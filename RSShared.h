// RSShared.h — FBReactionSkin 1.0.0 (com.anhdang.fbreactionskin)
// Khai bao dung chung cho tweak: doc prefs thang tu file plist.
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>

NS_ASSUME_NONNULL_BEGIN

#define RS_VERSION @"1.0.0"
#define RS_PREFS_DOMAIN @"com.anhdang.fbreactionskin"
#define RS_PREFS_CHANGED_NOTIFICATION CFSTR("com.anhdang.fbreactionskin/prefsChanged")

#define RS_KEY_ENABLED @"enabled"
#define RS_KEY_DEBUG_LOG @"debugLog"

// Doc prefs thang tu file plist o cac duong dan jailbreak (rootless/rootful/
// roothide). KHONG dung CFPreferences phia tweak: Facebook chay trong sandbox
// nen CFPreferences trong tien trinh app doc thu muc rieng cua app (rong) —
// bai hoc ClownEdit 1.0.5 (kenh file thang da chung minh tren Facebook).
NSDictionary<NSString *, id> * _Nullable RSReadPrefsDict(void);
BOOL RSBoolPref(NSString *key, BOOL fallback);
// Nguon da cap prefs o lan doc gan nhat: duong dan file thang, "CFPreferences"
// (du phong) hoac "mac-dinh" (khong nguon nao co gia tri).
NSString *RSLastPrefsSource(void);

NS_ASSUME_NONNULL_END
