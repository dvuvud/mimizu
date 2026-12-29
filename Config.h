#pragma once

#include <cstdint>

namespace config {

inline constexpr uint64_t kModifierFlagShift = 1ULL << 17;
inline constexpr uint64_t kModifierFlagControl = 1ULL << 18;
inline constexpr uint64_t kModifierFlagOption = 1ULL << 19;
inline constexpr uint64_t kModifierFlagCommand = 1ULL << 20;

inline constexpr const char *kSettingsPath = "data/settings.txt";
inline constexpr const char *kDefaultHotkey = "section";
inline constexpr const char *kDefaultSnipHotkey = "ctrl+section";
inline constexpr const char *kDefaultHoverModifier = "shift";
inline constexpr const char *kDefaultRegionHotkey = "ctrl+shift+section";
inline constexpr double kDefaultHoverRegion = 700.0; // points, until one is drawn
inline constexpr double kDefaultHoverCacheSeconds = 5.0;
inline constexpr bool kDebugMode = false;

inline constexpr const char *kOCRLanguage = "ja";
inline constexpr int kMaxLookupChars = 16;

inline constexpr const char *kDictionaryDir = "data/dictionaries";
inline constexpr const char *kDictionaryPath = "data/dictionaries/JMdict_e.xml";
inline constexpr const char *kDatabasePath = "data/dictionaries.db";
inline constexpr const char *kHistoryPath = "data/history.log";

inline constexpr double kPopupWidth = 420.0;
inline constexpr double kPopupMaxHeight = 420.0;
inline constexpr double kPopupAlpha = 0.97;
inline constexpr int kMaxEntriesShown = 8;

} // namespace config
