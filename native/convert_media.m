// Audio and video with AVFoundation, and the formats that need a program the
// person already has: ffmpeg, pandoc or LibreOffice.
#import <AVFoundation/AVFoundation.h>

#import "convert.h"

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static const NSTimeInterval FFMPEG_MOST = 30 * 60, OFFICE_MOST = 5 * 60;

static NSArray<AVAssetTrack *> *vlad_tracks(AVAsset *asset, AVMediaType type, NSError **error) {
    __block NSArray *found = nil;
    __block NSError *failed = nil;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [asset loadTracksWithMediaType:type completionHandler:^(NSArray<AVAssetTrack *> *tracks, NSError *e) {
        found = tracks;
        failed = e;
        dispatch_semaphore_signal(done);
    }];
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC));
    if (error) *error = failed;
    return found;
}

static void vlad_load(id<AVAsynchronousKeyValueLoading> from, NSArray<NSString *> *keys) {
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [from loadValuesAsynchronouslyForKeys:keys completionHandler:^{ dispatch_semaphore_signal(done); }];
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC));
}

// Decoded and written again as samples: the same way from a song or a video.
static NSString *vlad_audio(VladJob *job, AVURLAsset *asset, NSString *format, NSString *out) {
    NSError *error = nil;
    NSArray<AVAssetTrack *> *tracks = vlad_tracks(asset, AVMediaTypeAudio, &error);
    if (!tracks) return vlad_why(error, vlad_both(@"The file is damaged or can't be read", @"El archivo está dañado o no se puede leer"));
    if (!tracks.count) return vlad_both(@"It has no audio", @"No tiene audio");
    vlad_load(tracks[0], @[@"formatDescriptions"]);
    vlad_load(asset, @[@"duration"]);
    CMAudioFormatDescriptionRef about = (__bridge CMAudioFormatDescriptionRef)tracks[0].formatDescriptions.firstObject;
    const AudioStreamBasicDescription *was = about ? CMAudioFormatDescriptionGetStreamBasicDescription(about) : NULL;
    double rate = was && was->mSampleRate > 0 ? was->mSampleRate : 44100;
    // More than two channels are mixed down to two.
    int channels = was && was->mChannelsPerFrame == 1 ? 1 : 2;
    int bits = was && was->mFormatID == kAudioFormatLinearPCM && was->mBitsPerChannel > 16 ? 24 : 16;
    BOOL aac = [format isEqualToString:@"m4a"], big = [format isEqualToString:@"aiff"];
    if (aac) rate = MIN(MAX(rate, 8000), 48000);
    NSDictionary *decoded = @{AVFormatIDKey: @(kAudioFormatLinearPCM), AVSampleRateKey: @(rate), AVNumberOfChannelsKey: @(channels),
        AVLinearPCMBitDepthKey: @(bits), AVLinearPCMIsFloatKey: @NO, AVLinearPCMIsBigEndianKey: @NO,
        AVLinearPCMIsNonInterleaved: @NO};
    NSMutableDictionary *written = [decoded mutableCopy];
    written[AVLinearPCMIsBigEndianKey] = @(big);
    if (aac) written = [@{AVFormatIDKey: @(kAudioFormatMPEG4AAC), AVSampleRateKey: @(rate), AVNumberOfChannelsKey: @(channels)} mutableCopy];
    NSDictionary *types = @{@"m4a": AVFileTypeAppleM4A, @"wav": AVFileTypeWAVE, @"aiff": AVFileTypeAIFF,
        @"caf": AVFileTypeCoreAudioFormat};

    AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:asset error:&error];
    if (!reader) return vlad_why(error, vlad_both(@"The file is damaged or can't be read", @"El archivo está dañado o no se puede leer"));
    AVAssetReaderAudioMixOutput *from = [AVAssetReaderAudioMixOutput assetReaderAudioMixOutputWithAudioTracks:tracks audioSettings:decoded];
    if (![reader canAddOutput:from]) return vlad_both(@"This audio can't be read", @"Este audio no se puede leer");
    [reader addOutput:from];
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:[NSURL fileURLWithPath:out] fileType:types[format] error:&error];
    if (!writer) return vlad_why(error, vlad_both(@"Couldn't create the file", @"No se pudo crear el archivo"));
    AVAssetWriterInput *to = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio outputSettings:written];
    to.expectsMediaDataInRealTime = NO;
    if (![writer canAddInput:to]) return vlad_both(@"This audio can't be saved this way", @"Este audio no se puede guardar así");
    [writer addInput:to];
    if (![reader startReading]) return vlad_why(reader.error, vlad_both(@"The file is damaged or can't be read", @"El archivo está dañado o no se puede leer"));
    if (![writer startWriting]) return vlad_why(writer.error, vlad_both(@"Couldn't create the file", @"No se pudo crear el archivo"));
    [writer startSessionAtSourceTime:kCMTimeZero];

    double length = CMTimeGetSeconds(asset.duration);
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block BOOL over = NO, any = NO;
    [to requestMediaDataWhenReadyOnQueue:dispatch_queue_create("vlad.audio", DISPATCH_QUEUE_SERIAL) usingBlock:^{
        while (!over && to.isReadyForMoreMediaData) {
            @autoreleasepool {
                CMSampleBufferRef sample = job.cancelled ? NULL : [from copyNextSampleBuffer];
                BOOL more = sample && [to appendSampleBuffer:sample];
                if (more) {
                    any = YES;
                    if (length > 0) [job report:CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample)) / length];
                }
                if (sample) CFRelease(sample);
                if (!more) {
                    over = YES;
                    [to markAsFinished];
                    dispatch_semaphore_signal(done);
                }
            }
        }
    }];
    // A writer that fails may never ask again.
    while (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4))) {
        if (writer.status == AVAssetWriterStatusFailed) break;
    }
    if (job.cancelled || writer.status == AVAssetWriterStatusFailed) {
        NSError *failed = writer.error;
        [reader cancelReading];
        [writer cancelWriting];
        return job.cancelled ? vlad_both(@"Canceled", @"Cancelado") : vlad_why(failed, vlad_both(@"Couldn't save the audio", @"No se pudo guardar el audio"));
    }
    BOOL whole = reader.status == AVAssetReaderStatusCompleted;
    dispatch_semaphore_t closed = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(closed); }];
    dispatch_semaphore_wait(closed, DISPATCH_TIME_FOREVER);
    if (!whole) return vlad_why(reader.error, vlad_both(@"The audio is damaged", @"El audio está dañado"));
    if (writer.status != AVAssetWriterStatusCompleted) return vlad_why(writer.error, vlad_both(@"Couldn't save the audio", @"No se pudo guardar el audio"));
    return any ? nil : vlad_both(@"It has no audio", @"No tiene audio");
}

