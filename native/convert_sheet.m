// Excel workbooks: the cells of each sheet, and a workbook of one sheet from a
// table. Only what the cells say: no formulas, formatting or charts.
#import <Foundation/Foundation.h>
#include <math.h>

#import "convert.h"
#import "zip.h"

/// What Excel itself holds at most.
static const NSUInteger MOST_ROWS = 1048576, MOST_COLUMNS = 16384, MOST_TEXT = 32767;

// ---- dates ----

// How a number is meant to be seen.
enum { VLAD_NUMBER = 0, VLAD_DAY = 1, VLAD_TIME = 2, VLAD_ELAPSED = 4 };

static int vlad_seen_as(NSInteger format, NSString *code) {
    if (!code) {
        if ((format >= 14 && format <= 17) || (format >= 27 && format <= 31) || format == 36 || (format >= 50 && format <= 58)) return VLAD_DAY;
        if (format == 22) return VLAD_DAY | VLAD_TIME;
        if ((format >= 18 && format <= 21) || (format >= 32 && format <= 35) || format == 45 || format == 47) return VLAD_TIME;
        return format == 46 ? VLAD_ELAPSED : VLAD_NUMBER;
    }
    // Only its letters count: not what is quoted, nor a colour or a language.
    int seen = VLAD_NUMBER;
    BOOL months = NO;
    code = code.lowercaseString;
    for (NSUInteger i = 0; i < code.length; i++) {
        unichar c = [code characterAtIndex:i];
        if (c == ';') break;
        if (c == '\\' || c == '_' || c == '*') { i++; continue; }
        if (c == '"' || c == '[') {
            NSRange rest = NSMakeRange(i + 1, code.length - i - 1);
            NSRange end = [code rangeOfString:c == '"' ? @"\"" : @"]" options:0 range:rest];
            if (!end.length) break;
            NSString *inside = [code substringWithRange:NSMakeRange(i + 1, end.location - i - 1)];
            if (c == '[' && inside.length && ![inside stringByTrimmingCharactersInSet:
                    [NSCharacterSet characterSetWithCharactersInString:@"hms"]].length) return VLAD_ELAPSED;
            i = end.location;
            continue;
        }
        if (c == 'y' || c == 'd') seen |= VLAD_DAY;
        if (c == 'h' || c == 's') seen |= VLAD_TIME;
        if (c == 'm') months = YES;
    }
    return seen || !months ? seen : VLAD_DAY;
}

// The day "n" after 1 January 1970, as 2026-12-23.
static NSString *vlad_day(long long n) {
    long long z = n + 719468, era = (z >= 0 ? z : z - 146096) / 146097, doe = z - era * 146097;
    long long yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365, doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    long long mp = (5 * doy + 2) / 153, month = mp < 10 ? mp + 3 : mp - 9;
    return [NSString stringWithFormat:@"%04lld-%02lld-%02lld", yoe + era * 400 + (month <= 2), month, doy - (153 * mp + 2) / 5 + 1];
}

static NSString *vlad_dated(double value, int seen, BOOL from_1904) {
    long long seconds = llround(value * 86400);
    if (seen == VLAD_ELAPSED) {
        return [NSString stringWithFormat:@"%lld:%02lld:%02lld", seconds / 3600, seconds / 60 % 60, seconds % 60];
    }
    long long days = seconds / 86400, left = seconds % 86400;
    // Excel counts a 29 February 1900 that never was.
    NSString *day = vlad_day(days + (from_1904 ? -24107 : days < 60 ? -25568 : -25569));
    NSString *time = [NSString stringWithFormat:@"%02lld:%02lld:%02lld", left / 3600, left / 60 % 60, left % 60];
    return seen == VLAD_TIME ? (days ? [NSString stringWithFormat:@"%@ %@", day, time] : time)
        : left ? [NSString stringWithFormat:@"%@ %@", day, time] : day;
}

// A number as Excel would say it: 0.1, not the 0.10000000000000001 it keeps.
static NSString *vlad_number(NSString *text) {
    NSUInteger digits = 0;
    for (NSUInteger i = 0; i < text.length; i++) digits += [text characterAtIndex:i] >= '0' && [text characterAtIndex:i] <= '9';
    if (digits <= 15 && [text rangeOfString:@"e" options:NSCaseInsensitiveSearch].location == NSNotFound) return text;
    char *end = NULL;
    double value = strtod(text.UTF8String, &end);
    return end && !*end && isfinite(value) ? [NSString stringWithFormat:@"%.15g", value] : text;
}

// ---- reading ----

@interface VladBookSheet : NSObject
@property(copy) NSString *name, *part;
@end
@implementation VladBookSheet
@end

