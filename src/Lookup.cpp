#include "Lookup.h"

#include <algorithm>
#include <unordered_set>

#include "Config.h"
#include "Deinflector.h"
#include "Utf8.h"

namespace {

// JMdict part-of-speech tags to Yomitan's dictionary-form conditions.
uint32_t conditionsFor(const std::vector<std::string> &tags) {
  uint32_t c = 0;
  for (const std::string &t : tags) {
    if (t == "v1" || t == "v1-s") c |= kCondV1;
    else if (t.rfind("v5", 0) == 0) c |= kCondV5;
    else if (t == "vk") c |= kCondVk;
    else if (t == "vs-i" || t == "vs-s") c |= kCondVs;
    else if (t == "vz") c |= kCondVz;
    else if (t == "adj-i" || t == "adj-ix") c |= kCondAdjI;
  }
  return c;
}

std::string describe(const Deinflection &d) {
  std::string out;
  for (const auto &frame : d.trace) {
    if (!out.empty()) out += ", ";
    out += frame.first->name;
  }
  return out;
}

} // namespace

Lookup::Lookup(const Dictionary &dictionary, const Deinflector &deinflector)
    : dictionary_(dictionary), deinflector_(deinflector) {}

// Longest prefix first. At that length, keep both exact and deinflected matches.
std::optional<LookupResult> Lookup::lookupAt(const std::string &lineUtf8,
                                             size_t startCharIdx) const {
  std::vector<std::string> chars = utf8::splitChars(lineUtf8);
  if (startCharIdx >= chars.size()) return std::nullopt;

  size_t maxLen = std::min<size_t>(config::kMaxLookupChars, chars.size() - startCharIdx);

  for (size_t len = maxLen; len >= 1; --len) {
    LookupResult result{utf8::join(chars, startCharIdx, len), len, {}};
    std::unordered_set<const DictEntry *> seen;

    for (const Deinflection &d : deinflector_.transform(result.surface)) {
      for (const DictEntry *entry : dictionary_.lookupExact(d.text)) {
        if (d.conditions && !(d.conditions & conditionsFor(entry->pos))) continue;
        if (seen.insert(entry).second)
          result.matches.push_back({entry, describe(d), d.trace.size()});
      }
    }

    if (result.matches.empty()) continue;
    std::stable_sort(result.matches.begin(), result.matches.end(),
                     [](const Match &a, const Match &b) {
                       if (a.steps != b.steps) return a.steps < b.steps;
                       return a.entry->common > b.entry->common;
                     });
    return result;
  }

  return std::nullopt;
}
