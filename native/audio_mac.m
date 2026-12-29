// macOS AVFoundation audio playback shim for Bloodify (ARC).
#if !__has_feature(objc_arc)
#error "native/audio_mac.m requires -fobjc-arc"
#endif

#import <AVFoundation/AVFoundation.h>
#import <Foundation/Foundation.h>
#include <math.h>
#include <string.h>
#include "audio_abi.h"

@interface BloodifyAudioDelegate : NSObject <AVAudioPlayerDelegate>
@property (nonatomic, assign) BOOL didFinish;
@end

@implementation BloodifyAudioDelegate
- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    (void)player;
    (void)flag;
    self.didFinish = YES;
}
- (void)audioPlayerDecodeErrorDidOccur:(AVAudioPlayer *)player error:(NSError *)error {
    (void)player;
    (void)error;
    self.didFinish = YES;
}
@end

static NSObject *g_lock = nil;
static AVAudioPlayer *g_player = nil;
static BloodifyAudioDelegate *g_delegate = nil;
static float g_volume = 0.8f;

static void ensure_init(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        g_lock = [[NSObject alloc] init];
        g_delegate = [[BloodifyAudioDelegate alloc] init];
    });
}

static NSString *path_from_bytes(const uint8_t *path, uint64_t len) {
    if (path == NULL || len == 0u || len > BLOODIFY_AUDIO_MAX_PATH_BYTES) {
        return nil;
    }
    if (memchr(path, 0, (size_t)len) != NULL) {
        return nil;
    }
    return [[NSString alloc] initWithBytes:path length:(NSUInteger)len encoding:NSUTF8StringEncoding];
}

int32_t bloodify_audio_load(const uint8_t *path, uint64_t len) {
    ensure_init();
    NSString *nsPath = path_from_bytes(path, len);
    if (nsPath == nil) {
        return BLOODIFY_AUDIO_ERR_INVALID_ARG;
    }
    NSURL *url = [NSURL fileURLWithPath:nsPath isDirectory:NO];
    if (url == nil) {
        return BLOODIFY_AUDIO_ERR_INVALID_ARG;
    }
    @synchronized(g_lock) {
        if (g_player != nil) {
            [g_player stop];
            g_player.delegate = nil;
            g_player = nil;
        }
        g_delegate.didFinish = NO;

        NSError *err = nil;
        AVAudioPlayer *next = [[AVAudioPlayer alloc] initWithContentsOfURL:url error:&err];
        if (next == nil || err != nil) {
            return BLOODIFY_AUDIO_ERR_LOAD_FAILED;
        }
        next.delegate = g_delegate;
        next.meteringEnabled = YES;
        next.volume = g_volume;
        [next prepareToPlay];
        g_player = next;
    }
    return BLOODIFY_AUDIO_OK;
}

int32_t bloodify_audio_play(void) {
    ensure_init();
    @synchronized(g_lock) {
        if (g_player == nil) {
            return BLOODIFY_AUDIO_ERR_PLAY_FAILED;
        }
        if (g_delegate.didFinish) {
            g_player.currentTime = 0.0;
        }
        g_delegate.didFinish = NO;
        return [g_player play] ? BLOODIFY_AUDIO_OK : BLOODIFY_AUDIO_ERR_PLAY_FAILED;
    }
}

void bloodify_audio_pause(void) {
    ensure_init();
    @synchronized(g_lock) {
        if (g_player != nil && g_player.isPlaying) {
            [g_player pause];
        }
    }
}

void bloodify_audio_stop(void) {
    ensure_init();
    @synchronized(g_lock) {
        if (g_player != nil) {
            [g_player stop];
            g_player.currentTime = 0.0;
        }
        g_delegate.didFinish = NO;
    }
}

void bloodify_audio_seek(double seconds) {
    ensure_init();
    if (!isfinite(seconds)) {
        return;
    }
    @synchronized(g_lock) {
        if (g_player == nil) {
            return;
        }
        double dur = g_player.duration;
        double target = seconds < 0.0 ? 0.0 : (seconds > dur ? dur : seconds);
        g_player.currentTime = target;
        g_delegate.didFinish = NO;
    }
}

void bloodify_audio_set_volume(float volume) {
    ensure_init();
    if (!isfinite(volume)) {
        return;
    }
    float clamped = volume < 0.0f ? 0.0f : (volume > 1.0f ? 1.0f : volume);
    @synchronized(g_lock) {
        g_volume = clamped;
        if (g_player != nil) {
            g_player.volume = clamped;
        }
    }
}

double bloodify_audio_position(void) {
    ensure_init();
    @synchronized(g_lock) {
        if (g_player == nil) {
            return 0.0;
        }
        if (g_delegate.didFinish) {
            return g_player.duration;
        }
        return g_player.currentTime;
    }
}

double bloodify_audio_duration(void) {
    ensure_init();
    @synchronized(g_lock) {
        return g_player != nil ? g_player.duration : 0.0;
    }
}

int32_t bloodify_audio_is_playing(void) {
    ensure_init();
    @synchronized(g_lock) {
        return (g_player != nil && g_player.isPlaying) ? 1 : 0;
    }
}

int32_t bloodify_audio_did_finish(void) {
    ensure_init();
    @synchronized(g_lock) {
        return g_delegate.didFinish ? 1 : 0;
    }
}

float bloodify_audio_level(void) {
    ensure_init();
    @synchronized(g_lock) {
        if (g_player == nil || !g_player.isPlaying) {
            return 0.0f;
        }
        [g_player updateMeters];
        float db = [g_player averagePowerForChannel:0];
        if (!isfinite(db) || db <= -50.0f) {
            return 0.0f;
        }
        if (db >= 0.0f) {
            return 1.0f;
        }
        return (db + 50.0f) / 50.0f;
    }
}

double bloodify_audio_probe_duration(const uint8_t *path, uint64_t len) {
    NSString *nsPath = path_from_bytes(path, len);
    if (nsPath == nil) {
        return 0.0;
    }
    NSURL *url = [NSURL fileURLWithPath:nsPath isDirectory:NO];
    if (url == nil) {
        return 0.0;
    }
    NSError *err = nil;
    AVAudioFile *file = [[AVAudioFile alloc] initForReading:url error:&err];
    if (file == nil || err != nil) {
        return 0.0;
    }
    double sr = file.fileFormat.sampleRate;
    if (sr <= 0.0) {
        return 0.0;
    }
    return (double)file.length / sr;
}

void bloodify_audio_shutdown(void) {
    ensure_init();
    @synchronized(g_lock) {
        if (g_player != nil) {
            [g_player stop];
            g_player.delegate = nil;
            g_player = nil;
        }
        g_delegate.didFinish = NO;
    }
}
