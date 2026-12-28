#include "Deinflector.h"

#include <algorithm>

std::vector<Deinflection> Deinflector::transform(const std::string &source) const {
  std::vector<Deinflection> results{{source, 0, {}}};

  for (size_t i = 0; i < results.size(); ++i) {
    const Deinflection current = results[i]; // copy, push_back may reallocate
    const std::string &text = current.text;

    for (const DeinflectRule &rule : kDeinflectRules) {
      if (current.conditions && !(current.conditions & rule.conditionsIn)) continue;
      if (text.size() < rule.from.size()) continue;
      const size_t stem = text.size() - rule.from.size();
      if (rule.wholeWord && stem != 0) continue;
      if (text.compare(stem, std::string::npos, rule.from) != 0) continue;

      const bool cycle = std::any_of(current.trace.begin(), current.trace.end(), [&](const auto &f) {
        return f.first == &rule && f.second == text;
      });
      if (cycle) continue;

      Deinflection next{text.substr(0, stem), rule.conditionsOut, current.trace};
      next.text += rule.to;
      next.trace.insert(next.trace.begin(), {&rule, text});
      results.push_back(std::move(next));
    }
  }
  return results;
}
