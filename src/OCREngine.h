#pragma once

#import <CoreGraphics/CoreGraphics.h>

#include <string>
#include <vector>

struct TextLine {
  std::string text;
  CGRect box;
  std::vector<CGRect> charBoxes;
};

class OCREngine {
public:
  std::vector<TextLine> recognize(CGImageRef image) const;
};
