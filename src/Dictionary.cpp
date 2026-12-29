#include "Dictionary.h"

#include <sqlite3.h>

#include <algorithm>

namespace {
std::string column(sqlite3_stmt *s, int i) {
  const unsigned char *t = sqlite3_column_text(s, i);
  return t ? reinterpret_cast<const char *>(t) : "";
}
void bind(sqlite3_stmt *s, int i, const std::string &v) {
  sqlite3_bind_text(s, i, v.c_str(), (int)v.size(), SQLITE_TRANSIENT);
}
} // namespace

bool Dictionary::open(const std::string &dbPath) {
  close();
  if (sqlite3_open_v2(dbPath.c_str(), &db_, SQLITE_OPEN_READONLY, nullptr) != SQLITE_OK ||
      sqlite3_prepare_v2(db_,
                         "SELECT t.rowid, expression, reading, tags, rules, glossary, title,"
                         " score, d.id FROM terms t JOIN dicts d ON d.id = t.dict"
                         " WHERE expression = ?1 OR reading = ?1",
                         -1, &terms_, nullptr) != SQLITE_OK ||
      sqlite3_prepare_v2(db_,
                         "SELECT reading, kind, value, rank, title FROM meta m"
                         " JOIN dicts d ON d.id = m.dict WHERE expression = ?1 ORDER BY d.id",
                         -1, &meta_, nullptr) != SQLITE_OK) {
    close();
    return false;
  }
  return true;
}

void Dictionary::close() {
  sqlite3_finalize(terms_);
  sqlite3_finalize(meta_);
  sqlite3_close(db_);
  terms_ = meta_ = nullptr;
  db_ = nullptr;
}

std::string Dictionary::fingerprint() const {
  std::string out;
  sqlite3_stmt *s = nullptr;
  if (db_ && sqlite3_prepare_v2(db_, "SELECT fingerprint FROM info", -1, &s, nullptr) == SQLITE_OK &&
      sqlite3_step(s) == SQLITE_ROW)
    out = column(s, 0);
  sqlite3_finalize(s);
  return out;
}

std::vector<DictEntry> Dictionary::lookupExact(const std::string &key) const {
  std::vector<DictEntry> out;
  if (!terms_) return out;
  bind(terms_, 1, key);
  while (sqlite3_step(terms_) == SQLITE_ROW) {
    DictEntry e;
    e.id = sqlite3_column_int64(terms_, 0);
    e.expression = column(terms_, 1);
    e.reading = column(terms_, 2);
    e.tags = column(terms_, 3);
    e.rules = column(terms_, 4);
    e.glossary = column(terms_, 5);
    e.dictionary = column(terms_, 6);
    e.score = sqlite3_column_int(terms_, 7);
    e.dictionaryOrder = sqlite3_column_int(terms_, 8);
    out.push_back(std::move(e));
  }
  sqlite3_reset(terms_);
  return out;
}

TermInfo Dictionary::info(const std::string &expression, const std::string &reading) const {
  TermInfo info;
  if (!meta_) return info;
  bind(meta_, 1, expression);
  while (sqlite3_step(meta_) == SQLITE_ROW) {
    std::string r = column(meta_, 0);
    if (!r.empty() && r != reading) continue;
    std::string value = column(meta_, 2);
    if (sqlite3_column_int(meta_, 1) == 1) {
      if (info.pitch.find(value) == std::string::npos) info.pitch += value;
    } else {
      if (!info.frequency.empty()) info.frequency += ", ";
      info.frequency += column(meta_, 4) + ": " + value;
      info.rank = std::min<long>(info.rank, sqlite3_column_int64(meta_, 3));
    }
  }
  sqlite3_reset(meta_);
  return info;
}
