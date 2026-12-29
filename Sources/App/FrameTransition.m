#import "FrameTransition.h"
#import <CoreImage/CoreImage.h>

static NSString *FilterNameForEffect(TransitionEffect effect) {
    switch (effect) {
        case TransitionEffectDissolve:      return @"CIDissolveTransition";
        case TransitionEffectSwipe:         return @"CISwipeTransition";
        case TransitionEffectBarsSwipe:     return @"CIBarsSwipeTransition";
        case TransitionEffectCopyMachine:   return @"CICopyMachineTransition";
        case TransitionEffectFlash:         return @"CIFlashTransition";
        case TransitionEffectMod:           return @"CIModTransition";
        case TransitionEffectPageCurl:      return @"CIPageCurlTransition";
        case TransitionEffectPageCurlShadow:return @"CIPageCurlWithShadowTransition";
        case TransitionEffectRipple:        return @"CIRippleTransition";
        case TransitionEffectAccordionFold: return @"CIAccordionFoldTransition";
        case TransitionEffectDisintegrate:  return @"CIDisintegrateWithMaskTransition";
        default:                            return nil;
    }
}

static CIImage *CIImageFromPremultipliedRGBA(NSData *data, int width, int height, CGColorSpaceRef cs) {
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, data.bytes, data.length, NULL);
    if (!provider) return nil;
    CGImageRef cg = CGImageCreate(width, height, 8, 32, (size_t)(width * 4), cs,
                                  (CGBitmapInfo)(kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault),
                                  provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    if (!cg) return nil;
    CIImage *image = [CIImage imageWithCGImage:cg];
    CGImageRelease(cg);
    return image;
}

static CIImage *DefaultMaskImage(int width, int height) {
    CIFilter *noise = [CIFilter filterWithName:@"CIRandomGenerator"];
    CIImage *cropped = [[noise outputImage] imageByCroppingToRect:CGRectMake(0, 0, width, height)];
    CIFilter *blur = [CIFilter filterWithName:@"CIGaussianBlur"];
    [blur setValue:cropped forKey:kCIInputImageKey];
    [blur setValue:@(8.0) forKey:kCIInputRadiusKey];
    return [blur.outputImage imageByCroppingToRect:CGRectMake(0, 0, width, height)];
}

static CIImage *DefaultShadingImage(int width, int height) {
    CIFilter *gradient = [CIFilter filterWithName:@"CILinearGradient"];
    [gradient setValue:[CIVector vectorWithX:0 Y:0] forKey:@"inputPoint0"];
    [gradient setValue:[CIVector vectorWithX:width Y:height] forKey:@"inputPoint1"];
    [gradient setValue:[CIColor colorWithRed:0.75 green:0.75 blue:0.75 alpha:1.0] forKey:@"inputColor0"];
    [gradient setValue:[CIColor colorWithRed:0.20 green:0.20 blue:0.20 alpha:1.0] forKey:@"inputColor1"];
    return [gradient.outputImage imageByCroppingToRect:CGRectMake(0, 0, width, height)];
}

