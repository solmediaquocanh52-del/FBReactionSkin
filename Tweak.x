// Tweak.x — FBReactionSkin 1.0.1 (com.anhdang.fbreactionskin)
// Doi HINH 7 reaction co san cua Facebook (Like, Love, Care, Haha, Wow, Sad,
// Angry) sang phong cach Cinematic bong kinh — chi doi phan hien thi tren may
// nay, bam vao van gui dung loai reaction goc len server.
//
// Thay doi 1.0.1 (theo log may that cua 1.0.0, phien 2026-12-08 02:21):
//  - BO HAN nut noi "RS" + bang trong Facebook. Nhat ky chuyen ve trang
//    Cai dat cua tweak: kenh chinh CFPreferences (mien
//    com.anhdang.fbreactionskin, khoa logLines, giu 300 dong cuoi — kenh nay
//    da chung minh voi Messenger o ClownEdit 1.0.3, chua chung minh voi
//    Facebook) + file Documents/FBReactionSkin.log lam du phong. Trang thai
//    (so lan khoi dong, so lan phu hinh tung loai, so lan moc anh chay,
//    so lan dump, nguon doc cai dat) cung cong bo qua CFPreferences.
//  - Lop 2 SUA LOI 0x0: log 1.0.0 cho thay ca 7 view mang nhan reaction deu
//    co kich thuoc {0,0} nen phu hinh len do la vo hinh. Nay view nhan 0x0
//    thi leo chuoi superview tim view cha gan nhat co kich thuoc that
//    14–64pt lam NEO, phu hinh vao neo; ghi log toan bo chuoi superview
//    (du lieu neo con thieu cua 1.0.0). Kiem tra lop phu da co bang cach
//    quet truc tiep subviews cua neo — khong phu trung.
//  - Probe: khi nghi ngo khay reaction, dump MOI cua so (khong chi cua so
//    khoa FBShakeWindow), cong chuoi superview + cay con cua tung view
//    mang nhan, ngan sach lon hon cho nhanh chua view nhan.
// Log Documents: ghi bat dong bo qua hang doi rieng, tran ~5MB.
// Moi loi deu bi bat va chi tat lop do — khong duoc lam vang Facebook.

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import "RSShared.h"

#define RS_OVERLAY_TAG 987651

#pragma mark - Trang thai toan cuc

static BOOL gEnabled = YES;
static BOOL gDebugLog = YES;
static BOOL gLayer1Disabled = NO;
static BOOL gLayer2Disabled = NO;
static long gReplaceCount = 0;        // phien nay: so lan lop 1 thay hinh
static long gOverlayCount = 0;        // phien nay: so lan lop 2 dat lop phu
static long gImageHookFireCount = 0;  // phien nay: so lan moc anh khop
static int gPickerDumps = 0;          // phien nay: so lan dump probe
static BOOL gPickerDumpArmed = YES;
static dispatch_queue_t gLogQueue = NULL;
static NSMutableSet<NSString *> *gSeenImageNames = nil;
static NSMutableSet<NSString *> *gChainLoggedKeys = nil;
static NSMutableDictionary<NSString *, UIImage *> *gSkinCache = nil;
static __thread BOOL gInImageHook = NO;

// Trang thai ben vung (luu o Documents/FBReactionSkin-state.plist, cong bo
// qua CFPreferences cho trang Cai dat doc).
static long gStatStartups = 0;
static long gStatImageHookHits = 0;
static long gStatImageReplaces = 0;
static long gStatDumpCount = 0;
static NSMutableDictionary<NSString *, NSNumber *> *gStatOverlayCounts = nil;
static double gHandledClearTime = 0;
static double gPendingClearTime = 0;

// Buffer log cho kenh CFPreferences — CHI cham vao tren gLogQueue.
static NSMutableArray<NSString *> *gLogBuffer = nil;
static BOOL gCFDirty = NO;

#pragma mark - Duong dan Documents

static NSString *RSLogFilePath(void) {
    NSArray<NSString *> *dirs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *doc = dirs.firstObject ?: NSTemporaryDirectory();
    return [doc stringByAppendingPathComponent:@"FBReactionSkin.log"];
}

static NSString *RSStateFilePath(void) {
    NSArray<NSString *> *dirs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *doc = dirs.firstObject ?: NSTemporaryDirectory();
    return [doc stringByAppendingPathComponent:@"FBReactionSkin-state.plist"];
}

