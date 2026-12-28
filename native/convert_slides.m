// PowerPoint presentations: the text of each slide, and a presentation of
// pictures, one filling each slide.
#import <Foundation/Foundation.h>

#import "convert.h"
#import "zip.h"

// ---- reading ----

// What a slide says: its title apart, and the rest line by line.
@interface VladSlide : NSObject
@property NSMutableString *title;
@property NSMutableArray<NSString *> *lines;
@end
@implementation VladSlide
@end

static NSString *vlad_trimmed(NSString *s) {
    return [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static VladSlide *vlad_slide(VladJob *job, NSData *data, BOOL marked) {
    VladSlide *slide = [VladSlide new];
    slide.title = [NSMutableString string];
    slide.lines = [NSMutableArray array];
    NSMutableString *line = [NSMutableString string];
    NSMutableArray<NSString *> *row = [NSMutableArray array], *cell = [NSMutableArray array];
    __block NSString *holds = nil;
    __block BOOL placed = NO, table = NO;
    __block NSInteger level = 0, repeated = 0, rows = 0;
    BOOL read = vlad_xml(job, data, ^(NSString *name, NSDictionary *a) {
        // The same again, for programs that cannot show it the first way.
        if ([name isEqualToString:@"Fallback"]) repeated++;
        if (repeated) return;
        if ([name isEqualToString:@"sp"]) { placed = NO; holds = nil; }
        else if ([name isEqualToString:@"ph"]) { placed = YES; holds = a[@"type"] ?: @"body"; }
        else if ([name isEqualToString:@"tbl"]) { table = YES; rows = 0; if (marked) [slide.lines addObject:@""]; }
        else if ([name isEqualToString:@"tr"]) [row removeAllObjects];
        else if ([name isEqualToString:@"tc"]) [cell removeAllObjects];
        else if ([name isEqualToString:@"p"]) { [line setString:@""]; level = 0; }
        else if ([name isEqualToString:@"pPr"]) level = MIN(MAX([a[@"lvl"] integerValue], 0), 8);
        else if ([name isEqualToString:@"br"]) [line appendString:@"\n"];
    }, ^(NSString *name, NSString *text) {
        if ([name isEqualToString:@"Fallback"]) repeated--;
        if (repeated) return;
        if ([name isEqualToString:@"t"]) [line appendString:text];
        else if ([name isEqualToString:@"sp"]) { placed = NO; holds = nil; }
        else if ([name isEqualToString:@"p"]) {
            NSString *said = vlad_trimmed(line);
            [line setString:@""];
            // The date, the foot and the number are of the page, not of what it says.
            if (!said.length || (placed && [@[@"sldNum", @"dt", @"ftr"] containsObject:holds])) return;
            if (table) { [cell addObject:said]; return; }
            if ([@[@"title", @"ctrTitle"] containsObject:holds ?: @""]) {
                if (slide.title.length) [slide.title appendString:@" "];
                [slide.title appendString:[said stringByReplacingOccurrencesOfString:@"\n" withString:@" "]];
                return;
            }
            if (!marked) { [slide.lines addObject:said]; return; }
            BOOL list = placed && [@[@"body", @"obj"] containsObject:holds];
            NSString *pad = list ? [@"" stringByPaddingToLength:4 * level withString:@" " startingAtIndex:0] : @"";
            said = [vlad_plain_md(said) stringByReplacingOccurrencesOfString:@"\n" withString:list ? [@"  \n  " stringByAppendingString:pad] : @"  \n"];
            // One paragraph from the next, and a list from what is around it.
            BOOL after = [vlad_trimmed(slide.lines.lastObject ?: @"") hasPrefix:@"- "];
            if (slide.lines.count && !(list && after)) [slide.lines addObject:@""];
            [slide.lines addObject:[NSString stringWithFormat:@"%@%@%@", pad, list ? @"- " : @"", said]];
        } else if ([name isEqualToString:@"tc"]) {
            NSString *said = [cell componentsJoinedByString:@" "];
            said = [said stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
            [row addObject:marked ? [vlad_plain_md(said) stringByReplacingOccurrencesOfString:@"|" withString:@"\\|"] : said];
        } else if ([name isEqualToString:@"tr"] && row.count) {
            if (!marked) { [slide.lines addObject:[row componentsJoinedByString:@"\t"]]; return; }
            [slide.lines addObject:[NSString stringWithFormat:@"| %@ |", [row componentsJoinedByString:@" | "]]];
            if (!rows++) [slide.lines addObject:[@"|" stringByPaddingToLength:1 + 4 * row.count withString:@"---|" startingAtIndex:0]];
        } else if ([name isEqualToString:@"tbl"]) table = NO;
    });
    return read ? slide : nil;
}

NSString *vlad_from_slides(VladJob *job, NSString *source, NSString *format, NSString *out) {
    VladZip *zip = [VladZip open:source];
    if (!zip) return vlad_unopened(source);
    NSString *damaged = vlad_both(@"The presentation is damaged", @"La presentación está dañada");
    NSString *main = vlad_main_part(zip);
    NSDictionary *parts = main ? vlad_rels(zip, main, @"/slide") : nil;
    NSMutableArray<NSString *> *order = [NSMutableArray array];
    __block BOOL lost = NO;
    BOOL read = main && vlad_xml(job, [zip read:main], ^(NSString *name, NSDictionary *a) {
        if (![name isEqualToString:@"sldId"]) return;
        // Its sections name the slides again, without saying where they are.
        NSString *at = vlad_rel_id(a);
        if (parts[at ?: @""]) [order addObject:parts[at]];
        else if (at) lost = YES;
    }, nil);
    if (job.cancelled) return vlad_both(@"Canceled", @"Cancelado");
    if (!read || lost) return damaged;
    BOOL marked = [format isEqualToString:@"md"], any = NO;
    NSMutableArray<NSString *> *all = [NSMutableArray array];
    for (NSUInteger i = 0; i < order.count; i++) {
        @autoreleasepool {
            VladSlide *slide = vlad_slide(job, [zip read:order[i]], marked);
            if (job.cancelled) return vlad_both(@"Canceled", @"Cancelado");
            if (!slide) return damaged;
            any = any || slide.title.length || slide.lines.count;
            NSMutableArray *said = [NSMutableArray array];
            if (marked) {
                NSString *title = slide.title.length ? vlad_plain_md(slide.title)
                    : [NSString stringWithFormat:vlad_say(@"Slide %lu", @"Diapositiva %lu"), i + 1];
                [said addObject:[@"## " stringByAppendingString:title]];
                if (slide.lines.count && [slide.lines[0] length]) [said addObject:@""];
            } else if (slide.title.length) [said addObject:slide.title];
            [said addObjectsFromArray:slide.lines];
            if (said.count) [all addObject:[said componentsJoinedByString:@"\n"]];
            [job report:(i + 1.0) / order.count];
        }
    }
    if (!any) return vlad_both(@"The presentation has no text", @"La presentación no tiene texto");
    NSString *text = [[all componentsJoinedByString:@"\n\n"] stringByAppendingString:@"\n"];
    return vlad_store([text dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES], out);
}

// ---- writing ----

#define XML_HEAD @"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
#define RELS @"http://schemas.openxmlformats.org/officeDocument/2006/relationships"
#define PACKAGE @"http://schemas.openxmlformats.org/package/2006/"
#define SPACES @"xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" xmlns:r=\"" RELS \
    @"\" xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\""
#define EMPTY_TREE @"<p:nvGrpSpPr><p:cNvPr id=\"1\" name=\"\"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm>" \
    "<a:off x=\"0\" y=\"0\"/><a:ext cx=\"0\" cy=\"0\"/><a:chOff x=\"0\" y=\"0\"/><a:chExt cx=\"0\" cy=\"0\"/></a:xfrm></p:grpSpPr>"
#define KIND @"application/vnd.openxmlformats-officedocument.presentationml."

// The units of these files, and between one and 56 inches a side.
static const double EMU = 12700, LEAST = 914400, MOST = 51206400;

@implementation VladDeck {
    VladZipOut *_zip;
    long long _w, _h;
    NSUInteger _count;
}

+ (instancetype)to:(NSString *)out size:(CGSize)size {
    VladDeck *deck = [VladDeck new];
    deck->_zip = [VladZipOut to:out];
    // Larger or smaller as a whole, so that its shape stays.
    double w = MAX(size.width, 1) * EMU, h = MAX(size.height, 1) * EMU;
    double k = MAX(1, LEAST / MIN(w, h));
    k = MIN(k, MOST / MAX(w, h));
    deck->_w = llround(MIN(MAX(w * k, LEAST), MOST));
    deck->_h = llround(MIN(MAX(h * k, LEAST), MOST));
    return deck;
}

- (void)add:(NSData *)picture png:(BOOL)png size:(CGSize)size named:(NSString *)name {
    NSUInteger n = ++_count;
    // Whole, as large as fits, and in the middle.
    double k = MIN(_w / MAX(size.width, 1), _h / MAX(size.height, 1));
    long long w = MAX(1, llround(size.width * k)), h = MAX(1, llround(size.height * k));
    NSString *image = [NSString stringWithFormat:@"image%lu.%@", n, png ? @"png" : @"jpeg"], *safe = vlad_xml_safe(name);
    [_zip add:[@"ppt/media/" stringByAppendingString:image] data:picture];
    [_zip add:[NSString stringWithFormat:@"ppt/slides/slide%lu.xml", n] text:[NSString stringWithFormat:
        XML_HEAD @"<p:sld " SPACES @"><p:cSld><p:spTree>" EMPTY_TREE
        "<p:pic><p:nvPicPr><p:cNvPr id=\"2\" name=\"%@\" descr=\"%@\"/><p:cNvPicPr><a:picLocks noChangeAspect=\"1\"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>"
        "<p:blipFill><a:blip r:embed=\"rId2\"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>"
        "<p:spPr><a:xfrm><a:off x=\"%lld\" y=\"%lld\"/><a:ext cx=\"%lld\" cy=\"%lld\"/></a:xfrm><a:prstGeom prst=\"rect\"><a:avLst/></a:prstGeom></p:spPr></p:pic>"
        "</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>", safe, safe, (_w - w) / 2, (_h - h) / 2, w, h]];
    [_zip add:[NSString stringWithFormat:@"ppt/slides/_rels/slide%lu.xml.rels", n] text:[NSString stringWithFormat:
        XML_HEAD @"<Relationships xmlns=\"" PACKAGE @"relationships\">"
        "<Relationship Id=\"rId1\" Type=\"" RELS @"/slideLayout\" Target=\"../slideLayouts/slideLayout1.xml\"/>"
        "<Relationship Id=\"rId2\" Type=\"" RELS @"/image\" Target=\"../media/%@\"/></Relationships>", image]];
}

// The least a theme can say: PowerPoint opens no file without a whole one.
static NSString *vlad_theme(void) {
    NSMutableString *colours = [NSMutableString string];
    for (NSArray *c in @[@[@"dk1", @"000000"], @[@"lt1", @"FFFFFF"], @[@"dk2", @"44546A"], @[@"lt2", @"E7E6E6"], @[@"accent1", @"4472C4"],
            @[@"accent2", @"ED7D31"], @[@"accent3", @"A5A5A5"], @[@"accent4", @"FFC000"], @[@"accent5", @"5B9BD5"], @[@"accent6", @"70AD47"],
            @[@"hlink", @"0563C1"], @[@"folHlink", @"954F72"]]) {
        [colours appendFormat:@"<a:%@><a:srgbClr val=\"%@\"/></a:%@>", c[0], c[1], c[0]];
    }
    NSString *font = @"<a:latin typeface=\"Arial\"/><a:ea typeface=\"\"/><a:cs typeface=\"\"/>";
    NSString *fill = @"<a:solidFill><a:schemeClr val=\"phClr\"/></a:solidFill>";
    NSString *line = [NSString stringWithFormat:@"<a:ln w=\"6350\">%@</a:ln>", fill], *effect = @"<a:effectStyle><a:effectLst/></a:effectStyle>";
    return [NSString stringWithFormat:XML_HEAD @"<a:theme xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" name=\"Vlad\"><a:themeElements>"
        "<a:clrScheme name=\"Vlad\">%@</a:clrScheme>"
        "<a:fontScheme name=\"Vlad\"><a:majorFont>%@</a:majorFont><a:minorFont>%@</a:minorFont></a:fontScheme>"
        "<a:fmtScheme name=\"Vlad\"><a:fillStyleLst>%@%@%@</a:fillStyleLst><a:lnStyleLst>%@%@%@</a:lnStyleLst>"
        "<a:effectStyleLst>%@%@%@</a:effectStyleLst><a:bgFillStyleLst>%@%@%@</a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>",
        colours, font, font, fill, fill, fill, line, line, line, effect, effect, effect, fill, fill, fill];
}

- (NSString *)finish {
    NSMutableString *kinds = [NSMutableString string], *ids = [NSMutableString string], *links = [NSMutableString string];
    for (NSUInteger n = 1; n <= _count; n++) {
        [kinds appendFormat:@"<Override PartName=\"/ppt/slides/slide%lu.xml\" ContentType=\"" KIND @"slide+xml\"/>", n];
        [ids appendFormat:@"<p:sldId id=\"%lu\" r:id=\"rId%lu\"/>", 255 + n, 2 + n];
        [links appendFormat:@"<Relationship Id=\"rId%lu\" Type=\"" RELS @"/slide\" Target=\"slides/slide%lu.xml\"/>", 2 + n, n];
    }
    [_zip add:@"ppt/theme/theme1.xml" text:vlad_theme()];
    [_zip add:@"ppt/slideMasters/slideMaster1.xml" text:XML_HEAD @"<p:sldMaster " SPACES @"><p:cSld>"
        "<p:bg><p:bgPr><a:solidFill><a:schemeClr val=\"bg1\"/></a:solidFill><a:effectLst/></p:bgPr></p:bg><p:spTree>" EMPTY_TREE @"</p:spTree></p:cSld>"
        "<p:clrMap bg1=\"lt1\" tx1=\"dk1\" bg2=\"lt2\" tx2=\"dk2\" accent1=\"accent1\" accent2=\"accent2\" accent3=\"accent3\" accent4=\"accent4\""
        " accent5=\"accent5\" accent6=\"accent6\" hlink=\"hlink\" folHlink=\"folHlink\"/>"
        "<p:sldLayoutIdLst><p:sldLayoutId id=\"2147483649\" r:id=\"rId1\"/></p:sldLayoutIdLst>"
        "<p:txStyles><p:titleStyle/><p:bodyStyle/><p:otherStyle/></p:txStyles></p:sldMaster>"];
    [_zip add:@"ppt/slideMasters/_rels/slideMaster1.xml.rels" text:XML_HEAD @"<Relationships xmlns=\"" PACKAGE @"relationships\">"
        "<Relationship Id=\"rId1\" Type=\"" RELS @"/slideLayout\" Target=\"../slideLayouts/slideLayout1.xml\"/>"
        "<Relationship Id=\"rId2\" Type=\"" RELS @"/theme\" Target=\"../theme/theme1.xml\"/></Relationships>"];
    [_zip add:@"ppt/slideLayouts/slideLayout1.xml" text:XML_HEAD @"<p:sldLayout " SPACES @" type=\"blank\" preserve=\"1\"><p:cSld name=\"Blank\"><p:spTree>"
        EMPTY_TREE @"</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>"];
    [_zip add:@"ppt/slideLayouts/_rels/slideLayout1.xml.rels" text:XML_HEAD @"<Relationships xmlns=\"" PACKAGE @"relationships\">"
        "<Relationship Id=\"rId1\" Type=\"" RELS @"/slideMaster\" Target=\"../slideMasters/slideMaster1.xml\"/></Relationships>"];
    [_zip add:@"ppt/presentation.xml" text:[NSString stringWithFormat:XML_HEAD @"<p:presentation " SPACES @">"
        "<p:sldMasterIdLst><p:sldMasterId id=\"2147483648\" r:id=\"rId1\"/></p:sldMasterIdLst><p:sldIdLst>%@</p:sldIdLst>"
        "<p:sldSz cx=\"%lld\" cy=\"%lld\"/><p:notesSz cx=\"6858000\" cy=\"9144000\"/></p:presentation>", ids, _w, _h]];
    [_zip add:@"ppt/_rels/presentation.xml.rels" text:[NSString stringWithFormat:XML_HEAD @"<Relationships xmlns=\"" PACKAGE @"relationships\">"
        "<Relationship Id=\"rId1\" Type=\"" RELS @"/slideMaster\" Target=\"slideMasters/slideMaster1.xml\"/>"
        "<Relationship Id=\"rId2\" Type=\"" RELS @"/theme\" Target=\"theme/theme1.xml\"/>%@</Relationships>", links]];
    [_zip add:@"_rels/.rels" text:XML_HEAD @"<Relationships xmlns=\"" PACKAGE @"relationships\">"
        "<Relationship Id=\"rId1\" Type=\"" RELS @"/officeDocument\" Target=\"ppt/presentation.xml\"/></Relationships>"];
    [_zip add:@"[Content_Types].xml" text:[NSString stringWithFormat:XML_HEAD @"<Types xmlns=\"" PACKAGE @"content-types\">"
        "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
        "<Default Extension=\"xml\" ContentType=\"application/xml\"/><Default Extension=\"png\" ContentType=\"image/png\"/>"
        "<Default Extension=\"jpeg\" ContentType=\"image/jpeg\"/>"
        "<Override PartName=\"/ppt/presentation.xml\" ContentType=\"" KIND @"presentation.main+xml\"/>"
        "<Override PartName=\"/ppt/slideMasters/slideMaster1.xml\" ContentType=\"" KIND @"slideMaster+xml\"/>"
        "<Override PartName=\"/ppt/slideLayouts/slideLayout1.xml\" ContentType=\"" KIND @"slideLayout+xml\"/>"
        "<Override PartName=\"/ppt/theme/theme1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.theme+xml\"/>%@</Types>", kinds]];
    return [_zip finish];
}

@end
