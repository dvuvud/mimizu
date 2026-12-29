#pragma once

#import <CoreGraphics/CoreGraphics.h>

#include "Lookup.h"

class LookupPopup {
public:
  static void show(CGPoint screenPoint, const LookupResult &result);
  static void hide();
  static bool contains(CGPoint screenPoint);
};
