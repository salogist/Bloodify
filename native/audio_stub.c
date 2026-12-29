/* Non-macOS stub for Bloodify audio playback ABI.
 * Allows compilation and headless tests on Linux and Windows.
 */
#include "audio_abi.h"

int32_t bloodify_audio_load(const uint8_t *path, uint64_t len) {
    (void)path;
    (void)len;
    return BLOODIFY_AUDIO_ERR_UNSUPPORTED;
}

int32_t bloodify_audio_play(void) {
    return BLOODIFY_AUDIO_ERR_UNSUPPORTED;
}

void bloodify_audio_pause(void) {}
void bloodify_audio_stop(void) {}

void bloodify_audio_seek(double seconds) {
    (void)seconds;
}

void bloodify_audio_set_volume(float volume) {
    (void)volume;
}

double bloodify_audio_position(void) { return 0.0; }
double bloodify_audio_duration(void) { return 0.0; }
int32_t bloodify_audio_is_playing(void) { return 0; }
int32_t bloodify_audio_did_finish(void) { return 0; }
float bloodify_audio_level(void) { return 0.0f; }

double bloodify_audio_probe_duration(const uint8_t *path, uint64_t len) {
    (void)path;
    (void)len;
    return 0.0;
}

void bloodify_audio_shutdown(void) {}
