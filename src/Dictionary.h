#pragma once

#include <string>
#include <unordered_map>
#include <vector>

struct DictEntry {
  std::string kanji;
  std::string reading;
  std::vector<std::string> pos;
  std::vector<std::string> meanings;
  bool common = false;
};

class Dictionary {
public:
  bool load(const std::string &jmdictPath);
  size_t entryCount() const { return entries_.size(); }

  std::vector<const DictEntry *> lookupExact(const std::string &key) const;

private:
  std::vector<DictEntry> entries_;
  std::unordered_multimap<std::string, size_t> index_;

  void indexEntry(size_t idx);
};