// Its sheets, in order, and whether its days count from 1904. Not the ones that
// are only a chart.
static NSArray<VladBookSheet *> *vlad_sheets(VladZip *zip, NSString *book, BOOL *from_1904) {
    NSDictionary *parts = vlad_rels(zip, book, @"/worksheet");
    NSMutableArray *all = [NSMutableArray array];
    __block BOOL late = NO;
    BOOL read = book && vlad_xml(nil, [zip read:book], ^(NSString *name, NSDictionary *a) {
        if ([name isEqualToString:@"workbookPr"]) late = [@[@"1", @"true"] containsObject:a[@"date1904"] ?: @""];
        NSString *part = [name isEqualToString:@"sheet"] ? parts[vlad_rel_id(a) ?: @""] : nil;
        if (!part) return;
        VladBookSheet *sheet = [VladBookSheet new];
        sheet.name = a[@"name"] ?: @"";
        sheet.part = part;
        [all addObject:sheet];
    }, nil);
    if (from_1904) *from_1904 = late;
    return read ? all : nil;
}

NSUInteger vlad_sheet_count(NSString *source) {
    VladZip *zip = [VladZip open:source];
    return zip ? vlad_sheets(zip, vlad_main_part(zip), NULL).count : 0;
}

// The texts cells share, without how they are read aloud in Japanese.
static NSArray<NSString *> *vlad_shared(VladJob *job, VladZip *zip, NSString *book, BOOL *right) {
    NSString *part = vlad_rels(zip, book, @"/sharedStrings").allValues.firstObject;
    NSMutableArray *all = [NSMutableArray array];
    if (!part) return all;
    NSMutableString *one = [NSMutableString string];
    __block int aside = 0;
    *right = vlad_xml(job, [zip read:part], ^(NSString *name, NSDictionary *a) {
        if ([name isEqualToString:@"si"]) [one setString:@""];
        if ([name isEqualToString:@"rPh"]) aside++;
    }, ^(NSString *name, NSString *text) {
        if ([name isEqualToString:@"rPh"]) aside--;
        else if ([name isEqualToString:@"t"] && !aside) [one appendString:text];
        else if ([name isEqualToString:@"si"]) [all addObject:[one copy]];
    });
    return all;
}

// How each style shows a number.
static NSArray<NSNumber *> *vlad_styles(VladZip *zip, NSString *book) {
    NSString *part = vlad_rels(zip, book, @"/styles").allValues.firstObject;
    NSMutableArray *all = [NSMutableArray array];
    NSMutableDictionary<NSNumber *, NSString *> *codes = [NSMutableDictionary dictionary];
    __block BOOL inside = NO;
    if (part) vlad_xml(nil, [zip read:part], ^(NSString *name, NSDictionary *a) {
        if ([name isEqualToString:@"numFmt"]) codes[@([a[@"numFmtId"] integerValue])] = a[@"formatCode"];
        else if ([name isEqualToString:@"cellXfs"]) inside = YES;
        else if (inside && [name isEqualToString:@"xf"]) {
            NSInteger format = [a[@"numFmtId"] integerValue];
            [all addObject:@(vlad_seen_as(format, codes[@(format)]))];
        }
    }, ^(NSString *name, NSString *text) {
        if ([name isEqualToString:@"cellXfs"]) inside = NO;
    });
    return all;
}

// The column of "BC12", from 0; or NSNotFound.
static NSUInteger vlad_column(NSString *at) {
    NSUInteger n = 0, i = 0;
    for (; i < at.length; i++) {
        unichar c = [at characterAtIndex:i] & ~0x20;
        if (c < 'A' || c > 'Z') break;
        n = n * 26 + (c - 'A' + 1);
        if (n > MOST_COLUMNS) return NSNotFound;
    }
    return n ? n - 1 : NSNotFound;
}