#pragma mark - Trang thai ben vung (doc/ghi file state)

static void RSLoadState(void) {
    NSDictionary *state = [NSDictionary dictionaryWithContentsOfFile:RSStateFilePath()];
    if (![state isKindOfClass:[NSDictionary class]]) return;
    gStatStartups = [state[RS_KEY_STAT_STARTUPS] longValue];
    gStatImageHookHits = [state[RS_KEY_STAT_IMAGE_HOOK_HITS] longValue];
    gStatImageReplaces = [state[RS_KEY_STAT_IMAGE_REPLACES] longValue];
    gStatDumpCount = [state[RS_KEY_STAT_DUMP_COUNT] longValue];
    gHandledClearTime = [state[RS_KEY_CLEAR_REQUEST_TIME] doubleValue];
    NSDictionary *counts = state[RS_KEY_STAT_OVERLAY_COUNTS];
    if ([counts isKindOfClass:[NSDictionary class]]) {
        gStatOverlayCounts = [counts mutableCopy];
    }
}

// Chay tren gLogQueue. snap = anh chup bo dem tu luong chinh.
static void RSSaveStateOnQueue(NSDictionary<NSString *, id> *snap) {
    NSMutableDictionary *state = [snap mutableCopy];
    state[RS_KEY_CLEAR_REQUEST_TIME] = @(gHandledClearTime);
    [state writeToFile:RSStateFilePath() atomically:YES];
}

// Chay tren gLogQueue: day buffer log + bo dem len CFPreferences.
static void RSWriteCFOnQueue(NSDictionary<NSString *, id> *snap) {
    @try {
        CFStringRef domain = (__bridge CFStringRef)RS_PREFS_DOMAIN;
        NSArray<NSString *> *lines = gLogBuffer ? [gLogBuffer copy] : @[];
        CFPreferencesSetAppValue((__bridge CFStringRef)RS_KEY_LOG_LINES,
                                 (__bridge CFArrayRef)lines, domain);
        for (NSString *key in snap) {
            id value = snap[key];
            if ([value isKindOfClass:[NSString class]]) {
                CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                         (__bridge CFStringRef)value, domain);
            } else if ([value isKindOfClass:[NSNumber class]]) {
                CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                         (__bridge CFNumberRef)value, domain);
            } else if ([value isKindOfClass:[NSDictionary class]]) {
                CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                         (__bridge CFDictionaryRef)value, domain);
            }
        }
        CFPreferencesAppSynchronize(domain);
        gCFDirty = NO;
    } @catch (NSException *e) {
        // Kenh CF bi loi thi con file Documents — khong duoc lam vang app.
        (void)e;
    }
    RSSaveStateOnQueue(snap);
}

#pragma mark - Log (bat dong bo, ghi them o cuoi file + buffer CF)

static void RSWriteLogLine(NSString *line) {
    if (!gLogQueue) return;
    dispatch_async(gLogQueue, ^{
        @autoreleasepool {
            NSString *path = RSLogFilePath();
            NSFileManager *fm = [NSFileManager defaultManager];
            NSDictionary *attrs = [fm attributesOfItemAtPath:path error:nil];
            unsigned long long size = [attrs fileSize];
            if (size > 5ULL * 1024ULL * 1024ULL) {
                [fm removeItemAtPath:path error:nil];
                NSString *note = @"[FBReactionSkin] log vuot 5MB — da xoa lam moi\n";
                [note writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:nil];
            }
            NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
            if (!handle) {
                [line writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:nil];
            } else {
                [handle seekToEndOfFile];
                NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
                if (data) [handle writeData:data];
                [handle closeFile];
            }
            // Buffer cho kenh CFPreferences: giu 300 dong cuoi.
            if (!gLogBuffer) gLogBuffer = [NSMutableArray array];
            NSString *trimmed = [line stringByTrimmingCharactersInSet:
                                 [NSCharacterSet newlineCharacterSet]];
            if (trimmed.length > 0) {
                [gLogBuffer addObject:trimmed];
                while (gLogBuffer.count > 300) [gLogBuffer removeObjectAtIndex:0];
                gCFDirty = YES;
            }
        }
    });
}

static void RSLog(NSString *format, ...) {
    if (!gDebugLog) return;
    va_list args;
    va_start(args, format);
    NSString *body = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.dateFormat = @"HH:mm:ss.SSS";
    NSString *line = [NSString stringWithFormat:@"[%@] %@\n", [fmt stringFromDate:[NSDate date]], body];
    RSWriteLogLine(line);
}

