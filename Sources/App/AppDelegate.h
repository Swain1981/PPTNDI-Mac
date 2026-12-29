#import <AppKit/AppKit.h>

@interface AppDelegate : NSObject <NSApplicationDelegate>
- (void)prevPage;
- (void)nextPage;
- (void)removeSelectedItem;
- (void)handleDroppedURLs:(NSArray<NSURL *> *)urls;
@end
