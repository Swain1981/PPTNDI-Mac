#import "PlaylistPage.h"

@implementation PlaylistPage

- (instancetype)init {
    return [super init];
}

+ (instancetype)pageWithSlide:(NSArray<NSDictionary *> *)slideItems
                 canvasWidth:(double)canvasWidth
                canvasHeight:(double)canvasHeight
                       source:(NSURL *)url {
    PlaylistPage *page = [[self alloc] init];
    if (page) {
        page->_sourceURL = url;
        page->_isPPTXPage = YES;
        page->_slideItems = slideItems;
        page->_canvasWidthEMU = canvasWidth;
        page->_canvasHeightEMU = canvasHeight;
    }
    return page;
}

+ (instancetype)pageWithImageURL:(NSURL *)url frame:(NSData *)frame {
    PlaylistPage *page = [[self alloc] init];
    if (page) {
        page->_sourceURL = url;
        page->_isPPTXPage = NO;
        page->_slideItems = nil;
        page->_canvasWidthEMU = 12192000.0;
        page->_canvasHeightEMU = 6858000.0;
        page->_imageFrame = frame;
    }
    return page;
}

- (NSString *)displayName {
    return self.sourceURL.lastPathComponent ?: @"未命名文件";
}

@end
