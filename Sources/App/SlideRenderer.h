#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, BackgroundMode) {
    BackgroundModeTransparent = 0,
    BackgroundModeWhite,
    BackgroundModeBlack
};

/// Minimal PPTX -> RGBA frame renderer (placeholder engine for the prototype).
/// Uses `ditto` to unzip and NSXMLParser for slide shapes/text.
@interface SlideRenderer : NSObject

+ (int)defaultWidth;
+ (int)defaultHeight;

/// Returns @{ @"slides": NSArray<NSArray<NSDictionary *> *> *,
///             @"canvasWidth": NSNumber, @"canvasHeight": NSNumber }
+ (nullable NSDictionary *)loadPPTXAtURL:(NSURL *)url error:(NSString * _Nullable * _Nullable)errorMessage;

+ (NSData *)renderSlide:(nullable NSArray<NSDictionary *> *)items
           canvasWidth:(double)canvasWidth
          canvasHeight:(double)canvasHeight
             background:(BackgroundMode)mode
                  width:(int)width
                 height:(int)height;

+ (nullable NSData *)renderPNGAtURL:(NSURL *)url
                         background:(BackgroundMode)mode
                              width:(int)width
                             height:(int)height;

+ (NSData *)demoFrameWithBackground:(BackgroundMode)mode width:(int)width height:(int)height;

+ (nullable NSImage *)previewImageFromRGBA:(NSData *)rgba width:(int)width height:(int)height;

@end

NS_ASSUME_NONNULL_END