// Dong log bat buoc (ke ca khi tat debugLog): chi dung cho moc khoi dong.
static void RSLogAlways(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *body = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.dateFormat = @"yyyy-MM-dd HH:mm:ss.SSS";
    NSString *line = [NSString stringWithFormat:@"[%@] %@\n", [fmt stringFromDate:[NSDate date]], body];
    RSWriteLogLine(line);
}

#pragma mark - Prefs

static void RSReloadPrefs(void) {
    NSDictionary<NSString *, id> *dict = RSReadPrefsDict();
    if (dict) {
        id e = dict[RS_KEY_ENABLED];
        if ([e isKindOfClass:[NSNumber class]]) gEnabled = [e boolValue];
        id d = dict[RS_KEY_DEBUG_LOG];
        if ([d isKindOfClass:[NSNumber class]]) gDebugLog = [d boolValue];
        id c = dict[RS_KEY_CLEAR_REQUEST_TIME];
        if ([c isKindOfClass:[NSNumber class]]) gPendingClearTime = [c doubleValue];
        return;
    }
    // Khong doc duoc file thang: du phong CFPreferences (kem tin cay trong
    // sandbox Facebook — giu nguyen hanh vi 1.0.0).
    gEnabled = RSBoolPref(RS_KEY_ENABLED, YES);
    gDebugLog = RSBoolPref(RS_KEY_DEBUG_LOG, YES);
    CFPropertyListRef ct = CFPreferencesCopyAppValue((__bridge CFStringRef)RS_KEY_CLEAR_REQUEST_TIME,
                                                     (__bridge CFStringRef)RS_PREFS_DOMAIN);
    if (ct) {
        id v = CFBridgingRelease(ct);
        if ([v isKindOfClass:[NSNumber class]]) gPendingClearTime = [v doubleValue];
    }
}

// Trang Cai dat bam "Xoa log" se dat clearRequestTime = bay gio. Tweak ton
// trong yeu cau do: xoa file Documents + buffer CF, dat lai bo dem (giu so
// lan khoi dong), ghi nho thoi diem da xu ly vao file state.
static void RSCheckClearRequest(void) {
    if (gPendingClearTime <= 0 || gPendingClearTime <= gHandledClearTime) return;
    gHandledClearTime = gPendingClearTime;
    gStatImageHookHits = 0;
    gStatImageReplaces = 0;
    gStatDumpCount = 0;
    [gStatOverlayCounts removeAllObjects];
    gReplaceCount = 0;
    gOverlayCount = 0;
    gImageHookFireCount = 0;
    if (gLogQueue) {
        dispatch_async(gLogQueue, ^{
            [@"" writeToFile:RSLogFilePath() atomically:NO
                     encoding:NSUTF8StringEncoding error:nil];
            [gLogBuffer removeAllObjects];
            gCFDirty = YES;
        });
    }
    RSLogAlways(@"log: da xoa theo yeu cau tu Cai dat (clearRequestTime=%.0f)", gHandledClearTime);
}

static void RSPrefsChangedCallback(CFNotificationCenterRef center, void *observer,
                                   CFNotificationName name, const void *object,
                                   CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    RSReloadPrefs();
    RSCheckClearRequest();
    RSLog(@"prefs: da nap lai (enabled=%d debugLog=%d, nguon=%@)", gEnabled, gDebugLog, RSLastPrefsSource());
}

#pragma mark - Anh Cinematic

static NSArray<NSString *> *RSAssetDirCandidates(void) {
    NSMutableArray<NSString *> *dirs = [NSMutableArray arrayWithObjects:
        @"/var/jb/Library/FBReactionSkin",
        @"/Library/FBReactionSkin", nil];
    Dl_info info;
    if (dladdr((const void *)RSReadPrefsDict, &info) && info.dli_fname) {
        NSString *dylibPath = [NSString stringWithUTF8String:info.dli_fname];
        // <goc>/Library/MobileSubstrate/DynamicLibraries/FBReactionSkin.dylib
        // -> <goc>/Library/FBReactionSkin
        NSString *libDir = [[dylibPath stringByDeletingLastPathComponent] stringByDeletingLastPathComponent];
        NSString *sibling = [libDir stringByAppendingPathComponent:@"FBReactionSkin"];
        if (![dirs containsObject:sibling]) [dirs addObject:sibling];
    }
    return dirs;
}

