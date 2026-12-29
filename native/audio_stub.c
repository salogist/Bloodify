/* Non-macOS stub for Bloodify audio playback, extraction, and OS integration ABI.
 * Allows compilation and headless tests on Linux and Windows.
 */
#include "audio_abi.h"

int32_t bloodify_audio_load(const uint8_t *path, uint64_t len) {
    (void)path;
    (void)len;
    return BLOODIFY_AUDIO_ERR_UNSUPPORTED;
}

int32_t bloodify_audio_play(void) { return BLOODIFY_AUDIO_ERR_UNSUPPORTED; }
void bloodify_audio_pause(void) {}
void bloodify_audio_stop(void) {}
void bloodify_audio_seek(double seconds) { (void)seconds; }
void bloodify_audio_set_volume(float volume) { (void)volume; }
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

int32_t bloodify_audio_extract_artwork(
    const uint8_t *path, uint64_t len,
    uint8_t *out_rgba, uint64_t cap,
    uint32_t *out_w, uint32_t *out_h) {
    (void)path;
    (void)len;
    (void)out_rgba;
    (void)cap;
    if (out_w != 0) { *out_w = 0u; }
    if (out_h != 0) { *out_h = 0u; }
    return 0;
}

int32_t bloodify_audio_extract_lyrics(
    const uint8_t *path, uint64_t len,
    uint8_t *out_utf8, uint64_t cap) {
    (void)path;
    (void)len;
    (void)out_utf8;
    (void)cap;
    return 0;
}

void bloodify_macos_setup(void) {}

int32_t bloodify_macos_poll_cmd(double *out_seek_s) {
    if (out_seek_s != 0) { *out_seek_s = 0.0; }
    return BLOODIFY_CMD_NONE;
}

void bloodify_macos_update_now_playing(
    const uint8_t *title, uint64_t title_len,
    const uint8_t *artist, uint64_t artist_len,
    double duration_s, double position_s, int32_t playing,
    const uint8_t *rgba, uint64_t rgba_len, uint32_t w, uint32_t h) {
    (void)title; (void)title_len; (void)artist; (void)artist_len;
    (void)duration_s; (void)position_s; (void)playing;
    (void)rgba; (void)rgba_len; (void)w; (void)h;
}

void bloodify_macos_show_window(void) {}
void bloodify_macos_shutdown(void) {}
