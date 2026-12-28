// Documents. What textutil writes, textutil writes, in a process of its own: it
// can be stopped, and it reads HTML, which this side may only do on the main
// thread. Markdown goes through HTML; PDF pages are laid out here.
#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#import <PDFKit/PDFKit.h>

#import "convert.h"

static const NSTimeInterval TEXTUTIL_MOST = 120;
/// Longer than this and it is not a document anyone meant to open.
static const unsigned long long MOST_BYTES = 100 * 1024 * 1024;

// ---- reading text ----

NSString *vlad_decode(NSData *data, NSString **encoding) {
    const uint8_t *b = data.bytes;
    NSStringEncoding tried = NSUTF8StringEncoding;
    NSString *name = @"utf-8";
    if (data.length >= 2 && ((b[0] == 0xFF && b[1] == 0xFE) || (b[0] == 0xFE && b[1] == 0xFF))) {
        tried = NSUTF16StringEncoding;
        name = @"utf-16";
    } else if (memchr(b, 0, data.length)) {
        return nil;
    }
    NSString *text = [[NSString alloc] initWithData:data encoding:tried];
    // Not UTF-8: what Windows wrote before it, and at last byte by byte.
    if (!text) { text = [[NSString alloc] initWithData:data encoding:NSWindowsCP1252StringEncoding]; name = @"windows-1252"; }
    if (!text) { text = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding]; name = @"iso-8859-1"; }
    if ([text hasPrefix:@"\uFEFF"]) text = [text substringFromIndex:1];
    if (encoding) *encoding = name;
    return text;
}

static NSData *vlad_bytes(NSString *path, NSString **why) {
    NSDictionary *about = [NSFileManager.defaultManager attributesOfItemAtPath:path.stringByResolvingSymlinksInPath error:nil];
    if (about.fileSize > MOST_BYTES) { *why = vlad_both(@"The document is too large", @"El documento es demasiado grande"); return nil; }
    NSError *error = nil;
    NSData *data = [NSData dataWithContentsOfFile:path options:0 error:&error];
    if (!data) *why = vlad_why(error, vlad_both(@"Couldn't read the file", @"No se pudo leer el archivo"));
    return data;
}

// ---- HTML that goes in or out ----

// Pictures are not loaded: left in, each would be a broken one. What they say
// stays. The text is taken byte by byte, so that its encoding does not matter.
static NSString *vlad_no_pictures(NSString *html) {
    static NSRegularExpression *tags, *alt;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        tags = [NSRegularExpression regularExpressionWithPattern:
            @"<(?:img|iframe|video|audio|source|embed|object)\\b(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
            options:NSRegularExpressionCaseInsensitive error:nil];
        alt = [NSRegularExpression regularExpressionWithPattern:@"\\balt\\s*=\\s*(?:\"([^\"<>]*)\"|'([^'<>]*)')"
            options:NSRegularExpressionCaseInsensitive error:nil];
    });
    NSMutableString *out = [html mutableCopy];
    for (NSTextCheckingResult *m in [tags matchesInString:html options:0 range:NSMakeRange(0, html.length)].reverseObjectEnumerator) {
        NSString *tag = [html substringWithRange:m.range], *said = @"";
        NSTextCheckingResult *a = [alt firstMatchInString:tag options:0 range:NSMakeRange(0, tag.length)];
        if (a) {
            NSRange r = [a rangeAtIndex:1].location != NSNotFound ? [a rangeAtIndex:1] : [a rangeAtIndex:2];
            said = [tag substringWithRange:r];
        }
        [out replaceCharactersInRange:m.range withString:said];
    }
    return out;
}

// The copy of an HTML page that textutil reads.
static NSString *vlad_clean_html(NSData *data, NSString *to) {
    const uint8_t *b = data.bytes;
    if (data.length >= 2 && ((b[0] == 0xFF && b[1] == 0xFE) || (b[0] == 0xFE && b[1] == 0xFF))) {
        return [data writeToFile:to atomically:NO] ? nil : vlad_both(@"Couldn't prepare the document", @"No se pudo preparar el documento");
    }
    NSString *html = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
    html = vlad_no_pictures(html);
    // A page that does not say its encoding would be read as Western European.
    if ([html rangeOfString:@"charset" options:NSCaseInsensitiveSearch].location == NSNotFound
        && [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]) {
        html = [@"<meta charset=\"utf-8\">" stringByAppendingString:html];
    }
    NSData *clean = [html dataUsingEncoding:NSISOLatin1StringEncoding];
    return [clean writeToFile:to atomically:NO] ? nil : vlad_both(@"Couldn't prepare the document", @"No se pudo preparar el documento");
}

// ---- Markdown to HTML ----

