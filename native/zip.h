// The boxes Office files come in, and the XML inside. See zip.m.
#import <Foundation/Foundation.h>

@class VladJob;

@interface VladZip : NSObject
/// Nil if it is not a ZIP, or it is cut.
+ (instancetype)open:(NSString *)path;
/// Nil if there is no such piece, it is damaged or it is far too large.
- (NSData *)read:(NSString *)name;
@end

@interface VladZipOut : NSObject
+ (instancetype)to:(NSString *)path;
- (void)add:(NSString *)name data:(NSData *)data;
- (void)add:(NSString *)name text:(NSString *)text;
/// Nil if all of it was written, or why not.
- (NSString *)finish;
@end

/// Goes through some XML. "close" is given the text since the last tag, which is
/// all of it where there is nothing inside. NO if it is malformed or was stopped.
BOOL vlad_xml(VladJob *job, NSData *data, void (^open)(NSString *name, NSDictionary<NSString *, NSString *> *about),
    void (^close)(NSString *name, NSString *text));
/// A text to go inside XML, without what XML cannot hold.
NSString *vlad_xml_safe(NSString *s);
/// The "r:id" of a tag, whatever its prefix.
NSString *vlad_rel_id(NSDictionary<NSString *, NSString *> *about);
/// What "part" points to, by its id: all, or only what is of a type.
NSDictionary<NSString *, NSString *> *vlad_rels(VladZip *zip, NSString *part, NSString *type);
/// The piece everything hangs from: the workbook, the presentation.
NSString *vlad_main_part(VladZip *zip);
/// Why an Office file could not be opened.
NSString *vlad_unopened(NSString *source);
