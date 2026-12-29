#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

/// A single page inside a playlist item: one PPTX slide or one image.
@interface PlaylistPage : NSObject

@property (nonatomic, strong, readonly) NSURL *sourceURL;
@property (nonatomic, assign, readonly) BOOL isPPTXPage;
@property (nonatomic, strong, readonly, nullable) NSArray<NSDictionary *> *slideItems;
/// Cached RGBA frame at default output size for image pages (rebuilt when background changes).
@property (nonatomic, strong, nullable) NSData *imageFrame;
@property (nonatomic, assign, readonly) double canvasWidthEMU;
@property (nonatomic, assign, readonly) double canvasHeightEMU;
@property (nonatomic, readonly) NSString *displayName;

+ (instancetype)pageWithSlide:(NSArray<NSDictionary *> *)slideItems
                 canvasWidth:(double)canvasWidth
                canvasHeight:(double)canvasHeight
                       source:(NSURL *)url;
+ (instancetype)pageWithImageURL:(NSURL *)url frame:(NSData *)frame;
- (instancetype)init NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
