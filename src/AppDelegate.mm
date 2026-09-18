#import "AppDelegate.h"

#include <memory>
#include <utility>

#include "Config.h"
#include "Deinflector.h"
#include "Dictionary.h"
#include "History.h"
#include "Lookup.h"
#include "OCREngine.h"
#include "ResourcePaths.h"
#include "ResultOverlay.h"
#include "ScreenCapture.h"
#include "SelectionOverlay.h"
#include "Settings.h"

@implementation AppDelegate {
  NSStatusItem *_statusItem;
  Dictionary _dictionary;
  Deinflector _deinflector;
  std::unique_ptr<Lookup> _lookup;
  OCREngine _ocrEngine;
  Settings _settings;
  id _globalMonitor;
  id _localMonitor;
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
  [menu addItemWithTitle:@"Capture Region" action:@selector(triggerCapture) keyEquivalent:@""]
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
  if (_globalMonitor) {
    [NSEvent removeMonitor:_globalMonitor];
    _globalMonitor = nil;
  }
  if (_localMonitor) {
    [NSEvent removeMonitor:_localMonitor];
    _localMonitor = nil;
  }

  NSEventMask mask = NSEventMaskKeyDown;
  unsigned short keyCode = _settings.hotkey.keyCode;
  NSEventModifierFlags modifierMask = (NSEventModifierFlags)_settings.hotkey.modifierMask;
  auto matches = ^BOOL(NSEvent *event) {
    NSEventModifierFlags flags = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    return event.keyCode == keyCode && flags == modifierMask;
  };

  __weak AppDelegate *weakSelf = self;
  _globalMonitor = [NSEvent addGlobalMonitorForEventsMatchingMask:mask
                                                            handler:^(NSEvent *event) {
                                                              if (matches(event)) [weakSelf triggerCapture];
                                                            }];
  _localMonitor = [NSEvent
      addLocalMonitorForEventsMatchingMask:mask
                                    handler:^NSEvent *(NSEvent *event) {
                                      if (matches(event)) {
                                        [weakSelf triggerCapture];
                                        return nil;
                                      }
                                      return event;
                                    }];
}

- (void)triggerCapture {
  if (_isCapturing) {
    if (config::kDebugMode) NSLog(@"[Mimizu] Capture already in progress, ignoring hotkey");
    return;
  }
  _isCapturing = YES;

  Lookup *lookup = _lookup.get();
  OCREngine *ocr = &_ocrEngine;
  __weak AppDelegate *weakSelf = self;

  SelectionOverlay::begin([weakSelf, lookup, ocr](bool ok, CGRect rect) {
    __strong AppDelegate *strongSelf = weakSelf;

    if (!ok) {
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