// Without touching the pictures when the new box takes them as they are.
static NSString *vlad_video(VladJob *job, AVURLAsset *asset, NSString *format, NSString *out) {
    NSError *error = nil;
    NSArray *pictures = vlad_tracks(asset, AVMediaTypeVideo, &error);
    // Read, and only sound in it: it is not damaged.
    if (pictures && !pictures.count) return vlad_both(@"It has no video", @"No tiene video");
    if (!pictures) return vlad_why(error, vlad_both(@"The video is damaged or can't be read", @"El video está dañado o no se puede leer"));
    AVFileType type = @{@"mp4": AVFileTypeMPEG4, @"mov": AVFileTypeQuickTimeMovie, @"m4v": AVFileTypeAppleM4V}[format];
    if (!type) return vlad_both(@"That format isn't available", @"Ese formato no está disponible");
    __block BOOL as_is = NO;
    dispatch_semaphore_t asked = dispatch_semaphore_create(0);
    [AVAssetExportSession determineCompatibilityOfExportPreset:AVAssetExportPresetPassthrough withAsset:asset outputFileType:type
        completionHandler:^(BOOL compatible) {
        as_is = compatible;
        dispatch_semaphore_signal(asked);
    }];
    dispatch_semaphore_wait(asked, dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC));
    NSString *why = vlad_both(@"Couldn't convert the video", @"No se pudo convertir el video");
    for (NSString *preset in as_is ? @[AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality]
                                   : @[AVAssetExportPresetHighestQuality]) {
        [NSFileManager.defaultManager removeItemAtPath:out error:nil];
        AVAssetExportSession *session = [AVAssetExportSession exportSessionWithAsset:asset presetName:preset];
        if (!session || ![session.supportedFileTypes containsObject:type]) continue;
        session.outputURL = [NSURL fileURLWithPath:out];
        session.outputFileType = type;
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        [session exportAsynchronouslyWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
        [job onStop:^{ [session cancelExport]; }];
        while (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 5))) [job report:session.progress];
        [job onStop:nil];
        if (job.cancelled) return vlad_both(@"Canceled", @"Cancelado");
        if (session.status == AVAssetExportSessionStatusCompleted) return nil;
        why = vlad_why(session.error, vlad_both(@"Couldn't convert the video", @"No se pudo convertir el video"));
    }
    return why;
}

