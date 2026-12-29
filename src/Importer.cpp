#include "Importer.h"

#include <sqlite3.h>
#include <zlib.h>

#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iterator>
#include <vector>

#include "Json.h"

namespace fs = std::filesystem;

namespace {

constexpr const char *kSchemaVersion = "1";

std::string readFile(const std::string &path) {
  std::ifstream in(path, std::ios::binary);
  return {std::istreambuf_iterator<char>(in), std::istreambuf_iterator<char>()};
}

std::vector<std::string> zipsIn(const std::string &dir) {
  std::vector<std::string> out;
  std::error_code ec;
  for (const auto &e : fs::directory_iterator(dir, ec))
    if (e.path().extension() == ".zip") out.push_back(e.path().string());
  std::sort(out.begin(), out.end());
  return out;
}

// --- zip -------------------------------------------------------------------

uint32_t le(const std::string &d, size_t at, int bytes) {
  uint32_t v = 0;
  for (int i = bytes - 1; i >= 0; --i) v = (v << 8) | (at + i < d.size() ? (uint8_t)d[at + i] : 0);
  return v;
}

std::string inflateRaw(const char *data, size_t size, size_t outSize) {
  std::string out(outSize, '\0');
  z_stream z{};
  if (inflateInit2(&z, -MAX_WBITS) != Z_OK) return "";
  z.next_in = (Bytef *)data;
  z.avail_in = (uInt)size;
  z.next_out = (Bytef *)&out[0];
  z.avail_out = (uInt)outSize;
  int status = inflate(&z, Z_FINISH);
  inflateEnd(&z);
  return status == Z_STREAM_END ? out : "";
}

void forEachZipEntry(const std::string &zip,
                     const std::function<bool(const std::string &)> &wanted,
                     const std::function<void(const std::string &, const std::string &)> &use) {
  if (zip.size() < 22) return;
  size_t end = zip.size() - 22;
  while (end > 0 && le(zip, end, 4) != 0x06054b50) --end;
  uint32_t count = le(zip, end + 10, 2);
  size_t at = le(zip, end + 16, 4);

  for (uint32_t i = 0; i < count && le(zip, at, 4) == 0x02014b50; ++i) {
    uint32_t method = le(zip, at + 10, 2), packed = le(zip, at + 20, 4),
             size = le(zip, at + 24, 4), nameLen = le(zip, at + 28, 2);
    size_t local = le(zip, at + 42, 4);
    std::string name = zip.substr(at + 46, nameLen);
    at += 46 + nameLen + le(zip, at + 30, 2) + le(zip, at + 32, 2);
    if (!wanted(name)) continue;

    size_t data = local + 30 + le(zip, local + 26, 2) + le(zip, local + 28, 2);
    if (data + packed > zip.size()) continue;
    if (method == 0) use(name, zip.substr(data, packed));
    else if (method == 8) use(name, inflateRaw(zip.data() + data, packed, size));
  }
}

// --- Yomitan structured content to plain text ------------------------------
// Line prefixes the popup styles: "▸ " example, "\t" secondary text.

void newline(std::string &out) {
  while (!out.empty() && out.back() == ' ') out.pop_back();
  if (!out.empty() && out.back() != '\n') out += '\n';
}

void render(const Json &node, std::string &out) {
  if (node.type == Json::String) {
    out += node.string;
    return;
  }
  if (node.type == Json::Array) {
    for (const Json &child : node.array) render(child, out);
    return;
  }
  if (node.type != Json::Object) return;

  const std::string &tag = node["tag"].string;
  const std::string &kind = node["data"]["content"].string;
  if (tag == "rt" || tag == "rp" || tag == "img" || kind == "attribution" ||
      kind == "attribution-footnote" || kind == "forms" || kind == "graphic")
    return;

  const Json &content = node["content"];
  if (node["data"]["class"].string == "tag") { // part of speech, usage, field
    out += "[";
    render(content, out);
    out += "] ";
    return;
  }
  if (kind == "glossary" && content.type == Json::Array) {
    newline(out);
    for (size_t i = 0; i < content.array.size(); ++i) {
      if (i) out += "; ";
      render(content.array[i]["content"], out);
    }
    newline(out);
    return;
  }

  const bool block = tag == "div" || tag == "ul" || tag == "ol" || tag == "li" || tag == "tr" ||
                     tag == "p" || tag == "br" || tag == "details" || tag == "summary";
  if (block) newline(out);
  if (kind == "sense") { // Jitendex puts the circled number in the list style
    std::string marker = node["style"]["listStyleType"].string;
    marker.erase(std::remove(marker.begin(), marker.end(), '"'), marker.end());
    if (!marker.empty()) out += marker + " ";
  }
  if (kind == "example-sentence-a") out += "▸ ";
  else if (node["data"]["class"].string == "extra-box" && kind != "example-sentence") out += "\t";
  else if (kind == "example-sentence-b") out += "\t";

  if (kind == "sense-note" || kind == "info-gloss" || kind == "lang-source" || kind == "xref" ||
      kind == "antonym") {
    std::string inner;
    render(content, inner);
    std::replace(inner.begin(), inner.end(), '\n', ' ');
    out += inner;
  } else {
    render(content, out);
  }
  if (tag == "td" || tag == "th") out += " ";
  if (block) newline(out);
}

std::string renderGlossary(const Json &glossary) {
  std::string out, plain;
  for (const Json &item : glossary.array) {
    if (item.type == Json::String || item["type"].string == "text") {
      if (!plain.empty()) plain += "; ";
      plain += item.type == Json::String ? item.string : item["text"].string;
    } else if (item["type"].string == "structured-content") {
      newline(out);
      render(item["content"], out);
    }
  }
  if (!plain.empty()) {
    newline(out);
    out += plain;
  }
  while (!out.empty() && (out.back() == '\n' || out.back() == ' ')) out.pop_back();
  return out;
}

// --- database --------------------------------------------------------------

struct Db {
  sqlite3 *db = nullptr;
  sqlite3_stmt *term = nullptr, *meta = nullptr, *dict = nullptr;
  size_t terms = 0, metas = 0;
  int dicts = 0;

