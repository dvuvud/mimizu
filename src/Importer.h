#pragma once

#include <string>

namespace importer {

// Identifies the current set of source files, so we only import when it changes.
std::string fingerprint(const std::string &dictionaryDir, const std::string &jmdictXml);

// Builds the SQLite database from every Yomitan .zip in dictionaryDir. If none of
// them has words, JMdict XML is imported too. False if nothing could be imported.
bool build(const std::string &dictionaryDir, const std::string &jmdictXml,
           const std::string &dbPath);

} // namespace importer
