// Headless smoke test: verifies libndi load, RGBA sender, and NDI source discovery.
// Run from project root: clang -fobjc-arc -framework Foundation Sources/CNDI/ndi_bridge.c tools/smoke_test.m -o build/smoke_test && ./build/smoke_test
#import <Foundation/Foundation.h>
#import "../Sources/CNDI/include/ndi_min.h"
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

typedef struct { bool show_local_sources; const char *p_groups; const char *p_extra_ips; } find_create_t;
typedef struct { const char *p_ndi_name; const char *p_url_address; } source_t;

int main(void) {
    NSString *lib = [[[NSFileManager defaultManager] currentDirectoryPath]
                     stringByAppendingPathComponent:@"vendor/libndi.dylib"];
    if (pptndi_load(lib.fileSystemRepresentation) != 0) {
        fprintf(stderr, "load failed: %s\n", pptndi_last_error());
        return 1;
    }
    void *h = dlopen(lib.fileSystemRepresentation, RTLD_NOW);
    void *(*find_create)(const find_create_t *) = dlsym(h, "NDIlib_find_create_v2");
    void (*find_destroy)(void *) = dlsym(h, "NDIlib_find_destroy");
    bool (*find_wait)(void *, uint32_t) = dlsym(h, "NDIlib_find_wait_for_sources");
    const source_t *(*find_sources)(void *, uint32_t *) = dlsym(h, "NDIlib_find_get_current_sources");

    void *sender = pptndi_create_sender("PPT-NDI Smoke", 1);
    if (!sender) {
        fprintf(stderr, "sender failed: %s\n", pptndi_last_error());
        return 1;
    }
    find_create_t fc = { true, NULL, NULL };
    void *finder = find_create(&fc);
    if (!finder) {
        fprintf(stderr, "finder failed\n");
        return 1;
    }

    const int w = 1280, h_px = 720;
    NSMutableData *frame = [NSMutableData dataWithLength:(NSUInteger)(w * h_px * 4)];
    uint8_t *bytes = (uint8_t *)frame.mutableBytes;
    for (int i = 0; i < w * h_px; i++) {
        bytes[i * 4 + 0] = 30;
        bytes[i * 4 + 1] = 120;
        bytes[i * 4 + 2] = 230;
        bytes[i * 4 + 3] = 128; // semi-transparent alpha
    }
    for (int i = 0; i < 30; i++) {
        pptndi_send_rgba(sender, w, h_px, bytes, 30, 1);
        usleep(33000);
    }

    find_wait(finder, 3000);
    uint32_t count = 0;
    const source_t *sources = find_sources(finder, &count);
    printf("NDI sources found: %u\n", count);
    BOOL foundMine = NO;
    for (uint32_t i = 0; i < count; i++) {
        printf("  - %s\n", sources[i].p_ndi_name ?: "(null)");
        if (sources[i].p_ndi_name && strstr(sources[i].p_ndi_name, "PPT-NDI Smoke")) foundMine = YES;
    }
    find_destroy(finder);
    pptndi_destroy_sender(sender);
    printf("Result: %s\n", foundMine ? "PASS" : "NO LOCAL SOURCE MATCH");
    return foundMine ? 0 : 2;
}
