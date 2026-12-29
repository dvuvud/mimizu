#include <cstdio>
#include <filesystem>
#include <fstream>

#include "Deinflector.h"
#include "Dictionary.h"
#include "Importer.h"
#include "Layout.h"
#include "Lookup.h"

namespace {
int failures = 0;

void check(bool ok, const std::string &name) {
  if (ok) return;
  ++failures;
  std::printf("FAIL %s\n", name.c_str());
}

std::string entry(const std::string &k, const std::string &r, const std::string &pos) {
  return "<entry><k_ele><keb>" + k + "</keb></k_ele><r_ele><reb>" + r +
         "</reb></r_ele><sense><pos>&" + pos + ";</pos><gloss>x</gloss></sense></entry>\n";
}

// A line of square 10px characters.
layout::Line line(const std::string &text, int chars, double x, double y, bool vertical) {
  layout::Line l{text, {}};
  for (int i = 0; i < chars; ++i)
    l.chars.push_back({x + (vertical ? 0 : i * 10), y + (vertical ? i * 10 : 0), 10, 10});
  return l;
}
} // namespace

int main() {
  std::filesystem::create_directories("build/fixture");
  const std::string xml = "build/fixture/jmdict.xml", db = "build/fixture/test.db";
  std::ofstream(xml) << entry("食べる", "たべる", "v1") << entry("行く", "いく", "v5k-s")
                     << entry("為る", "する", "vs-i") << entry("下", "した", "n")
                     << entry("高い", "たかい", "adj-i") << entry("来る", "くる", "vk")
                     << entry("鯛", "たい", "n");
  if (!importer::build("build/fixture", xml, db)) return 1;
  Dictionary dict;
  if (!dict.open(db)) return 1;
  Deinflector deinflector;
  Lookup lookup(dict, deinflector);

  auto expect = [&](const std::string &text, const std::string &kanji, size_t chars) {
    auto result = lookup.lookupAt(text, 0);
    bool found = false;
    if (result && result->charLength == chars)
      for (const Match &m : result->matches) found |= m.expression == kanji;
    check(found, text + " -> " + kanji);
  };
  expect("食べさせられたくなかった", "食べる", 12);
  expect("食べちゃった", "食べる", 6);
  expect("行っとく", "行く", 4);
  expect("した", "下", 2);
  expect("した", "為る", 2);
  expect("高くなかった", "高い", 6);
  expect("来ませんでした", "来る", 7);
  expect("タベル", "食べる", 3);
  expect("鯛かった", "鯛", 1); // a noun can't be reached through an adjective rule

  // Vertical page, read right to left: 食べ / た。
  std::vector<layout::Line> page{line("私は食べ", 4, 100, 100, true), line("た。", 2, 85, 100, true)};
  layout::Hit hit;
  check(layout::hitTest(page, 105, 125, hit) && hit.text == "食べた。", "vertical wrap");
  check(!layout::hitTest(page, 300, 25, hit), "blank space");
  std::vector<layout::Line> flat{line("これは本", 4, 0, 0, false)};
  check(layout::hitTest(flat, 35, 5, hit) && hit.text == "本", "horizontal");

  double left, top;
  layout::anchor(200, 600, left, top);
  check(left == 140 && top == 40, "tall box: room below and to the left");
  layout::anchor(600, 100, left, top);
  check(left == 40 && top == 35, "wide box: room to the right and below");
  layout::anchor(185, 40, left, top);
  check(top == 20, "thin box: centred on the line");

  std::printf("%s\n", failures ? "tests failed" : "all tests passed");
  return failures ? 1 : 0;
}
