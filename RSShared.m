// RSShared.m — FBReactionSkin 1.0.0
#import "RSShared.h"

NSDictionary<NSString *, id> * _Nullable RSReadPrefsDict(void) {
    NSArray<NSString *> *paths = @[
        @"/var/jb/var/mobile/Library/Preferences/com.anhdang.fbreactionskin.plist",
        @"/var/mobile/Library/Preferences/com.anhdang.fbreactionskin.plist",
        @"/var/jb/Library/Preferences/com.anhdang.fbreactionskin.plist",
        @"/Library/Preferences/com.anhdang.fbreactionskin.plist",
    ];
    for (NSString *path in paths) {
        NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:path];
        if ([dict isKindOfClass:[NSDictionary class]] && dict.count > 0) {
            return dict;
        }
    }
    return nil;
}

BOOL RSBoolPref(NSString *key, BOOL fallback) {
    NSDictionary<NSString *, id> *dict = RSReadPrefsDict();
    id value = dict[key];
    if ([value isKindOfClass:[NSNumber class]]) {
        return [value boolValue];
    }
    return fallback;
}
