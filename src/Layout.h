#pragma once

#include <string>
#include <vector>

// Geometry of recognised text. Coordinates have a top-left origin.
namespace layout {

struct Box {
  double x = 0, y = 0, w = 0, h = 0;
};

struct Line {
  std::string text;
  std::vector<Box> chars; // one per code point
};

struct Hit {
  size_t line = 0, index = 0;
  std::string text; // from the hit character on, including a wrapped continuation
  // Image edges past which the word might continue. Capture more that way.
  bool moreLeft = false, moreTop = false, moreRight = false, moreBottom = false;
};

Box bounds(const Line &line);
bool vertical(const Line &line);
// Replaces unusable character boxes (e.g. every one spanning the whole line)
// with an even split along the line.
void repair(Line &line);
// False if the point isn't on any line. width and height are the image's.
bool hitTest(const std::vector<Line> &lines, double px, double py, double width, double height,
             Hit &hit);

} // namespace layout
