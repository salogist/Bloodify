/* C ABI for Bloodify's native audio playback backend.
 *
 * Implemented on macOS using AVFoundation (AVAudioPlayer) in audio_mac.m.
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

#ifdef __cplusplus
}
#endif

#endif /* BLOODIFY_AUDIO_ABI_H */
