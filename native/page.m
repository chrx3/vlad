// The words of a picture as those of a page: which make a line, which lines a
// paragraph, and in what order they are read, a column or a side bar whole
// before the next. What "Read the Screen" selects goes by it: see circle.m.
#import "vlad.h"

// How much two places share from top to bottom.
static CGFloat page_shared(NSRect a, NSRect b) { return MIN(NSMaxY(a), NSMaxY(b)) - MAX(NSMinY(a), NSMinY(b)); }

static NSRect page_around(NSArray<VladSpot *> *words) {
    NSRect all = NSZeroRect;
    for (VladSpot *one in words) all = NSUnionRect(all, one.at);
    return all;
}

// Words side by side, no further apart than two words of a line are: the wider
// air between columns parts them.
static NSArray<NSMutableArray<VladSpot *> *> *page_lines(NSArray<VladSpot *> *words) {
    NSArray<VladSpot *> *across = [words sortedArrayUsingComparator:^(VladSpot *a, VladSpot *b) {
        return NSMinX(a.at) < NSMinX(b.at) ? NSOrderedAscending : NSMinX(a.at) > NSMinX(b.at) ? NSOrderedDescending : NSOrderedSame;
    }];
    NSMutableArray<NSMutableArray<VladSpot *> *> *lines = [NSMutableArray array];
    for (VladSpot *word in across) {
        NSMutableArray *best = nil;
        CGFloat least = INFINITY;
        for (NSMutableArray<VladSpot *> *line in lines) {
            NSRect last = line.lastObject.at;
            CGFloat low = MIN(NSHeight(last), NSHeight(word.at)), gap = NSMinX(word.at) - NSMaxX(last);
            if (page_shared(last, word.at) < low * 0.55 || gap > low * 1.1 || gap < -low) continue;
            CGFloat off = fabs(gap) + fabs(NSMidY(last) - NSMidY(word.at));
            if (off < least) best = line, least = off;
        }
        if (best) [best addObject:word];
        else [lines addObject:[NSMutableArray arrayWithObject:word]];
    }
    [lines sortUsingComparator:^(NSArray<VladSpot *> *a, NSArray<VladSpot *> *b) {
        CGFloat x = NSMinY(page_around(a)), y = NSMinY(page_around(b));
        return x < y ? NSOrderedAscending : x > y ? NSOrderedDescending : NSOrderedSame;
    }];
    return lines;
}

// Lines of a size that follow each other, one under one, make a paragraph. A
// wide one over two columns parts from both.
static NSArray<NSArray<NSArray<VladSpot *> *> *> *page_blocks(NSArray<NSArray<VladSpot *> *> *lines) {
    NSUInteger n = lines.count;
    NSRect *at = calloc(n ?: 1, sizeof *at);
    for (NSUInteger i = 0; i < n; i++) at[i] = page_around(lines[i]);
    NSInteger *below = malloc((n ?: 1) * sizeof *below), *above = calloc(n ?: 1, sizeof *above), *from = malloc((n ?: 1) * sizeof *from);
    for (NSUInteger i = 0; i < n; i++) from[i] = below[i] = -1;
    for (NSUInteger i = 0; i < n; i++) {
        CGFloat nearest = INFINITY;
        int many = 0;
        for (NSUInteger j = i + 1; j < n; j++) {
            CGFloat low = MIN(NSHeight(at[i]), NSHeight(at[j])), gap = NSMinY(at[j]) - NSMaxY(at[i]);
            if (NSMinY(at[j]) > NSMaxY(at[i]) + NSHeight(at[i])) break;
            CGFloat shared = MIN(NSMaxX(at[i]), NSMaxX(at[j])) - MAX(NSMinX(at[i]), NSMinX(at[j]));
            if (gap > low || gap < -low * 0.5 || NSMidY(at[j]) <= NSMaxY(at[i]) - low * 0.4) continue;
            if (MAX(NSHeight(at[i]), NSHeight(at[j])) > low * 1.5 || shared < MIN(low, MIN(NSWidth(at[i]), NSWidth(at[j])) * 0.5)) continue;
            if (NSMinY(at[j]) < nearest - low * 0.5) nearest = NSMinY(at[j]), many = 0, below[i] = (NSInteger)j;
            if (NSMinY(at[j]) < nearest + low * 0.5) many++;
        }
        if (many > 1) below[i] = -1;
    }
    for (NSUInteger i = 0; i < n; i++) if (below[i] >= 0) above[below[i]]++;
    NSMutableArray<NSMutableArray *> *blocks = [NSMutableArray array];
    for (NSUInteger i = 0; i < n; i++) {
        NSInteger had = from[i];
        if (had < 0) had = (NSInteger)blocks.count, [blocks addObject:[NSMutableArray array]];
        [blocks[had] addObject:lines[i]];
        if (below[i] >= 0 && above[below[i]] == 1) from[below[i]] = had;
    }
    free(at), free(below), free(above), free(from);
    return blocks;
}

