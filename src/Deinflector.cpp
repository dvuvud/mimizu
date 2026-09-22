#include "Deinflector.h"

#include <algorithm>

namespace {

struct GodanColumn {
  std::string dict;
  std::string iStem;
  std::string aStem;
  std::string eStem;
  std::string oStem;
  std::string teOn;
  std::string taOn;
};

const std::vector<GodanColumn> &godanColumns() {
  static const std::vector<GodanColumn> cols = {
      {"う", "い", "わ", "え", "お", "って", "った"},
      {"く", "き", "か", "け", "こ", "いて", "いた"},
      {"ぐ", "ぎ", "が", "げ", "ご", "いで", "いだ"},
      {"す", "し", "さ", "せ", "そ", "して", "した"},
      {"つ", "ち", "た", "て", "と", "って", "った"},
      {"ぬ", "に", "な", "ね", "の", "んで", "んだ"},
      {"ぶ", "び", "ば", "べ", "ぼ", "んで", "んだ"},
      {"む", "み", "ま", "め", "も", "んで", "んだ"},
      {"る", "り", "ら", "れ", "ろ", "って", "った"},
  };
  return cols;
}

} // namespace

Deinflector::Deinflector() {
  addGodanRules();
  addIchidanRules();
  addAdjectiveRules();
}

void Deinflector::addGodanRules() {
  static const std::vector<std::string> progressiveTails = {
      "いる", "います", "いた", "いました", "いない", "いません",
      "る",   "た",     "ない", "も",       "から"};

  for (const GodanColumn &c : godanColumns()) {
    auto add = [&](const std::string &suffix, const std::string &reason) {
      rules_.push_back({suffix, c.dict, reason});
    };
    auto addChain = [&](const std::string &auxStem) {
      for (const std::string &tail : progressiveTails)
        rules_.push_back({auxStem + "て" + tail, auxStem + "る", "progressive"});
    };
    add(c.iStem + "ます", "polite");
    add(c.iStem + "ました", "polite past");
    add(c.iStem + "ません", "polite negative");
    add(c.iStem + "ませんでした", "polite past negative");
    add(c.iStem + "たい", "want to");
    add(c.iStem + "たかった", "wanted to");
    add(c.iStem + "たくない", "don't want to");
    add(c.iStem + "たくなかった", "didn't want to");
    add(c.iStem + "ながら", "while doing");
    add(c.iStem + "なさい", "polite command");
    add(c.aStem + "ない", "negative");
    add(c.aStem + "なかった", "past negative");
    add(c.aStem + "れる", "passive");
    add(c.aStem + "れない", "passive negative");
    add(c.aStem + "れた", "passive past");
    add(c.aStem + "せる", "causative");
    add(c.aStem + "せない", "causative negative");
    add(c.aStem + "せた", "causative past");
    add(c.aStem + "せられる", "causative passive");
    add(c.aStem + "せられない", "causative passive negative");
    add(c.aStem + "せられなかった", "causative passive past negative");
    add(c.aStem + "せられた", "causative passive past");
    add(c.aStem + "せられます", "causative passive polite");
    add(c.aStem + "せられました", "causative passive polite past");
    add(c.aStem + "せられません", "causative passive polite negative");
    add(c.aStem + "せられませんでした", "causative passive polite past negative");
    if (c.dict != "す") {
      add(c.aStem + "される", "causative passive (contracted)");
      add(c.aStem + "されない", "causative passive negative (contracted)");
      add(c.aStem + "されなかった", "causative passive past negative (contracted)");
      add(c.aStem + "された", "causative passive past (contracted)");
      add(c.aStem + "されます", "causative passive polite (contracted)");
      add(c.aStem + "されました", "causative passive polite past (contracted)");
      add(c.aStem + "されません", "causative passive polite negative (contracted)");
      add(c.aStem + "されませんでした", "causative passive polite past negative (contracted)");
    }
    add(c.eStem + "る", "potential");
    add(c.eStem + "ば", "conditional");
    add(c.eStem, "imperative");
    add(c.oStem + "う", "volitional");
    add(c.teOn, "te-form");
    add(c.taOn, "past");
    for (const std::string &tail : progressiveTails) add(c.teOn + tail, "progressive/te-form");

    addChain(c.aStem + "られ");
    addChain(c.aStem + "せ");
    addChain(c.aStem + "せられ");
    if (c.dict != "す") addChain(c.aStem + "され");
    addChain(c.eStem);
  }
}

