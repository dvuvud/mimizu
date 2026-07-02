#import "ResultOverlay.h"

#import <AppKit/AppKit.h>

#include <algorithm>

#import "KeyableWindow.h"

#include "History.h"
#include "LookupPopup.h"

namespace {
NSWindow *gResultWindow = nil;
void closeResultOverlay();
}

@interface MimizuResultView : NSView {
 @public
  CGImageRef image;
  std::vector<TextLine> lines;
  const Lookup *lookup;
  double scaleX;
  double scaleY;
  CGRect highlightRect;
  BOOL hasHighlight;
  std::string lastLoggedSurface;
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

- (void)drawRect:(NSRect)dirtyRect {
  CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
  CGContextSaveGState(ctx);
  CGContextTranslateCTM(ctx, 0, self.bounds.size.height);
  CGContextScaleCTM(ctx, 1.0, -1.0);
  CGContextDrawImage(ctx, NSRectToCGRect(self.bounds), image);
  CGContextRestoreGState(ctx);

  if (hasHighlight) {
    [[NSColor colorWithCalibratedRed:1.0 green:0.85 blue:0.2 alpha:0.35] setFill];
    NSRectFillUsingOperation(NSRectFromCGRect(highlightRect), NSCompositingOperationSourceOver);
    [[NSColor colorWithCalibratedRed:1.0 green:0.7 blue:0.0 alpha:0.9] setStroke];
    NSBezierPath *path = [NSBezierPath bezierPathWithRect:NSRectFromCGRect(highlightRect)];
    path.lineWidth = 1.5;
    [path stroke];
  }
}

- (size_t)charIndexInLine:(const TextLine &)line atImageX:(double)x {
  if (line.charBoxes.empty()) return 0;
  size_t best = 0;
  for (size_t i = 0; i < line.charBoxes.size(); ++i) {
    if (line.charBoxes[i].origin.x <= x) best = i;
    else break;
  }
  return best;
}

- (void)handleMouseAt:(NSPoint)viewPoint screenPoint:(NSPoint)screenPoint {
  CGPoint imgPoint = CGPointMake(viewPoint.x / scaleX, viewPoint.y / scaleY);

  for (const TextLine &line : lines) {
    CGRect padded = CGRectInset(line.box, -2, -4);
    if (!CGRectContainsPoint(padded, imgPoint)) continue;

    size_t idx = [self charIndexInLine:line atImageX:imgPoint.x];
    auto result = lookup->lookupAt(line.text, idx);
    if (!result) break;

    size_t endIdx = std::min(idx + result->charLength, line.charBoxes.size());
    CGRect unionBox = line.charBoxes[idx];
    for (size_t i = idx; i < endIdx; ++i) unionBox = CGRectUnion(unionBox, line.charBoxes[i]);

    highlightRect = CGRectMake(unionBox.origin.x * scaleX, unionBox.origin.y * scaleY,
                                unionBox.size.width * scaleX, unionBox.size.height * scaleY);
    hasHighlight = YES;
    [self setNeedsDisplay:YES];
    LookupPopup::show(CGPointMake(screenPoint.x, screenPoint.y), *result);
    if (result->surface != lastLoggedSurface) {
      History::record(*result);
      lastLoggedSurface = result->surface;
    }
    return;
  }

  if (hasHighlight) {
    hasHighlight = NO;
    [self setNeedsDisplay:YES];
  }
  LookupPopup::hide();
}

- (void)mouseMoved:(NSEvent *)event {
  NSPoint viewPoint = [self convertPoint:event.locationInWindow fromView:nil];
  NSPoint screenPoint = [self.window convertPointToScreen:event.locationInWindow];
  [self handleMouseAt:viewPoint screenPoint:screenPoint];
}

- (void)mouseExited:(NSEvent *)event {
  hasHighlight = NO;
  [self setNeedsDisplay:YES];
  LookupPopup::hide();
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
  [gResultWindow orderOut:nil];
  gResultWindow = nil;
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
  view->lines = std::move(lines);
  view->lookup = &lookup;
  size_t imgW = CGImageGetWidth(capturedImage);
  size_t imgH = CGImageGetHeight(capturedImage);
  view->scaleX = imgW ? cocoaRect.size.width / imgW : 1.0;
  view->scaleY = imgH ? cocoaRect.size.height / imgH : 1.0;
  view->hasHighlight = NO;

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