static NSString *vlad_escaped(NSString *s) {
    s = [s stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"];
    s = [s stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
    s = [s stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];
    return [s stringByReplacingOccurrencesOfString:@"\"" withString:@"&quot;"];
}

static NSString *vlad_tag(NSPresentationIntent *p, NSArray<NSPresentationIntent *> *above) {
    NSPresentationIntentKind parent = above.count ? above.lastObject.intentKind : (NSPresentationIntentKind)-1;
    switch (p.intentKind) {
        case NSPresentationIntentKindParagraph:
            return parent == NSPresentationIntentKindListItem || parent == NSPresentationIntentKindTableCell ? nil : @"p";
        case NSPresentationIntentKindHeader: return [NSString stringWithFormat:@"h%ld", MIN(MAX((long)p.headerLevel, 1), 6)];
        case NSPresentationIntentKindOrderedList: return @"ol";
        case NSPresentationIntentKindUnorderedList: return @"ul";
        case NSPresentationIntentKindListItem: return @"li";
        case NSPresentationIntentKindCodeBlock: return @"pre";
        case NSPresentationIntentKindBlockQuote: return @"blockquote";
        case NSPresentationIntentKindTable: return @"table";
        case NSPresentationIntentKindTableHeaderRow: case NSPresentationIntentKindTableRow: return @"tr";
        case NSPresentationIntentKindTableCell:
            return parent == NSPresentationIntentKindTableHeaderRow ? @"th" : @"td";
        default: return nil;
    }
}

NSString *vlad_markdown_html(NSString *markdown, NSString *title) {
    NSMutableString *out = [NSMutableString stringWithFormat:
        @"<!doctype html>\n<html><head><meta charset=\"utf-8\"><title>%@</title><style>\n"
        "body{font-family:Helvetica,Arial,sans-serif;font-size:12pt;line-height:1.35}\n"
        "pre,code{font-family:Menlo,monospace;font-size:11pt}\n"
        "table{border-collapse:collapse}td,th{border:1px solid #999;padding:3px 8px;text-align:left}\n"
        "blockquote{margin-left:24px;color:#555}\n</style></head><body>\n", vlad_escaped(title)];
    NSAttributedStringMarkdownParsingOptions *options = [NSAttributedStringMarkdownParsingOptions new];
    options.interpretedSyntax = NSAttributedStringMarkdownInterpretedSyntaxFull;
    options.failurePolicy = NSAttributedStringMarkdownParsingFailureReturnPartiallyParsedIfPossible;
    NSAttributedString *parsed = [[NSAttributedString alloc] initWithMarkdownString:markdown options:options baseURL:nil error:nil];
    if (!parsed) return [out stringByAppendingFormat:@"<pre>%@</pre></body></html>\n", vlad_escaped(markdown)];

    NSMutableArray<NSPresentationIntent *> *open = [NSMutableArray array];
    __block NSInteger column = 0;
    __block BOOL paragraphs = NO;
    // Closes the innermost blocks until "keep" are left.
    void (^close)(NSUInteger) = ^(NSUInteger keep) {
        while (open.count > keep) {
            NSPresentationIntent *p = open.lastObject;
            [open removeLastObject];
            if (p.intentKind == NSPresentationIntentKindTableHeaderRow || p.intentKind == NSPresentationIntentKindTableRow) {
                NSInteger columns = 0;
                for (NSPresentationIntent *up in open) if (up.intentKind == NSPresentationIntentKindTable) columns = up.columnCount;
                for (; column < columns; column++) [out appendString:@"<td></td>"];
            }
            NSString *tag = vlad_tag(p, open);
            if (tag) [out appendFormat:@"</%@>%@", tag, [@[@"th", @"td"] containsObject:tag] ? @"" : @"\n"];
        }
    };
    [parsed enumerateAttributesInRange:NSMakeRange(0, parsed.length) options:0
        usingBlock:^(NSDictionary<NSAttributedStringKey, id> *attributes, NSRange range, BOOL *stop) {
        NSMutableArray<NSPresentationIntent *> *chain = [NSMutableArray array];
        for (NSPresentationIntent *p = attributes[NSPresentationIntentAttributeName]; p; p = p.parentIntent) [chain insertObject:p atIndex:0];
        NSUInteger same = 0;
        while (same < open.count && same < chain.count && open[same].identity == chain[same].identity) same++;
        close(same);
        for (NSUInteger i = same; i < chain.count; i++) {
            NSPresentationIntent *p = chain[i];
            NSString *tag = vlad_tag(p, open);
            if (p.intentKind == NSPresentationIntentKindTableCell) {
                for (; column < p.column; column++) [out appendString:@"<td></td>"];
                column = p.column + 1;
            }
            if (p.intentKind == NSPresentationIntentKindTableHeaderRow || p.intentKind == NSPresentationIntentKindTableRow) column = 0;
            if (p.intentKind == NSPresentationIntentKindListItem) paragraphs = NO;
            if (p.intentKind == NSPresentationIntentKindParagraph && !tag) {
                if (paragraphs && open.lastObject.intentKind == NSPresentationIntentKindListItem) [out appendString:@"<br><br>"];
                paragraphs = YES;
            }
            if (p.intentKind == NSPresentationIntentKindThematicBreak) [out appendString:@"<hr>\n"];
            else if (p.intentKind == NSPresentationIntentKindOrderedList && i + 1 < chain.count && chain[i + 1].ordinal > 1) {
                [out appendFormat:@"<ol start=\"%ld\">", (long)chain[i + 1].ordinal];
            } else if (tag) [out appendFormat:@"<%@>", tag];
            [open addObject:p];
        }
        NSPresentationIntentKind inside = open.count ? open.lastObject.intentKind : (NSPresentationIntentKind)-1;
        if (inside == NSPresentationIntentKindThematicBreak) return;
        NSString *text = [parsed.string substringWithRange:range];
        NSInteger how = [attributes[NSInlinePresentationIntentAttributeName] integerValue];
        if (inside == NSPresentationIntentKindCodeBlock) {
            if ([text hasSuffix:@"\n"]) text = [text substringToIndex:text.length - 1];
            [out appendString:vlad_escaped(text)];
            return;
        }
        if (how & NSInlinePresentationIntentSoftBreak) { [out appendString:@"\n"]; return; }
        if (how & NSInlinePresentationIntentLineBreak) { [out appendString:@"<br>"]; return; }
        if (how & (NSInlinePresentationIntentInlineHTML | NSInlinePresentationIntentBlockHTML)) {
            // Shown as written, never run; comments are left out.
            if (![text hasPrefix:@"<!--"]) [out appendString:vlad_escaped(text)];
            return;
        }
        NSURL *picture = attributes[NSImageURLAttributeName];
        if (picture) {
            [out appendFormat:@"<img src=\"%@\" alt=\"%@\">", vlad_escaped(picture.relativeString), vlad_escaped(text)];
            return;
        }
        // A task of a list.
        if (chain.count >= 2 && chain[chain.count - 2].intentKind == NSPresentationIntentKindListItem) {
            if ([text hasPrefix:@"[ ] "]) text = [@"☐ " stringByAppendingString:[text substringFromIndex:4]];
            else if ([text hasPrefix:@"[x] "] || [text hasPrefix:@"[X] "]) text = [@"☑ " stringByAppendingString:[text substringFromIndex:4]];
        }
        NSString *said = vlad_escaped(text);
        if (how & NSInlinePresentationIntentCode) said = [NSString stringWithFormat:@"<code>%@</code>", said];
        if (how & NSInlinePresentationIntentStrikethrough) said = [NSString stringWithFormat:@"<del>%@</del>", said];
        if (how & NSInlinePresentationIntentEmphasized) said = [NSString stringWithFormat:@"<em>%@</em>", said];
        if (how & NSInlinePresentationIntentStronglyEmphasized) said = [NSString stringWithFormat:@"<strong>%@</strong>", said];
        NSURL *link = attributes[NSLinkAttributeName];
        if (link && ![link.scheme.lowercaseString isEqualToString:@"javascript"]) {
            said = [NSString stringWithFormat:@"<a href=\"%@\">%@</a>", vlad_escaped(link.absoluteString), said];
        }
        [out appendString:said];
    }];
    close(0);
    [out appendString:@"</body></html>\n"];
    return out;
}

// ---- formatted text to Markdown ----

// Only what would be read as a mark.
NSString *vlad_plain_md(NSString *s) {
    NSMutableString *out = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        BOOL mark = c == '\\' || c == '`' || c == '*' || c == '[' || c == ']' || c == '<';
        if (c == '_') {
            BOOL before = i && [NSCharacterSet.alphanumericCharacterSet characterIsMember:[s characterAtIndex:i - 1]];
            BOOL after = i + 1 < s.length && [NSCharacterSet.alphanumericCharacterSet characterIsMember:[s characterAtIndex:i + 1]];
            mark = !(before && after);
        }
        if (mark) [out appendString:@"\\"];
        [out appendFormat:@"%C", c];
    }
    return out;
}

// One paragraph with its bold, italics, code and links.
static NSString *vlad_inline_md(NSAttributedString *text, NSRange range, BOOL heading) {
    NSMutableString *out = [NSMutableString string];
    NSMutableString *held = [NSMutableString string];
    __block NSString *before = @"", *after = @"";
    void (^flush)(void) = ^{
        // Marks go against the words, not against the spaces around them.
        NSCharacterSet *blank = NSCharacterSet.whitespaceCharacterSet;
        NSString *words = [held stringByTrimmingCharactersInSet:blank];
        if (!words.length || !before.length) [out appendString:held];
        else {
            NSRange at = [held rangeOfString:words];
            [out appendFormat:@"%@%@%@%@%@", [held substringToIndex:at.location], before, words, after,
                [held substringFromIndex:NSMaxRange(at)]];
        }
        [held setString:@""];
    };
    [text enumerateAttributesInRange:range options:0 usingBlock:^(NSDictionary<NSAttributedStringKey, id> *a, NSRange r, BOOL *stop) {
        NSFont *font = a[NSFontAttributeName];
        NSFontDescriptorSymbolicTraits traits = font.fontDescriptor.symbolicTraits;
        BOOL code = (traits & NSFontDescriptorTraitMonoSpace) != 0;
        NSMutableString *open = [NSMutableString string], *shut = [NSMutableString string];
        void (^mark)(NSString *) = ^(NSString *m) { [open appendString:m]; [shut insertString:m atIndex:0]; };
        id link = a[NSLinkAttributeName];
        NSString *url = [link isKindOfClass:NSURL.class] ? [link absoluteString] : link;
        if (url.length) { [open appendString:@"["]; [shut setString:[NSString stringWithFormat:@"](%@)", url]]; }
        if ([a[NSStrikethroughStyleAttributeName] integerValue]) mark(@"~~");
        if ((traits & NSFontDescriptorTraitBold) && !heading) mark(@"**");
        if (traits & NSFontDescriptorTraitItalic) mark(@"*");
        if (code) mark(@"`");
        NSString *piece = [text.string substringWithRange:r];
        piece = [piece stringByReplacingOccurrencesOfString:@"\uFFFC" withString:@""];
        piece = code ? piece : vlad_plain_md(piece);
        piece = [piece stringByReplacingOccurrencesOfString:@"\u2028" withString:@"  \n"];
        if (![open isEqualToString:before] || ![shut isEqualToString:after]) {
            flush();
            before = [open copy];
            after = [shut copy];
        }
        [held appendString:piece];
    }];
    flush();
    return out;
}

static BOOL vlad_all_mono(NSAttributedString *text, NSRange range) {
    __block BOOL mono = range.length > 0;
    [text enumerateAttribute:NSFontAttributeName inRange:range options:0 usingBlock:^(NSFont *font, NSRange r, BOOL *stop) {
        if (!(font.fontDescriptor.symbolicTraits & NSFontDescriptorTraitMonoSpace)) mono = NO;
    }];
    return mono;
}

static NSString *vlad_markdown_of(NSAttributedString *text) {
    // The size most letters have is that of the body.
    NSCountedSet *sizes = [NSCountedSet set];
    [text enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, text.length) options:0
        usingBlock:^(NSFont *font, NSRange r, BOOL *stop) {
        NSNumber *size = @(round(font.pointSize ?: 12));
        for (NSUInteger i = 0; i < r.length && i < 2000; i += 8) [sizes addObject:size];
    }];
    double body = 12;
    NSUInteger most = 0;
    for (NSNumber *size in sizes) if ([sizes countForObject:size] > most) { most = [sizes countForObject:size]; body = size.doubleValue; }

    NSMutableString *out = [NSMutableString string];
    NSString *string = text.string;
    __block int last = 0;  // 0 nothing, 1 paragraph, 2 list, 3 code, 4 table
    NSMutableDictionary<NSNumber *, NSMutableArray *> *row = [NSMutableDictionary dictionary];
    __block NSTextTable *table = nil;
    __block NSInteger rowAt = -1, rows = 0;
    void (^line)(void) = ^{
        if (!row.count) return;
        [out appendString:@"|"];
        for (NSUInteger c = 0; c < table.numberOfColumns; c++) {
            [out appendFormat:@" %@ |", [row[@(c)] componentsJoinedByString:@" "] ?: @""];
        }
        [out appendString:@"\n"];
        if (!rows) {
            [out appendString:@"|"];
            for (NSUInteger c = 0; c < table.numberOfColumns; c++) [out appendString:@" --- |"];
            [out appendString:@"\n"];
        }
        rows++;
        [row removeAllObjects];
    };
    void (^start)(int) = ^(int kind) {
        if (last == 3 && kind != 3) [out appendString:@"```\n"];
        if (last == 4 && kind != 4) { line(); table = nil; }
        if (out.length && !(last == kind && kind != 1)) [out appendString:@"\n"];
        last = kind;
    };
    [string enumerateSubstringsInRange:NSMakeRange(0, string.length) options:NSStringEnumerationByParagraphs
        usingBlock:^(NSString *paragraph, NSRange range, NSRange enclosing, BOOL *stop) {
        NSDictionary *a = [text attributesAtIndex:MIN(range.location, text.length - 1) effectiveRange:NULL];
        NSParagraphStyle *style = a[NSParagraphStyleAttributeName];
        NSTextTableBlock *cell = nil;
        for (NSTextBlock *block in style.textBlocks) if ([block isKindOfClass:NSTextTableBlock.class]) cell = (NSTextTableBlock *)block;
        if (cell) {
            if (cell.table != table) { start(4); line(); table = cell.table; rowAt = cell.startingRow; rows = 0; }
            if (cell.startingRow != rowAt) { line(); rowAt = cell.startingRow; }
            NSNumber *column = @(cell.startingColumn);
            if (!row[column]) row[column] = [NSMutableArray array];
            NSString *words = [[vlad_inline_md(text, range, NO) stringByReplacingOccurrencesOfString:@"|" withString:@"\\|"]
                stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (words.length) [row[column] addObject:words];
            return;
        }
        NSRange body_range = range;
        if (style.textLists.count) {
            // The marker is in the text, between two tabs.
            NSRange first = [paragraph rangeOfString:@"\t"];
            if (first.location != NSNotFound) {
                NSRange second = [paragraph rangeOfString:@"\t" options:0
                    range:NSMakeRange(NSMaxRange(first), paragraph.length - NSMaxRange(first))];
                if (second.location != NSNotFound) {
                    body_range = NSMakeRange(range.location + NSMaxRange(second), range.length - NSMaxRange(second));
                }
            }
            NSString *format = style.textLists.lastObject.markerFormat;
            BOOL numbered = [format containsString:@"decimal"] || [format containsString:@"alpha"] || [format containsString:@"roman"];
            start(2);
            for (NSUInteger i = 1; i < style.textLists.count; i++) [out appendString:@"    "];
            [out appendFormat:@"%@ %@\n", numbered ? @"1." : @"-", vlad_inline_md(text, body_range, NO)];
            return;
        }
        // A list a Word document only spells out.
        NSRange spelled = [paragraph rangeOfString:@"^\\t*(([•◦▪‣⁃]\\t)|((\\d+|[a-z])[.)]\\t))" options:NSRegularExpressionSearch];
        if (spelled.location != NSNotFound) {
            NSString *marker = [paragraph substringWithRange:spelled];
            NSString *bare = [marker stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            start(2);
            for (NSUInteger i = 0; i + bare.length + 1 < marker.length; i++) [out appendString:@"    "];
            [out appendFormat:@"%@ %@\n", bare.length > 1 ? @"1." : @"-", vlad_inline_md(text,
                NSMakeRange(range.location + spelled.length, range.length - spelled.length), NO)];
            return;
        }
        if (![paragraph stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].length) {
            // Blank lines of code stay; elsewhere the writer adds its own.
            if (last == 3) [out appendString:@"\n"];
            return;
        }
        if (vlad_all_mono(text, range)) {
            BOOL fresh = last != 3;
            start(3);
            if (fresh) [out appendString:@"```\n"];
            [out appendFormat:@"%@\n", [paragraph stringByReplacingOccurrencesOfString:@"\u2028" withString:@"\n"]];
            return;
        }
        NSInteger level = style.headerLevel;
        NSFont *font = a[NSFontAttributeName];
        if (!level && (font.fontDescriptor.symbolicTraits & NSFontDescriptorTraitBold) && font.pointSize >= body * 1.15) {
            level = font.pointSize >= body * 1.8 ? 1 : font.pointSize >= body * 1.4 ? 2 : 3;
        }
        start(1);
        NSString *words = vlad_inline_md(text, range, level > 0);
        if (level) {
            [out appendFormat:@"%@ %@\n", [@"######" substringToIndex:MIN(level, 6)], words];
            return;
        }
        // A paragraph that begins like a mark would be read as one.
        NSRange mark = [words rangeOfString:@"^(#|>|-\\s|\\+\\s|\\d+[.)]\\s)" options:NSRegularExpressionSearch];
        if (mark.location == 0) {
            NSUInteger at = 0;
            while (at < words.length && [NSCharacterSet.decimalDigitCharacterSet characterIsMember:[words characterAtIndex:at]]) at++;
            words = [words stringByReplacingCharactersInRange:NSMakeRange(at, 0) withString:@"\\"];
        }
        [out appendFormat:@"%@\n", words];
    }];
    if (last == 3) [out appendString:@"```\n"];
    if (last == 4) line();
    return out;
}

// ---- pages ----

CGSize vlad_paper(NSString *region) {
    NSArray *letter = @[@"US", @"CA", @"MX", @"CL", @"CO", @"VE", @"PH", @"BZ", @"CR", @"GT", @"NI", @"PA", @"PR", @"SV"];
    return [letter containsObject:region ?: @""] ? CGSizeMake(612, 792) : CGSizeMake(595.28, 841.89);
}

// Lays the text out page after page, as it would print.
static NSString *vlad_print(VladJob *job, NSAttributedString *text, NSString *out) {
    CGSize paper = vlad_paper(NSLocale.currentLocale.countryCode);
    CGFloat margin = 71;
    NSSize area = NSMakeSize(paper.width - 2 * margin, paper.height - 2 * margin);
    NSMutableAttributedString *fit = [text mutableCopy];
    // A picture wider or taller than the page is made to fit.
    [fit enumerateAttribute:NSAttachmentAttributeName inRange:NSMakeRange(0, fit.length) options:0
        usingBlock:^(NSTextAttachment *attachment, NSRange r, BOOL *stop) {
        if (!attachment) return;
        NSData *data = attachment.fileWrapper.regularFileContents;
        NSImage *image = data ? [[NSImage alloc] initWithData:data] : attachment.image;
        NSSize size = image.size;
        if (size.width < 1 || size.height < 1) return;
        CGFloat k = MIN(1, MIN(area.width / size.width, (area.height - 4) / size.height));
        image.size = NSMakeSize(size.width * k, size.height * k);
        attachment.image = image;
        attachment.bounds = NSMakeRect(0, 0, image.size.width, image.size.height);
    }];
    CGRect box = CGRectMake(0, 0, paper.width, paper.height);
    NSMutableData *made = [NSMutableData data];
    CGDataConsumerRef into = CGDataConsumerCreateWithCFData((__bridge CFMutableDataRef)made);
    CGContextRef pdf = into ? CGPDFContextCreate(into, &box, NULL) : NULL;
    if (into) CGDataConsumerRelease(into);
    if (!pdf) return vlad_both(@"Couldn't create the PDF", @"No se pudo crear el PDF");
    __block NSString *why = nil;
    // Ink for light paper, whatever the system wears.
    [[NSAppearance appearanceNamed:NSAppearanceNameAqua] performAsCurrentDrawingAppearance:^{
        NSTextStorage *storage = [[NSTextStorage alloc] initWithAttributedString:fit];
        NSLayoutManager *layout = [NSLayoutManager new];
        layout.backgroundLayoutEnabled = NO;
        layout.allowsNonContiguousLayout = NO;
        [storage addLayoutManager:layout];
        NSUInteger laid = 0;
        for (int page = 0; !job.cancelled; page++) {
            @autoreleasepool {
                NSTextContainer *container = [[NSTextContainer alloc] initWithSize:area];
                container.lineFragmentPadding = 0;
                [layout addTextContainer:container];
                [layout ensureLayoutForTextContainer:container];
                NSRange glyphs = [layout glyphRangeForTextContainer:container];
                if (!glyphs.length && page) { if (laid < layout.numberOfGlyphs) why = vlad_both(@"Something doesn't fit on a page", @"Algo no cabe en una página"); break; }
                CGPDFContextBeginPage(pdf, NULL);
                CGContextSaveGState(pdf);
                CGContextTranslateCTM(pdf, 0, paper.height);
                CGContextScaleCTM(pdf, 1, -1);
                [NSGraphicsContext saveGraphicsState];
                NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:pdf flipped:YES];
                [layout drawBackgroundForGlyphRange:glyphs atPoint:NSMakePoint(margin, margin)];
                [layout drawGlyphsForGlyphRange:glyphs atPoint:NSMakePoint(margin, margin)];
                [NSGraphicsContext restoreGraphicsState];
                CGContextRestoreGState(pdf);
                // Links stay links.
                NSRange characters = [layout characterRangeForGlyphRange:glyphs actualGlyphRange:NULL];
                [storage enumerateAttribute:NSLinkAttributeName inRange:characters options:0 usingBlock:^(id link, NSRange r, BOOL *stop) {
                    NSURL *url = [link isKindOfClass:NSURL.class] ? link : link ? [NSURL URLWithString:link] : nil;
                    if (!url) return;
                    NSRange g = [layout glyphRangeForCharacterRange:r actualCharacterRange:NULL];
                    NSRect at = [layout boundingRectForGlyphRange:g inTextContainer:container];
                    CGPDFContextSetURLForRect(pdf, (__bridge CFURLRef)url,
                        CGRectMake(margin + at.origin.x, paper.height - margin - NSMaxY(at), at.size.width, at.size.height));
                }];
                CGPDFContextEndPage(pdf);
                laid = NSMaxRange(glyphs);
                [job report:0.3 + 0.7 * laid / MAX(layout.numberOfGlyphs, 1)];
                if (laid >= layout.numberOfGlyphs) break;
            }
        }
    }];
    CGPDFContextClose(pdf);
    CGContextRelease(pdf);
    return why || job.cancelled ? why : vlad_store(made, out);
}

// Word documents written by the system lose lists, links and tables. What they
// said goes into the words instead: the markers stay, an address follows its
// link and the cells of a row share a line.
static NSAttributedString *vlad_spelled_out(NSAttributedString *text) {
    NSMutableAttributedString *out = [text mutableCopy];
    NSMutableArray<NSArray *> *after = [NSMutableArray array];
    [text enumerateAttribute:NSLinkAttributeName inRange:NSMakeRange(0, text.length) options:0
        usingBlock:^(id link, NSRange r, BOOL *stop) {
        NSString *url = [link isKindOfClass:NSURL.class] ? [link absoluteString] : link;
        if (url.length && ![[text.string substringWithRange:r] containsString:url]) {
            [after addObject:@[@(NSMaxRange(r)), [NSString stringWithFormat:@" (%@)", url]]];
        }
    }];
    // From the end, so that what is ahead keeps its place.
    for (NSArray *one in after.reverseObjectEnumerator) {
        NSUInteger at = [one[0] unsignedIntegerValue];
        NSMutableDictionary *looks = [[out attributesAtIndex:at - 1 effectiveRange:NULL] mutableCopy];
        [looks removeObjectForKey:NSLinkAttributeName];
        [out insertAttributedString:[[NSAttributedString alloc] initWithString:one[1] attributes:looks] atIndex:at];
    }
    NSMutableArray<NSArray *> *paragraphs = [NSMutableArray array];
    [out.string enumerateSubstringsInRange:NSMakeRange(0, out.length) options:NSStringEnumerationByParagraphs
        usingBlock:^(NSString *paragraph, NSRange r, NSRange enclosing, BOOL *stop) {
        NSParagraphStyle *style = [out attribute:NSParagraphStyleAttributeName
            atIndex:MIN(r.location, out.length - 1) effectiveRange:NULL];
        [paragraphs addObject:@[[NSValue valueWithRange:r], [NSValue valueWithRange:enclosing],
            style ?: NSParagraphStyle.defaultParagraphStyle]];
    }];
    for (NSInteger i = (NSInteger)paragraphs.count - 1; i >= 0; i--) {
        NSRange r = [paragraphs[i][0] rangeValue], whole = [paragraphs[i][1] rangeValue];
        NSParagraphStyle *style = paragraphs[i][2];
        NSTextTableBlock *cell = (NSTextTableBlock *)style.textBlocks.lastObject;
        NSParagraphStyle *next = i + 1 < (NSInteger)paragraphs.count ? paragraphs[i + 1][2] : nil;
        NSTextTableBlock *beside = (NSTextTableBlock *)next.textBlocks.lastObject;
        if ([cell isKindOfClass:NSTextTableBlock.class] && [beside isKindOfClass:NSTextTableBlock.class]
                && cell.table == beside.table && cell.startingRow == beside.startingRow) {
            [out replaceCharactersInRange:NSMakeRange(NSMaxRange(r), NSMaxRange(whole) - NSMaxRange(r)) withString:@"\t"];
        }
        if (!style.textLists.count) continue;
        // Some readers leave the marker in the words and some do not. How deep in
        // a list is said by one tab for each level.
        NSMutableString *before = [NSMutableString string];
        for (NSUInteger deep = 1; deep < style.textLists.count; deep++) [before appendString:@"\t"];
        if (![[out.string substringWithRange:NSMakeRange(r.location, r.length)] hasPrefix:@"\t"]) {
            NSTextList *list = style.textLists.lastObject;
            NSString *marker = [list markerForItemNumber:[out itemNumberInTextList:list atIndex:r.location]];
            if (marker.length && [NSCharacterSet.alphanumericCharacterSet characterIsMember:[marker characterAtIndex:0]]
                    && ![marker hasSuffix:@"."] && ![marker hasSuffix:@")"]) marker = [marker stringByAppendingString:@"."];
            [before appendFormat:@"%@\t", marker];
        }
        if (before.length) [out replaceCharactersInRange:NSMakeRange(r.location, 0) withString:before];
    }
    [out enumerateAttribute:NSParagraphStyleAttributeName inRange:NSMakeRange(0, out.length) options:0
        usingBlock:^(NSParagraphStyle *style, NSRange r, BOOL *stop) {
        if (!style.textLists.count && !style.textBlocks.count) return;
        NSMutableParagraphStyle *bare = [style mutableCopy];
        bare.textLists = @[];
        bare.textBlocks = @[];
        [out addAttribute:NSParagraphStyleAttributeName value:bare range:r];
    }];
    [out.mutableString replaceOccurrencesOfString:@"\uFFFC" withString:@"" options:0 range:NSMakeRange(0, out.length)];
    return out;
}

// ---- documents ----

// A file that is not what its name says would be read as something else.
static BOOL vlad_looks_right(NSString *path, NSString *format) {
    if ([format isEqualToString:@"rtfd"]) {
        return [NSFileManager.defaultManager fileExistsAtPath:[path stringByAppendingPathComponent:@"TXT.rtf"]];
    }
    NSFileHandle *file = [NSFileHandle fileHandleForReadingAtPath:path];
    NSData *head = [file readDataOfLength:8];
    [file closeFile];
    BOOL (^starts)(const char *, size_t) = ^BOOL(const char *with, size_t n) {
        return head.length >= n && !memcmp(head.bytes, with, n);
    };
    if ([format isEqualToString:@"docx"] || [format isEqualToString:@"odt"]) return starts("PK\x03\x04", 4);
    if ([format isEqualToString:@"rtf"]) return starts("{\\rtf", 5);
    if ([format isEqualToString:@"doc"]) return starts("\xD0\xCF\x11\xE0", 4) || starts("{\\rtf", 5);
    if ([format isEqualToString:@"webarchive"]) return starts("bplist", 6) || starts("<?xml", 5);
    return YES;
}

static BOOL vlad_code(NSString *path) {
    return ![@[@"txt", @"log", @"md"] containsObject:vlad_format_of(path)];
}

// What textutil is given: the file itself, or a copy made ready for it.
static NSString *vlad_prepare(NSString *source, NSString *scratch, NSMutableArray *arguments, NSString **input) {
    NSString *format = vlad_format_of(source), *why = nil;
    VladKind kind = vlad_kind(source);
    *input = source;
    if (kind == VladMarkdown || [format isEqualToString:@"html"]) {
        NSData *data = vlad_bytes(source, &why);
        if (!data) return why;
        if (kind == VladMarkdown) {
            NSString *markdown = vlad_decode(data, NULL);
            if (!markdown) return vlad_both(@"It doesn't look like a text file", @"No parece un archivo de texto");
            NSString *html = vlad_markdown_html(markdown, source.lastPathComponent.stringByDeletingPathExtension);
            data = [html dataUsingEncoding:NSUTF8StringEncoding];
        }
        *input = [scratch stringByAppendingPathComponent:@"entrada.html"];
        [arguments addObjectsFromArray:@[@"-format", @"html"]];
        return vlad_clean_html(data, *input);
    }
    if (kind == VladPlain) {
        NSData *data = vlad_bytes(source, &why);
        if (!data) return why;
        NSString *encoding = nil;
        if (!vlad_decode(data, &encoding)) return vlad_both(@"It doesn't look like a text file", @"No parece un archivo de texto");
        [arguments addObjectsFromArray:@[@"-format", @"txt", @"-inputencoding", encoding,
            @"-font", vlad_code(source) ? @"Menlo" : @"Helvetica", @"-fontsize", vlad_code(source) ? @"11" : @"12"]];
        return nil;
    }
    if (!vlad_looks_right(source, format)) return vlad_both(@"The file is damaged or isn't what its name says", @"El archivo está dañado o no es lo que dice su nombre");
    [arguments addObjectsFromArray:@[@"-format", format]];
    return nil;
}

static NSString *vlad_textutil(VladJob *job, NSString *source, NSString *format, NSString *out, NSString *scratch) {
    NSMutableArray *arguments = [NSMutableArray arrayWithObjects:@"-convert", format, @"-noload", nil];
    NSString *input = nil;
    NSString *why = vlad_prepare(source, scratch, arguments, &input);
    if (why) return why;
    // A page of its own cannot carry the pictures beside it.
    if ([format isEqualToString:@"html"]) [arguments addObject:@"-nostore"];
    [arguments addObjectsFromArray:@[@"-output", out, @"--", input]];
    why = vlad_run(job, @"/usr/bin/textutil", arguments, scratch, TEXTUTIL_MOST);
    if (why) return [vlad_in(why, NO) isEqualToString:@"textutil couldn't convert it"] ? vlad_both(@"Couldn't read the document", @"No se pudo leer el documento") : why;
    // It can end well having written nothing.
    if (![NSFileManager.defaultManager fileExistsAtPath:out]) return vlad_both(@"Couldn't read the document", @"No se pudo leer el documento");
    return nil;
}

// The source as text with its looks, to make pages or Markdown of it.
static NSAttributedString *vlad_read(VladJob *job, NSString *source, NSString *scratch, NSString **why) {
    NSString *format = vlad_format_of(source);
    VladKind kind = vlad_kind(source);
    if (kind == VladPlain) {
        NSData *data = vlad_bytes(source, why);
        if (!data) return nil;
        NSString *text = vlad_decode(data, NULL);
        if (!text) { *why = vlad_both(@"It doesn't look like a text file", @"No parece un archivo de texto"); return nil; }
        text = [text stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
        NSFont *font = vlad_code(source) ? [NSFont fontWithName:@"Menlo" size:10] : [NSFont fontWithName:@"Helvetica" size:11.5];
        return [[NSAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: font}];
    }
    NSString *path = source;
    if (kind != VladRich) {
        path = [scratch stringByAppendingPathComponent:@"leido.rtfd"];
        *why = vlad_textutil(job, source, @"rtfd", path, scratch);
        if (*why) return nil;
        format = @"rtfd";
    } else if (!vlad_looks_right(source, format)) {
        *why = vlad_both(@"The file is damaged or isn't what its name says", @"El archivo está dañado o no es lo que dice su nombre");
        return nil;
    }
    NSError *error = nil;
    NSAttributedString *text = [[NSAttributedString alloc] initWithURL:[NSURL fileURLWithPath:path]
        options:@{NSDocumentTypeDocumentOption: [format isEqualToString:@"rtfd"] ? NSRTFDTextDocumentType : NSRTFTextDocumentType}
        documentAttributes:nil error:&error];
    if (!text) *why = vlad_why(error, vlad_both(@"Couldn't read the document", @"No se pudo leer el documento"));
    return text;
}

NSString *vlad_document(VladJob *job, NSString *source, NSString *format, NSString *out, NSString *scratch) {
    VladKind kind = vlad_kind(source);
    NSError *error = nil;
    if ([format isEqualToString:@"pdf"] || [format isEqualToString:@"md"]) {
        NSString *why = nil;
        // Plain text is already Markdown.
        if (kind == VladPlain && [format isEqualToString:@"md"]) {
            NSData *data = vlad_bytes(source, &why);
            if (!data) return why;
            NSString *text = vlad_decode(data, NULL);
            if (!text) return vlad_both(@"It doesn't look like a text file", @"No parece un archivo de texto");
            return [text writeToFile:out atomically:NO encoding:NSUTF8StringEncoding error:&error] ? nil
                : vlad_why(error, vlad_both(@"Couldn't save", @"No se pudo guardar"));
        }
        NSAttributedString *text = vlad_read(job, source, scratch, &why);
        if (!text) return why;
        [job report:0.3];
        if ([format isEqualToString:@"pdf"]) return vlad_print(job, text, out);
        NSString *markdown = text.length ? vlad_markdown_of(text) : @"";
        return [markdown writeToFile:out atomically:NO encoding:NSUTF8StringEncoding error:&error] ? nil
            : vlad_why(error, vlad_both(@"Couldn't save", @"No se pudo guardar"));
    }
    // HTML from Markdown keeps its headings and lists as they are.
    if (kind == VladMarkdown && [format isEqualToString:@"html"]) {
        NSString *why = nil;
        NSData *data = vlad_bytes(source, &why);
        if (!data) return why;
        NSString *markdown = vlad_decode(data, NULL);
        if (!markdown) return vlad_both(@"It doesn't look like a text file", @"No parece un archivo de texto");
        NSString *html = vlad_markdown_html(markdown, source.lastPathComponent.stringByDeletingPathExtension);
        return [html writeToFile:out atomically:NO encoding:NSUTF8StringEncoding error:&error] ? nil
            : vlad_why(error, vlad_both(@"Couldn't save", @"No se pudo guardar"));
    }
    // textutil ends well on a full disk having cut a docx or an odt short.
    if ([@[@"docx", @"doc", @"odt"] containsObject:format]) {
        NSString *why = nil;
        NSAttributedString *text = vlad_read(job, source, scratch, &why);
        if (!text) return why;
        [job report:0.6];
        if (![format isEqualToString:@"odt"] && kind != VladPlain) text = vlad_spelled_out(text);
        NSDictionary *types = @{@"docx": NSOfficeOpenXMLTextDocumentType, @"doc": NSDocFormatTextDocumentType,
            @"odt": NSOpenDocumentTextDocumentType};
        NSData *data = [text dataFromRange:NSMakeRange(0, text.length)
            documentAttributes:@{NSDocumentTypeDocumentAttribute: types[format]} error:&error];
        return data ? vlad_store(data, out) : vlad_why(error, vlad_both(@"Couldn't save", @"No se pudo guardar"));
    }
    NSString *why = vlad_textutil(job, source, format, out, scratch);
    if (why) return why;
    // What textutil leaves where a picture was.
    if ([format isEqualToString:@"txt"] || [format isEqualToString:@"html"]) {
        NSString *made = [NSString stringWithContentsOfFile:out encoding:NSUTF8StringEncoding error:nil];
        if (made) {
            made = [format isEqualToString:@"html"] ? vlad_no_pictures(made)
                : [made stringByReplacingOccurrencesOfString:@"\uFFFC" withString:@""];
            if (![made writeToFile:out atomically:NO encoding:NSUTF8StringEncoding error:&error]) {
                return vlad_why(error, vlad_both(@"Couldn't save", @"No se pudo guardar"));
            }
        }
    }
    return nil;
}

// ---- PDF ----

// A page as an image, or nil and why.
static NSData *vlad_page_data(PDFPage *page, BOOL png, NSString **why) {
    CGRect box = [page boundsForBox:kPDFDisplayBoxCropBox];
    BOOL side = (page.rotation / 90) % 2 != 0;
    CGFloat w = side ? box.size.height : box.size.width, h = side ? box.size.width : box.size.height;
    // Twice a point for each pixel, or less for a poster.
    CGFloat k = MIN(2, 8192 / MAX(MAX(w, h), 1));
    size_t wide = MAX(1, round(w * k)), high = MAX(1, round(h * k));
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef to = CGBitmapContextCreate(NULL, wide, high, 8, 0, space, (CGBitmapInfo)kCGImageAlphaNoneSkipLast);
    CGColorSpaceRelease(space);
    if (!to) {
        *why = vlad_both(@"The page is too large", @"La página es demasiado grande");
        return nil;
    }
    CGContextSetRGBFillColor(to, 1, 1, 1, 1);
    CGContextFillRect(to, CGRectMake(0, 0, wide, high));
    CGContextScaleCTM(to, k, k);
    [page drawWithBox:kPDFDisplayBoxCropBox toContext:to];
    CGImageRef image = CGBitmapContextCreateImage(to);
    CGContextRelease(to);
    NSMutableData *made = [NSMutableData data];
    CGImageDestinationRef file = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)made,
        png ? CFSTR("public.png") : CFSTR("public.jpeg"), 1, NULL);
    BOOL done = NO;
    if (file && image) {
        CGImageDestinationAddImage(file, image, (__bridge CFDictionaryRef)@{(id)kCGImagePropertyDPIWidth: @(72 * k),
            (id)kCGImagePropertyDPIHeight: @(72 * k), (id)kCGImageDestinationLossyCompressionQuality: @0.92});
        done = CGImageDestinationFinalize(file);
    }
    if (file) CFRelease(file);
    if (image) CGImageRelease(image);
    if (!done) *why = vlad_both(@"Couldn't save the image", @"No se pudo guardar la imagen");
    return done ? made : nil;
}

