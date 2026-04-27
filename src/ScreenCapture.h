#pragma once

#import <CoreGraphics/CoreGraphics.h>

class ScreenCapture {
public:
  static CGImageRef captureRect(CGRect cocoaRect);
};
