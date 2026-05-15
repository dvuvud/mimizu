#include "Lookup.h"

#include "Config.h"
#include "Deinflector.h"
#include "Utf8.h"

Lookup::Lookup(const Dictionary &dictionary, const Deinflector &deinflector)
    : dictionary_(dictionary), deinflector_(deinflector) {}

std::optional<LookupResult> Lookup::lookupAt(const std::string &lineUtf8,
                                              size_t startCharIdx) const {
  std::vector<std::string> chars = utf8::splitChars(lineUtf8);
  if (startCharIdx >= chars.size()) return std::nullopt;

  size_t maxLen = std::min<size_t>(config::kMaxLookupChars, chars.size() - startCharIdx);

  for (size_t len = maxLen; len >= 1; --len) {
    std::string candidate = utf8::join(chars, startCharIdx, len);

    auto entries = dictionary_.lookupExact(candidate);
    if (!entries.empty()) return LookupResult{candidate, len, "", entries};

    for (const Deinflection &d : deinflector_.candidates(candidate)) {
      auto deinflected = dictionary_.lookupExact(d.baseForm);
      if (!deinflected.empty()) return LookupResult{candidate, len, d.reason, deinflected};
    }
  }

  return std::nullopt;
}
