#import "AppDelegate.h"

#include <memory>
#include <utility>

#include "Config.h"
#include "Deinflector.h"
#include "Dictionary.h"
#include "History.h"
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
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
  [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];

  std::string dictionaryPath = paths::resolve(config::kDictionaryPath);
  NSLog(@"[Mimizu] Loading dictionary from %s ...", dictionaryPath.c_str());
  if (!_dictionary.load(dictionaryPath)) {
    NSLog(@"[Mimizu] WARNING: dictionary failed to load (%s). Lookups will return nothing. "
          @"See README for how to fetch JMdict_e.xml.",
          dictionaryPath.c_str());
  } else {
    NSLog(@"[Mimizu] Dictionary ready: %zu entries", _dictionary.entryCount());
  }
  _lookup = std::make_unique<Lookup>(_dictionary, _deinflector);
  TextLookup::start(*_lookup);

  _settings = Settings::load();

  [self setupStatusItem];
  [self setupHotkey];

  NSLog(@"[Mimizu] Ready. Hotkey: %s (edit %s and choose Reload Settings to change)",
        _settings.hotkeyDescription.c_str(), _settings.filePath().c_str());
}

- (void)setupStatusItem {
  _statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
  NSImage *icon = [NSImage imageWithSystemSymbolName:@"text.viewfinder"
                             accessibilityDescription:@"Mimizu"];
  [icon setTemplate:YES];
  _statusItem.button.image = icon;

  NSMenu *menu = [[NSMenu alloc] init];
  [menu addItemWithTitle:@"Snip Region (OCR)" action:@selector(triggerCapture) keyEquivalent:@""]
      .target = self;
  [menu addItem:[NSMenuItem separatorItem]];
  [menu addItemWithTitle:@"Open Settings File"
                   action:@selector(openSettingsFile)
            keyEquivalent:@""]
      .target = self;
  [menu addItemWithTitle:@"Reload Settings" action:@selector(reloadSettings) keyEquivalent:@""]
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
  NSLog(@"[Mimizu] Settings reloaded. Hotkey: %s", _settings.hotkeyDescription.c_str());
}

- (void)setupHotkey {
  __weak AppDelegate *weakSelf = self;
  HotKeys::set(0, _settings.hotkey, [weakSelf]() { [weakSelf lookupOrCapture]; });
  HotKeys::set(1, _settings.snipHotkey, [weakSelf]() { [weakSelf triggerCapture]; });
  TextLookup::setHoverModifier(_settings.hoverModifier);
}

// Text first: only OCR when there's no Japanese selection to read.
- (void)lookupOrCapture {
  if (_isCapturing || TextLookup::lookupSelection()) return;
  [self triggerCapture];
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
