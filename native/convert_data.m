// Tables: CSV, TSV and JSON to one another and to an HTML table. Read here by
// hand so that the order of the columns and the digits of the numbers stay.
#import <Foundation/Foundation.h>

#import "convert.h"

static const unsigned long long MOST_BYTES = 50 * 1024 * 1024;

@interface VladTable : NSObject
/// Nil when the rows have no names, as in a list of lists.
@property NSArray<NSString *> *names;
@property NSMutableArray<NSArray<NSString *> *> *rows;
@end
@implementation VladTable
@end

// ---- CSV ----

// The mark most used in the first line, outside quotes.
static unichar vlad_delimiter(NSString *s) {
    NSUInteger commas = 0, semicolons = 0, tabs = 0;
    BOOL quoted = NO;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c == '"') quoted = !quoted;
        else if (quoted) continue;
        else if (c == '\n' || c == '\r') break;
        else if (c == ',') commas++;
        else if (c == ';') semicolons++;
        else if (c == '\t') tabs++;
    }
    return semicolons > commas && semicolons >= tabs ? ';' : tabs > commas ? '\t' : ',';
}

// Rows of fields. Nil if a quote is never closed.
static NSMutableArray<NSArray<NSString *> *> *vlad_rows(VladJob *job, NSString *text, unichar mark) {
    NSUInteger n = text.length;
    unichar *s = malloc((n + 1) * sizeof *s);
    if (!s) return nil;
    [text getCharacters:s range:NSMakeRange(0, n)];
    NSMutableArray *rows = [NSMutableArray array], *row = [NSMutableArray array];
    NSMutableString *field = [NSMutableString string];
    NSUInteger i = 0;
    BOOL broken = NO;
    while (i < n && !job.cancelled) {
        // A field in quotes is one only if its closing quote ends it.
        if (s[i] == '"' && !field.length) {
            NSUInteger k = i + 1;
            NSMutableString *inside = [NSMutableString string];
            BOOL closed = NO;
            while (k < n) {
                if (s[k] != '"') { [inside appendFormat:@"%C", s[k++]]; continue; }
                if (k + 1 < n && s[k + 1] == '"') { [inside appendString:@"\""]; k += 2; continue; }
                closed = YES;
                k++;
                break;
            }
            if (!closed && mark != '\t') { broken = YES; break; }
            if (closed && (k == n || s[k] == mark || s[k] == '\n' || s[k] == '\r')) {
                [field setString:inside];
                i = k;
                if (i == n) break;
            }
        }
        unichar c = s[i];
        if (c == mark) {
            [row addObject:[field copy]];
            [field setString:@""];
            i++;
            // A mark at the very end leaves an empty field behind it.
            if (i == n) { [row addObject:@""]; [rows addObject:row]; row = [NSMutableArray array]; }
        } else if (c == '\n' || c == '\r') {
            [row addObject:[field copy]];
            [field setString:@""];
            [rows addObject:row];
            row = [NSMutableArray array];
            i += c == '\r' && i + 1 < n && s[i + 1] == '\n' ? 2 : 1;
        } else {
            NSUInteger k = i + 1;
            while (k < n && s[k] != mark && s[k] != '\n' && s[k] != '\r') k++;
            [field appendString:[NSString stringWithCharacters:s + i length:k - i]];
            i = k;
        }
    }
    free(s);
    if (broken) return nil;
    if (field.length || row.count) {
        [row addObject:[field copy]];
        [rows addObject:row];
    }
    // Blank lines say nothing, unless the table is a single column.
    NSUInteger widest = 0;
    for (NSArray *r in rows) widest = MAX(widest, r.count);
    if (widest > 1) {
        [rows filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSArray *r, id b) {
            return r.count > 1 || [r.firstObject length];
        }]];
    }
    return rows;
}