typedef NSArray<NSArray<VladSpot *> *> VladBlock;

static NSRect page_block(VladBlock *block) {
    NSRect all = NSZeroRect;
    for (NSArray<VladSpot *> *line in block) all = NSUnionRect(all, page_around(line));
    return all;
}

// What has clear air between, from left to right or from top to bottom.
static NSArray<NSArray<VladBlock *> *> *page_cut(NSArray<VladBlock *> *blocks, BOOL across) {
    NSArray<VladBlock *> *sorted = [blocks sortedArrayUsingComparator:^(VladBlock *a, VladBlock *b) {
        CGFloat x = across ? NSMinX(page_block(a)) : NSMinY(page_block(a)), y = across ? NSMinX(page_block(b)) : NSMinY(page_block(b));
        return x < y ? NSOrderedAscending : x > y ? NSOrderedDescending : NSOrderedSame;
    }];
    NSMutableArray<NSMutableArray<VladBlock *> *> *parts = [NSMutableArray array];
    CGFloat end = -INFINITY;
    for (VladBlock *block in sorted) {
        NSRect r = page_block(block);
        CGFloat from = across ? NSMinX(r) : NSMinY(r);
        if (from > end + (across ? 3 : NSHeight(page_around(block.firstObject)) * 0.6)) [parts addObject:[NSMutableArray array]];
        [parts.lastObject addObject:block];
        end = MAX(end, across ? NSMaxX(r) : NSMaxY(r));
    }
    return parts;
}

// A menu or a status bar: three things or more side by side, and no more.
static BOOL page_strip(NSArray<VladBlock *> *part) {
    if (part.count < 3) return NO;
    NSRect first = page_block(part.firstObject);
    for (VladBlock *block in part) if (block.count > 1 || page_shared(first, page_block(block)) < 0) return NO;
    return YES;
}

// Columns first, each whole. What goes across them parts the page in what is
// over it and what is under it; rows whose columns go on stay together.
static void page_order(NSArray<VladBlock *> *blocks, NSMutableArray<VladBlock *> *into) {
    if (blocks.count < 2) {
        [into addObjectsFromArray:blocks];
        return;
    }
    NSArray<NSArray<VladBlock *> *> *rows = page_cut(blocks, NO);
    // A menu over everything, or a bar under it, is read on its own: its
    // items are not the heads of the columns below.
    BOOL head = rows.count > 1 && page_strip(rows.firstObject), foot = rows.count > 1 && !head && page_strip(rows.lastObject);
    if (head || foot) {
        NSMutableArray<VladBlock *> *rest = [NSMutableArray array];
        for (NSUInteger i = head; i < rows.count - foot; i++) [rest addObjectsFromArray:rows[i]];
        page_order(head ? rows.firstObject : rest, into);
        page_order(head ? rest : rows.lastObject, into);
        return;
    }
    NSArray<NSArray<VladBlock *> *> *columns = page_cut(blocks, YES);
    if (columns.count > 1) {
        for (NSArray *one in columns) page_order(one, into);
        return;
    }
    if (rows.count < 2) {
        [into addObjectsFromArray:rows.firstObject];
        return;
    }
    NSArray<VladBlock *> *together = rows.firstObject;
    for (NSUInteger i = 1; i < rows.count; i++) {
        NSArray *both = [together arrayByAddingObjectsFromArray:rows[i]];
        if (!page_strip(together) && !page_strip(rows[i]) && page_cut(both, YES).count > 1) {
            together = both;
            continue;
        }
        page_order(together, into);
        together = rows[i];
    }
    page_order(together, into);
}

@implementation VladPage {
    NSMutableArray<VladSpot *> *_all, *_codes;
    NSArray<VladSpot *> *_words;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _all = [NSMutableArray array];
    _codes = [NSMutableArray array];
    _words = @[];
    return self;
}
- (NSArray<VladSpot *> *)words { return _words; }
- (NSArray<VladSpot *> *)codes { return _codes; }

// Read in parts that share a border, a word can come twice: the first stays.
- (NSArray<VladSpot *> *)add:(NSArray<VladSpot *> *)spots {
    NSMutableArray<VladSpot *> *taken = [NSMutableArray array];
    for (VladSpot *one in spots) {
        BOOL had = NO;
        for (VladSpot *other in one.code ? _codes : _all) {
            NSRect both = NSIntersectionRect(one.at, other.at);
            had = had || both.size.width * both.size.height > one.at.size.width * one.at.size.height * 0.5;
        }
        if (had) continue;
        one.link = one.code ? vlad_address([one.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]) : vlad_link_in(one.text);
        [one.code ? _codes : _all addObject:one];
        [taken addObject:one];
    }
    NSMutableArray<VladBlock *> *order = [NSMutableArray array];
    page_order(page_blocks(page_lines(_all)), order);
    NSMutableArray<VladSpot *> *words = [NSMutableArray arrayWithCapacity:_all.count];
    NSInteger row = 0;
    for (NSUInteger b = 0; b < order.count; b++) {
        for (NSArray<VladSpot *> *line in order[b]) {
            for (VladSpot *word in line) {
                word.row = row;
                word.block = (NSInteger)b;
                word.paragraph = order[b].count > 1;
                [words addObject:word];
            }
            row++;
        }
    }
    _words = words;
    return taken;
}

