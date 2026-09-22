#include "Lookup.h"

#include <unordered_set>

#include "Config.h"
#include "Deinflector.h"
#include "Utf8.h"

namespace {

constexpr int kMaxChainDepth = 3;

struct ChainResult {
  std::string reason;
  std::vector<const DictEntry *> entries;
};

std::optional<ChainResult> deinflectChain(const Dictionary &dictionary,
                                           const Deinflector &deinflector,
                                           const std::string &surface) {
  struct Item {
    std::string form;
    std::string reason;
  };

  std::vector<Item> frontier = {{surface, ""}};
  std::unordered_set<std::string> visited = {surface};

  for (int depth = 0; depth < kMaxChainDepth; ++depth) {
    std::vector<Item> next;
    for (const Item &item : frontier) {
      for (const Deinflection &d : deinflector.candidates(item.form)) {
        if (visited.count(d.baseForm)) continue;
        visited.insert(d.baseForm);

        std::string reason = item.reason.empty() ? d.reason : item.reason + ", " + d.reason;
        auto entries = dictionary.lookupExact(d.baseForm);
        if (!entries.empty()) return ChainResult{reason, entries};

        next.push_back({d.baseForm, reason});
      }
    }
    frontier = std::move(next);
    if (frontier.empty()) break;
  }
  return std::nullopt;
}

} // namespace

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

    if (auto chain = deinflectChain(dictionary_, deinflector_, candidate))
      return LookupResult{candidate, len, chain->reason, chain->entries};
  }

  return std::nullopt;
}