  ~Db() {
    sqlite3_finalize(term);
    sqlite3_finalize(meta);
    sqlite3_finalize(dict);
    sqlite3_close(db);
  }
  bool exec(const char *sql) { return sqlite3_exec(db, sql, 0, 0, 0) == SQLITE_OK; }
  static void text(sqlite3_stmt *s, int i, const std::string &v) {
    sqlite3_bind_text(s, i, v.c_str(), (int)v.size(), SQLITE_TRANSIENT);
  }
  static void step(sqlite3_stmt *s) {
    sqlite3_step(s);
    sqlite3_reset(s);
  }
  bool open(const std::string &path) {
    if (sqlite3_open(path.c_str(), &db) != SQLITE_OK) return false;
    return exec("PRAGMA journal_mode=OFF; PRAGMA synchronous=OFF; BEGIN;"
                "CREATE TABLE terms(expression TEXT, reading TEXT, tags TEXT, rules TEXT,"
                " score INTEGER, glossary TEXT, dict INTEGER);"
                "CREATE TABLE meta(expression TEXT, reading TEXT, kind INTEGER, value TEXT,"
                " rank INTEGER, dict INTEGER);"
                "CREATE TABLE dicts(id INTEGER PRIMARY KEY, title TEXT);"
                "CREATE TABLE info(fingerprint TEXT);") &&
           sqlite3_prepare_v2(db, "INSERT INTO terms VALUES(?,?,?,?,?,?,?)", -1, &term, 0) ==
               SQLITE_OK &&
           sqlite3_prepare_v2(db, "INSERT INTO meta VALUES(?,?,?,?,?,?)", -1, &meta, 0) ==
               SQLITE_OK &&
           sqlite3_prepare_v2(db, "INSERT INTO dicts VALUES(?,?)", -1, &dict, 0) == SQLITE_OK;
  }
  int addDictionary(const std::string &title) {
    sqlite3_bind_int(dict, 1, ++dicts);
    text(dict, 2, title);
    step(dict);
    return dicts;
  }
  void addTerm(const std::string &expression, const std::string &reading, const std::string &tags,
               const std::string &rules, int score, const std::string &glossary, int id) {
    if (expression.empty() || glossary.empty()) return;
    text(term, 1, expression);
    text(term, 2, reading.empty() ? expression : reading);
    text(term, 3, tags);
    text(term, 4, rules);
    sqlite3_bind_int(term, 5, score);
    text(term, 6, glossary);
    sqlite3_bind_int(term, 7, id);
    step(term);
    ++terms;
  }
  void addMeta(const std::string &expression, const std::string &reading, int kind,
               const std::string &value, long rank, int id) {
    text(meta, 1, expression);
    text(meta, 2, reading);
    sqlite3_bind_int(meta, 3, kind);
    text(meta, 4, value);
    sqlite3_bind_int64(meta, 5, rank);
    sqlite3_bind_int(meta, 6, id);
    step(meta);
    ++metas;
  }
};

std::string plainNumber(double n) { return std::to_string((long long)n); }

// term_meta_bank rows: [term, "freq" | "pitch", data]
void importMeta(Db &db, const Json &row, bool occurrence, int id) {
  const std::string &word = row.at(0).string;
  const std::string &mode = row.at(1).string;
  const Json &data = row.at(2);
  const std::string &reading = data["reading"].string;

  if (mode == "pitch") {
    std::string value;
    for (const Json &p : data["pitches"].array) {
      if (p["position"].type != Json::Number) continue;
      value += "[" + plainNumber(p["position"].number) + "]";
    }
    if (!value.empty()) db.addMeta(word, reading, 1, value, 0, id);
  } else if (mode == "freq") {
    const Json &f = data["frequency"].type == Json::Null ? data : data["frequency"];
    const Json &v = f.type == Json::Object ? f["value"] : f;
    long rank = v.type == Json::Number ? (long)v.number : std::atol(v.string.c_str());
    std::string shown = f["displayValue"].string;
    if (shown.empty()) shown = v.type == Json::Number ? plainNumber(v.number) : v.string;
    db.addMeta(word, reading, 0, shown, occurrence ? -rank : rank, id);
  }
}

void importZip(Db &db, const std::string &path) {
  std::string zip = readFile(path);
  std::string title = fs::path(path).stem().string();
  bool occurrence = false;
  forEachZipEntry(
      zip, [](const std::string &n) { return n == "index.json"; },
      [&](const std::string &, const std::string &data) {
        Json index = Json::parse(data);
        if (!index["title"].string.empty()) title = index["title"].string;
        occurrence = index["frequencyMode"].string == "occurrence-based";
      });
  title = title.substr(0, title.find(" ["));
  int id = db.addDictionary(title);

  auto isBank = [](const std::string &n) {
    return n.rfind("term_bank_", 0) == 0 || n.rfind("term_meta_bank_", 0) == 0;
  };
  forEachZipEntry(zip, isBank, [&](const std::string &name, const std::string &data) {
    Json bank = Json::parse(data);
    for (const Json &row : bank.array) {
      if (name.rfind("term_meta_", 0) == 0) {
        importMeta(db, row, occurrence, id);
        continue;
      }
      // [expression, reading, definitionTags, rules, score, glossary, sequence, termTags]
      db.addTerm(row.at(0).string, row.at(1).string, row.at(2).string, row.at(3).string,
                 (int)row.at(4).number, renderGlossary(row.at(5)), id);
    }
  });
  std::fprintf(stderr, "[Mimizu] Imported %s\n", title.c_str());
}

// --- JMdict XML ------------------------------------------------------------

std::vector<std::string> tags(const std::string &block, const std::string &tag) {
  std::vector<std::string> out;
  const std::string open = "<" + tag, close = "</" + tag + ">";
  for (size_t pos = 0; (pos = block.find(open, pos)) != std::string::npos;) {
    size_t after = pos + open.size();
    if (after >= block.size() || (block[after] != '>' && block[after] != ' ')) {
      pos = after;
      continue;
    }
    size_t start = block.find('>', pos), end = block.find(close, pos);
    if (start == std::string::npos || end == std::string::npos || end < start) break;
    out.push_back(block.substr(start + 1, end - start - 1));
    pos = end + close.size();
  }
  return out;
}

std::string decode(std::string s) {
  static const std::pair<const char *, const char *> entities[] = {
      {"&lt;", "<"}, {"&gt;", ">"}, {"&quot;", "\""}, {"&apos;", "'"}, {"&amp;", "&"}};
  for (const auto &[from, to] : entities)
    for (size_t p = 0; (p = s.find(from, p)) != std::string::npos; ++p)
      s.replace(p, std::string(from).size(), to);
  // DTD entities such as &v5k; become the bare code.
  if (s.size() > 2 && s.front() == '&' && s.back() == ';') s = s.substr(1, s.size() - 2);
  return s;
}

std::string join(const std::vector<std::string> &parts, const char *sep) {
  std::string out;
  for (const auto &p : parts) out += (out.empty() ? "" : sep) + decode(p);
  return out;
}

void importXml(Db &db, const std::string &path) {
  const std::string xml = readFile(path);
  if (xml.empty()) return;
  int id = db.addDictionary("JMdict");

  for (size_t pos = 0; (pos = xml.find("<entry>", pos)) != std::string::npos;) {
    size_t end = xml.find("</entry>", pos);
    if (end == std::string::npos) break;
    const std::string block = xml.substr(pos, end - pos);
    pos = end;

    std::vector<std::string> kebs = tags(block, "keb"), rebs = tags(block, "reb");
    if (rebs.empty()) continue;

    std::string glossary, rules;
    int score = 0, number = 0;
    for (const char *t : {"ke_pri", "re_pri"})
      for (const std::string &p : tags(block, t))
        if (p == "news1" || p == "ichi1" || p == "spec1" || p == "spec2" || p == "gai1")
          score = 100;

    std::vector<std::string> senses = tags(block, "sense");
    for (const std::string &sense : senses) {
      std::vector<std::string> info = tags(sense, "pos");
      for (const std::string &p : info) {
        std::string code = decode(p), rule;
        if (code.rfind("v1", 0) == 0) rule = "v1";
        else if (code.rfind("v5", 0) == 0) rule = "v5";
        else if (code == "vk" || code == "vz") rule = code;
        else if (code == "vs-i" || code == "vs-s") rule = "vs";
        else if (code == "adj-i" || code == "adj-ix") rule = "adj-i";
        if (!rule.empty() && rules.find(rule) == std::string::npos) rules += rule + " ";
      }
      for (const char *t : {"field", "misc", "dial"})
        for (const std::string &v : tags(sense, t)) info.push_back(v);

      newline(glossary);
      if (senses.size() > 1) glossary += std::to_string(++number) + ". ";
      if (!info.empty()) glossary += "[" + join(info, ", ") + "] ";
      glossary += join(tags(sense, "gloss"), "; ");
      if (auto notes = tags(sense, "s_inf"); !notes.empty())
        glossary += "\n\tNote: " + join(notes, "; ");
      std::vector<std::string> refs = tags(sense, "xref");
      if (!refs.empty()) glossary += "\n\tSee also: " + join(refs, ", ");
      if (auto ant = tags(sense, "ant"); !ant.empty()) glossary += "\n\tOpposite: " + join(ant, ", ");
      // Only present in the JMdict_e_examp edition.
      for (const std::string &example : tags(sense, "example")) {
        std::vector<std::string> sentences = tags(example, "ex_sent");
        if (sentences.size() < 2) continue;
        glossary += "\n▸ " + decode(sentences[0]) + "\n\t" + decode(sentences[1]);
      }
    }

    // One row per spelling, so every variant can be looked up.
    auto add = [&](const std::string &e, const std::string &r) {
      db.addTerm(e, r, "", rules, score, glossary, id);
    };
    for (const std::string &k : kebs) add(k, rebs.front());
    for (size_t i = kebs.empty() ? 0 : 1; i < rebs.size(); ++i)
      add(kebs.empty() ? rebs[i] : kebs.front(), rebs[i]);
  }
}

} // namespace

