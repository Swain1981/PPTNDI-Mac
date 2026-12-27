#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

/// A slide tile used both for the large CURRENT / NEXT previews and the
/// thumbnail strip. Draws a subtle dark checkerboard so transparency is visible.
@interface SlideTileView : NSView

@property (nonatomic, strong, nullable) NSImage *image;
@property (nonatomic, copy, nullable) NSString *badge;      // e.g. @"CURRENT", @"NEXT"
@property (nonatomic, assign) BOOL selected;                // highlights current page
@property (nonatomic, assign) NSInteger pageNumber;         // 1-based; 0 hides the footer
@property (nonatomic, assign) NSInteger index;              // zero-based page index
@property (nonatomic, copy, nullable) void (^onClick)(NSInteger index);

@end

NS_ASSUME_NONNULL_END
