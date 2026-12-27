// Export the actual frames produced by SlideRenderer as PNGs + a contact sheet.
#import <AppKit/AppKit.h>
#import "Sources/App/SlideRenderer.h"

static NSData *PNGFromRGBA(NSData *rgba, int w, int h) {
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)rgba);
    CGImageRef cg = CGImageCreate(w, h, 8, 32, (NSUInteger)(w * 4),
                                  CGColorSpaceCreateDeviceRGB(),
                                  (CGBitmapInfo)kCGImageAlphaPremultipliedLast,
                                  provider, NULL, true, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    if (!cg) return nil;
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:cg];
    CGImageRelease(cg);
    return [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *pptx = argc > 1 ? [NSString stringWithUTF8String:argv[1]]
                                  : [@"~/Downloads/PPTNDI_Test_10Slides.pptx" stringByExpandingTildeInPath];
        NSString *outDir = argc > 2 ? [NSString stringWithUTF8String:argv[2]]
                                    : [@"~/Downloads/PPTNDI_Render_Preview" stringByExpandingTildeInPath];
        [[NSFileManager defaultManager] createDirectoryAtPath:outDir
                                  withIntermediateDirectories:YES attributes:nil error:nil];

        NSString *err = nil;
        NSDictionary *res = [SlideRenderer loadPPTXAtURL:[NSURL fileURLWithPath:pptx] error:&err];
        if (!res) {
            fprintf(stderr, "load failed: %s\n", err.UTF8String ?: "unknown");
            return 1;
        }
        NSArray *slides = res[@"slides"];
        int w = [SlideRenderer defaultWidth], h = [SlideRenderer defaultHeight];
        double cw = [res[@"canvasWidth"] doubleValue], ch = [res[@"canvasHeight"] doubleValue];

        // Contact sheet: 2 columns x 5 rows, each cell 640x360 plus 8px gutter.
        int cellW = 640, cellH = 360, gutter = 10, cols = 2;
        int rows = (int)((slides.count + cols - 1) / cols);
        int sheetW = cols * cellW + (cols + 1) * gutter;
        int sheetH = rows * cellH + (rows + 1) * gutter;
        CGContextRef sheet = CGBitmapContextCreate(NULL, sheetW, sheetH, 8, (NSUInteger)(sheetW * 4),
                                                   CGColorSpaceCreateDeviceRGB(),
                                                   (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
        CGContextSetRGBFillColor(sheet, 0.92, 0.93, 0.95, 1.0);
        CGContextFillRect(sheet, CGRectMake(0, 0, sheetW, sheetH));

        for (NSUInteger i = 0; i < slides.count; i++) {
            NSData *rgba = [SlideRenderer renderSlide:slides[i]
                                         canvasWidth:cw canvasHeight:ch
                                          background:BackgroundModeTransparent
                                               width:w height:h];
            NSString *name = [NSString stringWithFormat:@"slide_%02lu.png", (unsigned long)(i + 1)];
            NSData *png = PNGFromRGBA(rgba, w, h);
            [png writeToFile:[outDir stringByAppendingPathComponent:name] atomically:YES];

            CGDataProviderRef p = CGDataProviderCreateWithCFData((__bridge CFDataRef)rgba);
            CGImageRef img = CGImageCreate(w, h, 8, 32, (NSUInteger)(w * 4),
                                           CGColorSpaceCreateDeviceRGB(),
                                           (CGBitmapInfo)kCGImageAlphaPremultipliedLast,
                                           p, NULL, true, kCGRenderingIntentDefault);
            CGDataProviderRelease(p);
            int r = (int)(i / cols), c = (int)(i % cols);
            // Draw into top-left-based sheet by flipping the destination rect.
            int dx = gutter + c * (cellW + gutter);
            int dyTop = gutter + r * (cellH + gutter);
            CGRect dest = CGRectMake(dx, sheetH - dyTop - cellH, cellW, cellH);
            CGContextDrawImage(sheet, dest, img);
            CGImageRelease(img);
            printf("exported %s\n", name.UTF8String);
        }

        NSData *sheetPNG = PNGFromRGBA([NSData dataWithBytes:CGBitmapContextGetData(sheet)
                                                      length:(NSUInteger)(sheetW * sheetH * 4)],
                                       sheetW, sheetH);
        NSString *sheetPath = [outDir stringByAppendingPathComponent:@"preview_all.png"];
        [sheetPNG writeToFile:sheetPath atomically:YES];
        CGContextRelease(sheet);
        printf("contact sheet: %s (%dx%d)\n", sheetPath.UTF8String, sheetW, sheetH);
    }
    return 0;
}