NSString *vlad_each_sheet(VladJob *job, NSString *source, NSString *(^take)(NSString *name, NSMutableArray<NSArray<NSString *> *> *rows)) {
    VladZip *zip = [VladZip open:source];
    if (!zip) return vlad_unopened(source);
    NSString *book = vlad_main_part(zip), *damaged = vlad_both(@"The spreadsheet is damaged", @"La planilla está dañada");
    BOOL from_1904 = NO, right = YES;
    NSArray<VladBookSheet *> *sheets = vlad_sheets(zip, book, &from_1904);
    if (!sheets.count) return damaged;
    NSArray<NSString *> *shared = vlad_shared(job, zip, book, &right);
    if (job.cancelled) return vlad_both(@"Canceled", @"Cancelado");
    if (!right) return damaged;
    NSArray<NSNumber *> *styles = vlad_styles(zip, book);
    BOOL any = NO;
    for (NSUInteger i = 0; i < sheets.count; i++) {
        @autoreleasepool {
            NSMutableArray *rows = [NSMutableArray array];
            __block NSMutableArray *row = nil;
            __block NSUInteger column = 0, widest = 0;
            __block NSString *type = nil, *value = nil;
            __block NSInteger style = 0;
            __block int aside = 0;
            NSMutableString *said = [NSMutableString string];
            BOOL read = vlad_xml(job, [zip read:sheets[i].part], ^(NSString *name, NSDictionary *a) {
                if ([name isEqualToString:@"row"]) {
                    row = [NSMutableArray array];
                    column = 0;
                } else if ([name isEqualToString:@"c"]) {
                    // Without its place, it goes after the one before.
                    NSUInteger at = a[@"r"] ? vlad_column(a[@"r"]) : NSNotFound;
                    if (at != NSNotFound) column = at;
                    type = a[@"t"];
                    style = [a[@"s"] integerValue];
                    value = nil;
                    [said setString:@""];
                } else if ([name isEqualToString:@"rPh"]) aside++;
            }, ^(NSString *name, NSString *text) {
                if ([name isEqualToString:@"v"]) value = [text copy];
                else if ([name isEqualToString:@"t"] && !aside) [said appendString:text];
                else if ([name isEqualToString:@"rPh"]) aside--;
                else if ([name isEqualToString:@"c"]) {
                    NSString *cell = value ?: @"";
                    if ([type isEqualToString:@"s"]) {
                        NSInteger n = value.integerValue;
                        cell = value.length && n >= 0 && (NSUInteger)n < shared.count ? shared[n] : @"";
                    } else if ([type isEqualToString:@"inlineStr"]) cell = [said copy];
                    else if ([type isEqualToString:@"b"]) cell = value.boolValue ? @"TRUE" : @"FALSE";
                    else if (value.length && (!type || [type isEqualToString:@"n"])) {
                        int seen = style >= 0 && (NSUInteger)style < styles.count ? styles[style].intValue : VLAD_NUMBER;
                        double number = value.doubleValue;
                        cell = seen && number >= 0 && number < 2958466 ? vlad_dated(number, seen, from_1904) : vlad_number(value);
                    }
                    if (cell.length && column < MOST_COLUMNS) {
                        while (row.count < column) [row addObject:@""];
                        if (row.count == column) [row addObject:cell];
                        else row[column] = cell;
                    }
                    column++;
                } else if ([name isEqualToString:@"row"]) {
                    // One with nothing says nothing.
                    if (row.count) [rows addObject:row];
                    widest = MAX(widest, row.count);
                    row = nil;
                }
            });
            if (job.cancelled) return vlad_both(@"Canceled", @"Cancelado");
            if (!read) return damaged;
            // Every row as long as the longest, unless a lone cell far away makes that absurd.
            if (rows.count * widest < 20000000) for (NSMutableArray *r in rows) while (r.count < widest) [r addObject:@""];
            if (rows.count) {
                any = YES;
                NSString *why = take(sheets[i].name, rows);
                if (why) return why;
            }
            [job report:(i + 1.0) / sheets.count];
        }
    }
    return any ? nil : vlad_both(@"The spreadsheet is empty", @"La planilla está vacía");
}

// ---- writing ----

// What is a number however it is read. Not 007, nor 1,5, nor a number so long
// that Excel would round it or show it as 1.2E+12: those stay as they are written.
static BOOL vlad_is_number(NSString *s) {
    NSUInteger n = s.length, i = 0, whole = 0, part = 0;
    if (!n || n > 17) return NO;
    if ([s characterAtIndex:0] == '-') i++;
    NSUInteger first = i;
    for (; i < n && [s characterAtIndex:i] >= '0' && [s characterAtIndex:i] <= '9'; i++) whole++;
    if (!whole || whole > 11 || (whole > 1 && [s characterAtIndex:first] == '0')) return NO;
    if (i < n && [s characterAtIndex:i] == '.') {
        for (i++; i < n && [s characterAtIndex:i] >= '0' && [s characterAtIndex:i] <= '9'; i++) part++;
        if (!part) return NO;
    }
    return i == n && whole + part <= 15;
}

static NSString *vlad_column_name(NSUInteger column) {
    NSString *name = @"";
    for (NSUInteger n = column + 1; n; n = (n - 1) / 26) name = [NSString stringWithFormat:@"%C%@", (unichar)('A' + (n - 1) % 26), name];
    return name;
}

