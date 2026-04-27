#import "ScreenCapture.h"

#import <AppKit/AppKit.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>

CGImageRef ScreenCapture::captureRect(CGRect cocoaRect) {
  NSScreen *screen = [NSScreen mainScreen];
  if (!screen) return nullptr;

  CGFloat screenHeight = screen.frame.size.height;
  CGRect quartzRect = CGRectMake(cocoaRect.origin.x,
                                  screenHeight - (cocoaRect.origin.y + cocoaRect.size.height),
                                  cocoaRect.size.width, cocoaRect.size.height);
  CGDirectDisplayID targetID =
      (CGDirectDisplayID)[screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
  CGFloat scale = screen.backingScaleFactor;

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

                                 SCContentFilter *filter =
                                     [[SCContentFilter alloc] initWithDisplay:targetDisplay
                                                             excludingWindows:@[]];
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
