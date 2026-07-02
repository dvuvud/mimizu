#pragma once

#include "Lookup.h"

class History {
public:
  static void record(const LookupResult &result);
};
