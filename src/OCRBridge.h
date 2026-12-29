// Objective-C view of VisionOCR.swift.
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

@interface MMZLine : NSObject
@property(nonatomic, readonly, copy) NSString *text;
@property(nonatomic, readonly, copy) NSArray<NSValue *> *boxes;
@end

@interface MMZRecognizer : NSObject
+ (BOOL)isAvailable;
+ (NSArray<MMZLine *> *)recognize:(CGImageRef)image;
@end
