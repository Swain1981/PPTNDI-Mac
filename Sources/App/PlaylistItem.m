#import "PlaylistItem.h"

@implementation PlaylistItem

- (instancetype)initWithName:(NSString *)name {
    self = [super init];
    if (self) {
        _name = name;
        _pages = [NSMutableArray array];
        _pageIndex = 0;
    }
    return self;
}

- (NSInteger)pageCount {
    return (NSInteger)self.pages.count;
}

- (NSString *)detailText {
    return self.pages.count == 0
        ? @"空白 · 0 页"
        : [NSString stringWithFormat:@"%lu 页", (unsigned long)self.pages.count];
}

@end