NSString *vlad_media(VladJob *job, NSString *source, NSString *format, NSString *out) {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:source] options:nil];
    BOOL video = [@[@"mp4", @"mov", @"m4v"] containsObject:format];
    return video ? vlad_video(job, asset, format, out) : vlad_audio(job, asset, format, out);
}

// ---- programs already installed ----

// The frames a GIF is made of.
#define GIF_FRAMES "fps=12,scale='min(640,iw)':-1:flags=lanczos"

#define OVER_WHITE "[a]drawbox=c=white:t=fill:replace=1[w];[w][b]overlay=format=auto,format=yuv420p"

static NSArray<NSString *> *vlad_codecs(NSString *format) {
    NSDictionary *all = @{
        @"mp3": @[@"-map", @"0:a:0", @"-vn", @"-codec:a", @"libmp3lame", @"-q:a", @"2"],
        @"flac": @[@"-map", @"0:a:0", @"-vn", @"-codec:a", @"flac"],
        @"m4a": @[@"-map", @"0:a:0", @"-vn", @"-codec:a", @"aac", @"-b:a", @"192k"],
        @"wav": @[@"-map", @"0:a:0", @"-vn", @"-codec:a", @"pcm_s16le"],
        @"mp4": @[@"-map", @"0:v:0", @"-map", @"0:a?", @"-codec:v", @"libx264", @"-pix_fmt", @"yuv420p",
                  @"-vf", @"scale=trunc(iw/2)*2:trunc(ih/2)*2", @"-codec:a", @"aac"],
        @"mov": @[@"-map", @"0:v:0", @"-map", @"0:a?", @"-codec:v", @"libx264", @"-pix_fmt", @"yuv420p",
                  @"-vf", @"scale=trunc(iw/2)*2:trunc(ih/2)*2", @"-codec:a", @"aac"],
        @"webm": @[@"-map", @"0:v:0", @"-map", @"0:a?", @"-codec:v", @"libvpx-vp9", @"-crf", @"32", @"-b:v", @"0",
                   @"-codec:a", @"libopus"],
        @"opus": @[@"-map", @"0:a:0", @"-vn", @"-af", @"aformat=channel_layouts=mono|stereo", @"-codec:a", @"libopus", @"-b:a", @"128k"],
        // Smaller, by the chip that makes video; and without it, slower.
        @"mp4+light": @[@"-map", @"0:v:0", @"-map", @"0:a?", @"-codec:v", @"hevc_videotoolbox", @"-q:v", @"55", @"-tag:v", @"hvc1",
                        @"-codec:a", @"aac", @"-b:a", @"128k", @"-movflags", @"+faststart"],
        @"mp4+light+slow": @[@"-map", @"0:v:0", @"-map", @"0:a?", @"-codec:v", @"libx265", @"-preset", @"fast", @"-crf", @"28",
                             @"-pix_fmt", @"yuv420p", @"-vf", @"scale=trunc(iw/2)*2:trunc(ih/2)*2", @"-tag:v", @"hvc1",
                             @"-codec:a", @"aac", @"-b:a", @"128k", @"-movflags", @"+faststart"],
        // A GIF, over white where it is clear.
        @"gif>mp4": @[@"-an", @"-filter_complex", @"[0:v:0]scale=trunc(iw/2)*2:trunc(ih/2)*2,format=rgba,split[a][b];" OVER_WHITE,
                      @"-codec:v", @"libx264", @"-movflags", @"+faststart"],
        // With its colours already chosen: see "vlad_film".
        @"gif": @[@"-an", @"-filter_complex", @"[0:v:0]" GIF_FRAMES "[a];[a][1:v]paletteuse"],
    };
    return all[format];
}

