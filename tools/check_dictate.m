// Checks how the words of a dictation are put together and which language they
// are heard in. It never opens the microphone nor asks for permission.
#import <AppKit/AppKit.h>

#import "vlad.h"

static int bad;
static void check(BOOL ok, NSString *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    bad += !ok;
}

// What is left of a series of guesses; one that starts with "|" closes.
static NSString *joined(NSArray<NSString *> *heard) {
    NSString *kept = @"", *now = @"";
    for (NSString *one in heard) {
        BOOL ends = [one hasPrefix:@"|"];
        vlad_dictate_join(&kept, &now, ends ? [one substringFromIndex:1] : one, ends);
    }
    return now.length ? (kept.length ? [NSString stringWithFormat:@"%@ %@", kept, now] : now) : kept;
}

int main(void) {
    @autoreleasepool {
        check([joined(@[@"hola", @"hola qué", @"Hola, ¿qué tal?"]) isEqualToString:@"Hola, ¿qué tal?"], @"a better guess takes the place of the one before");
        check([joined(@[@"Hola", @"|Hola.", @"cómo", @"|¿Cómo estás?"]) isEqualToString:@"Hola. ¿Cómo estás?"], @"after a pause it goes on, and nothing is lost");
        check([joined(@[@"|Hola.", @"Hola cómo", @"|Hola, ¿cómo estás?"]) isEqualToString:@"Hola, ¿cómo estás?"], @"all of it told again is not written twice");
        check([joined(@[@"Nos vemos mañana a las nueve", @"Trae"]) isEqualToString:@"Nos vemos mañana a las nueve Trae"], @"nor is it lost if it starts again without closing");
        check([joined(@[@"Nos vemos mañana a las nueve", @"Nos vemos"]) isEqualToString:@"Nos vemos"], @"a guess taken back is not another sentence");
        check([joined(@[@"|Sí.", @"|", @" "]) isEqualToString:@"Sí."], @"nothing heard changes nothing");
        check([joined(@[@"|Sí.", @"|Sí, claro."]) isEqualToString:@"Sí, claro."], @"the last one, whole, wins");

        BOOL (^only)(NSString *) = ^BOOL(NSString *one) { return [@[@"es-ES", @"es-CL", @"en-US"] containsObject:one]; };
        check([vlad_dictate_locale(YES, @"CL", only) isEqualToString:@"es-CL"], @"Spanish as it is spoken here");
        check([vlad_dictate_locale(YES, @"PE", only) isEqualToString:@"es-ES"], @"or the one that is ready");
        check([vlad_dictate_locale(NO, @"CL", only) isEqualToString:@"en-US"], @"English where there is no English of the place");
        check(vlad_dictate_locale(NO, nil, ^BOOL(NSString *one) { return NO; }) == nil, @"with none on this Mac it does not start");

        check(vlad_dictate(0, 0) == 1 && vlad_dictate_text(NULL, 0) == 0, @"dropping what never started does nothing");
        check(vlad_dictate(1, 1) == 0, @"outside the app it does not ask for the microphone");
        printf("%s\n", bad ? "failed" : "all good");
    }
    return bad != 0;
}