static NSData *RenderCITransition(CIImage *from, CIImage *to, double eased,
                                  TransitionEffect effect, CGFloat angle,
                                  int width, int height, CIContext *context, CGColorSpaceRef cs) {
    NSString *name = FilterNameForEffect(effect);
    if (!name || !from || !to) return nil;
    CIFilter *filter = [CIFilter filterWithName:name];
    if (!filter) return nil;

    CGRect extent = CGRectMake(0, 0, width, height);
    [filter setValue:from forKey:@"inputImage"];
    [filter setValue:to forKey:@"inputTargetImage"];
    [filter setValue:@(eased) forKey:@"inputTime"];

    NSSet *keys = [NSSet setWithArray:filter.inputKeys];
    if ([keys containsObject:@"inputExtent"]) {
        [filter setValue:[CIVector vectorWithX:0 Y:0 Z:width W:height] forKey:@"inputExtent"];
    }
    if ([keys containsObject:@"inputAngle"]) {
        [filter setValue:@(angle) forKey:@"inputAngle"];
    }
    if ([keys containsObject:@"inputCenter"]) {
        [filter setValue:[CIVector vectorWithX:width / 2.0 Y:height / 2.0] forKey:@"inputCenter"];
    }
    if ([keys containsObject:@"inputWidth"]) {
        [filter setValue:@(MAX(12.0, width * 0.08)) forKey:@"inputWidth"];
    }
    if ([keys containsObject:@"inputColor"]) {
        [filter setValue:[CIColor colorWithRed:0.12 green:0.48 blue:1.0 alpha:1.0] forKey:@"inputColor"];
    }
    if ([keys containsObject:@"inputOpacity"]) {
        [filter setValue:@(0.6) forKey:@"inputOpacity"];
    }
    if ([keys containsObject:@"inputRadius"] && [name isEqualToString:@"CIModTransition"]) {
        [filter setValue:@(width * 0.45) forKey:@"inputRadius"];
    }
    if ([keys containsObject:@"inputCompression"]) {
        [filter setValue:@(20.0) forKey:@"inputCompression"];
    }
    if ([keys containsObject:@"inputNumberOfFolds"]) {
        [filter setValue:@(3.0) forKey:@"inputNumberOfFolds"];
    }
    if ([keys containsObject:@"inputBottomHeight"]) {
        [filter setValue:@(height * 0.25) forKey:@"inputBottomHeight"];
    }
    if ([keys containsObject:@"inputFoldShadowAmount"]) {
        [filter setValue:@(0.4) forKey:@"inputFoldShadowAmount"];
    }
    if ([keys containsObject:@"inputMaskImage"]) {
        [filter setValue:DefaultMaskImage(width, height) forKey:@"inputMaskImage"];
    }
    if ([keys containsObject:@"inputShadingImage"]) {
        [filter setValue:DefaultShadingImage(width, height) forKey:@"inputShadingImage"];
    }
    if ([keys containsObject:@"inputBacksideImage"]) {
        [filter setValue:from forKey:@"inputBacksideImage"];
    }

    CIImage *output = [[filter outputImage] imageByCroppingToRect:extent];
    if (!output) return nil;

    NSUInteger byteLength = (NSUInteger)(width * height * 4);
    NSMutableData *straight = [NSMutableData dataWithLength:byteLength];
    [context render:output toBitmap:straight.mutableBytes rowBytes:(size_t)(width * 4)
             bounds:extent format:kCIFormatRGBA8 colorSpace:cs];

    // CIContext renders straight (non-premultiplied) RGBA8; NDI expects premultiplied RGBA.
    unsigned char *p = (unsigned char *)straight.mutableBytes;
    for (NSUInteger i = 0; i < byteLength; i += 4) {
        unsigned char a = p[i + 3];
        if (a < 255) {
            p[i]     = (unsigned char)((p[i]     * a + 127) / 255);
            p[i + 1] = (unsigned char)((p[i + 1] * a + 127) / 255);
            p[i + 2] = (unsigned char)((p[i + 2] * a + 127) / 255);
        }
    }
    return straight;
}

@interface FrameTransition ()
@property (nonatomic, assign) int width;
@property (nonatomic, assign) int height;
@property (nonatomic, strong) NSLock *lock;
@property (nonatomic, strong) CIContext *ciContext;
@property (nonatomic, strong) NSColorSpace *colorSpace;
@property (nonatomic, strong, nullable) NSData *fromFrame;
@property (nonatomic, strong, nullable) NSData *toFrame;
@property (nonatomic, strong, nullable) CIImage *fromImage;
@property (nonatomic, strong, nullable) CIImage *toImage;
@property (nonatomic, assign) NSTimeInterval startTime;
@property (nonatomic, assign) NSTimeInterval duration;
@property (nonatomic, assign) TransitionEffect effect;
@property (nonatomic, assign) CGFloat angle;
@property (nonatomic, assign) BOOL active;
@property (nonatomic, assign) double lastT;
@property (nonatomic, strong, nullable) NSData *cachedFrame;
@end

@implementation FrameTransition

+ (NSArray<NSString *> *)effectTitles {
    return @[@"无", @"柔和叠化", @"滑动擦除", @"条纹擦除", @"复印机扫描", @"闪光",
             @"圆形收缩", @"翻页", @"翻页（带阴影）", @"水波纹", @"手风琴折叠", @"遮罩瓦解"];
}

