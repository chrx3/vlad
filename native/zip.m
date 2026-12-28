// The boxes Office files come in: a ZIP with XML inside. Read by its index, one
// piece at a time and never more than it says it holds; written straight to disk.
#import <Foundation/Foundation.h>
#include <zlib.h>

#import "convert.h"
#import "zip.h"

/// Longer than this, unpacked, and it is a trap or no document anyone meant to open.
static const uint32_t MOST_PIECE = 256u * 1024 * 1024;

static uint32_t vlad_le(const uint8_t *b, int bytes) {
    uint32_t n = 0;
    for (int i = bytes - 1; i >= 0; i--) n = n << 8 | b[i];
    return n;
}

typedef struct {
    uint32_t at, packed, whole, sum;
    uint16_t way;
} VladPiece;

@implementation VladZip {
    NSData *_file;
    // By its name in lowercase: in these files "Slide1.xml" and "slide1.xml" are one.
    NSMutableDictionary<NSString *, NSValue *> *_pieces;
}

+ (instancetype)open:(NSString *)path {
    NSData *file = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
    const uint8_t *b = file.bytes;
    size_t n = file.length;
    if (n < 22) return nil;
    // Its index is told at the end, before a comment of 64 KB at most.
    size_t end = n - 22, first = end > 65535 ? end - 65535 : 0;
    while (vlad_le(b + end, 4) != 0x06054b50) if (end-- == first) return nil;
    uint32_t count = vlad_le(b + end + 10, 2);
    size_t at = vlad_le(b + end + 16, 4);
    VladZip *zip = [VladZip new];
    zip->_file = file;
    zip->_pieces = [NSMutableDictionary dictionary];
    for (uint32_t i = 0; i < count; i++) {
        if (at > n || n - at < 46 || vlad_le(b + at, 4) != 0x02014b50) return nil;
        size_t name = vlad_le(b + at + 28, 2), rest = vlad_le(b + at + 30, 2) + vlad_le(b + at + 32, 2);
        if (n - at - 46 < name + rest) return nil;
        VladPiece piece = {vlad_le(b + at + 42, 4), vlad_le(b + at + 20, 4), vlad_le(b + at + 24, 4), vlad_le(b + at + 16, 4),
            (uint16_t)vlad_le(b + at + 10, 2)};
        NSString *called = [[NSString alloc] initWithBytes:b + at + 46 length:name encoding:NSUTF8StringEncoding];
        if (called) zip->_pieces[called.lowercaseString] = [NSValue valueWithBytes:&piece objCType:@encode(VladPiece)];
        at += 46 + name + rest;
    }
    return zip;
}

- (NSData *)read:(NSString *)name {
    NSValue *found = _pieces[name.lowercaseString];
    if (!found) return nil;
    VladPiece p;
    [found getValue:&p size:sizeof p];
    const uint8_t *b = _file.bytes;
    size_t n = _file.length;
    if (p.whole > MOST_PIECE || p.at > n || n - p.at < 30 || vlad_le(b + p.at, 4) != 0x04034b50) return nil;
    size_t from = (size_t)p.at + 30 + vlad_le(b + p.at + 26, 2) + vlad_le(b + p.at + 28, 2);
    if (from > n || n - from < p.packed) return nil;
    NSMutableData *out = [NSMutableData dataWithLength:p.whole];
    if (!out) return nil;
    if (p.way == 0) {
        if (p.packed != p.whole) return nil;
        memcpy(out.mutableBytes, b + from, p.whole);
    } else if (p.way == Z_DEFLATED) {
        uint8_t none;
        z_stream s = {.next_in = (Bytef *)(b + from), .avail_in = p.packed,
            .next_out = p.whole ? out.mutableBytes : &none, .avail_out = p.whole};
        if (inflateInit2(&s, -MAX_WBITS) != Z_OK) return nil;
        int ended = inflate(&s, Z_FINISH);
        BOOL right = ended == Z_STREAM_END && s.total_out == p.whole;
        inflateEnd(&s);
        if (!right) return nil;
    } else {
        return nil;
    }
    return crc32(0, out.bytes, p.whole) == p.sum ? out : nil;
}

@end

@implementation VladZipOut {
    NSFileHandle *_file;
    NSMutableData *_index;
    unsigned long long _at;
    uint32_t _count;
    NSString *_why;
}

+ (instancetype)to:(NSString *)path {
    VladZipOut *zip = [VladZipOut new];
    zip->_index = [NSMutableData data];
    NSError *error = nil;
    if ([NSData.data writeToFile:path options:0 error:&error]) {
        zip->_file = [NSFileHandle fileHandleForWritingToURL:[NSURL fileURLWithPath:path] error:&error];
    }
    if (!zip->_file) zip->_why = vlad_why(error, vlad_both(@"Couldn't save", @"No se pudo guardar"));
    return zip;
}

