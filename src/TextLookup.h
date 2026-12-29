#pragma once

#include <cstdint>

#include "Lookup.h"

// Lookup on real text in other apps, via the Accessibility API. No OCR.
class TextLookup {
public:
  static void start(const Lookup &lookup);
  static void setHoverModifier(uint64_t modifier); // 0 disables hover
  // The box read around the pointer (points), and how long a reading is reused.
  static void setHoverBox(double width, double height, double cacheSeconds);
  // False if there is no Japanese selection, so the caller can fall back to OCR.
  static bool lookupSelection();
};
