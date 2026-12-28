#import "ResultOverlay.h"

#import <AppKit/AppKit.h>

#include <algorithm>

#import "KeyableWindow.h"

#include "LookupPopup.h"

namespace {
NSWindow *gResultWindow = nil;
void closeResultOverlay();
}

@interface MimizuLineTextView : NSTextView {
 @public
  std::string lineText;
  std::vector<CGRect> localCharBoxes;
  const Lookup *lookup;
  CGRect highlightRect;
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

- (size_t)charIndexAtLocalX:(double)x {
  if (localCharBoxes.empty()) return 0;
  size_t best = 0;
  for (size_t i = 0; i < localCharBoxes.size(); ++i) {
    if (localCharBoxes[i].origin.x <= x) best = i;
    else break;
  }
  return best;
}

- (void)mouseMoved:(NSEvent *)event {
  NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
  size_t idx = [self charIndexAtLocalX:p.x];
  auto result = lookup->lookupAt(lineText, idx);
  if (!result) {
    if (hasHighlight) {
      hasHighlight = NO;
      [self setNeedsDisplay:YES];
    }
    LookupPopup::hide();
    return;
  }

  size_t endIdx = std::min(idx + result->charLength, localCharBoxes.size());
  CGRect unionBox = localCharBoxes[idx];
  for (size_t i = idx; i < endIdx; ++i) unionBox = CGRectUnion(unionBox, localCharBoxes[i]);
  highlightRect = unionBox;
  hasHighlight = YES;
  [self setNeedsDisplay:YES];

  NSPoint screenPoint = [self.window convertPointToScreen:event.locationInWindow];
  LookupPopup::show(CGPointMake(screenPoint.x, screenPoint.y), *result);
}

- (void)mouseExited:(NSEvent *)event {
  hasHighlight = NO;
  [self setNeedsDisplay:YES];
  LookupPopup::hide();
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

  for (const TextLine &line : lines) {
    if (line.text.empty() || line.charBoxes.empty()) continue;

    NSString *nsText = [NSString stringWithUTF8String:line.text.c_str()];
    if (!nsText) continue;

    CGFloat fontSize = std::max(9.0, line.box.size.height * scaleY * 0.85);
    NSFont *font = [NSFont systemFontOfSize:fontSize];
    NSSize measured = [nsText sizeWithAttributes:@{NSFontAttributeName : font}];

    double viewX = line.box.origin.x * scaleX;
    double viewY = line.box.origin.y * scaleY;
    double viewW = std::max(line.box.size.width * scaleX, measured.width + 6);
    double viewH = std::max(line.box.size.height * scaleY, measured.height);

    MimizuLineTextView *lineView =
        [[MimizuLineTextView alloc] initWithFrame:NSMakeRect(viewX, viewY, viewW, viewH)];
    lineView.editable = NO;
    lineView.richText = NO;
    lineView.drawsBackground = NO;
    lineView.selectable = YES;
    lineView.textContainerInset = NSZeroSize;
    lineView.textContainer.lineFragmentPadding = 0;
    lineView.textContainer.widthTracksTextView = NO;
    lineView.textContainer.containerSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    lineView.horizontallyResizable = YES;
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

    lineView->lineText = line.text;
    lineView->lookup = &lookup;
    lineView->hasHighlight = NO;
    lineView->localCharBoxes.reserve(line.charBoxes.size());
    for (const CGRect &charBox : line.charBoxes) {
      lineView->localCharBoxes.push_back(
          CGRectMake((charBox.origin.x - line.box.origin.x) * scaleX,
                     (charBox.origin.y - line.box.origin.y) * scaleY, charBox.size.width * scaleX,
                     charBox.size.height * scaleY));
    }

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