static NSString *vlad_page_image(PDFPage *page, BOOL png, NSString *out) {
    NSString *why = nil;
    NSData *made = vlad_page_data(page, png, &why);
    return made ? vlad_store(made, out) : why;
}

// A slide of the size of the first page for each one, as an image.
static NSString *vlad_pdf_slides(VladJob *job, PDFDocument *pdf, NSString *out) {
    CGSize (^size)(PDFPage *) = ^(PDFPage *page) {
        CGSize s = [page boundsForBox:kPDFDisplayBoxCropBox].size;
        return (page.rotation / 90) % 2 ? CGSizeMake(s.height, s.width) : s;
    };
    VladDeck *deck = [VladDeck to:out size:size([pdf pageAtIndex:0])];
    NSString *why = nil;
    for (NSUInteger i = 0; i < pdf.pageCount && !why; i++) {
        @autoreleasepool {
            if (job.cancelled) return vlad_both(@"Canceled", @"Cancelado");
            PDFPage *page = [pdf pageAtIndex:i];
            NSData *picture = vlad_page_data(page, NO, &why);
            if (picture) [deck add:picture png:NO size:size(page) named:[NSString stringWithFormat:vlad_say(@"Page %lu", @"Página %lu"), i + 1]];
            [job report:(i + 1.0) / pdf.pageCount];
        }
    }
    NSString *unsaved = [deck finish];
    return why ?: unsaved;
}

