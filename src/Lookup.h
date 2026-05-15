#pragma once

#include <optional>
#include <string>
#include <vector>

#include "Dictionary.h"

struct LookupResult {
  std::string surface;
  size_t charLength = 0;
  std::string reason;
  std::vector<const DictEntry *> entries;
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