static UIImage * _Nullable RSSkinImage(NSString *key) {
    if (!gSkinCache) gSkinCache = [NSMutableDictionary dictionary];
    UIImage *cached = gSkinCache[key];
    if (cached) return cached;
    NSString *file = [key stringByAppendingPathExtension:@"png"];
    for (NSString *dir in RSAssetDirCandidates()) {
        NSString *path = [dir stringByAppendingPathComponent:file];
        UIImage *img = [UIImage imageWithContentsOfFile:path];
        if (img) {
            gSkinCache[key] = img;
            RSLog(@"skin: da nap %@ tu %@", key, path);
            return img;
        }
    }
    RSLog(@"skin: KHONG tim thay anh cho %@ (da thu %@)", key, RSAssetDirCandidates());
    return nil;
}

// Anh -> khoa reaction, dua tren TEN anh. Thu tu kiem tra quan trong:
// care truoc love (icon care co trai tim), angry truoc cac tu chung.
static NSString * _Nullable RSKeyForImageName(NSString *name) {
    if (![name isKindOfClass:[NSString class]] || name.length == 0) return nil;
    NSString *n = [name lowercaseString];
    BOOL mentionsReaction = [n containsString:@"reaction"] || [n containsString:@"emoji"];
    if ([n containsString:@"angry"] || [n containsString:@"anger"] || [n containsString:@"phann"]) {
        return mentionsReaction ? @"angry" : nil;
    }
    if ([n containsString:@"haha"] || [n containsString:@"laugh"]) {
        return mentionsReaction ? @"haha" : nil;
    }
    if ([n containsString:@"care"]) {
        return mentionsReaction ? @"care" : nil;
    }
    if ([n containsString:@"sad"] || [n containsString:@"cry"]) {
        return mentionsReaction ? @"sad" : nil;
    }
    if ([n containsString:@"wow"] || [n containsString:@"surpris"]) {
        return mentionsReaction ? @"wow" : nil;
    }
    if ([n containsString:@"love"] || [n containsString:@"heart"]) {
        return mentionsReaction ? @"love" : nil;
    }
    if ([n containsString:@"like"] || [n containsString:@"thumb"]) {
        return mentionsReaction ? @"like" : nil;
    }
    if (mentionsReaction) return @"";
    return nil;
}

#pragma mark - Quan ly quet (lop 2 + probe)

@interface RSManager : NSObject
@property (nonatomic, assign) BOOL started;
+ (instancetype)shared;
- (NSArray<UIWindow *> *)allWindows;
- (NSDictionary<NSString *, NSString *> *)labelToKey;
- (void)startScanner;
- (void)startFlushTimer;
- (void)flushTick;
- (void)scanTick;
- (void)scanView:(UIView *)view depth:(int)depth inControl:(BOOL)inControl foundKeys:(NSMutableSet<NSString *> *)foundKeys labelled:(NSMutableArray<NSDictionary *> *)labelled;
- (void)handleLabelledView:(UIView *)view key:(NSString *)key label:(NSString *)label;
- (UIView * _Nullable)existingOverlayIn:(UIView *)view;
- (UIView * _Nullable)anchorForView:(UIView *)view chain:(NSMutableArray<NSString *> *)chain;
- (void)dumpProbeWithLabelled:(NSArray<NSDictionary *> *)labelled;
- (void)dumpView:(UIView *)view depth:(int)depth lines:(NSMutableArray<NSString *> *)lines budget:(int *)budget;
@end

@implementation RSManager

+ (instancetype)shared {
    static RSManager *inst = nil;
    static dispatch_once_t once = 0;
    dispatch_once(&once, ^{ inst = [[RSManager alloc] init]; });
    return inst;
}

- (void)startScanner {
    if (self.started) return;
    self.started = YES;
    [NSTimer scheduledTimerWithTimeInterval:1.2 target:self selector:@selector(scanTick) userInfo:nil repeats:YES];
    RSLog(@"scanner: da khoi dong (chu ky 1.2s)");
}

- (void)startFlushTimer {
    [NSTimer scheduledTimerWithTimeInterval:2.5 target:self selector:@selector(flushTick) userInfo:nil repeats:YES];
    [self flushTick];
}

