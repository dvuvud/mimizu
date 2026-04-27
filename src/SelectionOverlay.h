#pragma once

#import <CoreGraphics/CoreGraphics.h>

#include <functional>

class SelectionOverlay {
public:
  static void begin(std::function<void(bool, CGRect)> onComplete);
};
