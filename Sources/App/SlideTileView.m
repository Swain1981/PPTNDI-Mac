#import "SlideTileView.h"

static NSColor *AccentBlue(void) {
    return [NSColor colorWithCalibratedRed:0.12 green:0.48 blue:1.0 alpha:1.0];
}

static NSColor *DimBlue(void) {
    return [NSColor colorWithCalibratedRed:0.16 green:0.30 blue:0.52 alpha:1.0];
}

@implementation SlideTileView

- (BOOL)isFlipped { return YES; }

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _pageNumber = 0;
        _index = -1;
        self.wantsLayer = YES;
    }
    return self;
}

- (void)drawRect:(NSRect)dirtyRect {
    NSRect bounds = self.bounds;
    CGFloat footerH = (self.pageNumber > 0) ? 22.0 : 0.0;
    NSRect canvas = NSMakeRect(0, 0, NSWidth(bounds), NSHeight(bounds) - footerH);

    // Dark checkerboard background to reveal alpha channel.
    [[NSColor colorWithCalibratedRed:0.10 green:0.12 blue:0.16 alpha:1.0] setFill];
    NSRectFill(canvas);
    CGFloat cell = 12.0;
    [[NSColor colorWithCalibratedRed:0.13 green:0.15 blue:0.20 alpha:1.0] setFill];
    int row = 0;
    for (CGFloat y = 0; y < NSHeight(canvas); y += cell, row++) {
        for (CGFloat x = (row % 2 == 0) ? 0 : cell; x < NSWidth(canvas); x += cell * 2) {
            NSRectFill(NSMakeRect(x, y, MIN(cell, NSWidth(canvas) - x), MIN(cell, NSHeight(canvas) - y)));
        }
    }

    // Slide image, aspect-fit centered.
    if (self.image) {
        NSSize imgSize = self.image.size;
        NSRect box = NSInsetRect(canvas, 4, 4);
        if (imgSize.width > 0 && imgSize.height > 0) {
            double s = MIN(NSWidth(box) / imgSize.width, NSHeight(box) / imgSize.height);
            NSSize drawSize = NSMakeSize(imgSize.width * s, imgSize.height * s);
            NSRect drawRect = NSMakeRect(NSMidX(box) - drawSize.width / 2.0,
                                         NSMidY(box) - drawSize.height / 2.0,
                                         drawSize.width, drawSize.height);
            [self.image drawInRect:drawRect];
        }
    }

    // Blue frame around the slide canvas (matches the reference UI).
    NSColor *border = (self.selected || self.badge.length > 0) ? AccentBlue() : DimBlue();
    [border setStroke];
    NSFrameRectWithWidth(NSInsetRect(canvas, 1.0, 1.0), (self.selected || self.badge.length > 0) ? 2.0 : 1.0);

    // Footer bar with page number for thumbnails.
    if (footerH > 0) {
        [[NSColor colorWithCalibratedRed:0.07 green:0.09 blue:0.13 alpha:1.0] setFill];
        NSRectFill(NSMakeRect(0, NSHeight(bounds) - footerH, NSWidth(bounds), footerH));
        if (self.selected) {
            [AccentBlue() setFill];
            NSRectFill(NSMakeRect(0, NSHeight(bounds) - footerH, NSWidth(bounds), footerH));
        }
        NSString *num = [NSString stringWithFormat:@"%ld", (long)self.pageNumber];
        NSMutableParagraphStyle *ps = [NSMutableParagraphStyle defaultParagraphStyle].mutableCopy;
        ps.alignment = NSTextAlignmentLeft;
        NSDictionary *attrs = @{
            NSFontAttributeName: [NSFont systemFontOfSize:12 weight:NSFontWeightMedium],
            NSForegroundColorAttributeName: self.selected ? [NSColor whiteColor]
                : [NSColor colorWithCalibratedWhite:0.65 alpha:1.0],
            NSParagraphStyleAttributeName: ps
        };
        [num drawInRect:NSMakeRect(8, NSHeight(bounds) - footerH + 3, NSWidth(bounds) - 16, footerH - 4)
             withAttributes:attrs];
    }

    // Corner badge (CURRENT / NEXT).
    if (self.badge.length > 0) {
        NSDictionary *attrs = @{
            NSFontAttributeName: [NSFont systemFontOfSize:12 weight:NSFontWeightBold],
            NSForegroundColorAttributeName: AccentBlue()
        };
        [self.badge drawAtPoint:NSMakePoint(10, NSHeight(canvas) - 24) withAttributes:attrs];
    }
}

- (void)mouseDown:(NSEvent *)event {
    if (self.onClick) self.onClick(self.index);
}

@end