// Day buffer log + bo dem trang thai len CFPreferences (trang Cai dat doc)
// va ghi file state. Anh chup bo dem lay o luong chinh, ghi o gLogQueue.
- (void)flushTick {
    if (!gLogQueue) return;
    // Bo qua luot nay neu khong co dong log moi va bo dem khong doi —
    // tranh ghi CFPreferences lien tuc khi Facebook chi dang mo khong.
    static long lastFlushedSum = -1;
    long sum = gStatStartups + gStatImageHookHits + gStatImageReplaces
             + gStatDumpCount + gOverlayCount;
    if (!gCFDirty && sum == lastFlushedSum) return;
    lastFlushedSum = sum;
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.dateFormat = @"HH:mm:ss dd/MM/yyyy";
    NSDictionary<NSString *, id> *snap = @{
        RS_KEY_STAT_STARTUPS: @(gStatStartups),
        RS_KEY_STAT_IMAGE_HOOK_HITS: @(gStatImageHookHits),
        RS_KEY_STAT_IMAGE_REPLACES: @(gStatImageReplaces),
        RS_KEY_STAT_DUMP_COUNT: @(gStatDumpCount),
        RS_KEY_STAT_OVERLAY_COUNTS: gStatOverlayCounts ? [gStatOverlayCounts copy] : @{},
        RS_KEY_STAT_SETTINGS_SOURCE: RSLastPrefsSource() ?: @"mac-dinh",
        RS_KEY_STAT_UPDATED_AT: [fmt stringFromDate:[NSDate date]] ?: @"",
    };
    dispatch_async(gLogQueue, ^{
        RSWriteCFOnQueue(snap);
    });
}

- (NSArray<UIWindow *> *)allWindows {
    NSMutableArray<UIWindow *> *wins = [NSMutableArray array];
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) {
            [wins addObjectsFromArray:((UIWindowScene *)scene).windows];
        }
    }
    return wins;
}

- (void)scanTick {
    if (gLayer2Disabled) return;
    @try {
        if (!gEnabled) return;
        NSMutableSet<NSString *> *found = [NSMutableSet set];
        NSMutableArray<NSDictionary *> *labelled = [NSMutableArray array];
        for (UIWindow *win in [self allWindows]) {
            if (win.hidden) continue;
            [self scanView:win depth:0 inControl:NO foundKeys:found labelled:labelled];
        }
        if (found.count >= 4 && gPickerDumpArmed && gPickerDumps < 3) {
            gPickerDumpArmed = NO;
            gPickerDumps++;
            gStatDumpCount++;
            RSLog(@"probe: nghi ngo khay reaction (%lu loai: %@) — dump lan %d (moi cua so + chuoi superview)",
                  (unsigned long)found.count, [[found allObjects] componentsJoinedByString:@","], gPickerDumps);
            [self dumpProbeWithLabelled:labelled];
        }
        if (found.count == 0) gPickerDumpArmed = YES;
    } @catch (NSException *e) {
        gLayer2Disabled = YES;
        RSLogAlways(@"scanner: LOI %@ — da tat lop 2 de bao ve Facebook", e.name);
    }
}

- (NSDictionary<NSString *, NSString *> *)labelToKey {
    static NSDictionary<NSString *, NSString *> *map = nil;
    static dispatch_once_t once = 0;
    dispatch_once(&once, ^{
        map = @{
            @"like": @"like", @"thích": @"like",
            @"love": @"love", @"yêu thích": @"love",
            @"care": @"care", @"thương thương": @"care",
            @"haha": @"haha",
            @"wow": @"wow",
            @"sad": @"sad", @"buồn": @"sad",
            @"angry": @"angry", @"phẫn nộ": @"angry",
        };
    });
    return map;
}

