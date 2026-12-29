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
};

Box bounds(const Line &line);
bool vertical(const Line &line);
// Replaces unusable character boxes (e.g. every one spanning the whole line)
// with an even split along the line.
void repair(Line &line);
// False if the point isn't on any line.
bool hitTest(const std::vector<Line> &lines, double px, double py, Hit &hit);

// Where the pointer sits inside a hover box of this size, from its top-left.
// Tall boxes are taken as vertical text (read down, then left), wide ones as
// horizontal, so most of the box lies in the reading direction.
void anchor(double width, double height, double &fromLeft, double &fromTop);

} // namespace layout
