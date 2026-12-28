#include "Dictionary.h"

#include "Config.h"

#include <fstream>
#include <iostream>
#include <sstream>

namespace {

void decodeEntitiesInPlace(std::string &s) {
  auto replaceAll = [&](const std::string &from, const std::string &to) {
    size_t pos = 0;
    while ((pos = s.find(from, pos)) != std::string::npos) {
      s.replace(pos, from.size(), to);
      pos += to.size();
    }
  };
  replaceAll("&lt;", "<");
  replaceAll("&gt;", ">");
  replaceAll("&quot;", "\"");
  replaceAll("&apos;", "'");
  replaceAll("&amp;", "&");
}

std::vector<std::string> extractAll(const std::string &block, const std::string &tag) {
  std::vector<std::string> out;
  const std::string openPrefix = "<" + tag;
  const std::string close = "</" + tag + ">";
  size_t pos = 0;
  while (true) {
    size_t openStart = block.find(openPrefix, pos);
    if (openStart == std::string::npos) break;
    size_t openEnd = block.find('>', openStart);
    if (openEnd == std::string::npos) break;
    size_t closeStart = block.find(close, openEnd);
    if (closeStart == std::string::npos) break;
    out.push_back(block.substr(openEnd + 1, closeStart - openEnd - 1));
    pos = closeStart + close.size();
  }
  return out;
}

std::string stripEntityMarkup(std::string s) {
  if (!s.empty() && s.front() == '&') s.erase(0, 1);
  if (!s.empty() && s.back() == ';') s.pop_back();
  return s;
}

} // namespace

void Dictionary::indexEntry(size_t idx) {
  const DictEntry &e = entries_[idx];
  if (!e.kanji.empty()) index_.emplace(e.kanji, idx);
  if (!e.reading.empty()) index_.emplace(e.reading, idx);
}

bool Dictionary::load(const std::string &jmdictPath) {
  std::ifstream file(jmdictPath, std::ios::binary);
  if (!file) {
    std::cerr << "Dictionary: could not open " << jmdictPath << "\n";
    return false;
  }

  std::ostringstream ss;
  ss << file.rdbuf();
  const std::string content = ss.str();

  size_t pos = 0;
  const std::string entryOpen = "<entry>";
  const std::string entryClose = "</entry>";

  while (true) {
    size_t start = content.find(entryOpen, pos);
    if (start == std::string::npos) break;
    size_t end = content.find(entryClose, start);
    if (end == std::string::npos) break;

    std::string block = content.substr(start, end - start);
    pos = end + entryClose.size();

    std::vector<std::string> kebs = extractAll(block, "keb");
    std::vector<std::string> rebs = extractAll(block, "reb");
    if (rebs.empty()) continue;

    DictEntry entry;
    entry.kanji = kebs.empty() ? "" : kebs.front();
    entry.reading = rebs.front();
    // JMdict frequency markers, used to rank common words first.
    for (const char *tag : {"ke_pri", "re_pri"})
      for (const std::string &p : extractAll(block, tag))
        if (p == "news1" || p == "ichi1" || p == "spec1" || p == "spec2" || p == "gai1")
          entry.common = true;

    for (const std::string &senseBlock : extractAll(block, "sense")) {
      for (std::string pos_ : extractAll(senseBlock, "pos"))
        entry.pos.push_back(stripEntityMarkup(pos_));
      for (std::string gloss : extractAll(senseBlock, "gloss")) {
        decodeEntitiesInPlace(gloss);
        entry.meanings.push_back(gloss);
      }
    }
    if (entry.meanings.empty()) continue;

    entries_.push_back(std::move(entry));
    size_t idx = entries_.size() - 1;
    for (const std::string &k : kebs) index_.emplace(k, idx);
    for (const std::string &r : rebs) index_.emplace(r, idx);
  }

  if (config::kDebugMode)
    std::cerr << "Dictionary: loaded " << entries_.size() << " entries\n";

  return !entries_.empty();
}

std::vector<const DictEntry *> Dictionary::lookupExact(const std::string &key) const {
  std::vector<const DictEntry *> results;
  auto range = index_.equal_range(key);
  for (auto it = range.first; it != range.second; ++it)
    results.push_back(&entries_[it->second]);
  return results;
}