- (void)scanView:(UIView *)view depth:(int)depth inControl:(BOOL)inControl foundKeys:(NSMutableSet<NSString *> *)foundKeys labelled:(NSMutableArray<NSDictionary *> *)labelled {
    if (!view || depth > 40) return;
    BOOL selfIsControl = [view isKindOfClass:[UIControl class]];
    NSString *label = view.accessibilityLabel;
    if (!inControl && [label isKindOfClass:[NSString class]] && label.length > 0) {
        NSString *norm = [[label stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
        NSString *key = [self labelToKey][norm];
        if (key) {
            BOOL isNewKey = ![foundKeys containsObject:key];
            [foundKeys addObject:key];
            if (isNewKey) {
                [labelled addObject:@{@"view": view, @"key": key, @"label": label}];
            }
            [self handleLabelledView:view key:key label:label];
        }
    }
    BOOL childInControl = inControl || selfIsControl;
    for (UIView *sub in view.subviews) {
        if (sub.tag == RS_OVERLAY_TAG) continue;
        [self scanView:sub depth:depth + 1 inControl:childInControl foundKeys:foundKeys labelled:labelled];
    }
}

// Tim lop phu da dat TRUC TIEP trong view (khong de quy — viewWithTag de quy
// co the nham lop phu cua reaction khac nam sau ben trong cung 1 neo lon).
- (UIView * _Nullable)existingOverlayIn:(UIView *)view {
    for (UIView *sub in view.subviews) {
        if (sub.tag == RS_OVERLAY_TAG) return sub;
    }
    return nil;
}

// Leo chuoi superview tu view len toi cua so, ghi tung muc vao chain.
// Tra ve view NEO: view cha gan nhat (khong phai chinh view) co ca hai
// chieu trong 14–64pt; du phong: view cha gan nhat co chieu cao 14–64pt
// va chieu ngang >= 14pt (truong hop neo la thanh khay ngang dai).
- (UIView * _Nullable)anchorForView:(UIView *)view chain:(NSMutableArray<NSString *> *)chain {
    UIView *cur = view;
    UIView *fallback = nil;
    int level = 0;
    while (cur && level < 40) {
        NSString *lbl = [cur.accessibilityLabel isKindOfClass:[NSString class]] ? cur.accessibilityLabel : @"";
        [chain addObject:[NSString stringWithFormat:@"  [%d] %@ f=%@ label='%@'%@",
                          level, NSStringFromClass([cur class]),
                          NSStringFromCGRect(cur.frame), lbl,
                          [cur isKindOfClass:[UIWindow class]] ? @" (WINDOW)" : @""]];
        if (cur != view) {
            CGSize s = cur.bounds.size;
            if (s.width >= 14 && s.width <= 64 && s.height >= 14 && s.height <= 64) {
                return cur;
            }
            if (!fallback && s.width >= 14 && s.height >= 14 && s.height <= 64) {
                fallback = cur;
            }
        }
        cur = cur.superview;
        level++;
    }
    return fallback;
}

- (void)handleLabelledView:(UIView *)view key:(NSString *)key label:(NSString *)label {
    // Truong hop 1: view mang nhan co kich thuoc that — phu len chinh no
    // (hanh vi 1.0.0, dung cho icon tong ket duoi bai viet).
    if (view.bounds.size.width >= 4 && view.bounds.size.height >= 4) {
        UIView *existing = [self existingOverlayIn:view];
        if (existing) {
            existing.frame = view.bounds;
            return;
        }
        UIImage *img = RSSkinImage(key);
        if (!img) return;
        UIImageView *overlay = [[UIImageView alloc] initWithImage:img];
        overlay.tag = RS_OVERLAY_TAG;
        overlay.frame = view.bounds;
        overlay.contentMode = UIViewContentModeScaleAspectFit;
        overlay.userInteractionEnabled = NO;
        overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [view addSubview:overlay];
        gOverlayCount++;
        gStatOverlayCounts[key] = @([gStatOverlayCounts[key] longValue] + 1);
        RSLog(@"overlay: phu %@ len %@ (label '%@', frame %@)",
              key, NSStringFromClass([view class]), label,
              NSStringFromCGRect(view.frame));
        return;
    }
    // Truong hop 2 (LOI 1.0.0): view mang nhan kich thuoc 0x0 — phu len do
    // la vo hinh. Leo chuoi superview tim NEO co kich thuoc that.
    NSMutableArray<NSString *> *chain = [NSMutableArray array];
    UIView *anchor = [self anchorForView:view chain:chain];
    BOOL firstForKey = ![gChainLoggedKeys containsObject:key];
    if (firstForKey) [gChainLoggedKeys addObject:key];
    if (!anchor) {
        if (firstForKey) {
            RSLog(@"overlay: '%@' (%@) view 0x0, KHONG tim thay neo (no-anchor) — chuoi superview:\n%@",
                  label, key, [chain componentsJoinedByString:@"\n"]);
        }
        return;
    }
    if ([self existingOverlayIn:anchor]) {
        // Neo da co lop phu (ComponentKit tai tao view nhan lien tuc, hoac
        // nhieu nhan dung chung 1 neo) — khong phu trung.
        return;
    }
    UIImage *img = RSSkinImage(key);
    if (!img) return;
    CGFloat side = MIN(anchor.bounds.size.height, 48.0);
    side = MIN(side, anchor.bounds.size.width);
    if (side < 8) return;
    UIImageView *overlay = [[UIImageView alloc] initWithImage:img];
    overlay.tag = RS_OVERLAY_TAG;
    overlay.contentMode = UIViewContentModeScaleAspectFit;
    overlay.userInteractionEnabled = NO;
    overlay.frame = CGRectMake((anchor.bounds.size.width - side) / 2.0,
                               (anchor.bounds.size.height - side) / 2.0,
                               side, side);
    [anchor addSubview:overlay];
    [anchor bringSubviewToFront:overlay];
    gOverlayCount++;
    gStatOverlayCounts[key] = @([gStatOverlayCounts[key] longValue] + 1);
    RSLog(@"overlay: phu %@ len NEO %@ (label '%@', neo frame %@, view goc frame %@)",
          key, NSStringFromClass([anchor class]), label,
          NSStringFromCGRect(anchor.frame), NSStringFromCGRect(view.frame));
    if (firstForKey) {
        RSLog(@"overlay: chuoi superview cua '%@' (%@) — neo la muc in dam:\n%@",
              label, key, [chain componentsJoinedByString:@"\n"]);
    }
}

- (void)dumpProbeWithLabelled:(NSArray<NSDictionary *> *)labelled {
    // Phan 1: tung view mang nhan — chuoi superview day du + cay con cua no.
    // Day la du lieu neo ma 1.0.0 thieu (dump cu chi di cay chinh cua
    // FBShakeWindow va bi cat o 20 dong).
    for (NSDictionary *item in labelled) {
        UIView *v = item[@"view"];
        NSString *key = item[@"key"];
        NSString *label = item[@"label"];
        NSMutableArray<NSString *> *chain = [NSMutableArray array];
        [self anchorForView:v chain:chain];
        RSLog(@"probe-view: '%@' (%@) window=%@ | chuoi superview:\n%@",
              label, key,
              v.window ? NSStringFromClass([v.window class]) : @"(khong co window)",
              [chain componentsJoinedByString:@"\n"]);
        NSMutableArray<NSString *> *lines = [NSMutableArray array];
        int budget = 120;
        [self dumpView:v depth:0 lines:lines budget:&budget];
        RSLog(@"probe-view: cay con cua '%@' (%@) (%lu dong):\n%@",
              label, key, (unsigned long)lines.count,
              [lines componentsJoinedByString:@"\n"]);
    }
    // Phan 2: MOI cua so (khong chi cua so khoa) — khay reaction co the nam
    // o cua so rieng. Bo qua cay con cua UITextView (o nhiem log nhu ban
    // 1.0.0 bi cay UITextView cua bang RS chiem dump).
    for (UIWindow *win in [self allWindows]) {
        if (win.hidden) continue;
        NSMutableArray<NSString *> *lines = [NSMutableArray array];
        int budget = 400;
        [self dumpView:win depth:0 lines:lines budget:&budget];
        RSLog(@"probe: cay view cua so %@ (%lu dong):\n%@", NSStringFromClass([win class]),
              (unsigned long)lines.count, [lines componentsJoinedByString:@"\n"]);
    }
}

- (void)dumpView:(UIView *)view depth:(int)depth lines:(NSMutableArray<NSString *> *)lines budget:(int *)budget {
    if (!view || *budget <= 0 || depth > 12) return;
    (*budget)--;
    NSMutableString *indent = [NSMutableString string];
    for (int i = 0; i < depth; i++) [indent appendString:@"  "];
    NSString *label = [view.accessibilityLabel isKindOfClass:[NSString class]] ? view.accessibilityLabel : @"";
    NSString *extra = @"";
    if ([view isKindOfClass:[UIImageView class]]) {
        UIImage *im = ((UIImageView *)view).image;
        extra = im ? [NSString stringWithFormat:@" image=%@", im] : @" image=nil";
    }
    // Facebook ve bang ComponentKit + lop C++ (FBRichTextLayer khong phoi
    // chuoi qua ObjC — ClownEdit da chung minh). Reaction rat co the la
    // drawable Keyframes/KF ve thang len layer nen probe ghi ca class cua
    // layer.contents (CGImage / KFImage / drawable la) + so sublayer.
    // KHONG cat view 0x0 mang nhan reaction: chinh chung la dau moi.
    id contents = view.layer.contents;
    NSString *contentsInfo = contents
        ? [NSString stringWithFormat:@" contents=%@", NSStringFromClass([contents class])]
        : @" contents=-";
    [lines addObject:[NSString stringWithFormat:@"%@%@ f=%@ label='%@' layer=%@ sublayers=%lu%@%@",
                      indent, NSStringFromClass([view class]), NSStringFromCGRect(view.frame),
                      label, NSStringFromClass([view.layer class]),
                      (unsigned long)view.layer.sublayers.count, contentsInfo, extra]];
    if (depth > 0 && [view isKindOfClass:[UITextView class]]) {
        [lines addObject:[NSString stringWithFormat:@"%@  (bo qua cay con UITextView)", indent]];
        return;
    }
    for (UIView *sub in view.subviews) {
        if (sub.tag == RS_OVERLAY_TAG) continue;
        [self dumpView:sub depth:depth + 1 lines:lines budget:budget];
    }
}

@end

#pragma mark - Lop 1: moc UIImage imageNamed

static UIImage * _Nullable RSReplacementForName(NSString *name) {
    if (!gEnabled || gLayer1Disabled || gInImageHook) return nil;
    if (![name isKindOfClass:[NSString class]]) return nil;
    NSString *key = nil;
    @try {
        key = RSKeyForImageName(name);
    } @catch (NSException *e) {
        gLayer1Disabled = YES;
        RSLogAlways(@"lop1: loi khi khop ten anh (%@) — tat lop 1", e.name);
        return nil;
    }
    if (!key) return nil;
    gImageHookFireCount++;
    gStatImageHookHits++;
    if (key.length == 0) {
        // Ten co "reaction"/"emoji" nhung khong khop loai nao: probe thuan.
        if (![gSeenImageNames containsObject:name]) {
            [gSeenImageNames addObject:name];
            RSLog(@"probe-img: ten anh reaction chua khop loai: '%@'", name);
        }
        return nil;
    }
    if (![gSeenImageNames containsObject:name]) {
        [gSeenImageNames addObject:name];
        NSArray<NSString *> *stack = [NSThread callStackSymbols];
        NSUInteger take = MIN(stack.count, (NSUInteger)8);
        RSLog(@"probe-img: '%@' -> %@ | stack: %@", name, key,
              [[stack subarrayWithRange:NSMakeRange(0, take)] componentsJoinedByString:@" | "]);
    }
    gInImageHook = YES;
    UIImage *img = RSSkinImage(key);
    gInImageHook = NO;
    if (img) {
        gReplaceCount++;
        gStatImageReplaces++;
    }
    return img;
}

%hook UIImage

+ (UIImage *)imageNamed:(NSString *)name {
    UIImage *rep = RSReplacementForName(name);
    if (rep) return rep;
    return %orig;
}

+ (UIImage *)imageNamed:(NSString *)name inBundle:(NSBundle *)bundle compatibleWithTraitCollection:(UITraitCollection *)traitCollection {
    UIImage *rep = RSReplacementForName(name);
    if (rep) return rep;
    return %orig;
}

%end

#pragma mark - Khoi dong

%ctor {
    @autoreleasepool {
        gLogQueue = dispatch_queue_create("com.anhdang.fbreactionskin.log", DISPATCH_QUEUE_SERIAL);
        gSeenImageNames = [NSMutableSet set];
        gChainLoggedKeys = [NSMutableSet set];
        gStatOverlayCounts = [NSMutableDictionary dictionary];
        RSLoadState();
        gStatStartups++;
        RSReloadPrefs();
        RSCheckClearRequest();
        RSLogAlways(@"=== FBReactionSkin %@ khoi dong trong %@ | enabled=%d debugLog=%d ===",
                    RS_VERSION, [[NSBundle mainBundle] bundleIdentifier], gEnabled, gDebugLog);
        RSLogAlways(@"prefs: nguon doc cai dat = %@", RSLastPrefsSource());
        RSLogAlways(@"hooks: UIImage imageNamed x2 da cai (lop 1); scanner lop 2 se chay sau khi app active; nhat ky xem o Cai dat > FBReactionSkin > Nhat ky (khong con nut noi trong Facebook)");
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                        RSPrefsChangedCallback, RS_PREFS_CHANGED_NOTIFICATION,
                                        NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            @try {
                [[RSManager shared] startScanner];
                [[RSManager shared] startFlushTimer];
            } @catch (NSException *e) {
                gLayer2Disabled = YES;
                RSLogAlways(@"khoi dong scanner loi %@ — tat lop 2", e.name);
            }
        });
    }
}
