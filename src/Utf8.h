#pragma once

#include <cstdint>
#include <string>
#include <vector>

// Minimal UTF-8 helpers. Mimizu only ever deals with Japanese OCR output,
// so we split on codepoints rather than full grapheme clusters.
namespace utf8 {

inline std::vector<std::string> splitChars(const std::string &s) {
  std::vector<std::string> chars;
  size_t i = 0;
  while (i < s.size()) {
    unsigned char c = s[i];
    size_t len = 1;
    if ((c & 0x80) == 0x00) len = 1;
    else if ((c & 0xE0) == 0xC0) len = 2;
    else if ((c & 0xF0) == 0xE0) len = 3;
    else if ((c & 0xF8) == 0xF0) len = 4;
    if (i + len > s.size()) len = s.size() - i;
    chars.push_back(s.substr(i, len));
    i += len;
  }
  return chars;
}

inline std::string join(const std::vector<std::string> &chars, size_t start,
                         size_t len) {
  std::string out;
  for (size_t i = start; i < start + len && i < chars.size(); ++i) out += chars[i];
  return out;
}

} // namespace utf8