static NSString *vlad_field(NSString *s, NSString *mark) {
    BOOL quote = [s containsString:mark] || [s containsString:@"\n"] || [s containsString:@"\r"] || [s hasPrefix:@"\""]
        || (s.length && ([s hasPrefix:@" "] || [s hasSuffix:@" "]));
    return quote ? [NSString stringWithFormat:@"\"%@\"", [s stringByReplacingOccurrencesOfString:@"\"" withString:@"\"\""]] : s;
}

static NSData *vlad_separated(VladTable *table, NSString *mark) {
    NSMutableString *out = [NSMutableString string];
    void (^line)(NSArray<NSString *> *) = ^(NSArray<NSString *> *row) {
        for (NSUInteger i = 0; i < row.count; i++) {
            if (i) [out appendString:mark];
            [out appendString:vlad_field(row[i], mark)];
        }
        [out appendString:@"\n"];
    };
    if (table.names) line(table.names);
    for (NSArray *row in table.rows) line(row);
    NSMutableData *data = [NSMutableData data];
    // Without its mark, a spreadsheet would garble the accents of a CSV.
    if ([mark isEqualToString:@","] && ![out canBeConvertedToEncoding:NSASCIIStringEncoding]) {
        [data appendBytes:"\xEF\xBB\xBF" length:3];
    }
    [data appendData:[out dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES]];
    return data;
}

// ---- JSON ----

// A number, true or false, as it was written.
@interface VladRaw : NSObject
@property(copy) NSString *text;
@end
@implementation VladRaw
@end

@interface VladObject : NSObject
@property NSMutableArray<NSString *> *keys;
@property NSMutableDictionary *values;
@end
@implementation VladObject
@end

// Reads text already known to be JSON, keeping the order of its keys.
typedef struct { const unichar *s; NSUInteger n, i; int depth; } VladReader;

static void vlad_blank(VladReader *r) {
    while (r->i < r->n && (r->s[r->i] == ' ' || r->s[r->i] == '\n' || r->s[r->i] == '\r' || r->s[r->i] == '\t')) r->i++;
}

static NSString *vlad_string_at(VladReader *r) {
    NSMutableString *out = [NSMutableString string];
    r->i++;
    while (r->i < r->n && r->s[r->i] != '"') {
        unichar c = r->s[r->i++];
        if (c == '\\' && r->i < r->n) {
            unichar e = r->s[r->i++];
            if (e == 'n') c = '\n';
            else if (e == 't') c = '\t';
            else if (e == 'r') c = '\r';
            else if (e == 'b') c = '\b';
            else if (e == 'f') c = '\f';
            else if (e == 'u' && r->i + 4 <= r->n) {
                unsigned v = 0;
                for (int k = 0; k < 4; k++) {
                    unichar h = r->s[r->i++];
                    v = v * 16 + (h <= '9' ? h - '0' : (h | 32) - 'a' + 10);
                }
                c = v;
            } else c = e;
        }
        [out appendFormat:@"%C", c];
    }
    r->i++;
    return out;
}

static id vlad_value(VladReader *r) {
    vlad_blank(r);
    if (r->i >= r->n || r->depth > 200) return nil;
    unichar c = r->s[r->i];
    if (c == '"') return vlad_string_at(r);
    if (c == '{' || c == '[') {
        BOOL object = c == '{';
        unichar close = object ? '}' : ']';
        NSMutableArray *list = [NSMutableArray array];
        VladObject *made = [VladObject new];
        made.keys = list;
        made.values = [NSMutableDictionary dictionary];
        r->i++;
        r->depth++;
        while (1) {
            vlad_blank(r);
            if (r->i >= r->n) return nil;
            if (r->s[r->i] == close) break;
            if (r->s[r->i] == ',') { r->i++; continue; }
            if (object) {
                NSString *key = vlad_string_at(r);
                vlad_blank(r);
                r->i++;  // the colon
                id value = vlad_value(r);
                if (!value) return nil;
                if (!made.values[key]) [list addObject:key];
                made.values[key] = value;
            } else {
                id value = vlad_value(r);
                if (!value) return nil;
                [list addObject:value];
            }
        }
        r->i++;
        r->depth--;
        return object ? made : list;
    }
    NSUInteger from = r->i;
    while (r->i < r->n && !strchr(",]} \n\r\t", (char)r->s[r->i])) r->i++;
    NSString *word = [NSString stringWithCharacters:r->s + from length:r->i - from];
    if ([word isEqualToString:@"null"]) return NSNull.null;
    VladRaw *raw = [VladRaw new];
    raw.text = word;
    return raw;
}

