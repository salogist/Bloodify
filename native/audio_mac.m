// macOS AVFoundation playback, artwork/lyrics extraction, NSStatusItem menu bar,
// MediaPlayer Now Playing/remote commands, and Dock icon shim for Bloodify (ARC).
#if !__has_feature(objc_arc)
#error "native/audio_mac.m requires -fobjc-arc"
#endif

#import <AVFoundation/AVFoundation.h>
#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <MediaPlayer/MediaPlayer.h>
#include <math.h>
#include <string.h>
#include "audio_abi.h"

#define CMD_QUEUE_CAP 32

typedef struct {
    int32_t code;
    double  seek_s;
} BloodifyRemoteEvent;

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

@interface BloodifyMenuTarget : NSObject
- (void)onTogglePlay:(id)sender;
- (void)onNext:(id)sender;
- (void)onPrev:(id)sender;
- (void)onShuffle:(id)sender;
- (void)onRepeat:(id)sender;
- (void)onShowWindow:(id)sender;
- (void)onQuit:(id)sender;
@end

static NSObject *g_lock = nil;
static AVAudioPlayer *g_player = nil;
static BloodifyAudioDelegate *g_delegate = nil;
static float g_volume = 0.8f;

static BloodifyRemoteEvent g_cmd_q[CMD_QUEUE_CAP];
static int g_cmd_head = 0;
static int g_cmd_tail = 0;
static int g_cmd_count = 0;

static BOOL g_macos_ready = NO;
static NSStatusItem *g_status_item = nil;
static BloodifyMenuTarget *g_menu_target = nil;
static NSMenuItem *g_menu_track = nil;
static NSMenuItem *g_menu_play = nil;
static id g_rc_toggle = nil;
static id g_rc_play = nil;
static id g_rc_pause = nil;
static id g_rc_next = nil;
static id g_rc_prev = nil;
static id g_rc_seek = nil;

static void ensure_init(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        g_lock = [[NSObject alloc] init];
        g_delegate = [[BloodifyAudioDelegate alloc] init];
    });
}

static void push_cmd(int32_t code, double seek_s) {
    ensure_init();
    @synchronized(g_lock) {
        if (g_cmd_count >= CMD_QUEUE_CAP) {
            g_cmd_head = (g_cmd_head + 1) % CMD_QUEUE_CAP;
            g_cmd_count -= 1;
        }
        g_cmd_q[g_cmd_tail].code = code;
        g_cmd_q[g_cmd_tail].seek_s = seek_s;
        g_cmd_tail = (g_cmd_tail + 1) % CMD_QUEUE_CAP;
        g_cmd_count += 1;
    }
}

@implementation BloodifyMenuTarget
- (void)onTogglePlay:(id)sender { (void)sender; push_cmd(BLOODIFY_CMD_TOGGLE_PLAY_PAUSE, 0.0); }
- (void)onNext:(id)sender { (void)sender; push_cmd(BLOODIFY_CMD_NEXT, 0.0); }
- (void)onPrev:(id)sender { (void)sender; push_cmd(BLOODIFY_CMD_PREV, 0.0); }
- (void)onShuffle:(id)sender { (void)sender; push_cmd(BLOODIFY_CMD_SHUFFLE, 0.0); }
- (void)onRepeat:(id)sender { (void)sender; push_cmd(BLOODIFY_CMD_REPEAT, 0.0); }
- (void)onShowWindow:(id)sender { (void)sender; push_cmd(BLOODIFY_CMD_SHOW_WINDOW, 0.0); }
- (void)onQuit:(id)sender { (void)sender; push_cmd(BLOODIFY_CMD_QUIT, 0.0); }
@end

static NSString *utf8_from_bytes(const uint8_t *bytes, uint64_t len) {
    if (bytes == NULL || len == 0u || len > BLOODIFY_AUDIO_MAX_PATH_BYTES) {
        return nil;
    }
    if (memchr(bytes, 0, (size_t)len) != NULL) {
        return nil;
    }
    return [[NSString alloc] initWithBytes:bytes length:(NSUInteger)len encoding:NSUTF8StringEncoding];
}