- (void)write:(NSData *)data {
    NSError *error = nil;
    if (_why) return;
    if (![_file writeData:data error:&error]) _why = vlad_why(error, vlad_both(@"Couldn't save", @"No se pudo guardar"));
    _at += data.length;
}

static void vlad_put_le(NSMutableData *to, uint32_t n, int bytes) {
    for (int i = 0; i < bytes; i++) {
        uint8_t b = n >> (8 * i);
        [to appendBytes:&b length:1];
    }
}

- (void)add:(NSString *)name data:(NSData *)data {
    if (_why) return;
    if (data.length > UINT32_MAX / 2 || _at + data.length > UINT32_MAX - (1 << 24) || _count == UINT16_MAX) {
        _why = vlad_both(@"The result would be too large", @"El resultado sería demasiado grande");
        return;
    }
    NSData *called = [name dataUsingEncoding:NSUTF8StringEncoding], *body = data;
    uint32_t sum = (uint32_t)crc32(0, data.bytes, (uInt)data.length);
    // A picture is packed already.
    if ([@[@"xml", @"rels"] containsObject:name.pathExtension]) {
        z_stream s = {0};
        if (deflateInit2(&s, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -MAX_WBITS, 8, Z_DEFAULT_STRATEGY) == Z_OK) {
            NSMutableData *packed = [NSMutableData dataWithLength:deflateBound(&s, data.length)];
            s.next_in = (Bytef *)data.bytes;
            s.avail_in = (uInt)data.length;
            s.next_out = packed.mutableBytes;
            s.avail_out = (uInt)packed.length;
            if (deflate(&s, Z_FINISH) == Z_STREAM_END) {
                packed.length = s.total_out;
                body = packed;
            }
            deflateEnd(&s);
        }
    }
    // What the piece says of itself, the same before it and in the index. No
    // time: 1 January 1980, as these files usually carry.
    NSMutableData *about = [NSMutableData data];
    vlad_put_le(about, 20, 2);
    vlad_put_le(about, 0x0800, 2);
    vlad_put_le(about, body == data ? 0 : Z_DEFLATED, 2);
    vlad_put_le(about, 0x00210000, 4);
    vlad_put_le(about, sum, 4);
    vlad_put_le(about, (uint32_t)body.length, 4);
    vlad_put_le(about, (uint32_t)data.length, 4);
    vlad_put_le(about, (uint32_t)called.length, 2);
    vlad_put_le(about, 0, 2);
    uint32_t at = (uint32_t)_at;
    NSMutableData *head = [NSMutableData data];
    vlad_put_le(head, 0x04034b50, 4);
    [head appendData:about];
    [head appendData:called];
    [self write:head];
    [self write:body];
    vlad_put_le(_index, 0x02014b50, 4);
    vlad_put_le(_index, 20, 2);
    [_index appendData:about];
    vlad_put_le(_index, 0, 2);
    vlad_put_le(_index, 0, 2);
    vlad_put_le(_index, 0, 2);
    vlad_put_le(_index, 0, 4);
    vlad_put_le(_index, at, 4);
    [_index appendData:called];
    _count++;
}

- (void)add:(NSString *)name text:(NSString *)text {
    [self add:name data:[text dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES]];
}

- (NSString *)finish {
    uint32_t at = (uint32_t)_at;
    NSMutableData *end = [_index mutableCopy];
    vlad_put_le(end, 0x06054b50, 4);
    vlad_put_le(end, 0, 4);
    vlad_put_le(end, _count, 2);
    vlad_put_le(end, _count, 2);
    vlad_put_le(end, (uint32_t)_index.length, 4);
    vlad_put_le(end, at, 4);
    vlad_put_le(end, 0, 2);
    [self write:end];
    NSError *error = nil;
    if (_file && ![_file closeAndReturnError:&error] && !_why) _why = vlad_why(error, vlad_both(@"Couldn't save", @"No se pudo guardar"));
    return _why;
}

@end

// ---- XML ----

@interface VladXML : NSObject <NSXMLParserDelegate>
@property VladJob *job;
@property(copy) void (^open)(NSString *, NSDictionary<NSString *, NSString *> *);
@property(copy) void (^close)(NSString *, NSString *);
@property NSMutableString *text;
@end
@implementation VladXML
- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)name namespaceURI:(NSString *)uri
    qualifiedName:(NSString *)whole attributes:(NSDictionary<NSString *, NSString *> *)about {
    [self.text setString:@""];
    if (self.job.cancelled) [parser abortParsing];
    else if (self.open) self.open(name, about);
}
- (void)parser:(NSXMLParser *)parser didEndElement:(NSString *)name namespaceURI:(NSString *)uri qualifiedName:(NSString *)whole {
    if (self.close) self.close(name, self.text);
    [self.text setString:@""];
}
- (void)parser:(NSXMLParser *)parser foundCharacters:(NSString *)some { [self.text appendString:some]; }
- (void)parser:(NSXMLParser *)parser foundCDATA:(NSData *)some {
    [self.text appendString:[[NSString alloc] initWithData:some encoding:NSUTF8StringEncoding] ?: @""];
}
@end

