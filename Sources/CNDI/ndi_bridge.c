#include "include/ndi_min.h"
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

static void *g_handle = NULL;
static char g_error[512] = "";

static bool (*fn_initialize)(void);
static void (*fn_destroy)(void);
static void *(*fn_send_create)(const NDIlib_send_create_t *);
static void (*fn_send_destroy)(void *);
static void (*fn_send_video_v2)(void *, const NDIlib_video_frame_v2_t *);

static void set_error(const char *msg) {
    snprintf(g_error, sizeof(g_error), "%s", msg ? msg : "unknown error");
}

const char *pptndi_last_error(void) {
    return g_error;
}

int pptndi_load(const char *dylib_path) {
    if (g_handle) {
        return 0;
    }
    if (!dylib_path) {
        set_error("dylib path is NULL");
        return -1;
    }

    g_handle = dlopen(dylib_path, RTLD_NOW | RTLD_LOCAL);
    if (!g_handle) {
        set_error(dlerror());
        return -1;
    }

    fn_initialize    = (bool (*)(void))dlsym(g_handle, "NDIlib_initialize");
    fn_destroy       = (void (*)(void))dlsym(g_handle, "NDIlib_destroy");
    fn_send_create   = (void *(*)(const NDIlib_send_create_t *))dlsym(g_handle, "NDIlib_send_create");
    fn_send_destroy  = (void (*)(void *))dlsym(g_handle, "NDIlib_send_destroy");
    fn_send_video_v2 = (void (*)(void *, const NDIlib_video_frame_v2_t *))dlsym(g_handle, "NDIlib_send_send_video_v2");

    if (!fn_initialize || !fn_destroy || !fn_send_create || !fn_send_destroy || !fn_send_video_v2) {
        set_error("missing required NDIlib symbols");
        dlclose(g_handle);
        g_handle = NULL;
        return -1;
    }

    g_error[0] = '\0';
    return 0;
}

void *pptndi_create_sender(const char *name, int clock_video) {
    if (!g_handle) {
        set_error("libndi.dylib not loaded");
        return NULL;
    }
    if (!fn_initialize()) {
        set_error("NDIlib_initialize failed");
        return NULL;
    }
    NDIlib_send_create_t desc;
    desc.p_ndi_name = name;
    desc.p_groups = NULL;
    desc.clock_video = clock_video ? true : false;
    desc.clock_audio = false;
    void *instance = fn_send_create(&desc);
    if (!instance) {
        set_error("NDIlib_send_create failed (name conflict or runtime issue)");
    }
    return instance;
}

void pptndi_send_rgba(void *sender, int width, int height,
                      const uint8_t *rgba, int fps_n, int fps_d) {
    if (!sender || !rgba || width <= 0 || height <= 0) return;

    NDIlib_video_frame_v2_t frame;
    memset(&frame, 0, sizeof(frame));
    frame.xres = width;
    frame.yres = height;
    frame.FourCC = NDIlib_FourCC_video_type_RGBA;
    frame.frame_rate_N = fps_n;
    frame.frame_rate_D = fps_d;
    frame.picture_aspect_ratio = 0.0f;
    frame.frame_format_type = NDIlib_frame_format_type_progressive;
    frame.timecode = NDIlib_send_timecode_synthesize;
    frame.p_data = (uint8_t *)rgba;
    frame.line_stride_in_bytes = width * 4;
    frame.p_metadata = NULL;
    frame.timestamp = 0;

    fn_send_video_v2(sender, &frame);
}

void pptndi_destroy_sender(void *sender) {
    if (!g_handle) return;
    if (sender) fn_send_destroy(sender);
    fn_destroy();
    dlclose(g_handle);
    g_handle = NULL;
}
