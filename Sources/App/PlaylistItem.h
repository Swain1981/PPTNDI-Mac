#import <AppKit/AppKit.h>
#import "PlaylistPage.h"

NS_ASSUME_NONNULL_BEGIN

/// One named entry in the sidebar playlist. Holds the pages imported into it
/// (from one or more PPTX decks and/or image files); an empty item is a blank page.
@interface PlaylistItem : NSObject

@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong, readonly) NSMutableArray<PlaylistPage *> *pages;
/// Last viewed page inside this item, remembered when switching playlist entries.
@property (nonatomic, assign) NSInteger pageIndex;

@property (nonatomic, readonly) NSInteger pageCount;
@property (nonatomic, readonly) NSString *detailText;

- (instancetype)initWithName:(NSString *)name NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
