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
};
