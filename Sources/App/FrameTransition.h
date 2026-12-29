#import <AppKit/AppKit.h>
#import "SlideRenderer.h"

NS_ASSUME_NONNULL_BEGIN

/// Built-in Core Image transition filters (kCICategoryTransition) plus "none".
typedef NS_ENUM(NSInteger, TransitionEffect) {
    TransitionEffectNone = 0,
    TransitionEffectDissolve = 1,       // CIDissolveTransition
    TransitionEffectSwipe = 2,          // CISwipeTransition
    TransitionEffectBarsSwipe = 3,      // CIBarsSwipeTransition
    TransitionEffectCopyMachine = 4,    // CICopyMachineTransition
    TransitionEffectFlash = 5,          // CIFlashTransition
    TransitionEffectMod = 6,            // CIModTransition
    TransitionEffectPageCurl = 7,       // CIPageCurlTransition
    TransitionEffectPageCurlShadow = 8, // CIPageCurlWithShadowTransition
    TransitionEffectRipple = 9,         // CIRippleTransition
    TransitionEffectAccordionFold = 10, // CIAccordionFoldTransition
    TransitionEffectDisintegrate = 11   // CIDisintegrateWithMaskTransition
};

/// Thread-safe Core Image transition blender producing premultiplied RGBA frames.
@interface FrameTransition : NSObject

+ (NSArray<NSString *> *)effectTitles;
+ (BOOL)effectSupportsAngle:(TransitionEffect)effect;
+ (nullable NSString *)filterNameForEffect:(TransitionEffect)effect;

- (instancetype)initWithWidth:(int)width height:(int)height;
- (void)startFromFrame:(nullable NSData *)fromFrame
               toFrame:(NSData *)toFrame
              duration:(NSTimeInterval)duration
                effect:(TransitionEffect)effect
            background:(BackgroundMode)mode
                 angle:(CGFloat)angle;
/// Returns the frame that should be output at `now` (seconds since reference date).
- (nullable NSData *)frameForTime:(NSTimeInterval)now;
- (void)finishImmediately;

@property (nonatomic, readonly) BOOL active;

@end

NS_ASSUME_NONNULL_END
