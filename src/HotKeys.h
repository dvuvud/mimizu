#pragma once

#include <functional>

#include "Settings.h"

// Carbon global hotkeys. Unlike an NSEvent monitor they consume the key press,
// so pressing the lookup key can't type over the text you just selected.
class HotKeys {
public:
  static void set(int slot, const Hotkey &hotkey, std::function<void()> action);
};
