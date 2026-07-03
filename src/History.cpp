#include "History.h"

#include <ctime>
#include <fstream>

#include "Config.h"
#include "ResourcePaths.h"

namespace {

std::string timestamp() {
  std::time_t t = std::time(nullptr);
  std::tm tm{};
  localtime_r(&t, &tm);
  char buf[32];
  std::strftime(buf, sizeof(buf), "%Y-%m-%d %H:%M:%S", &tm);
  return buf;
}

} // namespace

void History::record(const std::string &capturedText) {
  if (capturedText.empty()) return;

  std::ofstream out(paths::resolve(config::kHistoryPath), std::ios::app);
  if (!out) return;

  out << timestamp() << "\t" << capturedText << "\n";
}
