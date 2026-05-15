#pragma once

#include <string>
#include <vector>

struct Deinflection {
  std::string baseForm;
  std::string reason;
};

class Deinflector {
public:
  Deinflector();
  std::vector<Deinflection> candidates(const std::string &surface) const;

private:
  struct Rule {
    std::string suffix;
    std::string replacement;
    std::string reason;
  };
  std::vector<Rule> rules_;

  void addGodanRules();
  void addIchidanRules();
  void addAdjectiveRules();
};
