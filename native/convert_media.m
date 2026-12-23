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
    if (!tracks) return vlad_why(error, @"El archivo está dañado o no se puede leer");
    if (!tracks.count) return @"No tiene audio";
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
    if (!reader) return vlad_why(error, @"El archivo está dañado o no se puede leer");
    AVAssetReaderAudioMixOutput *from = [AVAssetReaderAudioMixOutput assetReaderAudioMixOutputWithAudioTracks:tracks audioSettings:decoded];
    if (![reader canAddOutput:from]) return @"Este audio no se puede leer";
    [reader addOutput:from];
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:[NSURL fileURLWithPath:out] fileType:types[format] error:&error];
    if (!writer) return vlad_why(error, @"No se pudo crear el archivo");
    AVAssetWriterInput *to = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio outputSettings:written];
    to.expectsMediaDataInRealTime = NO;
    if (![writer canAddInput:to]) return @"Este audio no se puede guardar así";
    [writer addInput:to];
    if (![reader startReading]) return vlad_why(reader.error, @"El archivo está dañado o no se puede leer");
    if (![writer startWriting]) return vlad_why(writer.error, @"No se pudo crear el archivo");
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
        return job.cancelled ? @"Cancelado" : vlad_why(failed, @"No se pudo guardar el audio");
    }
    BOOL whole = reader.status == AVAssetReaderStatusCompleted;
    dispatch_semaphore_t closed = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(closed); }];
    dispatch_semaphore_wait(closed, DISPATCH_TIME_FOREVER);
    if (!whole) return vlad_why(reader.error, @"El audio está dañado");
    if (writer.status != AVAssetWriterStatusCompleted) return vlad_why(writer.error, @"No se pudo guardar el audio");
    return any ? nil : @"No tiene audio";
}

// Without touching the pictures when the new box takes them as they are.
static NSString *vlad_video(VladJob *job, AVURLAsset *asset, NSString *format, NSString *out) {
    NSError *error = nil;
    NSArray *pictures = vlad_tracks(asset, AVMediaTypeVideo, &error);
    if (!pictures.count) return vlad_why(error, @"El video está dañado o no se puede leer");
    AVFileType type = @{@"mp4": AVFileTypeMPEG4, @"mov": AVFileTypeQuickTimeMovie, @"m4v": AVFileTypeAppleM4V}[format];
    if (!type) return @"Ese formato no está disponible";
    __block BOOL as_is = NO;
    dispatch_semaphore_t asked = dispatch_semaphore_create(0);
    [AVAssetExportSession determineCompatibilityOfExportPreset:AVAssetExportPresetPassthrough withAsset:asset outputFileType:type
        completionHandler:^(BOOL compatible) {
        as_is = compatible;
        dispatch_semaphore_signal(asked);
    }];
    dispatch_semaphore_wait(asked, dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC));
    NSString *why = @"No se pudo convertir el video";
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
        if (job.cancelled) return @"Cancelado";
        if (session.status == AVAssetExportSessionStatusCompleted) return nil;
        why = vlad_why(session.error, @"No se pudo convertir el video");
    }
    return why;
}

NSString *vlad_media(VladJob *job, NSString *source, NSString *format, NSString *out) {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:source] options:nil];
    BOOL video = [@[@"mp4", @"mov", @"m4v"] containsObject:format];
    return video ? vlad_video(job, asset, format, out) : vlad_audio(job, asset, format, out);
}

// ---- programs already installed ----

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
        @"gif": @[@"-an", @"-filter_complex",
                  @"[0:v:0]fps=12,scale='min(640,iw)':-1:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse"],
    };
    return all[format];
}

NSString *vlad_external(VladJob *job, NSString *source, NSString *format, NSString *out, NSString *scratch) {
    if ([format isEqualToString:@"pdf+lo"] || [format isEqualToString:@"xlsx"]
        || vlad_kind(source) == VladSheets || vlad_kind(source) == VladSlides) {
        NSString *office = vlad_tool(@"soffice");
        if (!office) return @"LibreOffice ya no está instalado";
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
        return [NSFileManager.defaultManager moveItemAtPath:made toPath:out error:nil] ? nil : @"LibreOffice no pudo convertirlo";
    }
    if ([format isEqualToString:@"epub"]) {
        NSString *pandoc = vlad_tool(@"pandoc");
        if (!pandoc) return @"pandoc ya no está instalado";
        NSString *own = vlad_format_of(source);
        NSString *from = [@[@"docx", @"odt", @"html"] containsObject:own] ? own : @"markdown";
        // Sandboxed: a document must not make it read other files or the network.
        return vlad_run(job, pandoc, @[@"--sandbox", @"-f", from, @"-t", @"epub3",
            [@"--metadata=title:" stringByAppendingString:source.lastPathComponent.stringByDeletingPathExtension],
            @"-o", out, source], scratch, OFFICE_MOST);
    }
    NSString *ffmpeg = vlad_tool(@"ffmpeg");
    if (!ffmpeg) return @"ffmpeg ya no está instalado";
    NSArray *codecs = vlad_codecs(format);
    if (!codecs) return @"Ese formato no está disponible";
    NSMutableArray *arguments = [NSMutableArray arrayWithArray:@[@"-nostdin", @"-hide_banner", @"-loglevel", @"error", @"-y",
        // A list of files or addresses inside must not take it to the network.
        @"-protocol_whitelist", @"file,pipe,crypto,data", @"-i", source]];
    [arguments addObjectsFromArray:codecs];
    [arguments addObject:out];
    return vlad_run(job, ffmpeg, arguments, scratch, FFMPEG_MOST);
}
