#import "TextLookup.h"

#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>

#include <unistd.h>

#include "Config.h"
#include "History.h"
#include "LookupPopup.h"
#include "OCREngine.h"
#include "ScreenCapture.h"

namespace {

const Lookup *gLookup = nullptr;
uint64_t gHoverModifier = 0;
NSUInteger gGeneration = 0; // cancels pending hover lookups
NSTimeInterval gShownAt = 0;

// The last patch of screen we read, reused while the modifier stays held.
struct Page {
  std::vector<layout::Line> lines;
  CGRect region = CGRectZero; // Cocoa screen coordinates
  double width = 0, height = 0; // image pixels
  NSTimeInterval at = 0;
};
Page gPage;
bool gReading = false;
constexpr CGFloat kHoverRegion = 500; // points around the pointer
constexpr NSTimeInterval kPageLifetime = 30.0;

id copyAttribute(id element, CFStringRef name) {
  CFTypeRef value = nullptr;
  if (AXUIElementCopyAttributeValue((__bridge AXUIElementRef)element, name, &value) !=
      kAXErrorSuccess)
    return nil;
  return CFBridgingRelease(value);
}

id copyParameterized(id element, CFStringRef name, id parameter) {
  if (!parameter) return nil;
  CFTypeRef value = nullptr;
  if (AXUIElementCopyParameterizedAttributeValue((__bridge AXUIElementRef)element, name,
                                                 (__bridge CFTypeRef)parameter,
                                                 &value) != kAXErrorSuccess)
    return nil;
  return CFBridgingRelease(value);
}

// Firefox builds no accessibility tree until a client asks for the application's
// role, and Electron apps want AXManualAccessibility. Both build it
// asynchronously, so the very first lookup in an app can still miss.
void wakeAccessibility(pid_t pid) {
  id app = CFBridgingRelease(AXUIElementCreateApplication(pid));
  copyAttribute(app, kAXRoleAttribute);
  AXUIElementSetAttributeValue((__bridge AXUIElementRef)app, CFSTR("AXManualAccessibility"),
                               kCFBooleanTrue);
}

bool containsJapanese(NSString *s) {
  for (NSUInteger i = 0; i < s.length; ++i) {
    unichar c = [s characterAtIndex:i];
    if ((c >= 0x3040 && c <= 0x30FF) || (c >= 0x3400 && c <= 0x9FFF) ||
        (c >= 0xF900 && c <= 0xFAFF) || (c >= 0xFF66 && c <= 0xFF9F) || c == 0x3005)
      return true;
  }
  return false;
}

// Native text views expose character ranges.
NSString *textByRange(id element, CGPoint point) {
  id pointValue = CFBridgingRelease(AXValueCreate(kAXValueTypeCGPoint, &point));
  id rangeValue =
      copyParameterized(element, kAXRangeForPositionParameterizedAttribute, pointValue);
  CFRange hit;
  if (!rangeValue ||
      !AXValueGetValue((__bridge AXValueRef)rangeValue, kAXValueTypeCFRange, &hit))
    return nil;

  // The position snaps to the nearest character, which can be one to the right
  // of the pointer or far away in blank space. Check the bounds.
  CFIndex start = -1;
  for (CFIndex i = hit.location; i >= 0 && i >= hit.location - 1; --i) {
    CFRange one = CFRangeMake(i, 1);
    id oneValue = CFBridgingRelease(AXValueCreate(kAXValueTypeCFRange, &one));
    id boundsValue =
        copyParameterized(element, kAXBoundsForRangeParameterizedAttribute, oneValue);
    CGRect bounds;
    if (!boundsValue ||
        !AXValueGetValue((__bridge AXValueRef)boundsValue, kAXValueTypeCGRect, &bounds)) {
      start = hit.location; // no bounds support, trust the hit
      break;
    }
    if (CGRectContainsPoint(CGRectInset(bounds, -1, -1), point)) {
      start = i;
      break;
    }
  }
  if (start < 0) return nil;

  CFIndex length = config::kMaxLookupChars;
  NSNumber *count = copyAttribute(element, kAXNumberOfCharactersAttribute);
  if (count) length = MIN(length, (CFIndex)count.longValue - start);
  if (length <= 0) return nil;

  CFRange wanted = CFRangeMake(start, length);
  id wantedValue = CFBridgingRelease(AXValueCreate(kAXValueTypeCFRange, &wanted));
  NSString *text =
      copyParameterized(element, kAXStringForRangeParameterizedAttribute, wantedValue);
  if (text) return text;

  NSString *all = copyAttribute(element, kAXValueAttribute);
  if (![all isKindOfClass:NSString.class] || (CFIndex)all.length < start + length) return nil;
  return [all substringWithRange:NSMakeRange(start, length)];
}

// WebKit (Safari) uses opaque "text markers" instead of ranges.
NSString *textByMarker(id element, CGPoint point) {
  id pointValue = CFBridgingRelease(AXValueCreate(kAXValueTypeCGPoint, &point));
  id marker = copyParameterized(element, CFSTR("AXTextMarkerForPosition"), pointValue);
  id whole = copyParameterized(element, CFSTR("AXTextMarkerRangeForUIElement"), element);
  id end = copyParameterized(element, CFSTR("AXEndTextMarkerForTextMarkerRange"), whole);
  if (!marker || !end) return nil;
  id range = copyParameterized(element, CFSTR("AXTextMarkerRangeForUnorderedTextMarkers"),
                               @[ marker, end ]);
  return copyParameterized(element, CFSTR("AXStringForTextMarkerRange"), range);
}

bool showLookup(NSString *text, NSPoint mouse) {
  text = [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]
             .firstObject;
  if (!text.length || !containsJapanese(text)) return false;
  auto result = gLookup->lookupAt(std::string(text.UTF8String), 0);
  if (!result) return false;
  gShownAt = NSProcessInfo.processInfo.systemUptime;
  LookupPopup::show(CGPointMake(mouse.x, mouse.y), *result);
  return true;
}

bool modifierHeld() {
  NSEventModifierFlags held =
      NSEvent.modifierFlags & (NSEventModifierFlagShift | NSEventModifierFlagControl |
                               NSEventModifierFlagOption | NSEventModifierFlagCommand);
  return gHoverModifier && held == gHoverModifier;
}

// The text Accessibility reports under the pointer, or nil.
NSString *accessibleText(NSPoint mouse) {
  // Accessibility uses a top-left origin on the primary screen.
  CGPoint point = CGPointMake(mouse.x, NSMaxY(NSScreen.screens.firstObject.frame) - mouse.y);
  id system = CFBridgingRelease(AXUIElementCreateSystemWide());
  AXUIElementRef hit = nullptr;
  if (AXUIElementCopyElementAtPosition((__bridge AXUIElementRef)system, point.x, point.y, &hit) !=
          kAXErrorSuccess ||
      !hit)
    return nil;
  id element = CFBridgingRelease(hit);
  pid_t pid = 0;
  if (AXUIElementGetPid(hit, &pid) == kAXErrorSuccess) wakeAccessibility(pid);

  // Markers first: they're WebKit's API, and native text views don't have them.
  NSString *text = textByMarker(element, point);
  return text.length ? text : textByRange(element, point);
}

CGRect screenAt(NSPoint point) {
  for (NSScreen *s in NSScreen.screens)
    if (NSPointInRect(point, s.frame)) return NSRectToCGRect(s.frame);
  return CGRectZero;
}

// The captured region stretched to the screen edge wherever the word may go on.
// CGRectNull if there's nothing more to capture.
CGRect widerRegion(const layout::Hit &hit, CGRect region, CGRect screen) {
  double left = CGRectGetMinX(region), right = CGRectGetMaxX(region);
  double bottom = CGRectGetMinY(region), top = CGRectGetMaxY(region); // Cocoa: y goes up
  bool grew = false;
  auto stretch = [&](bool wanted, double &edge, double limit) {
    if (!wanted || fabs(edge - limit) < 2) return;
    edge = limit;
    grew = true;
  };
  stretch(hit.moreLeft, left, CGRectGetMinX(screen));
  stretch(hit.moreRight, right, CGRectGetMaxX(screen));
  stretch(hit.moreBottom, bottom, CGRectGetMinY(screen));
  stretch(hit.moreTop, top, CGRectGetMaxY(screen));
  return grew ? CGRectMake(left, bottom, right - left, top - bottom) : CGRectNull;
}

// False if the last reading doesn't cover the pointer, or cuts off the text
// there; in that case *wider is the region to read instead.
bool showFromPage(NSPoint mouse, CGRect *wider) {
  if (NSProcessInfo.processInfo.systemUptime - gPage.at > kPageLifetime) return false;
  if (!CGRectContainsPoint(gPage.region, NSPointToCGPoint(mouse))) return false;
  double x = (mouse.x - gPage.region.origin.x) * gPage.width / gPage.region.size.width;
  double y = (CGRectGetMaxY(gPage.region) - mouse.y) * gPage.height / gPage.region.size.height;
  layout::Hit hit;
  if (!layout::hitTest(gPage.lines, x, y, gPage.width, gPage.height, hit)) return false;
  *wider = widerRegion(hit, gPage.region, screenAt(mouse));
  if (!CGRectIsNull(*wider)) return false;
  if (!showLookup(@(hit.text.c_str()), mouse)) LookupPopup::hide();
  return true;
}

// Reads the pixels around the pointer, off the main thread.
void readScreen(NSPoint mouse, CGRect wanted) {
  if (gReading) return;
  if (CGRectIsNull(wanted))
    wanted = CGRectMake(mouse.x - kHoverRegion / 2, mouse.y - kHoverRegion / 2, kHoverRegion,
                        kHoverRegion);
  CGRect region = CGRectIntegral(CGRectIntersection(wanted, screenAt(mouse)));
  if (CGRectIsEmpty(region)) return;

  gReading = true;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    Page page;
    page.region = region;
    if (CGImageRef image = ScreenCapture::captureRect(region)) {
      page.width = CGImageGetWidth(image);
      page.height = CGImageGetHeight(image);
      page.lines = toLayout(OCREngine().recognize(image));
      CGImageRelease(image);
    }
    dispatch_async(dispatch_get_main_queue(), ^{
      gReading = false;
      gPage = page;
      gPage.at = NSProcessInfo.processInfo.systemUptime;
      if (!modifierHeld() || NSApp.isActive) return;
      NSPoint now = NSEvent.mouseLocation; // it may have moved meanwhile
      if (LookupPopup::contains(NSPointToCGPoint(now))) return;
      CGRect wider = CGRectNull;
      if (!showFromPage(now, &wider)) {
        LookupPopup::hide();
        // Text cut off, or the pointer left what we captured: read again.
        if (!CGRectIsNull(wider) || !CGRectContainsPoint(gPage.region, NSPointToCGPoint(now)))
          readScreen(now, wider);
      }
    });
  });
}

