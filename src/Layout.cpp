#include "Layout.h"

#include <algorithm>

#include "Config.h"
#include "Utf8.h"

namespace layout {

Box bounds(const Line &line) {
  if (line.chars.empty()) return {};
  double x0 = 1e18, y0 = 1e18, x1 = -1e18, y1 = -1e18;
  for (const Box &b : line.chars) {
    x0 = std::min(x0, b.x);
    y0 = std::min(y0, b.y);
    x1 = std::max(x1, b.x + b.w);
    y1 = std::max(y1, b.y + b.h);
  }
  return {x0, y0, x1 - x0, y1 - y0};
}

bool vertical(const Line &line) {
  Box b = bounds(line);
  return line.chars.size() > 1 && b.h > b.w * 1.5;
}

void repair(Line &line) {
  if (line.chars.size() < 2) return;
  Box b = bounds(line);
  bool v = vertical(line);
  double thickness = v ? b.w : b.h;
  bool usable = std::all_of(line.chars.begin(), line.chars.end(), [&](const Box &c) {
    return (v ? c.h : c.w) < thickness * 1.8;
  });
  if (usable) return;
  double step = (v ? b.h : b.w) / line.chars.size();
  for (size_t i = 0; i < line.chars.size(); ++i)
    line.chars[i] = v ? Box{b.x, b.y + i * step, b.w, step} : Box{b.x + i * step, b.y, step, b.h};
}

namespace {

// The column to the left (vertical) or the line below (horizontal), ignoring
// furigana and anything not right next to this one.
int nextLine(const std::vector<Line> &lines, size_t current) {
  const bool v = vertical(lines[current]);
  const Box a = bounds(lines[current]);
  const double thickness = v ? a.w : a.h;
  int best = -1;
  double bestGap = thickness * 1.8;
  for (size_t i = 0; i < lines.size(); ++i) {
    if (i == current || lines[i].chars.empty()) continue;
    const Box b = bounds(lines[i]);
    const double ratio = (v ? b.w : b.h) / thickness;
    if (ratio < 0.7 || ratio > 1.4) continue;
    const double gap = v ? a.x - (b.x + b.w) : b.y - (a.y + a.h);
    const double overlap = v ? std::min(a.y + a.h, b.y + b.h) - std::max(a.y, b.y)
                             : std::min(a.x + a.w, b.x + b.w) - std::max(a.x, b.x);
    if (gap > -thickness * 0.3 && gap < bestGap && overlap > 0) {
      best = (int)i;
      bestGap = gap;
    }
  }
  return best;
}

} // namespace

bool hitTest(const std::vector<Line> &lines, double px, double py, double width, double height,
             Hit &hit) {
  int found = -1;
  double smallest = 1e18;
  for (size_t i = 0; i < lines.size(); ++i) {
    const Box b = bounds(lines[i]);
    if (px < b.x - 2 || px > b.x + b.w + 2 || py < b.y - 2 || py > b.y + b.h + 2) continue;
    if (b.w * b.h < smallest) {
      smallest = b.w * b.h;
      found = (int)i;
    }
  }
  if (found < 0) return false;

  const Line &line = lines[found];
  const bool v = vertical(line);
  size_t index = 0;
  for (size_t i = 0; i < line.chars.size(); ++i)
    if ((v ? line.chars[i].y : line.chars[i].x) <= (v ? py : px)) index = i;

  std::vector<std::string> chars = utf8::splitChars(line.text);
  if (index >= chars.size()) return false;
  hit = {(size_t)found, index, utf8::join(chars, index, chars.size() - index)};

  const std::string &last = chars.back();
  const bool sentenceEnd =
      last == "。" || last == "」" || last == "』" || last == "！" || last == "？";
  if (chars.size() - index >= (size_t)config::kMaxLookupChars) return true;

  const Box b = bounds(line);
  const double thickness = v ? b.w : b.h;
  const double margin = thickness * 1.5; // a cut-off character may be dropped
  if (v ? b.y + b.h > height - margin : b.x + b.w > width - margin) {
    (v ? hit.moreBottom : hit.moreRight) = true; // this line itself is cut off
    return true;
  }
  if (sentenceEnd) return true;

  const int next = nextLine(lines, found);
  if (next < 0) { // the next line may be outside the picture altogether
    if (v) hit.moreLeft = b.x < thickness * 3;
    else hit.moreBottom = b.y + b.h > height - thickness * 3;
    return true;
  }
  hit.text += lines[next].text;
  const Box n = bounds(lines[next]);
  if ((v ? n.y : n.x) < margin) (v ? hit.moreTop : hit.moreLeft) = true; // its start is cut off
  return true;
}

} // namespace layout
