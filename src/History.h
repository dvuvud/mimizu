#pragma once

#include <string>

class History {
public:
  static void record(const std::string &capturedText);
};
