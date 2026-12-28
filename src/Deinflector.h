#pragma once

#include <string>
#include <utility>
#include <vector>

#include "DeinflectRules.h"

struct Deinflection {
  std::string text;
  uint32_t conditions = 0; // 0 means unchanged input, which matches anything
  // Applied rules and the text each was applied to, newest first.
  std::vector<std::pair<const DeinflectRule *, std::string>> trace;
};

// C++ port of Yomitan's LanguageTransformer.transform().
class Deinflector {
public:
  std::vector<Deinflection> transform(const std::string &source) const;
};
