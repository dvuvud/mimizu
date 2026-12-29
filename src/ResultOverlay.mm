#import "ResultOverlay.h"

#import <AppKit/AppKit.h>

#include <algorithm>
#include <optional>

#import "KeyableWindow.h"

#include "LookupPopup.h"

namespace {
NSWindow *gResultWindow = nil;
void closeResultOverlay();
}

@interface MimizuLineTextView : NSTextView {
 @public
  const std::vector<layout::Line> *page; // owned by the superview
  const Lookup *lookup;
  CGRect highlightRect; // in our coordinates
  BOOL hasHighlight;
}
@end

@implementation MimizuLineTextView

- (BOOL)isFlipped {
  return YES;
}

- (void)updateTrackingAreas {
  [super updateTrackingAreas];
  for (NSTrackingArea *area in self.trackingAreas) [self removeTrackingArea:area];
  NSTrackingAreaOptions opts = NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited |
                                NSTrackingActiveAlways | NSTrackingInVisibleRect;
  NSTrackingArea *area = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                       options:opts
                                                         owner:self
                                                      userInfo:nil];
  [self addTrackingArea:area];
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
  if (self.window.firstResponder == self && (event.modifierFlags & NSEventModifierFlagCommand)) {
    NSString *chars = event.charactersIgnoringModifiers.lowercaseString;
    if ([chars isEqualToString:@"c"]) {
      [self copy:nil];
      return YES;
    }
    if ([chars isEqualToString:@"a"]) {
      [self selectAll:nil];
      return YES;
    }
  }
  return [super performKeyEquivalent:event];
}

- (void)keyDown:(NSEvent *)event {
  closeResultOverlay();
}

- (void)rightMouseDown:(NSEvent *)event {
  closeResultOverlay();
}

- (void)otherMouseDown:(NSEvent *)event {
  closeResultOverlay();
}

- (void)scrollWheel:(NSEvent *)event {
  closeResultOverlay();
}

- (void)mouseMoved:(NSEvent *)event {
  NSPoint p = [self.superview convertPoint:event.locationInWindow fromView:nil];
  layout::Hit hit;
  std::optional<LookupResult> result;
  // No edge clipping check: the user chose what to snip.
  if (layout::hitTest(*page, p.x, p.y, 1e9, 1e9, hit)) result = lookup->lookupAt(hit.text, 0);
  if (!result) {
    hasHighlight = NO;
    [self setNeedsDisplay:YES];
    return;
  }

  const std::vector<layout::Box> &boxes = (*page)[hit.line].chars;
  size_t end = std::min(hit.index + result->charLength, boxes.size());
  CGRect area = CGRectNull;
  for (size_t i = hit.index; i < end; ++i)
    area = CGRectUnion(area, CGRectMake(boxes[i].x, boxes[i].y, boxes[i].w, boxes[i].h));
  highlightRect = NSRectToCGRect([self convertRect:NSRectFromCGRect(area) fromView:self.superview]);
  hasHighlight = YES;
  [self setNeedsDisplay:YES];

  NSPoint screenPoint = [self.window convertPointToScreen:event.locationInWindow];
  LookupPopup::show(CGPointMake(screenPoint.x, screenPoint.y), *result);
}

