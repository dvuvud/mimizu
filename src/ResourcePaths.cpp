#include "ResourcePaths.h"

#include <mach-o/dyld.h>

#include <cstdlib>
#include <vector>

namespace {

std::string projectRoot() {
  std::vector<char> buf(4096);
  uint32_t size = static_cast<uint32_t>(buf.size());
  if (_NSGetExecutablePath(buf.data(), &size) != 0) {
    buf.resize(size);
    if (_NSGetExecutablePath(buf.data(), &size) != 0) return ".";
  }

  std::vector<char> real(4096);
  if (!realpath(buf.data(), real.data())) return ".";
  std::string exePath(real.data());

  const std::string appMarker = ".app/Contents/MacOS/";
  size_t appPos = exePath.find(appMarker);
  std::string base = (appPos != std::string::npos) ? exePath.substr(0, appPos + 4) : exePath;

  for (int i = 0; i < 2; ++i) {
    size_t slash = base.find_last_of('/');
    if (slash == std::string::npos) break;
    base = base.substr(0, slash);
  }
  return base;
}

} // namespace

std::string paths::resolve(const std::string &relativePath) {
  return projectRoot() + "/" + relativePath;
}
