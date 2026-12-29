#include "Settings.h"

#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <algorithm>
#include <fstream>
#include <sstream>
#include <unordered_map>
#include <vector>

#include "Config.h"
#include "ResourcePaths.h"

namespace {

std::string trim(const std::string &s) {
  size_t start = s.find_first_not_of(" \t\r\n");
  if (start == std::string::npos) return "";
  size_t end = s.find_last_not_of(" \t\r\n");
  return s.substr(start, end - start + 1);
}

std::string lower(std::string s) {
  for (char &c : s) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  return s;
}

std::vector<std::string> split(const std::string &s, char delim) {
  std::vector<std::string> parts;
  std::stringstream ss(s);
  std::string part;
  while (std::getline(ss, part, delim)) parts.push_back(trim(part));
  return parts;
}

unsigned short keyCodeForName(const std::string &name) {
  static const std::unordered_map<std::string, unsigned short> table = {
      {"a", 0x00}, {"s", 0x01}, {"d", 0x02}, {"f", 0x03}, {"h", 0x04}, {"g", 0x05},
      {"z", 0x06}, {"x", 0x07}, {"c", 0x08}, {"v", 0x09}, {"section", 0x0A}, {"b", 0x0B},
      {"q", 0x0C}, {"w", 0x0D}, {"e", 0x0E}, {"r", 0x0F}, {"y", 0x10}, {"t", 0x11},
      {"1", 0x12}, {"2", 0x13}, {"3", 0x14}, {"4", 0x15}, {"6", 0x16}, {"5", 0x17},
      {"9", 0x19}, {"7", 0x1A}, {"8", 0x1C}, {"0", 0x1D}, {"o", 0x1F}, {"u", 0x20},
      {"i", 0x22}, {"p", 0x23}, {"return", 0x24}, {"l", 0x25}, {"j", 0x26}, {"k", 0x28},
      {"n", 0x2D}, {"m", 0x2E}, {"tab", 0x30}, {"space", 0x31}, {"escape", 0x35},
  };
  auto it = table.find(lower(name));
  return it != table.end() ? it->second : 0x0A;
}

uint64_t modifierForName(const std::string &name) {
  std::string n = lower(name);
  if (n == "cmd" || n == "command") return config::kModifierFlagCommand;
  if (n == "ctrl" || n == "control") return config::kModifierFlagControl;
  if (n == "opt" || n == "option" || n == "alt") return config::kModifierFlagOption;
  if (n == "shift") return config::kModifierFlagShift;
  return 0;
}

Hotkey parseHotkey(const std::string &value) {
  std::vector<std::string> parts = split(value, '+');
  Hotkey hk;
  if (parts.empty()) {
    hk.keyCode = keyCodeForName(config::kDefaultHotkey);
    return hk;
  }
  for (size_t i = 0; i + 1 < parts.size(); ++i) hk.modifierMask |= modifierForName(parts[i]);
  hk.keyCode = keyCodeForName(parts.back());
  return hk;
}

}

Settings Settings::load() {
  Settings settings;
  settings.ensureFileExists();

  std::ifstream file(settings.filePath());
  std::string line;
  std::string hotkeyValue = config::kDefaultHotkey;
  std::string snipValue = config::kDefaultSnipHotkey;
  std::string hoverValue = config::kDefaultHoverModifier;
  std::string regionKeyValue = config::kDefaultRegionHotkey;
  settings.hoverWidth = settings.hoverHeight = config::kDefaultHoverRegion;
  settings.hoverCacheSeconds = config::kDefaultHoverCacheSeconds;

  while (std::getline(file, line)) {
    size_t hash = line.find('#');
    if (hash != std::string::npos) line = line.substr(0, hash);
    size_t eq = line.find('=');
    if (eq == std::string::npos) continue;
    std::string key = lower(trim(line.substr(0, eq)));
    std::string value = trim(line.substr(eq + 1));
    if (key == "hotkey" && !value.empty()) hotkeyValue = value;
    if (key == "snip_hotkey" && !value.empty()) snipValue = value;
    if (key == "hover_modifier" && !value.empty()) hoverValue = value;
    if (key == "region_hotkey" && !value.empty()) regionKeyValue = value;
    if (key == "hover_region") {
      double w = 0, h = 0;
      if (std::sscanf(value.c_str(), "%lfx%lf", &w, &h) == 2 && w >= 40 && h >= 40) {
        settings.hoverWidth = w;
        settings.hoverHeight = h;
      }
    }
    if (key == "hover_cache_seconds" && !value.empty())
      settings.hoverCacheSeconds = std::max(0.0, std::atof(value.c_str()));
  }

  settings.hotkey = parseHotkey(hotkeyValue);
  settings.hotkeyDescription = hotkeyValue;
  settings.snipHotkey = parseHotkey(snipValue);
  settings.hoverModifier = modifierForName(hoverValue); // "none" gives 0
  settings.regionHotkey = parseHotkey(regionKeyValue);
  return settings;
}

void Settings::saveHoverRegion(double width, double height) {
  hoverWidth = std::round(width);
  hoverHeight = std::round(height);
  const std::string wanted = "hover_region = " + std::to_string((int)hoverWidth) + "x" +
                             std::to_string((int)hoverHeight);
  std::string out, line;
  bool replaced = false;
  std::ifstream in(filePath());
  while (std::getline(in, line)) {
    size_t eq = line.find('=');
    if (eq != std::string::npos && lower(trim(line.substr(0, eq))) == "hover_region") {
      line = wanted;
      replaced = true;
    }
    out += line + "\n";
  }
  in.close();
  if (!replaced) out += wanted + "\n";
  std::ofstream(filePath()) << out;
}

std::string Settings::filePath() const {
  return paths::resolve(config::kSettingsPath);
}

void Settings::ensureFileExists() const {
  std::ifstream existing(filePath());
  if (existing.good()) return;

  std::ofstream out(filePath());
  if (!out) return;
  out << "# Mimizu settings. Edit and choose \"Reload Settings\" from the menu bar\n";
  out << "# icon to apply changes without restarting.\n";
  out << "#\n";
  out << "# hotkey: one key name, optionally prefixed with modifiers joined by +\n";
  out << "# modifiers: cmd, ctrl, opt, shift\n";
  out << "# keys: a-z, 0-9, section, space, tab, return, escape\n";
  out << "#\n";
  out << "# \"section\" is the unlabeled key next to left shift on most European\n";
  out << "# keyboards (types § or ½) and is rarely bound by anything else,\n";
  out << "# which is why it's the default.\n";
  out << "#\n";
  out << "# hotkey: look up the selected text, or snip if nothing is selected\n";
  out << "# snip_hotkey: always snip and OCR\n";
  out << "# hover_modifier: hold and hover to look up (shift, ctrl, opt, cmd, none)\n";
  out << "hotkey = section\n";
  out << "snip_hotkey = ctrl+section\n";
  out << "hover_modifier = shift\n";
  out << "# region_hotkey: draw the size of the box that hover reads\n";
  out << "# hover_region: that box, width x height in points\n";
  out << "# hover_cache_seconds: how long one reading is reused while held\n";
  out << "region_hotkey = ctrl+shift+section\n";
  out << "hover_region = 700x700\n";
  out << "hover_cache_seconds = 5\n";
}