// Nil, and why, if its pages cannot be read.
static PDFDocument *vlad_pdf(NSString *source, NSString **why) {
    PDFDocument *pdf = [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:source]];
    *why = !pdf ? vlad_both(@"The PDF is damaged", @"El PDF está dañado")
        : pdf.isLocked ? vlad_both(@"The PDF is password-protected", @"El PDF tiene contraseña")
        : !pdf.pageCount ? vlad_both(@"The PDF has no pages", @"El PDF no tiene páginas") : nil;
    return *why ? nil : pdf;
}

NSString *vlad_join_pdfs(VladJob *job, NSArray<NSString *> *sources, NSString *out) {
    PDFDocument *all = [PDFDocument new];
    // A page needs the document it comes from until all is written.
    NSMutableArray<PDFDocument *> *kept = [NSMutableArray array];
    for (NSUInteger i = 0; i < sources.count; i++) {
        @autoreleasepool {
            if (job.cancelled) return vlad_both(@"Canceled", @"Cancelado");
            NSString *why = nil;
            PDFDocument *pdf = vlad_pdf(sources[i], &why);
            if (!pdf) return vlad_about(sources[i].lastPathComponent, why);
            [kept addObject:pdf];
            for (NSUInteger p = 0; p < pdf.pageCount; p++) {
                PDFPage *page = [[pdf pageAtIndex:p] copy];
                if (!page) return vlad_about(sources[i].lastPathComponent, vlad_both(@"The PDF is damaged", @"El PDF está dañado"));
                [all insertPage:page atIndex:all.pageCount];
            }
            [job report:0.8 * (i + 1) / sources.count];
        }
    }
    NSData *made = [all dataRepresentation];
    return made ? vlad_store(made, out) : vlad_both(@"Couldn't create the PDF", @"No se pudo crear el PDF");
}