// Real text first; pixels only where the app doesn't give us any.
void hoverLookup() {
  if (NSApp.isActive) return; // our own OCR overlay handles its own hover
  NSPoint mouse = NSEvent.mouseLocation;
  if (LookupPopup::contains(NSPointToCGPoint(mouse))) return;

  NSString *text = accessibleText(mouse);
  if (text && containsJapanese(text)) {
    if (!showLookup(text, mouse)) LookupPopup::hide();
    return;
  }
  CGRect wider = CGRectNull;
  if (!showFromPage(mouse, &wider)) readScreen(mouse, wider);
}

void onMouseOrFlags() {
  NSUInteger generation = ++gGeneration;
  if (!modifierHeld()) {
    gPage.at = 0; // the screen may change before the next hover
    return;
  }
  if (NSEvent.pressedMouseButtons) return;

  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(),
                 ^{
                   if (generation == gGeneration) hoverLookup();
                 });
}

// Fallback for apps that don't expose their selection: copy it, then restore
// whatever was on the clipboard.
NSString *copySelection() {
  NSPasteboard *board = NSPasteboard.generalPasteboard;
  NSMutableArray<NSPasteboardItem *> *saved = [NSMutableArray array];
  for (NSPasteboardItem *item in board.pasteboardItems) {
    NSPasteboardItem *copy = [[NSPasteboardItem alloc] init];
    for (NSPasteboardType type in item.types) {
      NSData *data = [item dataForType:type];
      if (data) [copy setData:data forType:type];
    }
    [saved addObject:copy];
  }

  NSInteger before = board.changeCount;
  for (bool down : {true, false}) {
    CGEventRef event = CGEventCreateKeyboardEvent(nullptr, kVK_ANSI_C, down);
    CGEventSetFlags(event, kCGEventFlagMaskCommand);
    CGEventPost(kCGHIDEventTap, event);
    CFRelease(event);
  }
  for (int i = 0; i < 25 && board.changeCount == before; ++i) usleep(10000);
  if (board.changeCount == before) return nil;

  NSString *text = [board stringForType:NSPasteboardTypeString];
  [board clearContents];
  if (saved.count) [board writeObjects:saved];
  return text;
}

} // namespace

