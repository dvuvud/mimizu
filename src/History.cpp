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

void History::record(const LookupResult &result) {
  if (result.entries.empty()) return;

  std::ofstream out(paths::resolve(config::kHistoryPath), std::ios::app);
  if (!out) return;

  const DictEntry *entry = result.entries.front();

  out << timestamp() << "\t" << result.surface;
  if (!result.reason.empty()) out << " (" << result.reason << ")";
  out << "\t";
  if (!entry->kanji.empty()) out << entry->kanji << "（" << entry->reading << "）";
  else out << entry->reading;
  out << "\t";
  for (size_t i = 0; i < entry->meanings.size(); ++i) {
    if (i) out << "; ";
    out << entry->meanings[i];
  }
  out << "\n";
}
