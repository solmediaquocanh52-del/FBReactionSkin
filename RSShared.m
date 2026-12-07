// RSShared.m — FBReactionSkin 1.0.0
// Doc prefs: FILE THANG la duong chinh (ClownEdit 1.0.5 da chung minh tren may
// that: module trong Facebook chi doc dung cong tac khi doc thang file plist
// /var/jb/var/mobile/Library/Preferences/...); CFPreferences chi la du phong.
#import "RSShared.h"

static NSString *gLastPrefsSource = @"mac-dinh";

NSString *RSLastPrefsSource(void) {
    return gLastPrefsSource;
}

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
            gLastPrefsSource = [@"file thang: " stringByAppendingString:path];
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
    // Du phong: CFPreferences (kem tin cay trong sandbox Facebook, chi dung khi
    // khong doc duoc file thang).
    CFPropertyListRef cfValue = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                          (__bridge CFStringRef)RS_PREFS_DOMAIN);
    if (cfValue) {
        id bridged = CFBridgingRelease(cfValue);
        if ([bridged isKindOfClass:[NSNumber class]]) {
            gLastPrefsSource = @"CFPreferences (du phong)";
            return [bridged boolValue];
        }
    }
    return fallback;
}