// Up to "most" bytes of a file, from its start or its end.
static NSString *vlad_some_of(NSString *path, NSUInteger most, BOOL end) {
    NSFileHandle *file = [NSFileHandle fileHandleForReadingAtPath:path];
    unsigned long long size = 0;
    if (!file || ![file seekToEndReturningOffset:&size error:nil]) return @"";
    if (![file seekToOffset:end && size > most ? size - most : 0 error:nil]) return @"";
    NSData *data = [file readDataUpToLength:most error:nil];
    // Cut anywhere, it may not be whole UTF-8; what is looked for is plain.
    return data ? [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding] : @"";
}

// The number after the last "name", or -1.
static double vlad_last(NSString *text, NSString *name) {
    NSRange at = [text rangeOfString:name options:NSBackwardsSearch];
    return at.length ? [text substringFromIndex:NSMaxRange(at)].doubleValue : -1;
}

// How long ffmpeg says that what it reads lasts, in seconds; 0 if it does not.
static double vlad_lasts(NSString *said) {
    NSRange at = [said rangeOfString:@"Duration: "];
    int hours = 0, minutes = 0;
    double seconds = 0;
    if (!at.length || sscanf([said substringFromIndex:NSMaxRange(at)].UTF8String, "%d:%d:%lf", &hours, &minutes, &seconds) != 3) return 0;
    return hours * 3600.0 + minutes * 60.0 + seconds;
}

// Runs ffmpeg and tells how far it is, from "from" to "to" of the whole. The
// second it is at comes from its report or, while it writes nothing yet, from
// each frame it looks at.
static NSString *vlad_film(VladJob *job, NSString *ffmpeg, NSArray<NSString *> *rest, NSString *scratch, double from, double to) {
    NSString *report = [scratch stringByAppendingPathComponent:@"vlad-avance.txt"], *said = [scratch stringByAppendingPathComponent:@"vlad-errores.txt"];
    [NSFileManager.defaultManager removeItemAtPath:report error:nil];
    __block double lasts = 0;
    NSArray *start = @[@"-nostdin", @"-hide_banner", @"-nostats", @"-loglevel", @"info", @"-y", @"-progress", report];
    return vlad_run_seen(job, ffmpeg, [start arrayByAddingObjectsFromArray:rest], scratch, FFMPEG_MOST, ^{
        if (lasts <= 0) lasts = vlad_lasts(vlad_some_of(said, 65536, NO));
        if (lasts <= 0) return;
        double at = MAX(vlad_last(vlad_some_of(report, 2048, YES), @"out_time_us=") / 1e6, vlad_last(vlad_some_of(said, 4096, YES), @"pts_time:"));
        if (at > 0) [job report:from + (to - from) * MIN(at / lasts, 1)];
    });
}

