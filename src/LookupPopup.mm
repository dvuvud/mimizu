#import "LookupPopup.h"

#import <AppKit/AppKit.h>

#include "Config.h"

namespace {

NSPanel *gPanel = nil;
NSTextField *gLabel = nil;

void ensurePanel() {
  if (gPanel) return;

  gPanel = [[NSPanel alloc]
      initWithContentRect:NSMakeRect(0, 0, config::kPopupWidth, config::kPopupHeight)
                styleMask:NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskBorderless
                  backing:NSBackingStoreBuffered
                    defer:NO];
  gPanel.level = NSScreenSaverWindowLevel + 1;
  gPanel.opaque = NO;
  gPanel.backgroundColor = [NSColor clearColor];
  gPanel.hasShadow = YES;
  gPanel.alphaValue = config::kPopupAlpha;
  gPanel.ignoresMouseEvents = YES;
  gPanel.collectionBehavior =
      NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;

  NSView *content = [[NSView alloc] initWithFrame:gPanel.contentView.bounds];
  content.wantsLayer = YES;
  content.layer.backgroundColor = [NSColor colorWithWhite:0.08 alpha:1.0].CGColor;
  content.layer.cornerRadius = 10.0;
  gPanel.contentView = content;

  gLabel = [[NSTextField alloc]
      initWithFrame:NSInsetRect(content.bounds, 12, 10)];
  gLabel.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
  gLabel.editable = NO;
  gLabel.selectable = NO;
  gLabel.bezeled = NO;
  gLabel.drawsBackground = NO;
  gLabel.lineBreakMode = NSLineBreakByWordWrapping;
  gLabel.maximumNumberOfLines = 0;
  [content addSubview:gLabel];
}

NSString *joinMeanings(const std::vector<std::string> &meanings) {
  NSMutableArray *parts = [NSMutableArray array];
  for (const auto &m : meanings) [parts addObject:[NSString stringWithUTF8String:m.c_str()]];
  return [parts componentsJoinedByString:@"; "];
}

NSString *utf8(const std::string &s) {
  return [NSString stringWithUTF8String:s.c_str()];
}

} // namespace

void LookupPopup::show(CGPoint screenPoint, const LookupResult &result) {
  ensurePanel();

  NSMutableAttributedString *body = [[NSMutableAttributedString alloc] init];
  NSDictionary *headAttrs = @{
    NSFontAttributeName : [NSFont boldSystemFontOfSize:15],
    NSForegroundColorAttributeName : [NSColor whiteColor]
  };
  NSDictionary *subAttrs = @{
    NSFontAttributeName : [NSFont systemFontOfSize:11],
    NSForegroundColorAttributeName : [NSColor colorWithWhite:0.7 alpha:1.0]
  };
  NSDictionary *bodyAttrs = @{
    NSFontAttributeName : [NSFont systemFontOfSize:12.5],
    NSForegroundColorAttributeName : [NSColor colorWithWhite:0.92 alpha:1.0]
  };

  if (!result.reason.empty()) {
    NSString *line = [NSString
        stringWithFormat:@"%@  (%@)\n", utf8(result.surface), utf8(result.reason)];
    [body appendAttributedString:[[NSAttributedString alloc] initWithString:line
                                                                   attributes:subAttrs]];
  }

  int shown = 0;
  for (const DictEntry *entry : result.entries) {
    if (shown++ >= config::kMaxEntriesShown) break;

    NSString *headword = entry->kanji.empty()
        ? utf8(entry->reading)
        : [NSString stringWithFormat:@"%@（%@）", utf8(entry->kanji), utf8(entry->reading)];
    [body appendAttributedString:[[NSAttributedString alloc]
                                      initWithString:[headword stringByAppendingString:@"\n"]
                                          attributes:headAttrs]];

    NSString *meanings = joinMeanings(entry->meanings);
    [body appendAttributedString:[[NSAttributedString alloc]
                                      initWithString:[meanings stringByAppendingString:@"\n\n"]
                                          attributes:bodyAttrs]];
  }

  gLabel.attributedStringValue = body;

  NSScreen *screen = [NSScreen mainScreen];
  NSRect screenFrame = screen ? screen.frame : NSMakeRect(0, 0, 1920, 1080);
  double x = screenPoint.x + 16;
  double y = screenPoint.y - config::kPopupHeight - 16;
  if (x + config::kPopupWidth > NSMaxX(screenFrame)) x = screenPoint.x - config::kPopupWidth - 16;
  if (y < NSMinY(screenFrame)) y = screenPoint.y + 16;

  [gPanel setFrame:NSMakeRect(x, y, config::kPopupWidth, config::kPopupHeight) display:YES];
  [gPanel orderFront:nil];
}

void LookupPopup::hide() {
  [gPanel orderOut:nil];
}
