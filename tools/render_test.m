// Verifies PPTX parsing + RGBA rendering without launching the GUI.
#import <Foundation/Foundation.h>
#import "../Sources/App/SlideRenderer.h"

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *path = argc > 1 ? [NSString stringWithUTF8String:argv[1]]
                                  : @"resources/test_minimal.pptx";
        NSString *err = nil;
        NSDictionary *res = [SlideRenderer loadPPTXAtURL:[NSURL fileURLWithPath:path] error:&err];
        if (!res) {
            fprintf(stderr, "PPTX load failed: %s\n", err.UTF8String ?: "unknown");
            return 1;
        }
        NSArray *slides = res[@"slides"];
        printf("slides: %lu, canvas: %.0f x %.0f\n", (unsigned long)slides.count,
               [res[@"canvasWidth"] doubleValue], [res[@"canvasHeight"] doubleValue]);
        for (NSUInteger i = 0; i < slides.count; i++) {
            NSData *rgba = [SlideRenderer renderSlide:slides[i]
                                          canvasWidth:[res[@"canvasWidth"] doubleValue]
                                         canvasHeight:[res[@"canvasHeight"] doubleValue]
                                            background:BackgroundModeTransparent
                                                 width:[SlideRenderer defaultWidth]
                                                height:[SlideRenderer defaultHeight]];
            printf("  slide %lu: %lu items, %lu RGBA bytes\n", (unsigned long)(i + 1),
                   (unsigned long)[slides[i] count], (unsigned long)rgba.length);
        }
        return slides.count > 0 ? 0 : 2;
    }
}
