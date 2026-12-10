// SPDX-License-Identifier: LGPL-2.1-or-later
#include "soundtouch_bpm.h"

#include <cmath>
#include <cstdint>

#include "BPMDetect.h"

namespace {
constexpr uint32_t kSampleRate = 22050;
constexpr uint32_t kMaxBlockFrames = 4096;
constexpr uint32_t kMaxTotalFrames = kSampleRate * 90;

struct Detector {
  soundtouch::BPMDetect bpm{1, kSampleRate};
  uint32_t frames = 0;
  bool finalized = false;
  bool failed = false;
};
}  // namespace

void* shizuku_bpm_create(void) noexcept {
  try {
    return new Detector;
  } catch (...) {
    return nullptr;
  }
}

int32_t shizuku_bpm_put(
    void* handle, const float* samples, uint32_t frame_count) noexcept {
  if (!handle || !samples || frame_count == 0 ||
      frame_count > kMaxBlockFrames) {
    return SHIZUKU_BPM_INVALID_INPUT;
  }
  auto* detector = static_cast<Detector*>(handle);
  if (detector->finalized || detector->failed) {
    return SHIZUKU_BPM_INVALID_STATE;
  }
  if (frame_count > kMaxTotalFrames - detector->frames) {
    return SHIZUKU_BPM_INPUT_LIMIT;
  }
  for (uint32_t i = 0; i < frame_count; ++i) {
    if (!std::isfinite(samples[i])) return SHIZUKU_BPM_INVALID_INPUT;
  }
  try {
    detector->bpm.inputSamples(samples, static_cast<int>(frame_count));
    detector->frames += frame_count;
    return SHIZUKU_BPM_OK;
  } catch (...) {
    detector->failed = true;
    return SHIZUKU_BPM_NATIVE_ERROR;
  }
}

int32_t shizuku_bpm_get(void* handle, float* bpm) noexcept {
  if (!handle || !bpm) return SHIZUKU_BPM_INVALID_INPUT;
  *bpm = 0;
  auto* detector = static_cast<Detector*>(handle);
  if (detector->finalized || detector->failed) {
    return SHIZUKU_BPM_INVALID_STATE;
  }
  detector->finalized = true;
  try {
    *bpm = detector->bpm.getBpm();
    return SHIZUKU_BPM_OK;
  } catch (...) {
    detector->failed = true;
    return SHIZUKU_BPM_NATIVE_ERROR;
  }
}

void shizuku_bpm_destroy(void* handle) noexcept {
  try {
    delete static_cast<Detector*>(handle);
  } catch (...) {
  }
}