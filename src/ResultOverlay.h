#pragma once

#import <CoreGraphics/CoreGraphics.h>

#include <vector>

#include "Lookup.h"
#include "OCREngine.h"

class ResultOverlay {
public:
  static void show(CGRect cocoaRect, CGImageRef capturedImage, std::vector<TextLine> lines,
                    const Lookup &lookup);
};