static NSData *load_sidecar_artwork_data(NSString *trackPath) {
    NSString *dir = [trackPath stringByDeletingLastPathComponent];
    if (dir == nil || dir.length == 0) {
        return nil;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *entries = [fm contentsOfDirectoryAtPath:dir error:nil];
    if (entries == nil) {
        return nil;
    }
    NSSet<NSString *> *preferred = [NSSet setWithObjects:
        @"cover.jpg", @"cover.jpeg", @"cover.png", @"cover.webp", @"cover.heic",
        @"folder.jpg", @"folder.jpeg", @"folder.png",
        @"artwork.jpg", @"artwork.jpeg", @"artwork.png",
        @"front.jpg", @"front.jpeg", @"front.png",
        nil];
    NSString *stemLower = [[[trackPath lastPathComponent] stringByDeletingPathExtension] lowercaseString];
    NSString *best = nil;
    for (NSString *name in entries) {
        NSString *lower = [name lowercaseString];
        if ([preferred containsObject:lower]) {
            best = [dir stringByAppendingPathComponent:name];
            break;
        }
        if (best == nil && stemLower.length > 0) {
            NSString *ext = [lower pathExtension];
            if ([ext isEqualToString:@"jpg"] || [ext isEqualToString:@"jpeg"] || [ext isEqualToString:@"png"]) {
                if ([[lower stringByDeletingPathExtension] isEqualToString:stemLower]) {
                    best = [dir stringByAppendingPathComponent:name];
                }
            }
        }
    }
    if (best == nil) {
        return nil;
    }
    return [NSData dataWithContentsOfFile:best];
}

static NSData *load_artwork_data(NSString *trackPath) {
    NSURL *url = [NSURL fileURLWithPath:trackPath isDirectory:NO];
    if (url != nil) {
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
        NSArray<AVMetadataItem *> *items = [AVMetadataItem metadataItemsFromArray:asset.commonMetadata
                                                                          withKey:AVMetadataCommonKeyArtwork
                                                                         keySpace:AVMetadataKeySpaceCommon];
        for (AVMetadataItem *item in items) {
            NSData *data = item.dataValue;
            if (data != nil && data.length > 0) {
                return data;
            }
            id value = item.value;
            if ([value isKindOfClass:[NSData class]] && [(NSData *)value length] > 0) {
                return (NSData *)value;
            }
            if ([value isKindOfClass:[NSDictionary class]]) {
                id nested = [(NSDictionary *)value objectForKey:@"data"];
                if ([nested isKindOfClass:[NSData class]] && [(NSData *)nested length] > 0) {
                    return (NSData *)nested;
                }
            }
        }
    }
    return load_sidecar_artwork_data(trackPath);
}

static int32_t decode_square_rgba(NSData *data, uint8_t *out_rgba, uint64_t cap, uint32_t *out_w, uint32_t *out_h) {
    if (data == nil || out_rgba == NULL || out_w == NULL || out_h == NULL) {
        return 0;
    }
    uint32_t side = BLOODIFY_ARTWORK_SIDE;
    uint64_t need = (uint64_t)side * (uint64_t)side * 4u;
    if (cap < need) {
        return BLOODIFY_AUDIO_ERR_INVALID_ARG;
    }
    CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (src == NULL) {
        return 0;
    }
    CGImageRef img = CGImageSourceCreateImageAtIndex(src, 0, NULL);
    CFRelease(src);
    if (img == NULL) {
        return 0;
    }
    size_t iw = CGImageGetWidth(img);
    size_t ih = CGImageGetHeight(img);
    if (iw == 0 || ih == 0) {
        CGImageRelease(img);
        return 0;
    }
    size_t sq = iw < ih ? iw : ih;
    CGRect cropRect = CGRectMake((CGFloat)(iw - sq) * 0.5, (CGFloat)(ih - sq) * 0.5, (CGFloat)sq, (CGFloat)sq);
    CGImageRef cropped = CGImageCreateWithImageInRect(img, cropRect);
    CGImageRelease(img);
    if (cropped == NULL) {
        return 0;
    }
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (cs == NULL) {
        CGImageRelease(cropped);
        return BLOODIFY_AUDIO_ERR_LOAD_FAILED;
    }
    memset(out_rgba, 0, (size_t)need);
    CGContextRef ctx = CGBitmapContextCreate(
        out_rgba,
        side,
        side,
        8,
        (size_t)side * 4u,
        cs,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (ctx == NULL) {
        CGImageRelease(cropped);
        return BLOODIFY_AUDIO_ERR_LOAD_FAILED;
    }
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawImage(ctx, CGRectMake(0, 0, (CGFloat)side, (CGFloat)side), cropped);
    CGContextRelease(ctx);
    CGImageRelease(cropped);
    *out_w = side;
    *out_h = side;
    return 1;
}

int32_t bloodify_audio_load(const uint8_t *path, uint64_t len) {
    ensure_init();
    NSString *nsPath = utf8_from_bytes(path, len);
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
    NSString *nsPath = utf8_from_bytes(path, len);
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

int32_t bloodify_audio_extract_artwork(
    const uint8_t *path, uint64_t len,
    uint8_t *out_rgba, uint64_t cap,
    uint32_t *out_w, uint32_t *out_h) {
    if (out_w != NULL) { *out_w = 0u; }
    if (out_h != NULL) { *out_h = 0u; }
    NSString *nsPath = utf8_from_bytes(path, len);
    if (nsPath == nil || out_rgba == NULL || out_w == NULL || out_h == NULL) {
        return BLOODIFY_AUDIO_ERR_INVALID_ARG;
    }
    @autoreleasepool {
        NSData *data = load_artwork_data(nsPath);
        if (data == nil || data.length == 0) {
            return 0;
        }
        return decode_square_rgba(data, out_rgba, cap, out_w, out_h);
    }
}

int32_t bloodify_audio_extract_lyrics(
    const uint8_t *path, uint64_t len,
    uint8_t *out_utf8, uint64_t cap) {
    NSString *nsPath = utf8_from_bytes(path, len);
    if (nsPath == nil || out_utf8 == NULL || cap == 0u) {
        return BLOODIFY_AUDIO_ERR_INVALID_ARG;
    }
    @autoreleasepool {
        NSURL *url = [NSURL fileURLWithPath:nsPath isDirectory:NO];
        if (url == nil) {
            return 0;
        }
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
        NSString *lyrics = asset.lyrics;
        if (lyrics == nil || lyrics.length == 0) {
            return 0;
        }
        NSData *utf8 = [lyrics dataUsingEncoding:NSUTF8StringEncoding];
        if (utf8 == nil || utf8.length == 0) {
            return 0;
        }
        uint64_t n = (uint64_t)utf8.length;
        if (n > cap) {
            n = cap;
        }
        memcpy(out_utf8, utf8.bytes, (size_t)n);
        return (int32_t)n;
    }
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

static void apply_dock_icon(void) {
    if (NSApp == nil) {
        return;
    }
    NSString *iconPath = [[NSBundle mainBundle] pathForResource:@"Bloodify" ofType:@"icns"];
    if (iconPath == nil) {
        NSString *local = [[NSFileManager defaultManager].currentDirectoryPath stringByAppendingPathComponent:@"assets/Bloodify.icns"];
        if ([[NSFileManager defaultManager] fileExistsAtPath:local]) {
            iconPath = local;
        }
    }
    if (iconPath != nil) {
        NSImage *icon = [[NSImage alloc] initWithContentsOfFile:iconPath];
        if (icon != nil) {
            [NSApp setApplicationIconImage:icon];
        }
    }
}

void bloodify_macos_setup(void) {
    ensure_init();
    if (g_macos_ready || NSApp == nil) {
        return;
    }
    g_macos_ready = YES;
    apply_dock_icon();

    g_menu_target = [[BloodifyMenuTarget alloc] init];
    g_status_item = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    if (g_status_item != nil && g_status_item.button != nil) {
        NSImage *sym = [NSImage imageWithSystemSymbolName:@"waveform" accessibilityDescription:@"Bloodify"];
        if (sym != nil) {
            sym.template = YES;
            g_status_item.button.image = sym;
        } else {
            g_status_item.button.title = @"♪";
        }
        g_status_item.button.toolTip = @"Bloodify";

        NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Bloodify"];
        menu.autoenablesItems = NO;

        g_menu_track = [[NSMenuItem alloc] initWithTitle:@"Bloodify — Ready" action:nil keyEquivalent:@""];
        g_menu_track.enabled = NO;
        [menu addItem:g_menu_track];
        [menu addItem:[NSMenuItem separatorItem]];

        g_menu_play = [[NSMenuItem alloc] initWithTitle:@"Play" action:@selector(onTogglePlay:) keyEquivalent:@""];
        g_menu_play.target = g_menu_target;
        [menu addItem:g_menu_play];

        NSMenuItem *nextItem = [[NSMenuItem alloc] initWithTitle:@"Next Track" action:@selector(onNext:) keyEquivalent:@""];
        nextItem.target = g_menu_target;
        [menu addItem:nextItem];

        NSMenuItem *prevItem = [[NSMenuItem alloc] initWithTitle:@"Previous Track" action:@selector(onPrev:) keyEquivalent:@""];
        prevItem.target = g_menu_target;
        [menu addItem:prevItem];

        [menu addItem:[NSMenuItem separatorItem]];

        NSMenuItem *shufItem = [[NSMenuItem alloc] initWithTitle:@"Toggle Shuffle" action:@selector(onShuffle:) keyEquivalent:@""];
        shufItem.target = g_menu_target;
        [menu addItem:shufItem];

        NSMenuItem *repItem = [[NSMenuItem alloc] initWithTitle:@"Cycle Repeat" action:@selector(onRepeat:) keyEquivalent:@""];
        repItem.target = g_menu_target;
        [menu addItem:repItem];

        [menu addItem:[NSMenuItem separatorItem]];

        NSMenuItem *showItem = [[NSMenuItem alloc] initWithTitle:@"Show Bloodify" action:@selector(onShowWindow:) keyEquivalent:@""];
        showItem.target = g_menu_target;
        [menu addItem:showItem];

        NSMenuItem *quitItem = [[NSMenuItem alloc] initWithTitle:@"Quit Bloodify" action:@selector(onQuit:) keyEquivalent:@""];
        quitItem.target = g_menu_target;
        [menu addItem:quitItem];

        g_status_item.menu = menu;
    }

    MPRemoteCommandCenter *rcc = [MPRemoteCommandCenter sharedCommandCenter];
    rcc.togglePlayPauseCommand.enabled = YES;
    g_rc_toggle = [rcc.togglePlayPauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        (void)event;
        push_cmd(BLOODIFY_CMD_TOGGLE_PLAY_PAUSE, 0.0);
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    rcc.playCommand.enabled = YES;
    g_rc_play = [rcc.playCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        (void)event;
        push_cmd(BLOODIFY_CMD_PLAY, 0.0);
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    rcc.pauseCommand.enabled = YES;
    g_rc_pause = [rcc.pauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        (void)event;
        push_cmd(BLOODIFY_CMD_PAUSE, 0.0);
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    rcc.nextTrackCommand.enabled = YES;
    g_rc_next = [rcc.nextTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        (void)event;
        push_cmd(BLOODIFY_CMD_NEXT, 0.0);
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    rcc.previousTrackCommand.enabled = YES;
    g_rc_prev = [rcc.previousTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        (void)event;
        push_cmd(BLOODIFY_CMD_PREV, 0.0);
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    rcc.changePlaybackPositionCommand.enabled = YES;
    g_rc_seek = [rcc.changePlaybackPositionCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        if ([event isKindOfClass:[MPChangePlaybackPositionCommandEvent class]]) {
            double pos = [(MPChangePlaybackPositionCommandEvent *)event positionTime];
            push_cmd(BLOODIFY_CMD_SEEK, pos);
            return MPRemoteCommandHandlerStatusSuccess;
        }
        return MPRemoteCommandHandlerStatusCommandFailed;
    }];
}

int32_t bloodify_macos_poll_cmd(double *out_seek_s) {
    ensure_init();
    if (out_seek_s != NULL) {
        *out_seek_s = 0.0;
    }
    @synchronized(g_lock) {
        if (g_cmd_count == 0) {
            return BLOODIFY_CMD_NONE;
        }
        BloodifyRemoteEvent ev = g_cmd_q[g_cmd_head];
        g_cmd_head = (g_cmd_head + 1) % CMD_QUEUE_CAP;
        g_cmd_count -= 1;
        if (out_seek_s != NULL) {
            *out_seek_s = ev.seek_s;
        }
        return ev.code;
    }
}

static NSImage *nsimage_from_rgba(const uint8_t *rgba, uint64_t len, uint32_t w, uint32_t h) {
    if (rgba == NULL || w == 0u || h == 0u) {
        return nil;
    }
    uint64_t need = (uint64_t)w * (uint64_t)h * 4u;
    if (len < need) {
        return nil;
    }
    NSData *copy = [NSData dataWithBytes:rgba length:(NSUInteger)need];
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (cs == NULL) {
        return nil;
    }
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)copy);
    if (provider == NULL) {
        CGColorSpaceRelease(cs);
        return nil;
    }
    CGImageRef cg = CGImageCreate(
        w, h, 8, 32, (size_t)w * 4u, cs,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big,
        provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(cs);
    if (cg == NULL) {
        return nil;
    }
    NSImage *img = [[NSImage alloc] initWithCGImage:cg size:NSMakeSize((CGFloat)w, (CGFloat)h)];
    CGImageRelease(cg);
    return img;
}

void bloodify_macos_update_now_playing(
    const uint8_t *title, uint64_t title_len,
    const uint8_t *artist, uint64_t artist_len,
    double duration_s, double position_s, int32_t playing,
    const uint8_t *rgba, uint64_t rgba_len, uint32_t w, uint32_t h) {
    if (!g_macos_ready) {
        return;
    }
    NSString *nsTitle = (title != NULL && title_len > 0u)
        ? [[NSString alloc] initWithBytes:title length:(NSUInteger)title_len encoding:NSUTF8StringEncoding]
        : @"";
    NSString *nsArtist = (artist != NULL && artist_len > 0u)
        ? [[NSString alloc] initWithBytes:artist length:(NSUInteger)artist_len encoding:NSUTF8StringEncoding]
        : @"";
    if (nsTitle == nil) { nsTitle = @""; }
    if (nsArtist == nil) { nsArtist = @""; }

    if (g_menu_track != nil) {
        if (nsTitle.length == 0) {
            g_menu_track.title = @"Bloodify — Ready";
        } else if (nsArtist.length == 0) {
            g_menu_track.title = nsTitle;
        } else {
            g_menu_track.title = [NSString stringWithFormat:@"%@ — %@", nsTitle, nsArtist];
        }
    }
    if (g_menu_play != nil) {
        g_menu_play.title = playing ? @"Pause" : @"Play";
    }
    if (g_status_item != nil && g_status_item.button != nil) {
        g_status_item.button.toolTip = nsTitle.length > 0 ? nsTitle : @"Bloodify";
    }

    MPNowPlayingInfoCenter *center = [MPNowPlayingInfoCenter defaultCenter];
    if (nsTitle.length == 0) {
        center.nowPlayingInfo = nil;
        center.playbackState = MPNowPlayingPlaybackStateStopped;
        return;
    }
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    info[MPMediaItemPropertyTitle] = nsTitle;
    if (nsArtist.length > 0) {
        info[MPMediaItemPropertyArtist] = nsArtist;
    }
    if (isfinite(duration_s) && duration_s > 0.0) {
        info[MPMediaItemPropertyPlaybackDuration] = @(duration_s);
    }
    info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(isfinite(position_s) && position_s > 0.0 ? position_s : 0.0);
    info[MPNowPlayingInfoPropertyPlaybackRate] = @(playing ? 1.0 : 0.0);

    if (rgba != NULL && w > 0u && h > 0u) {
        NSImage *artImg = nsimage_from_rgba(rgba, rgba_len, w, h);
        if (artImg != nil) {
            MPMediaItemArtwork *art = [[MPMediaItemArtwork alloc] initWithBoundsSize:artImg.size
                                                                      requestHandler:^NSImage * _Nonnull(CGSize size) {
                (void)size;
                return artImg;
            }];
            info[MPMediaItemPropertyArtwork] = art;
        }
    }
    center.nowPlayingInfo = info;
    center.playbackState = playing ? MPNowPlayingPlaybackStatePlaying : MPNowPlayingPlaybackStatePaused;
}

void bloodify_macos_show_window(void) {
    if (NSApp == nil) {
        return;
    }
    [NSApp activate];
    for (NSWindow *win in NSApp.windows) {
        if ([win isKindOfClass:[NSPanel class]]) {
            continue;
        }
        [win makeKeyAndOrderFront:nil];
        return;
    }
}

void bloodify_macos_shutdown(void) {
    if (!g_macos_ready) {
        return;
    }
    g_macos_ready = NO;
    MPRemoteCommandCenter *rcc = [MPRemoteCommandCenter sharedCommandCenter];
    if (g_rc_toggle != nil) { [rcc.togglePlayPauseCommand removeTarget:g_rc_toggle]; g_rc_toggle = nil; }
    if (g_rc_play != nil) { [rcc.playCommand removeTarget:g_rc_play]; g_rc_play = nil; }
    if (g_rc_pause != nil) { [rcc.pauseCommand removeTarget:g_rc_pause]; g_rc_pause = nil; }
    if (g_rc_next != nil) { [rcc.nextTrackCommand removeTarget:g_rc_next]; g_rc_next = nil; }
    if (g_rc_prev != nil) { [rcc.previousTrackCommand removeTarget:g_rc_prev]; g_rc_prev = nil; }
    if (g_rc_seek != nil) { [rcc.changePlaybackPositionCommand removeTarget:g_rc_seek]; g_rc_seek = nil; }
    [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = nil;
    if (g_status_item != nil) {
        [[NSStatusBar systemStatusBar] removeStatusItem:g_status_item];
        g_status_item = nil;
    }
    g_menu_track = nil;
    g_menu_play = nil;
    g_menu_target = nil;
}
