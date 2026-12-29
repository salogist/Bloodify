/* C ABI for Bloodify's native audio playback, artwork/lyrics extraction,
 * macOS menu bar item (NSStatusItem), and MediaPlayer integration.
 *
 * Implemented on macOS in audio_mac.m (ARC).
 * Stubbed in audio_stub.c on non-macOS platforms so builds succeed cleanly.
 */
#ifndef BLOODIFY_AUDIO_ABI_H
#define BLOODIFY_AUDIO_ABI_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define BLOODIFY_AUDIO_OK              0
#define BLOODIFY_AUDIO_ERR_UNSUPPORTED (-1)
#define BLOODIFY_AUDIO_ERR_INVALID_ARG (-2)
#define BLOODIFY_AUDIO_ERR_LOAD_FAILED (-3)
#define BLOODIFY_AUDIO_ERR_PLAY_FAILED (-4)

#define BLOODIFY_AUDIO_MAX_PATH_BYTES ((uint64_t)1048576u)
#define BLOODIFY_ARTWORK_SIDE         448u
#define BLOODIFY_ARTWORK_MAX_BYTES    ((uint64_t)BLOODIFY_ARTWORK_SIDE * (uint64_t)BLOODIFY_ARTWORK_SIDE * 4u)
#define BLOODIFY_LYRICS_MAX_BYTES     ((uint64_t)262144u)

#define BLOODIFY_CMD_NONE              0
#define BLOODIFY_CMD_TOGGLE_PLAY_PAUSE 1
#define BLOODIFY_CMD_PLAY              2
#define BLOODIFY_CMD_PAUSE             3
#define BLOODIFY_CMD_NEXT              4
#define BLOODIFY_CMD_PREV              5
#define BLOODIFY_CMD_SHUFFLE           6
#define BLOODIFY_CMD_REPEAT            7
#define BLOODIFY_CMD_SHOW_WINDOW       8
#define BLOODIFY_CMD_QUIT              9
#define BLOODIFY_CMD_SEEK              10

int32_t bloodify_audio_load(const uint8_t *path, uint64_t len);
int32_t bloodify_audio_play(void);
void    bloodify_audio_pause(void);
void    bloodify_audio_stop(void);
void    bloodify_audio_seek(double seconds);
void    bloodify_audio_set_volume(float volume);
double  bloodify_audio_position(void);
double  bloodify_audio_duration(void);
int32_t bloodify_audio_is_playing(void);
int32_t bloodify_audio_did_finish(void);
float   bloodify_audio_level(void);
double  bloodify_audio_probe_duration(const uint8_t *path, uint64_t len);
void    bloodify_audio_shutdown(void);

/* Extracts embedded or sidecar artwork center-cropped to square RGBA8 sRGB.
 * Returns 1 when pixels were written, 0 when no artwork exists, <0 on error.
 */
int32_t bloodify_audio_extract_artwork(
    const uint8_t *path, uint64_t len,
    uint8_t *out_rgba, uint64_t cap,
    uint32_t *out_w, uint32_t *out_h);

/* Extracts embedded UTF-8 lyrics (AVURLAsset.lyrics).
 * Returns byte length written (0 if none), <0 on error.
 */
int32_t bloodify_audio_extract_lyrics(
    const uint8_t *path, uint64_t len,
    uint8_t *out_utf8, uint64_t cap);

/* macOS menu bar, MediaPlayer remote commands, Now Playing info, and Dock icon. */
void    bloodify_macos_setup(void);
int32_t bloodify_macos_poll_cmd(double *out_seek_s);
void    bloodify_macos_update_now_playing(
    const uint8_t *title, uint64_t title_len,
    const uint8_t *artist, uint64_t artist_len,
    double duration_s, double position_s, int32_t playing,
    const uint8_t *rgba, uint64_t rgba_len, uint32_t w, uint32_t h);
void    bloodify_macos_show_window(void);
void    bloodify_macos_shutdown(void);

#ifdef __cplusplus
}
#endif

#endif /* BLOODIFY_AUDIO_ABI_H */
