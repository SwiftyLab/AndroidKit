// The NDK's audio and media codec APIs AVFoundation uses: AAudio streams for playback and recording, and
// MediaExtractor, MediaCodec and MediaMuxer for decoding and encoding files. Empty on other platforms, so the
// package still builds on Linux for host tests.
#pragma once

#ifdef __ANDROID__
#include <aaudio/AAudio.h>
#include <media/NdkMediaCodec.h>
#include <media/NdkMediaExtractor.h>
#include <media/NdkMediaFormat.h>
#include <media/NdkMediaMuxer.h>
#endif