std::string importer::fingerprint(const std::string &dictionaryDir, const std::string &jmdictXml) {
  std::string out = kSchemaVersion;
  std::vector<std::string> files = zipsIn(dictionaryDir);
  files.push_back(jmdictXml);
  for (const std::string &f : files) {
    std::error_code ec;
    auto size = fs::file_size(f, ec);
    if (ec) continue;
    auto time = fs::last_write_time(f, ec).time_since_epoch().count();
    out += "|" + fs::path(f).filename().string() + ":" + std::to_string(size) + ":" +
           std::to_string((long long)time);
  }
  return out;
}

bool importer::build(const std::string &dictionaryDir, const std::string &jmdictXml,
                     const std::string &dbPath) {
  const std::string temp = dbPath + ".tmp";
  std::remove(temp.c_str());
  {
    Db db;
    if (!db.open(temp)) return false;
    for (const std::string &zip : zipsIn(dictionaryDir)) importZip(db, zip);
    if (db.terms == 0) importXml(db, jmdictXml);
    if (db.terms == 0) {
      std::remove(temp.c_str());
      return false;
    }
    sqlite3_stmt *info = nullptr;
    sqlite3_prepare_v2(db.db, "INSERT INTO info VALUES(?)", -1, &info, 0);
    Db::text(info, 1, fingerprint(dictionaryDir, jmdictXml));
    Db::step(info);
    sqlite3_finalize(info);
    if (!db.exec("CREATE INDEX t_e ON terms(expression); CREATE INDEX t_r ON terms(reading);"
                 "CREATE INDEX m_e ON meta(expression); COMMIT;"))
      return false;
    std::fprintf(stderr, "[Mimizu] %zu words, %zu frequency/pitch records\n", db.terms, db.metas);
  }
  return std::rename(temp.c_str(), dbPath.c_str()) == 0;
}
