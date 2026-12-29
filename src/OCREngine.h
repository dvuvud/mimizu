#pragma once

#import <CoreGraphics/CoreGraphics.h>

#include <string>
#include <vector>

#include "Layout.h"

struct TextLine {
  std::string text;
  CGRect box;
  std::vector<CGRect> charBoxes;
};

// Recognised lines in the form hit testing wants.
std::vector<layout::Line> toLayout(const std::vector<TextLine> &lines);

class OCREngine {
public:
  std::vector<TextLine> recognize(CGImageRef image) const;
};