void TextLookup::start(const Lookup &lookup) {
  gLookup = &lookup;

  // Prompts for Accessibility permission if it's missing.
  AXIsProcessTrustedWithOptions(
      (__bridge CFDictionaryRef) @{(__bridge NSString *)kAXTrustedCheckOptionPrompt : @YES});
  // Don't let a hung app stall us.
  id system = CFBridgingRelease(AXUIElementCreateSystemWide());
  AXUIElementSetMessagingTimeout((__bridge AXUIElementRef)system, 0.25f);

  [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskMouseMoved | NSEventMaskFlagsChanged
                                         handler:^(NSEvent *event) { onMouseOrFlags(); }];
  // Any click, key or scroll dismisses the popup. Events older than the popup
  // (such as our own synthetic Cmd+C) are ignored.
  [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown |
                                                 NSEventMaskRightMouseDown |
                                                 NSEventMaskOtherMouseDown | NSEventMaskKeyDown |
                                                 NSEventMaskScrollWheel
                                         handler:^(NSEvent *event) {
                                           if (event.timestamp <= gShownAt) return;
                                           ++gGeneration; // e.g. Shift+letter while typing
                                           gPage.at = 0;
                                           LookupPopup::hide();
                                         }];
}

void TextLookup::setHoverModifier(uint64_t modifier) {
  gHoverModifier = modifier;
}

bool TextLookup::lookupSelection() {
  // Querying our own windows through Accessibility can hang.
  if (NSApp.isActive) return false;

  wakeAccessibility(NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier);
  id system = CFBridgingRelease(AXUIElementCreateSystemWide());
  id focused = copyAttribute(system, kAXFocusedUIElementAttribute);
  NSString *text = focused ? copyAttribute(focused, kAXSelectedTextAttribute) : nil;
  if (![text isKindOfClass:NSString.class] || !text.length) text = copySelection();

  text = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (!text.length || !containsJapanese(text)) return false;

  NSString *logLine = [[text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]
      componentsJoinedByString:@" "];
  History::record(std::string(logLine.UTF8String));
  if (!showLookup(text, NSEvent.mouseLocation)) NSBeep();
  return true;
}