NSString *vlad_each_page(VladJob *job, NSString *source, NSString *format, NSString *out, NSUInteger count,
    NSString *(^draw)(NSUInteger page, NSString *to)) {
    NSError *error = nil;
    NSString *folder = [out.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"paginas"];
    if (count > 1 && ![NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:NO
            attributes:nil error:&error]) return vlad_why(error, vlad_both(@"Couldn't create the folder", @"No se pudo crear la carpeta"));
    NSString *name = source.lastPathComponent.stringByDeletingPathExtension;
    if (name.length > 60) name = [name substringWithRange:[name rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 60)]];
    NSString *why = nil;
    for (NSUInteger i = 0; i < count && !why && !job.cancelled; i++) {
        @autoreleasepool {
            NSString *to = count == 1 ? out : [folder stringByAppendingPathComponent:
                [NSString stringWithFormat:@"%@ - %0*lu.%@", name, count > 999 ? 4 : 3, i + 1, format]];
            why = draw(i, to);
            [job report:(i + 1.0) / count];
        }
    }
    return why;
}

NSString *vlad_from_pdf(VladJob *job, NSString *source, NSString *format, NSString *out) {
    NSString *unread = nil;
    PDFDocument *pdf = vlad_pdf(source, &unread);
    if (!pdf) return unread;
    NSUInteger count = pdf.pageCount;
    NSError *error = nil;
    if ([format isEqualToString:@"pptx"]) return vlad_pdf_slides(job, pdf, out);
    if ([format isEqualToString:@"png"] || [format isEqualToString:@"jpg"]) {
        BOOL png = [format isEqualToString:@"png"];
        return vlad_each_page(job, source, format, out, count, ^(NSUInteger i, NSString *to) {
            return vlad_page_image([pdf pageAtIndex:i], png, to);
        });
    }
    NSMutableArray<NSString *> *pages = [NSMutableArray array];
    BOOL words = NO;
    for (NSUInteger i = 0; i < count && !job.cancelled; i++) {
        @autoreleasepool {
            NSString *text = [pdf pageAtIndex:i].string ?: @"";
            words = words || [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length;
            [pages addObject:text];
            [job report:0.8 * (i + 1) / count];
        }
    }
    if (job.cancelled) return vlad_both(@"Canceled", @"Cancelado");
    if (!words) return vlad_both(@"The PDF has no text: it looks scanned", @"El PDF no tiene texto: parece escaneado");
    if ([format isEqualToString:@"txt"]) {
        return [[pages componentsJoinedByString:@"\n\n"] writeToFile:out atomically:NO encoding:NSUTF8StringEncoding error:&error]
            ? nil : vlad_why(error, vlad_both(@"Couldn't save", @"No se pudo guardar"));
    }
    NSAttributedString *text = [[NSAttributedString alloc] initWithString:[pages componentsJoinedByString:@"\n\f"]
        attributes:@{NSFontAttributeName: [NSFont fontWithName:@"Helvetica" size:11]}];
    NSData *data = [text dataFromRange:NSMakeRange(0, text.length) documentAttributes:@{NSDocumentTypeDocumentAttribute:
        [format isEqualToString:@"docx"] ? NSOfficeOpenXMLTextDocumentType : NSRTFTextDocumentType} error:&error];
    return data ? vlad_store(data, out) : vlad_why(error, vlad_both(@"Couldn't save", @"No se pudo guardar"));
}
