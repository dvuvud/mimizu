#include <cstdio>
#include <fstream>

#include "Deinflector.h"
#include "Dictionary.h"
#include "Lookup.h"

namespace {
int failures = 0;

std::string entry(const std::string &k, const std::string &r, const std::string &pos) {
  return "<entry><k_ele><keb>" + k + "</keb></k_ele><r_ele><reb>" + r +
         "</reb></r_ele><sense><pos>&" + pos + ";</pos><gloss>x</gloss></sense></entry>\n";
}
} // namespace

int main() {
  const char *path = "build/fixture.xml";
  std::ofstream(path) << entry("食べる", "たべる", "v1") << entry("行く", "いく", "v5k-s")
                      << entry("為る", "する", "vs-i") << entry("下", "した", "n")
                      << entry("高い", "たかい", "adj-i") << entry("来る", "くる", "vk")
                      << entry("鯛", "たい", "n");
  Dictionary dict;
  if (!dict.load(path)) return 1;
  Deinflector deinflector;
  Lookup lookup(dict, deinflector);

  auto expect = [&](const std::string &text, const std::string &kanji, size_t chars) {
    auto result = lookup.lookupAt(text, 0);
    bool found = false;
    if (result && result->charLength == chars)
      for (const Match &m : result->matches) found |= m.entry->kanji == kanji;
    if (!found) {
      ++failures;
      std::printf("FAIL %s -> %s\n", text.c_str(), kanji.c_str());
    }
  };
  expect("食べさせられたくなかった", "食べる", 12);
  expect("食べちゃった", "食べる", 6);
  expect("行っとく", "行く", 4);
  expect("した", "下", 2);
  expect("した", "為る", 2);
  expect("高くなかった", "高い", 6);
  expect("来ませんでした", "来る", 7);
  // A noun must not be reachable through a verb or adjective rule.
  expect("鯛かった", "鯛", 1);

  std::printf("%s\n", failures ? "tests failed" : "all tests passed");
  return failures ? 1 : 0;
}
