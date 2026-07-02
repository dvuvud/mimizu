#pragma once

#include <cstdint>

namespace config {

inline constexpr unsigned short kActivationKeyCode = 0x01;
inline constexpr uint64_t kModifierFlagControl = 1ULL << 18;
inline constexpr uint64_t kModifierFlagCommand = 1ULL << 20;
inline constexpr uint64_t kActivationModifierMask =
    kModifierFlagCommand | kModifierFlagControl;

inline constexpr bool kDebugMode = false;

inline constexpr const char *kOCRLanguage = "ja";
inline constexpr int kMaxLookupChars = 12;

inline constexpr const char *kDictionaryPath = "data/dictionaries/JMdict_e.xml";
inline constexpr const char *kHistoryPath = "data/history.log";

inline constexpr double kPopupWidth = 380.0;
inline constexpr double kPopupHeight = 160.0;
inline constexpr double kPopupAlpha = 0.97;
inline constexpr int kMaxEntriesShown = 5;

} // namespace config