// The popup stays, so the pointer can move into it and scroll.
- (void)mouseExited:(NSEvent *)event {
  hasHighlight = NO;
  [self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)dirtyRect {
  [super drawRect:dirtyRect];

  if (hasHighlight) {
    [[NSColor colorWithCalibratedRed:1.0 green:0.85 blue:0.2 alpha:0.35] setFill];
    NSRectFillUsingOperation(NSRectFromCGRect(highlightRect), NSCompositingOperationSourceOver);
    [[NSColor colorWithCalibratedRed:1.0 green:0.7 blue:0.0 alpha:0.9] setStroke];
    NSBezierPath *path = [NSBezierPath bezierPathWithRect:NSRectFromCGRect(highlightRect)];
    path.lineWidth = 1.5;
    [path stroke];
  }
}

@end

@interface MimizuResultView : NSView {
 @public
  CGImageRef image;
  std::vector<layout::Line> page; // in view coordinates
}
@end

@implementation MimizuResultView

- (BOOL)isFlipped {
  return YES;
}

- (BOOL)acceptsFirstResponder {
  return YES;
}

- (void)dealloc {
  if (image) CGImageRelease(image);
}

- (void)drawRect:(NSRect)dirtyRect {
  CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
  CGContextSaveGState(ctx);
  CGContextTranslateCTM(ctx, 0, self.bounds.size.height);
  CGContextScaleCTM(ctx, 1.0, -1.0);
  CGContextDrawImage(ctx, NSRectToCGRect(self.bounds), image);
  CGContextRestoreGState(ctx);
}

- (void)mouseDown:(NSEvent *)event {
  closeResultOverlay();
}

- (void)rightMouseDown:(NSEvent *)event {
  closeResultOverlay();
}

- (void)otherMouseDown:(NSEvent *)event {
  closeResultOverlay();
}

- (void)scrollWheel:(NSEvent *)event {
  closeResultOverlay();
}

- (void)keyDown:(NSEvent *)event {
  closeResultOverlay();
}

@end

namespace {
id gResignObserver = nil;

void closeResultOverlay() {
  if (gResignObserver) {
    [[NSNotificationCenter defaultCenter] removeObserver:gResignObserver];
    gResignObserver = nil;
  }
  LookupPopup::hide();
  // Dismissed by the user (not by switching windows): give focus back to the
  // previous app so text lookup works there again.
  BOOL wasKey = gResultWindow.isKeyWindow;
  [gResultWindow orderOut:nil];
  gResultWindow = nil;
  if (wasKey) [NSApp hide:nil];
}
} // namespace

void ResultOverlay::show(CGRect cocoaRect, CGImageRef capturedImage, std::vector<TextLine> lines,
                          const Lookup &lookup) {
  if (!capturedImage) return;
  closeResultOverlay();

  NSWindow *window = [[KeyableWindow alloc] initWithContentRect:NSRectFromCGRect(cocoaRect)
                                                       styleMask:NSWindowStyleMaskBorderless
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
  window.level = NSScreenSaverWindowLevel;
  window.opaque = YES;
  window.acceptsMouseMovedEvents = YES;
  window.collectionBehavior =
      NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;

  MimizuResultView *view = [[MimizuResultView alloc] initWithFrame:NSRectFromCGRect(cocoaRect)];
  view->image = capturedImage;

  size_t imgW = CGImageGetWidth(capturedImage);
  size_t imgH = CGImageGetHeight(capturedImage);
  double scaleX = imgW ? cocoaRect.size.width / imgW : 1.0;
  double scaleY = imgH ? cocoaRect.size.height / imgH : 1.0;

  std::vector<layout::Line> page = toLayout(lines);
  for (layout::Line &line : page)
    for (layout::Box &c : line.chars) c = {c.x * scaleX, c.y * scaleY, c.w * scaleX, c.h * scaleY};
  view->page = std::move(page);

  for (const layout::Line &line : view->page) {
    if (line.text.empty() || line.chars.empty()) continue;

    NSString *nsText = [NSString stringWithUTF8String:line.text.c_str()];
    if (!nsText) continue;

    const layout::Box box = layout::bounds(line);
    const bool vertical = layout::vertical(line);
    CGFloat fontSize = std::max(9.0, (vertical ? box.w : box.h) * 0.85);
    NSFont *font = [NSFont systemFontOfSize:fontSize];
    NSSize measured = [nsText sizeWithAttributes:@{NSFontAttributeName : font}];

    NSRect frame = NSMakeRect(box.x, box.y, box.w, box.h);
    if (!vertical) frame.size.width = std::max(box.w, measured.width + 6);

    MimizuLineTextView *lineView = [[MimizuLineTextView alloc] initWithFrame:frame];
    if (vertical) {
      [lineView setLayoutOrientation:NSTextLayoutOrientationVertical];
      lineView.frame = frame;
    }
    lineView.editable = NO;
    lineView.richText = NO;
    lineView.drawsBackground = NO;
    lineView.selectable = YES;
    lineView.textContainerInset = NSZeroSize;
    lineView.textContainer.lineFragmentPadding = 0;
    lineView.textContainer.widthTracksTextView = NO;
    lineView.textContainer.containerSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    lineView.horizontallyResizable = !vertical;
    lineView.insertionPointColor = [NSColor clearColor];
    lineView.selectedTextAttributes = @{
      NSBackgroundColorAttributeName : [NSColor colorWithCalibratedRed:0.2
                                                                   green:0.5
                                                                    blue:1.0
                                                                   alpha:0.4]
    };
    [lineView.textStorage
        setAttributedString:[[NSAttributedString alloc]
                                 initWithString:nsText
                                     attributes:@{
                                       NSFontAttributeName : font,
                                       NSForegroundColorAttributeName : [NSColor clearColor]
                                     }]];

    lineView->page = &view->page;
    lineView->lookup = &lookup;
    lineView->hasHighlight = NO;

    [view addSubview:lineView];
  }

  window.contentView = view;
  gResultWindow = window;

  gResignObserver = [[NSNotificationCenter defaultCenter]
      addObserverForName:NSWindowDidResignKeyNotification
                  object:window
                   queue:nil
              usingBlock:^(NSNotification *note) {
                closeResultOverlay();
              }];

  [window makeKeyAndOrderFront:nil];
  [window makeFirstResponder:view];
  [NSApp activateIgnoringOtherApps:YES];
}
