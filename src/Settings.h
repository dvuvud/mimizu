#pragma once

#include <cstdint>
#include <string>

struct Hotkey {
  unsigned short keyCode = 0;
  uint64_t modifierMask = 0;
};

class Settings {
public:
  static Settings load();
  void ensureFileExists() const;
  std::string filePath() const;

  Hotkey hotkey;
  std::string hotkeyDescription;
  Hotkey snipHotkey;
  uint64_t hoverModifier = 0; // 0 = hover lookup off
  Hotkey regionHotkey;
  double hoverWidth = 0, hoverHeight = 0; // points
  double hoverCacheSeconds = 0;

  // Rewrites just the hover_region line, keeping everything else.
  void saveHoverRegion(double width, double height);
};
