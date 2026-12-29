#pragma once

#include <optional>
#include <string>
#include <vector>

#include "Dictionary.h"

// One headword, with its definitions from every dictionary that has it.
struct Match {
  std::string expression;
  std::string reading;
  std::string surface; // the text it matched
  std::string reason;  // inflection chain, empty for an exact match
  size_t steps = 0;
  TermInfo info;
  std::vector<DictEntry> definitions;
};

struct LookupResult {
  std::string surface; // longest match
  size_t charLength = 0;
  std::vector<Match> matches;
};

class Deinflector;

class Lookup {
public:
  Lookup(const Dictionary &dictionary, const Deinflector &deinflector);
  std::optional<LookupResult> lookupAt(const std::string &lineUtf8, size_t startCharIdx) const;

private:
  const Dictionary &dictionary_;
  const Deinflector &deinflector_;
};
