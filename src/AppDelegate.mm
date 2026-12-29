#import "AppDelegate.h"

#include <algorithm>
#include <memory>
#include <utility>

#include "Config.h"
#include "Deinflector.h"
#include "Dictionary.h"
#include "History.h"
#include "Importer.h"
#include "HotKeys.h"
#include "Lookup.h"
#include "LookupPopup.h"
#include "OCREngine.h"
#include "ResourcePaths.h"
#include "ResultOverlay.h"
#include "ScreenCapture.h"
#include "SelectionOverlay.h"
#include "Settings.h"
#include "TextLookup.h"

@implementation AppDelegate {
  NSStatusItem *_statusItem;
  Dictionary _dictionary;
  Deinflector _deinflector;
  std::unique_ptr<Lookup> _lookup;
  OCREngine _ocrEngine;
  Settings _settings;
  BOOL _isCapturing;
  BOOL _isImporting;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
  [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];

  _lookup = std::make_unique<Lookup>(_dictionary, _deinflector);
  TextLookup::start(*_lookup);

  _settings = Settings::load();

  [self setupStatusItem];
  [self setupHotkey];
  [self loadDictionaries];

  NSLog(@"[Mimizu] Ready. Hotkey: %s (edit %s and choose Reload Settings to change)",
        _settings.hotkeyDescription.c_str(), _settings.filePath().c_str());
}

// Opens the database, rebuilding it in the background if the files changed.
- (void)loadDictionaries {
  if (_isImporting) return;
  std::string dir = paths::resolve(config::kDictionaryDir);
  std::string xml = paths::resolve(config::kDictionaryPath);
  std::string db = paths::resolve(config::kDatabasePath);
  _dictionary.open(db); // an older database stays usable meanwhile
  if (_dictionary.fingerprint() == importer::fingerprint(dir, xml)) return;

  _isImporting = YES;
  _statusItem.button.title = @" Importing…";
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    bool ok = importer::build(dir, xml, db);
    dispatch_async(dispatch_get_main_queue(), ^{
      self->_isImporting = NO;
      self->_statusItem.button.title = @"";
      if (ok) self->_dictionary.open(db);
      else NSLog(@"[Mimizu] No dictionary could be imported from %s. See README.", dir.c_str());
    });
  });
}

- (void)openDictionaries {
  NSString *path = @(paths::resolve(config::kDictionaryDir).c_str());
  [[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:path]];
}

- (void)setupStatusItem {
  _statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
  NSImage *icon = [NSImage imageWithSystemSymbolName:@"text.viewfinder"
                             accessibilityDescription:@"Mimizu"];
  [icon setTemplate:YES];
  _statusItem.button.image = icon;
  _statusItem.button.imagePosition = NSImageLeft;

  NSMenu *menu = [[NSMenu alloc] init];
  [menu addItemWithTitle:@"Snip Region (OCR)" action:@selector(triggerCapture) keyEquivalent:@""]
      .target = self;
  [menu addItem:[NSMenuItem separatorItem]];
  [menu addItemWithTitle:@"Open Settings File"
                   action:@selector(openSettingsFile)
            keyEquivalent:@""]
      .target = self;
  [menu addItemWithTitle:@"Set Hover Box" action:@selector(chooseHoverBox) keyEquivalent:@""]
      .target = self;
  [menu addItemWithTitle:@"Open Dictionaries Folder"
                   action:@selector(openDictionaries)
            keyEquivalent:@""]
      .target = self;
  [menu addItemWithTitle:@"Reload Settings and Dictionaries"
                   action:@selector(reloadSettings)
            keyEquivalent:@""]
      .target = self;
  [menu addItem:[NSMenuItem separatorItem]];
  [menu addItemWithTitle:@"Quit Mimizu" action:@selector(terminate:) keyEquivalent:@"q"].target =
      NSApp;
  _statusItem.menu = menu;
}

- (void)openSettingsFile {
  NSString *path = [NSString stringWithUTF8String:_settings.filePath().c_str()];
  [[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:path]];
}

- (void)reloadSettings {
  _settings = Settings::load();
  [self setupHotkey];
  [self loadDictionaries];
  NSLog(@"[Mimizu] Settings reloaded. Hotkey: %s", _settings.hotkeyDescription.c_str());
}

- (void)setupHotkey {
  __weak AppDelegate *weakSelf = self;
  HotKeys::set(0, _settings.hotkey, [weakSelf]() { [weakSelf lookupOrCapture]; });
  HotKeys::set(1, _settings.snipHotkey, [weakSelf]() { [weakSelf triggerCapture]; });
  TextLookup::setHoverModifier(_settings.hoverModifier);
  HotKeys::set(2, _settings.regionHotkey, [weakSelf]() { [weakSelf chooseHoverBox]; });
  TextLookup::setHoverBox(_settings.hoverWidth, _settings.hoverHeight,
                          _settings.hoverCacheSeconds);
}

// Text first: only OCR when there's no Japanese selection to read.
- (void)lookupOrCapture {
  if (_isCapturing || TextLookup::lookupSelection()) return;
  [self triggerCapture];
}

// Draw a box like a snip; only its size is kept, hover places it at the pointer.
- (void)chooseHoverBox {
  if (_isCapturing) return;
  _isCapturing = YES;
  LookupPopup::hide();
  __weak AppDelegate *weakSelf = self;
  SelectionOverlay::begin([weakSelf](bool ok, CGRect rect) {
    __strong AppDelegate *strongSelf = weakSelf;
    [NSApp hide:nil]; // hand focus back, or hover stays off
    strongSelf->_isCapturing = NO;
    if (!ok) return;
    if (rect.size.width < 10 || rect.size.height < 10) {
      NSBeep(); // too small to be meant as a box
      return;
    }
    Settings &s = strongSelf->_settings;
    // A thin drag along one line of text still counts.
    s.saveHoverRegion(std::max(rect.size.width, 40.0), std::max(rect.size.height, 40.0));
    NSLog(@"[Mimizu] Hover box set to %.0fx%.0f", s.hoverWidth, s.hoverHeight);
    TextLookup::setHoverBox(s.hoverWidth, s.hoverHeight, s.hoverCacheSeconds);
  });
}

- (void)triggerCapture {
  if (_isCapturing) {
    if (config::kDebugMode) NSLog(@"[Mimizu] Capture already in progress, ignoring hotkey");
    return;
  }
  _isCapturing = YES;
  LookupPopup::hide();

  Lookup *lookup = _lookup.get();
  OCREngine *ocr = &_ocrEngine;
  __weak AppDelegate *weakSelf = self;

  SelectionOverlay::begin([weakSelf, lookup, ocr](bool ok, CGRect rect) {
    __strong AppDelegate *strongSelf = weakSelf;

    if (!ok) {
      [NSApp hide:nil];
      strongSelf->_isCapturing = NO;
      return;
    }

    CGImageRef image = ScreenCapture::captureRect(rect);
    if (!image) {
      NSLog(@"[Mimizu] Capture failed (check Screen Recording permission)");
      strongSelf->_isCapturing = NO;
      return;
    }

    std::vector<TextLine> lines = ocr->recognize(image);
    if (config::kDebugMode) NSLog(@"[Mimizu] OCR found %zu line(s)", lines.size());

    std::string capturedText;
    for (size_t i = 0; i < lines.size(); ++i) {
      if (i) capturedText += " / ";
      capturedText += lines[i].text;
    }
    History::record(capturedText);

    ResultOverlay::show(rect, image, std::move(lines), *lookup);
    strongSelf->_isCapturing = NO;
  });
}

@end
