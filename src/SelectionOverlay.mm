#import "SelectionOverlay.h"

#import <AppKit/AppKit.h>

#import "KeyableWindow.h"

namespace {
NSWindow *gOverlayWindow = nil;
}

@interface MimizuSelectionView : NSView
@property(nonatomic, copy) void (^onComplete)(BOOL, CGRect);
@end

@implementation MimizuSelectionView {
  NSPoint _start;
  NSPoint _end;
  BOOL _dragging;
}

- (BOOL)acceptsFirstResponder {
  return YES;
}

- (void)mouseDown:(NSEvent *)event {
  _start = [self convertPoint:event.locationInWindow fromView:nil];
  _end = _start;
  _dragging = YES;
  [self setNeedsDisplay:YES];
}

- (void)mouseDragged:(NSEvent *)event {
  _end = [self convertPoint:event.locationInWindow fromView:nil];
  [self setNeedsDisplay:YES];
}

- (void)mouseUp:(NSEvent *)event {
  _end = [self convertPoint:event.locationInWindow fromView:nil];
  _dragging = NO;
  CGRect rect = CGRectMake(MIN(_start.x, _end.x), MIN(_start.y, _end.y),
                            fabs(_end.x - _start.x), fabs(_end.y - _start.y));
  if (rect.size.width > 2 && rect.size.height > 2) {
    if (self.onComplete) self.onComplete(YES, rect);
  } else {
    if (self.onComplete) self.onComplete(NO, CGRectZero);
  }
}

- (void)keyDown:(NSEvent *)event {
  if (event.keyCode == 53) {
    if (self.onComplete) self.onComplete(NO, CGRectZero);
  }
}

- (void)drawRect:(NSRect)dirtyRect {
  [[NSColor colorWithWhite:0 alpha:0.12] setFill];
  NSRectFill(self.bounds);
  if (!_dragging) return;

  NSRect r = NSMakeRect(MIN(_start.x, _end.x), MIN(_start.y, _end.y),
                         fabs(_end.x - _start.x), fabs(_end.y - _start.y));
  [[NSColor clearColor] setFill];
  NSRectFillUsingOperation(r, NSCompositingOperationCopy);
  NSBezierPath *path = [NSBezierPath bezierPathWithRect:r];
  path.lineWidth = 2.0;
  CGFloat dash[] = {8.0, 4.0};
  [path setLineDash:dash count:2 phase:0];
  [[NSColor systemRedColor] setStroke];
  [path stroke];
}

@end

void SelectionOverlay::begin(std::function<void(bool, CGRect)> onComplete) {
  NSScreen *screen = [NSScreen mainScreen];
  if (!screen) {
    onComplete(false, CGRectZero);
    return;
  }

  NSRect screenFrame = screen.frame;
  NSWindow *window = [[KeyableWindow alloc] initWithContentRect:screenFrame
                                                       styleMask:NSWindowStyleMaskBorderless
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
  window.level = NSScreenSaverWindowLevel;
  window.backgroundColor = [NSColor clearColor];
  window.opaque = NO;
  window.ignoresMouseEvents = NO;
  window.collectionBehavior =
      NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;

  MimizuSelectionView *view = [[MimizuSelectionView alloc] initWithFrame:screenFrame];
  std::function<void(bool, CGRect)> cb = std::move(onComplete);
  view.onComplete = ^(BOOL ok, CGRect rect) {
    [gOverlayWindow orderOut:nil];
    gOverlayWindow = nil;
    // The view's coordinates are relative to its screen.
    cb(ok, CGRectOffset(rect, screenFrame.origin.x, screenFrame.origin.y));
  };

  window.contentView = view;
  gOverlayWindow = window;

  [window makeKeyAndOrderFront:nil];
  [window makeFirstResponder:view];
  [NSApp activateIgnoringOtherApps:YES];
}
