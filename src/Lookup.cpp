#include "Lookup.h"

#include <algorithm>
#include <set>
#include <sstream>

#include "Config.h"
#include "Deinflector.h"
#include "Utf8.h"

namespace {

uint32_t conditionsFor(const std::string &rules) {
  uint32_t c = 0;
  std::istringstream in(rules);
  for (std::string r; in >> r;) {
    if (r.rfind("v1", 0) == 0) c |= kCondV1;
    else if (r.rfind("v5", 0) == 0) c |= kCondV5;
    else if (r == "vk") c |= kCondVk;
    else if (r == "vs") c |= kCondVs;
    else if (r == "vz") c |= kCondVz;
    else if (r == "adj-i") c |= kCondAdjI;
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

// Katakana (U+30A1..U+30F6) to hiragana, so タベル finds たべる.
std::string hiragana(const std::string &s) {
  std::string out;
  for (const std::string &c : utf8::splitChars(s)) {
    if (c.size() == 3) {
      int cp = ((c[0] & 0x0F) << 12) | ((c[1] & 0x3F) << 6) | (c[2] & 0x3F);
      if (cp >= 0x30A1 && cp <= 0x30F6) {
        cp -= 0x60;
        out += char(0xE0 | (cp >> 12));
        out += char(0x80 | ((cp >> 6) & 0x3F));
        out += char(0x80 | (cp & 0x3F));
        continue;
      }
    }
    out += c;
  }
  return out;
}

} // namespace

Lookup::Lookup(const Dictionary &dictionary, const Deinflector &deinflector)
    : dictionary_(dictionary), deinflector_(deinflector) {}

// Longest prefix first; shorter words follow, as in Yomitan.
std::optional<LookupResult> Lookup::lookupAt(const std::string &lineUtf8,
                                             size_t startCharIdx) const {
  std::vector<std::string> chars = utf8::splitChars(lineUtf8);
  if (startCharIdx >= chars.size()) return std::nullopt;

  size_t maxLen = std::min<size_t>(config::kMaxLookupChars, chars.size() - startCharIdx);
  LookupResult result;
  std::set<long long> seen;

  for (size_t len = maxLen; len >= 1 && result.matches.size() < config::kMaxEntriesShown; --len) {
    const std::string surface = utf8::join(chars, startCharIdx, len);
    std::vector<std::string> variants{surface};
    if (hiragana(surface) != surface) variants.push_back(hiragana(surface));

    std::vector<Match> found;
    for (const std::string &variant : variants) {
      for (const Deinflection &d : deinflector_.transform(variant)) {
        for (DictEntry &e : dictionary_.lookupExact(d.text)) {
          if (d.conditions && !(d.conditions & conditionsFor(e.rules))) continue;
          if (!seen.insert(e.id).second) continue;
          auto it = std::find_if(found.begin(), found.end(), [&](const Match &m) {
            return m.expression == e.expression && m.reading == e.reading;
          });
          if (it == found.end()) {
            found.push_back({e.expression, e.reading, surface, describe(d), d.trace.size(), {}, {}});
            it = found.end() - 1;
          }
          it->definitions.push_back(std::move(e));
        }
      }
    }
    if (found.empty()) continue;

    auto best = [](const Match &m) {
      int score = m.definitions.front().score;
      for (const DictEntry &e : m.definitions) score = std::max(score, e.score);
      return score;
    };
    for (Match &m : found) {
      m.info = dictionary_.info(m.expression, m.reading);
      std::stable_sort(m.definitions.begin(), m.definitions.end(),
                       [](const DictEntry &a, const DictEntry &b) {
                         if (a.dictionaryOrder != b.dictionaryOrder)
                           return a.dictionaryOrder < b.dictionaryOrder;
                         return a.score > b.score;
                       });
    }
    std::stable_sort(found.begin(), found.end(), [&](const Match &a, const Match &b) {
      if (a.steps != b.steps) return a.steps < b.steps;
      if (a.info.rank != b.info.rank) return a.info.rank < b.info.rank;
      return best(a) > best(b);
    });

    if (!result.charLength) {
      result.surface = surface;
      result.charLength = len;
    }
    for (Match &m : found) {
      if (result.matches.size() >= config::kMaxEntriesShown) break;
      result.matches.push_back(std::move(m));
    }
  }

  if (result.matches.empty()) return std::nullopt;
  return result;
}
