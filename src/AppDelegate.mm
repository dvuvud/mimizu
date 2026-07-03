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

@implementation AppDelegate {
  NSStatusItem *_statusItem;
  Dictionary _dictionary;
  Deinflector _deinflector;
  std::unique_ptr<Lookup> _lookup;
  OCREngine _ocrEngine;
  id _globalMonitor;
  id _localMonitor;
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

  [self setupStatusItem];
  [self setupHotkey];

  NSLog(@"[Mimizu] Ready. Press Cmd+Ctrl+S to capture a region.");
}

- (void)setupStatusItem {
  _statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
  NSImage *icon = [NSImage imageWithSystemSymbolName:@"text.viewfinder"
                             accessibilityDescription:@"Mimizu"];
  [icon setTemplate:YES];
  _statusItem.button.image = icon;

  NSMenu *menu = [[NSMenu alloc] init];
  [menu addItemWithTitle:@"Capture Region (⌘⌃S)"
                   action:@selector(triggerCapture)
            keyEquivalent:@""]
      .target = self;
  [menu addItem:[NSMenuItem separatorItem]];
  [menu addItemWithTitle:@"Quit Mimizu" action:@selector(terminate:) keyEquivalent:@"q"].target =
      NSApp;
  _statusItem.menu = menu;
}

- (void)setupHotkey {
  NSEventMask mask = NSEventMaskKeyDown;
  auto matches = ^BOOL(NSEvent *event) {
    NSEventModifierFlags flags = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    return event.keyCode == config::kActivationKeyCode &&
           flags == (NSEventModifierFlags)config::kActivationModifierMask;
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
  Lookup *lookup = _lookup.get();
  OCREngine *ocr = &_ocrEngine;

  SelectionOverlay::begin([lookup, ocr](bool ok, CGRect rect) {
    if (!ok) return;

    CGImageRef image = ScreenCapture::captureRect(rect);
    if (!image) {
      NSLog(@"[Mimizu] Capture failed (check Screen Recording permission)");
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
  });
}

@end
