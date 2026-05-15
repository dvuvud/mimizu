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
  for (const GodanColumn &c : godanColumns()) {
    auto add = [&](const std::string &suffix, const std::string &reason) {
      rules_.push_back({suffix, c.dict, reason});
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
    add(c.aStem + "させられる", "causative passive");
    add(c.eStem + "る", "potential");
    add(c.eStem + "ば", "conditional");
    add(c.eStem, "imperative");
    add(c.oStem + "う", "volitional");
    add(c.teOn, "te-form");
    add(c.taOn, "past");
    for (const std::string &tail :
         {std::string("いる"), std::string("います"), std::string("いた"),
          std::string("いました"), std::string("いない"), std::string("いません"),
          std::string("る"), std::string("た"), std::string("ない"), std::string("も"),
          std::string("から")}) {
      add(c.teOn + tail, "progressive/te-form");
    }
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