static void vlad_quote(NSString *s, NSMutableString *out) {
    [out appendString:@"\""];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c == '"') [out appendString:@"\\\""];
        else if (c == '\\') [out appendString:@"\\\\"];
        else if (c == '\n') [out appendString:@"\\n"];
        else if (c == '\r') [out appendString:@"\\r"];
        else if (c == '\t') [out appendString:@"\\t"];
        else if (c < 32) [out appendFormat:@"\\u%04x", c];
        else [out appendFormat:@"%C", c];
    }
    [out appendString:@"\""];
}

// A value inside a cell, on one line.
static void vlad_write_value(id value, NSMutableString *out) {
    if ([value isKindOfClass:NSString.class]) vlad_quote(value, out);
    else if ([value isKindOfClass:VladRaw.class]) [out appendString:[value text]];
    else if ([value isKindOfClass:NSArray.class]) {
        [out appendString:@"["];
        for (NSUInteger i = 0; i < [value count]; i++) {
            if (i) [out appendString:@","];
            vlad_write_value(value[i], out);
        }
        [out appendString:@"]"];
    } else if ([value isKindOfClass:VladObject.class]) {
        VladObject *o = value;
        [out appendString:@"{"];
        for (NSUInteger i = 0; i < o.keys.count; i++) {
            if (i) [out appendString:@","];
            vlad_quote(o.keys[i], out);
            [out appendString:@":"];
            vlad_write_value(o.values[o.keys[i]], out);
        }
        [out appendString:@"}"];
    } else [out appendString:@"null"];
}

static NSString *vlad_cell(id value) {
    if (!value || value == NSNull.null) return @"";
    if ([value isKindOfClass:NSString.class]) return value;
    NSMutableString *out = [NSMutableString string];
    vlad_write_value(value, out);
    return out;
}

// A list of objects, of lists or of values; an object holding just such a list;
// or one object, a single row. Nil for anything else.
static VladTable *vlad_tabled(id value) {
    if ([value isKindOfClass:VladObject.class]) {
        VladObject *o = value;
        id only = o.keys.count == 1 ? o.values[o.keys[0]] : nil;
        if ([only isKindOfClass:NSArray.class]) value = only;
        else if (o.keys.count) value = @[o];
        else return nil;
    }
    if (![value isKindOfClass:NSArray.class]) return nil;
    NSArray *list = value;
    VladTable *table = [VladTable new];
    table.rows = [NSMutableArray array];
    NSUInteger objects = 0, lists = 0;
    for (id each in list) {
        objects += [each isKindOfClass:VladObject.class];
        lists += [each isKindOfClass:NSArray.class];
    }
    if (objects == list.count && objects) {
        NSMutableOrderedSet *names = [NSMutableOrderedSet orderedSet];
        for (VladObject *o in list) [names addObjectsFromArray:o.keys];
        table.names = names.array;
        for (VladObject *o in list) {
            NSMutableArray *row = [NSMutableArray array];
            for (NSString *name in table.names) [row addObject:vlad_cell(o.values[name])];
            [table.rows addObject:row];
        }
    } else if (lists == list.count && lists) {
        for (NSArray *each in list) {
            NSMutableArray *row = [NSMutableArray array];
            for (id cell in each) [row addObject:vlad_cell(cell)];
            [table.rows addObject:row];
        }
    } else if (!objects && !lists) {
        table.names = @[vlad_say(@"value", @"valor")];
        for (id each in list) [table.rows addObject:@[vlad_cell(each)]];
    } else {
        return nil;
    }
    return table;
}

