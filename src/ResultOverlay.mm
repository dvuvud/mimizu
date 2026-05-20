#import "ResultOverlay.h"

#import <AppKit/AppKit.h>

#include <algorithm>

#include "LookupPopup.h"

namespace {
NSWindow *gResultWindow = nil;
}

@interface MimizuResultView : NSView {
 @public
  CGImageRef image;
  NSImage *nsImage;
  std::vector<TextLine> lines;
  const Lookup *lookup;
  double scaleX;
  double scaleY;
  CGRect highlightRect;
  BOOL hasHighlight;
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
  [nsImage drawInRect:self.bounds
             fromRect:NSZeroRect
            operation:NSCompositingOperationSourceOver
             fraction:1.0];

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
  [gResultWindow orderOut:nil];
  gResultWindow = nil;
}

- (void)keyDown:(NSEvent *)event {
  if (event.keyCode == 53) {
    [gResultWindow orderOut:nil];
    gResultWindow = nil;
  }
}

@end

void ResultOverlay::show(CGRect cocoaRect, CGImageRef capturedImage, std::vector<TextLine> lines,
                          const Lookup &lookup) {
  if (!capturedImage) return;
  [gResultWindow orderOut:nil];
  gResultWindow = nil;

  NSWindow *window = [[NSWindow alloc] initWithContentRect:NSRectFromCGRect(cocoaRect)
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
  view->nsImage = [[NSImage alloc] initWithCGImage:capturedImage
                                               size:NSRectFromCGRect(cocoaRect).size];
  view->lines = std::move(lines);
  view->lookup = &lookup;
  size_t imgW = CGImageGetWidth(capturedImage);
  size_t imgH = CGImageGetHeight(capturedImage);
  view->scaleX = imgW ? cocoaRect.size.width / imgW : 1.0;
  view->scaleY = imgH ? cocoaRect.size.height / imgH : 1.0;
  view->hasHighlight = NO;

  window.contentView = view;
  gResultWindow = window;

  [window makeKeyAndOrderFront:nil];
  [window makeFirstResponder:view];
  [NSApp activateIgnoringOtherApps:YES];
}
