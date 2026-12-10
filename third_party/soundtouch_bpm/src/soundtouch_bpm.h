// SPDX-License-Identifier: LGPL-2.1-or-later
#ifndef SHIZUKU_SOUNDTOUCH_BPM_H
#define SHIZUKU_SOUNDTOUCH_BPM_H

#include <stdint.h>

#ifdef __cplusplus
#define SHIZUKU_BPM_NOEXCEPT noexcept
extern "C" {
#else
#define SHIZUKU_BPM_NOEXCEPT
#endif

#ifdef _WIN32
#define SHIZUKU_BPM_API __declspec(dllexport)
#else
#define SHIZUKU_BPM_API __attribute__((visibility("default")))
#endif

enum ShizukuBpmStatus {
  SHIZUKU_BPM_OK = 0,
  SHIZUKU_BPM_INVALID_INPUT = 1,
  SHIZUKU_BPM_INVALID_STATE = 2,
  SHIZUKU_BPM_INPUT_LIMIT = 3,
  SHIZUKU_BPM_NATIVE_ERROR = 4,
};

// Each handle accepts mono float frames at 22050 Hz, at most 90 seconds total.
SHIZUKU_BPM_API void* shizuku_bpm_create(void) SHIZUKU_BPM_NOEXCEPT;

// Samples must be finite; each call accepts between 1 and 4096 frames.
SHIZUKU_BPM_API int32_t shizuku_bpm_put(
    void* handle, const float* samples, uint32_t frame_count) SHIZUKU_BPM_NOEXCEPT;

// Finalizes once using the upstream aggregate BPM estimate.
// A successful value of zero means no tempo was detected.
SHIZUKU_BPM_API int32_t shizuku_bpm_get(
    void* handle, float* bpm) SHIZUKU_BPM_NOEXCEPT;

SHIZUKU_BPM_API void shizuku_bpm_destroy(void* handle) SHIZUKU_BPM_NOEXCEPT;

#ifdef __cplusplus
}
#endif

#endif