#define XML_HEAD @"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
#define MAIN @"http://schemas.openxmlformats.org/spreadsheetml/2006/main"
#define RELS @"http://schemas.openxmlformats.org/officeDocument/2006/relationships"
#define PACKAGE @"http://schemas.openxmlformats.org/package/2006/"

NSString *vlad_write_book(VladJob *job, NSString *name, NSArray<NSArray<NSString *> *> *rows, NSString *out) {
    NSString *large = vlad_both(@"The table is too large for Excel", @"La tabla es demasiado grande para Excel");
    if (rows.count > MOST_ROWS) return large;
    NSMutableData *sheet = [NSMutableData data];
    void (^say)(NSString *) = ^(NSString *s) { [sheet appendData:[s dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES]]; };
    say(XML_HEAD @"<worksheet xmlns=\"" MAIN @"\"><sheetData>");
    NSMutableArray<NSString *> *columns = [NSMutableArray array];
    for (NSUInteger r = 0; r < rows.count; r++) {
        @autoreleasepool {
            if (job.cancelled) return vlad_both(@"Canceled", @"Cancelado");
            NSArray<NSString *> *row = rows[r];
            if (row.count > MOST_COLUMNS) return large;
            while (columns.count < row.count) [columns addObject:vlad_column_name(columns.count)];
            NSMutableString *line = [NSMutableString stringWithFormat:@"<row r=\"%lu\">", r + 1];
            for (NSUInteger c = 0; c < row.count; c++) {
                NSString *cell = row[c];
                if (!cell.length) continue;
                if (cell.length > MOST_TEXT) return vlad_both(@"A cell is too long for Excel", @"Una celda es demasiado larga para Excel");
                if (vlad_is_number(cell)) [line appendFormat:@"<c r=\"%@%lu\"><v>%@</v></c>", columns[c], r + 1, cell];
                else [line appendFormat:@"<c r=\"%@%lu\" t=\"inlineStr\"><is><t xml:space=\"preserve\">%@</t></is></c>", columns[c], r + 1, vlad_xml_safe(cell)];
            }
            [line appendString:@"</row>"];
            say(line);
            [job report:0.5 + 0.4 * (r + 1) / rows.count];
        }
    }
    say(@"</sheetData></worksheet>");
    // What the name of a sheet cannot hold.
    NSString *title = [[name componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"[]:*?/\\'"]] componentsJoinedByString:@" "];
    if (title.length > 31) title = [title substringWithRange:[title rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 28)]];
    title = [vlad_xml_safe(title) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!title.length || [title caseInsensitiveCompare:@"History"] == NSOrderedSame) title = vlad_say(@"Sheet 1", @"Hoja 1");

    VladZipOut *zip = [VladZipOut to:out];
    [zip add:@"[Content_Types].xml" text:XML_HEAD @"<Types xmlns=\"" PACKAGE @"content-types\">"
        "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
        "<Default Extension=\"xml\" ContentType=\"application/xml\"/>"
        "<Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/>"
        "<Override PartName=\"/xl/worksheets/sheet1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        "<Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/></Types>"];
    [zip add:@"_rels/.rels" text:XML_HEAD @"<Relationships xmlns=\"" PACKAGE @"relationships\">"
        "<Relationship Id=\"rId1\" Type=\"" RELS @"/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>"];
    [zip add:@"xl/workbook.xml" text:[NSString stringWithFormat:XML_HEAD @"<workbook xmlns=\"" MAIN @"\" xmlns:r=\"" RELS @"\">"
        "<sheets><sheet name=\"%@\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>", title]];
    [zip add:@"xl/_rels/workbook.xml.rels" text:XML_HEAD @"<Relationships xmlns=\"" PACKAGE @"relationships\">"
        "<Relationship Id=\"rId1\" Type=\"" RELS @"/worksheet\" Target=\"worksheets/sheet1.xml\"/>"
        "<Relationship Id=\"rId2\" Type=\"" RELS @"/styles\" Target=\"styles.xml\"/></Relationships>"];
    [zip add:@"xl/styles.xml" text:XML_HEAD @"<styleSheet xmlns=\"" MAIN @"\">"
        "<fonts count=\"1\"><font><sz val=\"12\"/><name val=\"Calibri\"/><family val=\"2\"/></font></fonts>"
        "<fills count=\"2\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill></fills>"
        "<borders count=\"1\"><border><left/><right/><top/><bottom/><diagonal/></border></borders>"
        "<cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs>"
        "<cellXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\" xfId=\"0\"/></cellXfs>"
        "<cellStyles count=\"1\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/></cellStyles></styleSheet>"];
    [zip add:@"xl/worksheets/sheet1.xml" data:sheet];
    return [zip finish];
}
