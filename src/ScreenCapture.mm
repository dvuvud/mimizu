#import "ScreenCapture.h"

#import <AppKit/AppKit.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>

#include <unistd.h>

CGImageRef ScreenCapture::captureRect(CGRect cocoaRect) {
  // Cocoa has a bottom-left origin and Quartz a top-left one, both anchored to
  // the primary display. CoreGraphics calls, so this is safe off the main thread.
  CGFloat primaryHeight = CGDisplayBounds(CGMainDisplayID()).size.height;
  CGRect global = CGRectMake(cocoaRect.origin.x, primaryHeight - CGRectGetMaxY(cocoaRect),
                             cocoaRect.size.width, cocoaRect.size.height);
  CGDirectDisplayID targetID = CGMainDisplayID();
  uint32_t count = 0;
  CGGetDisplaysWithPoint(CGPointMake(CGRectGetMidX(global), CGRectGetMidY(global)), 1, &targetID,
                         &count);
  CGRect bounds = CGDisplayBounds(targetID);
  CGRect quartzRect = CGRectOffset(global, -bounds.origin.x, -bounds.origin.y);
  CGDisplayModeRef mode = CGDisplayCopyDisplayMode(targetID);
  CGFloat scale =
      mode ? (CGFloat)CGDisplayModeGetPixelWidth(mode) / CGDisplayModeGetWidth(mode) : 2.0;
  CGDisplayModeRelease(mode);

  __block CGImageRef result = nullptr;
  dispatch_semaphore_t sem = dispatch_semaphore_create(0);

  [SCShareableContent
      getShareableContentExcludingDesktopWindows:YES
                             onScreenWindowsOnly:YES
                               completionHandler:^(SCShareableContent *content, NSError *error) {
                                 SCDisplay *targetDisplay = nil;
                                 for (SCDisplay *d in content.displays) {
                                   if (d.displayID == targetID) {
                                     targetDisplay = d;
                                     break;
                                   }
                                 }
                                 if (!targetDisplay) targetDisplay = content.displays.firstObject;
                                 if (!targetDisplay) {
                                   dispatch_semaphore_signal(sem);
                                   return;
                                 }

                                 NSMutableArray<SCWindow *> *own = [NSMutableArray array];
                                 for (SCWindow *w in content.windows)
                                   if (w.owningApplication.processID == getpid()) [own addObject:w];
                                 SCContentFilter *filter =
                                     [[SCContentFilter alloc] initWithDisplay:targetDisplay
                                                             excludingWindows:own];
                                 SCStreamConfiguration *streamConfig =
                                     [[SCStreamConfiguration alloc] init];
                                 streamConfig.sourceRect = quartzRect;
                                 streamConfig.width = (size_t)(quartzRect.size.width * scale);
                                 streamConfig.height = (size_t)(quartzRect.size.height * scale);
                                 streamConfig.showsCursor = NO;

                                 [SCScreenshotManager
                                     captureImageWithFilter:filter
                                               configuration:streamConfig
                                           completionHandler:^(CGImageRef image, NSError *captureError) {
                                             if (image) result = CGImageRetain(image);
                                             dispatch_semaphore_signal(sem);
                                           }];
                               }];

  dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)));
  return result;
}
