#pragma once

#include <cstdlib>
#include <string>
#include <utility>
#include <vector>

// Just enough JSON for Yomitan dictionary banks. Malformed input gives nulls.
struct Json {
  enum Type { Null, Bool, Number, String, Array, Object };
  Type type = Null;
  double number = 0;
  std::string string;
  std::vector<Json> array;
  std::vector<std::pair<std::string, Json>> object;

  const Json &operator[](const char *key) const {
    for (const auto &kv : object)
      if (kv.first == key) return kv.second;
    return none();
  }
  const Json &at(size_t i) const { return i < array.size() ? array[i] : none(); }
  static const Json &none() {
    static const Json empty;
    return empty;
  }
  static Json parse(const std::string &text) {
    const char *p = text.c_str();
    return value(p, 0);
  }

private:
  static void skip(const char *&p) {
    while (*p == ' ' || *p == '\n' || *p == '\r' || *p == '\t' || *p == ',' || *p == ':') ++p;
  }
  static unsigned hex4(const char *&p) {
    unsigned v = 0;
    for (int i = 0; i < 4 && *p; ++i, ++p)
      v = v * 16 + (*p <= '9' ? *p - '0' : (*p | 32) - 'a' + 10);
    return v;
  }
  static std::string str(const char *&p) {
    std::string out;
    ++p;
    while (*p && *p != '"') {
      if (*p != '\\') {
        out += *p++;
        continue;
      }
      ++p;
      char c = *p ? *p++ : 0;
      if (c == 'n') out += '\n';
      else if (c == 't') out += '\t';
      else if (c == 'r' || c == 'b' || c == 'f') out += ' ';
      else if (c != 'u') out += c;
      else {
        unsigned cp = hex4(p);
        if (cp >= 0xD800 && cp < 0xDC00 && p[0] == '\\' && p[1] == 'u') {
          p += 2;
          cp = 0x10000 + ((cp - 0xD800) << 10) + (hex4(p) - 0xDC00);
        }
        if (cp < 0x80) out += char(cp);
        else {
          int extra = cp < 0x800 ? 1 : cp < 0x10000 ? 2 : 3;
          out += char((0xF00 >> (extra + 1) & 0xFF) | (cp >> (6 * extra)));
          while (extra--) out += char(0x80 | ((cp >> (6 * extra)) & 0x3F));
        }
      }
    }
    if (*p) ++p;
    return out;
  }
  static Json value(const char *&p, int depth) {
    Json j;
    skip(p);
    if (depth > 200) return j;
    if (*p == '"') {
      j.type = String;
      j.string = str(p);
    } else if (*p == '[' || *p == '{') {
      const bool isObject = *p == '{';
      j.type = isObject ? Object : Array;
      ++p;
      for (skip(p); *p && *p != ']' && *p != '}'; skip(p)) {
        const char *before = p;
        if (isObject) {
          if (*p != '"') break;
          std::string key = str(p);
          j.object.emplace_back(std::move(key), value(p, depth + 1));
        } else {
          j.array.push_back(value(p, depth + 1));
        }
        if (p == before) break;
      }
      if (*p) ++p;
    } else if (*p == 't' || *p == 'f' || *p == 'n') {
      j.type = *p == 'n' ? Null : Bool;
      j.number = *p == 't';
      while (*p >= 'a' && *p <= 'z') ++p;
    } else {
      char *end = nullptr;
      j.number = std::strtod(p, &end);
      if (end != p) j.type = Number;
      p = end;
    }
    return j;
  }
};
