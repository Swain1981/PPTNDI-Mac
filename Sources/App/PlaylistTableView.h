#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Table view that shows a context menu on right-click using menuForEvent:.
@interface PlaylistTableView : NSTableView

/// Returns the context menu for the given row; provided by AppDelegate.
@property (nonatomic, copy, nullable) NSMenu * (^contextMenuForRow)(NSInteger row);

@end

NS_ASSUME_NONNULL_END