NSString *vlad_external(VladJob *job, NSString *source, NSString *format, NSString *out, NSString *scratch) {
    if ([format isEqualToString:@"pdf+lo"]
        || vlad_kind(source) == VladSheets || vlad_kind(source) == VladSlides) {
        NSString *office = vlad_tool(@"soffice");
        if (!office) return vlad_both(@"LibreOffice is no longer installed", @"LibreOffice ya no está instalado");
        NSString *to = [format isEqualToString:@"pdf+lo"] ? @"pdf" : format;
        NSString *folder = [scratch stringByAppendingPathComponent:@"office"];
        // A profile of its own: one already open would take the order and ignore it.
        NSString *profile = [scratch stringByAppendingPathComponent:@"perfil"];
        NSString *why = vlad_run(job, office, @[@"--headless", @"--norestore",
            [@"-env:UserInstallation=" stringByAppendingString:[NSURL fileURLWithPath:profile].absoluteString],
            @"--convert-to", to, @"--outdir", folder, source], scratch, OFFICE_MOST);
        if (why) return why;
        NSString *made = [[folder stringByAppendingPathComponent:source.lastPathComponent.stringByDeletingPathExtension]
            stringByAppendingPathExtension:to];
        return [NSFileManager.defaultManager moveItemAtPath:made toPath:out error:nil] ? nil : vlad_both(@"LibreOffice couldn't convert it", @"LibreOffice no pudo convertirlo");
    }
    if ([format isEqualToString:@"epub"]) {
        NSString *pandoc = vlad_tool(@"pandoc");
        if (!pandoc) return vlad_both(@"pandoc is no longer installed", @"pandoc ya no está instalado");
        NSString *own = vlad_format_of(source);
        NSString *from = [@[@"docx", @"odt", @"html"] containsObject:own] ? own : @"markdown";
        // Sandboxed: a document must not make it read other files or the network.
        return vlad_run(job, pandoc, @[@"--sandbox", @"-f", from, @"-t", @"epub3",
            [@"--metadata=title:" stringByAppendingString:source.lastPathComponent.stringByDeletingPathExtension],
            @"-o", out, source], scratch, OFFICE_MOST);
    }
    NSString *ffmpeg = vlad_tool(@"ffmpeg");
    if (!ffmpeg) return vlad_both(@"ffmpeg is no longer installed", @"ffmpeg ya no está instalado");
    BOOL light = [format isEqualToString:@"mp4+light"];
    NSArray *codecs = vlad_codecs(vlad_kind(source) == VladPicture ? [@"gif>" stringByAppendingString:format] : format);
    if (!codecs) return vlad_both(@"That format isn't available", @"Ese formato no está disponible");
    // A list of files or addresses inside must not take it to the network.
    NSMutableArray *arguments = [NSMutableArray arrayWithArray:@[@"-protocol_whitelist", @"file,pipe,crypto,data", @"-i", source]];
    double from = 0;
    if ([format isEqualToString:@"gif"]) {
        // First its colours, from all of it. In one go the frames would wait for
        // them in memory, hundreds of MB, and nothing would be known meanwhile.
        NSString *colours = [scratch stringByAppendingPathComponent:@"colores.png"];
        from = 0.35;
        NSString *why = vlad_film(job, ffmpeg, [arguments arrayByAddingObjectsFromArray:@[@"-an", @"-filter_complex",
            @"[0:v:0]" GIF_FRAMES ",showinfo=checksum=0,palettegen", @"-frames:v", @"1", @"-update", @"1", colours]], scratch, 0, from);
        if (why) return why;
        [arguments addObjectsFromArray:@[@"-i", colours]];
    }
    [arguments addObjectsFromArray:codecs];
    [arguments addObject:out];
    NSString *why = vlad_film(job, ffmpeg, arguments, scratch, from, 1);
    if (why && light && !job.cancelled) {
        // Not every Mac has the chip, nor does it take every size.
        why = vlad_film(job, ffmpeg, [@[@"-protocol_whitelist", @"file,pipe,crypto,data", @"-i", source]
            arrayByAddingObjectsFromArray:[vlad_codecs(@"mp4+light+slow") arrayByAddingObject:out]], scratch, 0, 1);
    }
    if (!why && light) {
        NSFileManager *files = NSFileManager.defaultManager;
        unsigned long long was = [files attributesOfItemAtPath:source.stringByResolvingSymlinksInPath error:nil].fileSize;
        if ([files attributesOfItemAtPath:out error:nil].fileSize > was * 0.95) {
            return vlad_both(@"It's already light: it wouldn't get smaller", @"Ya es liviano: no quedaría más chico");
        }
    }
    // Asked for the first sound of a file that has none: say that, as for the rest.
    if (why && [codecs containsObject:@"0:a:0"]) {
        NSString *said = [NSString stringWithContentsOfFile:[scratch stringByAppendingPathComponent:@"vlad-errores.txt"]
            encoding:NSUTF8StringEncoding error:nil];
        if ([said containsString:@"matches no streams"]) return vlad_both(@"It has no audio", @"No tiene audio");
    }
    return why;
}
