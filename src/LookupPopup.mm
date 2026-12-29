#import "LookupPopup.h"

#import <AppKit/AppKit.h>

#include <sstream>

#include "Config.h"

namespace {

NSPanel *gPanel = nil;
NSTextView *gText = nil;

void ensurePanel() {
  if (gPanel) return;

  gPanel = [[NSPanel alloc]
      initWithContentRect:NSMakeRect(0, 0, config::kPopupWidth, config::kPopupMaxHeight)
                styleMask:NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskBorderless
                  backing:NSBackingStoreBuffered
                    defer:NO];
  gPanel.level = NSScreenSaverWindowLevel + 1;
  gPanel.opaque = NO;
  gPanel.backgroundColor = [NSColor clearColor];
  gPanel.hasShadow = YES;
  gPanel.alphaValue = config::kPopupAlpha;
  gPanel.canHide = NO; // still shows after the app has been hidden
  gPanel.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
  gPanel.collectionBehavior =
      NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;

  NSView *content = [[NSView alloc] initWithFrame:gPanel.contentView.bounds];
  content.wantsLayer = YES;
  content.layer.backgroundColor = [NSColor colorWithWhite:0.08 alpha:1.0].CGColor;
  content.layer.cornerRadius = 10.0;
  gPanel.contentView = content;

  NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSInsetRect(content.bounds, 4, 6)];
  scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
  scroll.drawsBackground = NO;
  scroll.hasVerticalScroller = YES;
  scroll.autohidesScrollers = YES;
  scroll.scrollerStyle = NSScrollerStyleOverlay;

  gText = [[NSTextView alloc] initWithFrame:scroll.bounds];
  gText.editable = NO;
  gText.selectable = NO;
  gText.drawsBackground = NO;
  gText.textContainerInset = NSMakeSize(6, 4);
  gText.autoresizingMask = NSViewWidthSizable;
  gText.verticallyResizable = YES;
  gText.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
  gText.textContainer.widthTracksTextView = YES;
  scroll.documentView = gText;
  [content addSubview:scroll];
}

NSString *utf8(const std::string &s) {
  return [NSString stringWithUTF8String:s.c_str()] ?: @"";
}

void append(NSMutableAttributedString *body, NSString *line, CGFloat size, NSColor *color,
            CGFloat indent = 0, bool bold = false) {
  NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
  style.firstLineHeadIndent = indent;
  style.headIndent = indent;
  NSDictionary *attributes = @{
    NSFontAttributeName : bold ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size],
    NSForegroundColorAttributeName : color,
    NSParagraphStyleAttributeName : style
  };
  [body appendAttributedString:[[NSAttributedString alloc]
                                   initWithString:[line stringByAppendingString:@"\n"]
                                       attributes:attributes]];
}

NSAttributedString *render(const LookupResult &result) {
  NSMutableAttributedString *body = [[NSMutableAttributedString alloc] init];
  NSColor *white = [NSColor whiteColor];
  NSColor *text = [NSColor colorWithWhite:0.92 alpha:1.0];
  NSColor *dim = [NSColor colorWithWhite:0.62 alpha:1.0];
  NSColor *example = [NSColor colorWithCalibratedRed:0.95 green:0.85 blue:0.6 alpha:1.0];
  NSColor *accent = [NSColor colorWithCalibratedRed:0.55 green:0.75 blue:1.0 alpha:1.0];

  for (const Match &m : result.matches) {
    std::string head = m.expression;
    if (m.reading != m.expression) head += "（" + m.reading + "）";
    if (!m.info.pitch.empty()) head += "  " + m.info.pitch;
    if (body.length) append(body, @"", 6, dim);
    append(body, utf8(head), 17, white, 0, true);
    if (!m.reason.empty())
      append(body, utf8(m.surface + "  (" + m.reason + ")"), 11, dim);
    if (!m.info.frequency.empty()) append(body, utf8(m.info.frequency), 11, dim);

    for (const DictEntry &e : m.definitions) {
      append(body, utf8(e.dictionary + (e.tags.empty() ? "" : "  " + e.tags)), 10, accent);
      std::istringstream lines(e.glossary);
      std::string line;
      for (int n = 0; n < 40 && std::getline(lines, line); ++n) {
        if (line.rfind("▸", 0) == 0) append(body, utf8(line), 13, example, 12);
        else if (!line.empty() && line[0] == '\t') append(body, utf8(line.substr(1)), 11.5, dim, 24);
        else append(body, utf8(line), 12.5, text);
      }
    }
  }
  return body;
}

} // namespace

void LookupPopup::show(CGPoint screenPoint, const LookupResult &result) {
  ensurePanel();
  [gText.textStorage setAttributedString:render(result)];
  [gText.layoutManager ensureLayoutForTextContainer:gText.textContainer];
  double needed =
      NSHeight([gText.layoutManager usedRectForTextContainer:gText.textContainer]) + 22;
  double height = MIN(config::kPopupMaxHeight, ceil(needed));

  NSScreen *screen = [NSScreen mainScreen];
  for (NSScreen *s in [NSScreen screens])
    if (NSPointInRect(NSPointFromCGPoint(screenPoint), s.frame)) screen = s;
  NSRect area = screen ? screen.frame : NSMakeRect(0, 0, 1920, 1080);
  double x = screenPoint.x + 16;
  double y = screenPoint.y - height - 16;
  if (x + config::kPopupWidth > NSMaxX(area)) x = screenPoint.x - config::kPopupWidth - 16;
  if (y < NSMinY(area)) y = MIN(screenPoint.y + 16, NSMaxY(area) - height);

  [gPanel setFrame:NSMakeRect(x, y, config::kPopupWidth, height) display:YES];
  [gText scrollPoint:NSZeroPoint];
  [gPanel orderFrontRegardless];
}

void LookupPopup::hide() {
  [gPanel orderOut:nil];
}

bool LookupPopup::contains(CGPoint screenPoint) {
  return gPanel.isVisible && NSPointInRect(NSPointFromCGPoint(screenPoint), gPanel.frame);
}