BOOL vlad_xml(VladJob *job, NSData *data, void (^open)(NSString *, NSDictionary<NSString *, NSString *> *), void (^close)(NSString *, NSString *)) {
    if (!data) return NO;
    // Nothing outside the file is ever fetched: that is how the parser starts.
    NSXMLParser *parser = [[NSXMLParser alloc] initWithData:data];
    parser.shouldProcessNamespaces = YES;
    VladXML *reader = [VladXML new];
    reader.job = job;
    reader.open = open;
    reader.close = close;
    reader.text = [NSMutableString string];
    parser.delegate = reader;
    return [parser parse];
}

NSString *vlad_xml_safe(NSString *s) {
    NSMutableString *out = [NSMutableString stringWithCapacity:s.length];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c == '&') [out appendString:@"&amp;"];
        else if (c == '<') [out appendString:@"&lt;"];
        else if (c == '>') [out appendString:@"&gt;"];
        else if (c == '"') [out appendString:@"&quot;"];
        else if (c == '\r') { if (i + 1 >= s.length || [s characterAtIndex:i + 1] != '\n') [out appendString:@"\n"]; }
        else if (CFStringIsSurrogateHighCharacter(c) && i + 1 < s.length && CFStringIsSurrogateLowCharacter([s characterAtIndex:i + 1])) {
            [out appendString:[s substringWithRange:NSMakeRange(i++, 2)]];
        }
        // XML has no way to hold the rest: a file with one of them does not open.
        else if ((c >= 0x20 || c == '\t' || c == '\n') && c < 0xFFFE && !CFStringIsSurrogateHighCharacter(c)
            && !CFStringIsSurrogateLowCharacter(c)) [out appendFormat:@"%C", c];
    }
    return out;
}

// ---- how the pieces of an Office file point to one another ----

NSString *vlad_rel_id(NSDictionary<NSString *, NSString *> *about) {
    for (NSString *key in about) if ([key hasSuffix:@":id"]) return about[key];
    return nil;
}

// "target" as "part" sees it, from the root of the box.
static NSString *vlad_target(NSString *part, NSString *target) {
    NSMutableArray *way = [target hasPrefix:@"/"] ? [NSMutableArray array]
        : [[part.stringByDeletingLastPathComponent componentsSeparatedByString:@"/"] mutableCopy];
    for (NSString *step in [target componentsSeparatedByString:@"/"]) {
        if ([step isEqualToString:@".."]) [way removeLastObject];
        else if (step.length && ![step isEqualToString:@"."]) [way addObject:step];
    }
    [way removeObject:@""];
    return [way componentsJoinedByString:@"/"];
}

NSDictionary<NSString *, NSString *> *vlad_rels(VladZip *zip, NSString *part, NSString *type) {
    NSString *at = [[part.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"_rels"]
        stringByAppendingPathComponent:[part.lastPathComponent stringByAppendingString:@".rels"]];
    NSMutableDictionary *all = [NSMutableDictionary dictionary];
    vlad_xml(nil, [zip read:at], ^(NSString *name, NSDictionary *a) {
        if (![name isEqualToString:@"Relationship"] || !a[@"Id"] || !a[@"Target"] || [a[@"TargetMode"] isEqualToString:@"External"]) return;
        if (!type || [a[@"Type"] hasSuffix:type]) all[a[@"Id"]] = vlad_target(part, a[@"Target"]);
    }, nil);
    return all;
}

NSString *vlad_main_part(VladZip *zip) {
    return vlad_rels(zip, @"", @"/officeDocument").allValues.firstObject;
}

NSString *vlad_unopened(NSString *source) {
    // With a password it is no ZIP but the box of the old formats, with the ZIP
    // inside and locked.
    NSData *head = [[NSFileHandle fileHandleForReadingAtPath:source] readDataUpToLength:8 error:nil];
    if (head.length == 8 && !memcmp(head.bytes, "\xD0\xCF\x11\xE0\xA1\xB1\x1A\xE1", 8)) {
        return vlad_both(@"The file is password-protected", @"El archivo tiene contraseña");
    }
    return vlad_both(@"The file is damaged", @"El archivo está dañado");
}