void Deinflector::addIchidanRules() {
  static const std::vector<std::pair<std::string, std::string>> suffixes = {
      {"ます", "polite"},
      {"ました", "polite past"},
      {"ません", "polite negative"},
      {"ませんでした", "polite past negative"},
      {"たい", "want to"},
      {"たかった", "wanted to"},
      {"たくない", "don't want to"},
      {"たくなかった", "didn't want to"},
      {"ない", "negative"},
      {"なかった", "past negative"},
      {"られる", "potential/passive"},
      {"られない", "potential/passive negative"},
      {"られた", "potential/passive past"},
      {"させる", "causative"},
      {"させない", "causative negative"},
      {"させた", "causative past"},
      {"させられる", "causative passive"},
      {"させられない", "causative passive negative"},
      {"させられなかった", "causative passive past negative"},
      {"させられた", "causative passive past"},
      {"させられます", "causative passive polite"},
      {"させられました", "causative passive polite past"},
      {"させられません", "causative passive polite negative"},
      {"させられませんでした", "causative passive polite past negative"},
      {"よう", "volitional"},
      {"れば", "conditional"},
      {"ろ", "imperative"},
      {"よ", "imperative"},
      {"て", "te-form"},
      {"た", "past"},
      {"ている", "progressive"},
      {"ています", "progressive polite"},
      {"ていた", "progressive past"},
      {"ていました", "progressive polite past"},
      {"ていない", "progressive negative"},
      {"ていません", "progressive polite negative"},
      {"てる", "progressive (colloquial)"},
      {"てた", "progressive past (colloquial)"},
      {"てない", "progressive negative (colloquial)"},
  };
  for (const auto &[suffix, reason] : suffixes) rules_.push_back({suffix, "る", reason});

  static const std::vector<std::string> progressiveTails = {
      "いる", "います", "いた", "いました", "いない", "いません",
      "る",   "た",     "ない", "も",       "から"};
  for (const std::string &aux : {std::string("られ"), std::string("させ"), std::string("させられ")})
    for (const std::string &tail : progressiveTails)
      rules_.push_back({aux + "て" + tail, aux + "る", "progressive"});
}

void Deinflector::addAdjectiveRules() {
  static const std::vector<std::pair<std::string, std::string>> iAdj = {
      {"くない", "negative"},       {"くなかった", "past negative"},
      {"かった", "past"},           {"くて", "te-form"},
      {"く", "adverbial"},          {"すぎる", "too much"},
      {"そう", "seems"},            {"かろう", "volitional"},
  };
  for (const auto &[suffix, reason] : iAdj) rules_.push_back({suffix, "い", reason});

  static const std::vector<std::pair<std::string, std::string>> copula = {
      {"だった", "past"},   {"でした", "polite past"}, {"じゃない", "negative"},
      {"じゃなかった", "past negative"}, {"ではない", "negative"},
      {"ではなかった", "past negative"}, {"です", "polite"},
      {"だ", "plain"},      {"に", "adverbial"},
  };
  for (const auto &[suffix, reason] : copula) rules_.push_back({suffix, "", reason});
}

std::vector<Deinflection> Deinflector::candidates(const std::string &surface) const {
  std::vector<Deinflection> out;
  for (const Rule &r : rules_) {
    if (surface.size() < r.suffix.size()) continue;
    if (surface.compare(surface.size() - r.suffix.size(), r.suffix.size(), r.suffix) != 0)
      continue;
    std::string stem = surface.substr(0, surface.size() - r.suffix.size());
    std::string base = stem + r.replacement;
    if (base.empty() || base == surface) continue;
    out.push_back({base, r.reason});
  }
  return out;
}
