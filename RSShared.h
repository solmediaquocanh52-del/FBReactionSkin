// RSShared.h — FBReactionSkin 1.0.3 (com.anhdang.fbreactionskin)
// Khai bao dung chung cho tweak: doc prefs thang tu file plist.
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>

NS_ASSUME_NONNULL_BEGIN

#define RS_VERSION @"1.0.3"
#define RS_PREFS_DOMAIN @"com.anhdang.fbreactionskin"
#define RS_PREFS_CHANGED_NOTIFICATION CFSTR("com.anhdang.fbreactionskin/prefsChanged")

#define RS_KEY_ENABLED @"enabled"
#define RS_KEY_DEBUG_LOG @"debugLog"
#define RS_KEY_COVER_TRAY @"coverTray"

// Kenh nhat ky + trang thai qua CFPreferences (tweak ghi, trang Cai dat doc).
// Facebook chay trong sandbox nen cac gia tri CFPreferences tu tien trinh
// Facebook co the bi giu lai trong container cua chinh no — trang Cai dat
// doc CFPreferences truoc, khong co thi tim tiep trong container Facebook
// (Library/Preferences cua container + Documents/FBReactionSkin.log).
#define RS_KEY_LOG_LINES @"logLines"
#define RS_KEY_CLEAR_REQUEST_TIME @"clearRequestTime"
#define RS_KEY_STAT_STARTUPS @"statStartups"
#define RS_KEY_STAT_IMAGE_HOOK_HITS @"statImageHookHits"
#define RS_KEY_STAT_IMAGE_REPLACES @"statImageReplaces"
#define RS_KEY_STAT_DUMP_COUNT @"statDumpCount"
#define RS_KEY_STAT_SETTINGS_SOURCE @"statSettingsSource"
#define RS_KEY_STAT_OVERLAY_COUNTS @"statOverlayCounts"
#define RS_KEY_STAT_LAYER_COUNTS @"statLayerCounts"
#define RS_KEY_STAT_LAYER_DUMP_COUNT @"statLayerDumpCount"
#define RS_KEY_STAT_COVER_COUNTS @"statCoverCounts"
#define RS_KEY_STAT_COVER_SHOWS @"statCoverShows"
#define RS_KEY_STAT_UPDATED_AT @"statUpdatedAt"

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