+ (BOOL)effectSupportsAngle:(TransitionEffect)effect {
    switch (effect) {
        case TransitionEffectSwipe:
        case TransitionEffectBarsSwipe:
        case TransitionEffectCopyMachine:
        case TransitionEffectMod:
        case TransitionEffectPageCurl:
        case TransitionEffectPageCurlShadow:
            return YES;
        default:
            return NO;
    }
}

+ (nullable NSString *)filterNameForEffect:(TransitionEffect)effect {
    return FilterNameForEffect(effect);
}

- (instancetype)initWithWidth:(int)width height:(int)height {
    self = [super init];
    if (self) {
        _width = width;
        _height = height;
        _lock = [[NSLock alloc] init];
        _ciContext = [CIContext contextWithOptions:nil];
        _colorSpace = [NSColorSpace deviceRGBColorSpace];
        _active = NO;
        _lastT = -1;
    }
    return self;
}

- (void)startFromFrame:(nullable NSData *)fromFrame
               toFrame:(NSData *)toFrame
              duration:(NSTimeInterval)duration
                effect:(TransitionEffect)effect
            background:(BackgroundMode)mode
                 angle:(CGFloat)angle {
    [self.lock lock];
    NSUInteger byteLength = (NSUInteger)(self.width * self.height * 4);
    if (effect == TransitionEffectNone || duration <= 0 ||
        !fromFrame || fromFrame.length != byteLength || toFrame.length != byteLength ||
        [fromFrame isEqualToData:toFrame] || !FilterNameForEffect(effect)) {
        self.active = NO;
        self.fromFrame = nil;
        self.fromImage = nil;
        self.toImage = nil;
        self.toFrame = toFrame;
        self.cachedFrame = nil;
        [self.lock unlock];
        return;
    }
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    self.fromImage = CIImageFromPremultipliedRGBA(fromFrame, self.width, self.height, cs);
    self.toImage = CIImageFromPremultipliedRGBA(toFrame, self.width, self.height, cs);
    CGColorSpaceRelease(cs);
    self.fromFrame = fromFrame;
    self.toFrame = toFrame;
    self.startTime = [NSDate timeIntervalSinceReferenceDate];
    self.duration = duration;
    self.effect = effect;
    // `mode` is already baked into the source/target frames by the renderer.
    (void)mode;
    self.angle = angle;
    self.active = (self.fromImage && self.toImage);
    self.lastT = -1;
    self.cachedFrame = nil;
    [self.lock unlock];
}

- (nullable NSData *)frameForTime:(NSTimeInterval)now {
    [self.lock lock];
    NSData *toFrame = self.toFrame;
    if (!self.active || !self.fromImage || !self.toImage || !toFrame) {
        [self.lock unlock];
        return toFrame;
    }
    double t = (now - self.startTime) / self.duration;
    if (t >= 1.0) {
        self.active = NO;
        self.fromFrame = nil;
        self.fromImage = nil;
        self.toImage = nil;
        self.cachedFrame = nil;
        [self.lock unlock];
        return toFrame;
    }
    if (t < 0.0) t = 0.0;
    double quantized = floor(t * 60.0) / 60.0;
    if (self.cachedFrame && fabs(quantized - self.lastT) < 1e-6) {
        NSData *cached = self.cachedFrame;
        [self.lock unlock];
        return cached;
    }
    // Smoothstep easing avoids the abrupt linear ramp of a plain alpha fade.
    double eased = quantized * quantized * (3.0 - 2.0 * quantized);
    NSData *blended = RenderCITransition(self.fromImage, self.toImage, eased, self.effect,
                                         self.angle, self.width, self.height,
                                         self.ciContext, (CGColorSpaceRef)self.colorSpace.CGColorSpace);
    self.lastT = quantized;
    self.cachedFrame = blended ?: toFrame;
    NSData *result = self.cachedFrame;
    [self.lock unlock];
    return result;
}

- (void)finishImmediately {
    [self.lock lock];
    self.active = NO;
    self.fromFrame = nil;
    self.fromImage = nil;
    self.toImage = nil;
    self.cachedFrame = nil;
    [self.lock unlock];
}

@end
