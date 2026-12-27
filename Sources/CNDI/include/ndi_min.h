#ifndef PPTNDI_MIN_H
#define PPTNDI_MIN_H

#include <stdbool.h>
#include <stdint.h>

/* Minimal ABI-compatible subset of NDI 6 SDK headers (Processing.NDI.structs.h / Send.h).
   Layout verified against NDI SDK for macOS v5/v6; identical on x86_64 and arm64. */

#define NDI_LIB_FOURCC(ch0, ch1, ch2, ch3) \
    ((int32_t)((uint32_t)(uint8_t)(ch0) | \
               ((uint32_t)(uint8_t)(ch1) << 8) | \
               ((uint32_t)(uint8_t)(ch2) << 16) | \
               ((uint32_t)(uint8_t)(ch3) << 24)))

#define NDIlib_FourCC_video_type_RGBA NDI_LIB_FOURCC('R', 'G', 'B', 'A')
#define NDIlib_frame_format_type_progressive 1
#define NDIlib_send_timecode_synthesize INT64_MAX

typedef struct NDIlib_send_create_t {
    const char *p_ndi_name;
    const char *p_groups;
    bool clock_video;
    bool clock_audio;
} NDIlib_send_create_t;

typedef struct NDIlib_video_frame_v2_t {
    int xres, yres;
    int32_t FourCC;
    int frame_rate_N, frame_rate_D;
    float picture_aspect_ratio;
    int frame_format_type;
    int64_t timecode;
    uint8_t *p_data;
    int line_stride_in_bytes;
    const char *p_metadata;
    int64_t timestamp;
} NDIlib_video_frame_v2_t;

/* Dynamic loader bridge: loads libndi.dylib at runtime so the app needs no
   SDK headers, no link-time rpath tricks, and works on both Intel and Apple Silicon. */

int pptndi_load(const char *dylib_path);
const char *pptndi_last_error(void);
void *pptndi_create_sender(const char *name, int clock_video);
void pptndi_send_rgba(void *sender, int width, int height,
                      const uint8_t *rgba, int fps_n, int fps_d);
void pptndi_destroy_sender(void *sender);

#endif