// The word or the code under a point, with a little air around it.
- (VladSpot *)at:(NSPoint)p {
    for (VladSpot *one in _codes) if (NSPointInRect(p, one.at)) return one;
    for (VladSpot *one in _words) if (NSPointInRect(p, NSInsetRect(one.at, -2, -2))) return one;
    return nil;
}

// Where a drag has got to: the line closest to it, above and below counting
// more than at the side, and in it the word under it or closest.
- (VladSpot *)near:(NSPoint)p block:(NSInteger)prefer {
    VladSpot *best = nil;
    CGFloat least = INFINITY;
    for (NSUInteger i = 0, j; i < _words.count; i = j) {
        NSRect r = _words[i].at;
        for (j = i + 1; j < _words.count && _words[j].row == _words[i].row; j++) r = NSUnionRect(r, _words[j].at);
        CGFloat dx = MAX(0, MAX(NSMinX(r) - p.x, p.x - NSMaxX(r))), dy = MAX(0, MAX(NSMinY(r) - p.y, p.y - NSMaxY(r)));
        CGFloat off = (dy * 4 + dx) * (_words[i].block == prefer ? 0.6 : 1);
        if (off >= least) continue;
        least = off;
        CGFloat close = INFINITY;
        for (NSUInteger k = i; k < j; k++) {
            CGFloat d = MAX(0, MAX(NSMinX(_words[k].at) - p.x, p.x - NSMaxX(_words[k].at)));
            if (d < close) close = d, best = _words[k];
        }
    }
    return best;
}

// All that is read from one to the other. Along one row of a table, or of a page
// with columns, only what is between them in it.
- (NSArray<VladSpot *> *)from:(VladSpot *)a to:(VladSpot *)b {
    NSUInteger i = [_words indexOfObjectIdenticalTo:a], j = [_words indexOfObjectIdenticalTo:b];
    if (i == NSNotFound || j == NSNotFound) return @[];
    if (a.block != b.block && page_shared(a.at, b.at) > MIN(NSHeight(a.at), NSHeight(b.at)) * 0.5) {
        NSRect between = NSUnionRect(a.at, b.at);
        return [_words filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(VladSpot *one, NSDictionary *none) {
            return page_shared(one.at, a.at) > MIN(NSHeight(a.at), NSHeight(one.at)) * 0.5 && NSMidX(one.at) > NSMinX(between) && NSMidX(one.at) < NSMaxX(between);
        }]];
    }
    return [_words subarrayWithRange:NSMakeRange(MIN(i, j), MAX(i, j) - MIN(i, j) + 1)];
}

- (NSArray<VladSpot *> *)paragraph:(VladSpot *)of {
    return [_words filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(VladSpot *one, NSDictionary *none) { return one.block == of.block; }]];
}

// Those with their middle inside; a code counts if most of it is in.
- (NSArray<VladSpot *> *)within:(NSRect)r {
    return [_words filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(VladSpot *one, NSDictionary *none) {
        return NSPointInRect(NSMakePoint(NSMidX(one.at), NSMidY(one.at)), r);
    }]];
}
- (NSArray<VladSpot *> *)codesWithin:(NSRect)r {
    return [_codes filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(VladSpot *one, NSDictionary *none) {
        return NSPointInRect(NSMakePoint(NSMidX(one.at), NSMidY(one.at)), r);
    }]];
}
@end

// The words of a line together and each line on its own, with air between two
// paragraphs. Codes say what they hold only when there is no text with them.
NSString *vlad_page_text(NSArray<VladSpot *> *words) {
    NSMutableString *text = [NSMutableString string], *codes = [NSMutableString string];
    VladSpot *last;
    for (VladSpot *one in words) {
        if (one.code) {
            [codes appendFormat:@"%@%@", codes.length ? @"\n" : @"", one.text];
            continue;
        }
        if (last) {
            BOOL same = one.row == last.row || (one.block != last.block && page_shared(one.at, last.at) > NSHeight(one.at) * 0.5 && NSMinX(one.at) >= NSMaxX(last.at));
            [text appendString:same ? @" " : one.block != last.block && one.paragraph && last.paragraph ? @"\n\n" : @"\n"];
        }
        [text appendString:one.text];
        last = one;
    }
    return text.length ? text : codes;
}