// The first row as names, every one of them different.
static NSData *vlad_json(VladTable *table) {
    NSArray *names = table.names;
    NSArray *rows = table.rows;
    NSMutableString *out = [NSMutableString stringWithString:@"["];
    if (!names) {
        names = rows.firstObject ?: @[];
        rows = rows.count ? [rows subarrayWithRange:NSMakeRange(1, rows.count - 1)] : @[];
    }
    NSUInteger widest = names.count;
    for (NSArray *row in rows) widest = MAX(widest, row.count);
    NSMutableArray *keys = [NSMutableArray array];
    NSMutableSet *used = [NSMutableSet set];
    for (NSUInteger i = 0; i < widest; i++) {
        NSString *name = i < names.count && [names[i] length] ? names[i] : [NSString stringWithFormat:vlad_say(@"column %lu", @"columna %lu"), i + 1];
        NSString *key = name;
        for (int n = 2; [used containsObject:key]; n++) key = [NSString stringWithFormat:@"%@ %d", name, n];
        [used addObject:key];
        [keys addObject:key];
    }
    for (NSUInteger r = 0; r < rows.count; r++) {
        NSArray *row = rows[r];
        [out appendString:r ? @",\n  {" : @"\n  {"];
        for (NSUInteger i = 0; i < widest; i++) {
            if (i >= row.count && i >= names.count) break;
            if (i) [out appendString:@", "];
            vlad_quote(keys[i], out);
            [out appendString:@": "];
            vlad_quote(i < row.count ? row[i] : @"", out);
        }
        [out appendString:@"}"];
    }
    [out appendString:rows.count ? @"\n]\n" : @"]\n"];
    return [out dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
}

static NSData *vlad_html_table(VladTable *table, NSString *title) {
    NSString *(^safe)(NSString *) = ^(NSString *s) {
        s = [s stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"];
        s = [s stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
        s = [s stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];
        s = [s stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
        return [s stringByReplacingOccurrencesOfString:@"\n" withString:@"<br>"];
    };
    NSArray *names = table.names;
    NSArray *rows = table.rows;
    if (!names && rows.count) {
        names = rows.firstObject;
        rows = [rows subarrayWithRange:NSMakeRange(1, rows.count - 1)];
    }
    NSMutableString *out = [NSMutableString stringWithFormat:
        @"<!doctype html>\n<html><head><meta charset=\"utf-8\"><title>%@</title><style>"
        "body{font-family:-apple-system,Helvetica,Arial,sans-serif;font-size:13px;margin:24px}"
        "table{border-collapse:collapse}td,th{border:1px solid #bbb;padding:4px 10px;text-align:left;vertical-align:top}"
        "th{background:#f2f2f2}</style></head><body>\n<table>\n<thead><tr>", safe(title)];
    for (NSString *name in names) [out appendFormat:@"<th>%@</th>", safe(name)];
    [out appendString:@"</tr></thead>\n<tbody>\n"];
    for (NSArray *row in rows) {
        [out appendString:@"<tr>"];
        for (NSString *cell in row) [out appendFormat:@"<td>%@</td>", safe(cell)];
        [out appendString:@"</tr>\n"];
    }
    [out appendString:@"</tbody>\n</table></body></html>\n"];
    return [out dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
}

// The sheets of a workbook: of one, "out"; of several, a folder with one each.
NSString *vlad_book(VladJob *job, NSString *source, NSString *format, NSString *out) {
    BOOL several = vlad_sheet_count(source) > 1;
    NSString *folder = [out.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"paginas"];
    NSError *error = nil;
    if (several && ![NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:NO
            attributes:nil error:&error]) return vlad_why(error, vlad_both(@"Couldn't create the folder", @"No se pudo crear la carpeta"));
    __block NSUInteger made = 0;
    return vlad_each_sheet(job, source, ^NSString *(NSString *name, NSMutableArray *rows) {
        VladTable *table = [VladTable new];
        table.rows = rows;
        NSData *data = [format isEqualToString:@"csv"] ? vlad_separated(table, @",") : [format isEqualToString:@"json"] ? vlad_json(table) : nil;
        if (!data) return vlad_both(@"That format isn't available", @"Ese formato no está disponible");
        if (!several) return vlad_store(data, out);
        // In their order, and with no name twice.
        NSString *safe = [[name componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/:\n"]] componentsJoinedByString:@"-"];
        if (safe.length > 60) safe = [safe substringWithRange:[safe rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 60)]];
        NSString *file = [NSString stringWithFormat:@"%02lu - %@.%@", ++made, safe, format];
        return vlad_store(data, [folder stringByAppendingPathComponent:file]);
    });
}

NSString *vlad_table(VladJob *job, NSString *source, NSString *format, NSString *out) {
    NSError *error = nil;
    NSDictionary *about = [NSFileManager.defaultManager attributesOfItemAtPath:source.stringByResolvingSymlinksInPath error:nil];
    if (about.fileSize > MOST_BYTES) return vlad_both(@"The table is too large", @"La tabla es demasiado grande");
    NSData *data = [NSData dataWithContentsOfFile:source options:0 error:&error];
    if (!data) return vlad_why(error, vlad_both(@"Couldn't read the file", @"No se pudo leer el archivo"));
    NSString *text = vlad_decode(data, NULL);
    if (!text) return vlad_both(@"It doesn't look like a text file", @"No parece un archivo de texto");
    VladKind kind = vlad_kind(source);
    VladTable *table = nil;
    if (kind == VladJSON) {
        NSData *utf8 = [text dataUsingEncoding:NSUTF8StringEncoding];
        if (!utf8 || ![NSJSONSerialization JSONObjectWithData:utf8 options:NSJSONReadingFragmentsAllowed error:nil]) {
            return vlad_both(@"The JSON is malformed", @"El JSON está mal escrito");
        }
        unichar *s = malloc((text.length + 1) * sizeof *s);
        if (!s) return vlad_both(@"The table is too large", @"La tabla es demasiado grande");
        [text getCharacters:s range:NSMakeRange(0, text.length)];
        VladReader reader = {s, text.length, 0, 0};
        table = vlad_tabled(vlad_value(&reader));
        free(s);
        if (!table) return vlad_both(@"The JSON isn't a table", @"El JSON no es una tabla");
    } else {
        NSMutableArray *rows = vlad_rows(job, text, kind == VladTSV ? '\t' : vlad_delimiter(text));
        if (!rows) return vlad_both(@"The CSV has unclosed quotes", @"El CSV tiene comillas sin cerrar");
        if (!rows.count) return vlad_both(@"The file is empty", @"El archivo está vacío");
        table = [VladTable new];
        table.rows = rows;
    }
    if (job.cancelled) return vlad_both(@"Canceled", @"Cancelado");
    [job report:0.5];
    if ([format isEqualToString:@"xlsx"]) {
        NSArray *rows = table.names ? [@[table.names] arrayByAddingObjectsFromArray:table.rows] : table.rows;
        return vlad_write_book(job, source.lastPathComponent.stringByDeletingPathExtension, rows, out);
    }
    NSData *made = [format isEqualToString:@"csv"] ? vlad_separated(table, @",")
        : [format isEqualToString:@"tsv"] ? vlad_separated(table, @"\t")
        : [format isEqualToString:@"json"] ? vlad_json(table)
        : [format isEqualToString:@"html"] ? vlad_html_table(table, source.lastPathComponent.stringByDeletingPathExtension) : nil;
    if (!made) return vlad_both(@"That format isn't available", @"Ese formato no está disponible");
    return [made writeToFile:out options:0 error:&error] ? nil : vlad_why(error, vlad_both(@"Couldn't save", @"No se pudo guardar"));
}
