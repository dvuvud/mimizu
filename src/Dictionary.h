#pragma once

#include <string>
#include <vector>

struct sqlite3;
struct sqlite3_stmt;

struct DictEntry {
  long long id = 0;
  std::string expression;
  std::string reading;
  std::string tags;
  std::string rules; // Yomitan conditions, e.g. "v1" or "v5"
  std::string glossary;
  std::string dictionary;
  int dictionaryOrder = 0;
  int score = 0;
};

struct TermInfo {
  std::string frequency; // "Name: 123", comma separated
  std::string pitch;     // "[0][2]"
  long rank = 0x7fffffff; // lower is more common
};

class Dictionary {
public:
  Dictionary() = default;
  Dictionary(const Dictionary &) = delete;
  ~Dictionary() { close(); }

  bool open(const std::string &dbPath);
  void close();
  std::string fingerprint() const;

  // Matches either the written form or the reading.
  std::vector<DictEntry> lookupExact(const std::string &key) const;
  TermInfo info(const std::string &expression, const std::string &reading) const;

private:
  sqlite3 *db_ = nullptr;
  sqlite3_stmt *terms_ = nullptr;
  sqlite3_stmt *meta_ = nullptr;
};
