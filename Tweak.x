// Tweak.x — FBReactionSkin 1.0.2 (com.anhdang.fbreactionskin)
// Doi HINH 7 reaction co san cua Facebook (Like, Love, Care, Haha, Wow, Sad,
// Angry) sang phong cach Cinematic bong kinh — chi doi phan hien thi tren may
// nay, bam vao van gui dung loai reaction goc len server.
//
// Thay doi 1.0.2 (theo log may that cua 1.0.1, phien 2026-12-08 02:43 — anh
// bao "van loi", hinh chua doi):
//  - CHOT CAU TRUC: ca 7 view mang nhan reaction KHONG phai icon — moi view
//    la UIView {0,0} chi chua 1 UILabel co kich thuoc bang dung do dai TEN
//    reaction (Thich 30.7x13.3, Thuong thuong 83x13.3...). Chung la thanh
//    phan NHAN CHU. Phu hinh len khung view la vo nghia (1.0.0+1.0.1 da dat
//    21 lop phu vo hinh) -> BO HAN co che phu hinh len view/neo.
//  - Ca 7 view nhan dung chung 1 view cha: UIView {{28,y},{334,0}} nam truc
//    tiep duoi FBNewsFeedView, LAYER cua no co 15 sublayer. 334pt ~ chieu
//    rong khay reaction — hinh hoc icon that gan nhu chac chan nam trong
//    cay LAYER cua container nay (chua vong nao dump cay layer ca).
//  - PROBE MOI (trong tam vong nay): khi tim thay container, dump de quy
//    cay LAYER cua no (class, frame layer, class cua contents, name, an,
//    zPosition). Dump toi da 3 lan/phien + dump them moi khi cau truc
//    layer thay doi dang ke (so sublayer hoac frame bat ky sublayer nao).
//    Cung dump cay layer cua cac view khac co layer 10–20 sublayer va
//    chieu rong 300–360 khi nghi ngo khay dang mo.
//  - THU THAY HINH O TANG LAYER: tu cay layer cua container, tim cac layer
//    ung vien icon = layer (hoac layer chau) co contents, khung gan vuong
//    28–56pt, xep thanh 1 hang ngang; sap xep theo x, 7 layer dau tien
//    tu trai sang phai lan luot la like, love, care, haha, wow, sad,
//    angry. Moi loai them 1 CALayer con ten "RSkin.<loai>" (contents =
//    CGImage Cinematic, contentsGravity resizeAspect) vao superlayer cua
//    layer icon goc, frame = frame cua layer goc trong he toa do cua
//    superlayer do, zPosition tren cac layer anh em; layer goc chi bi an
//    (opacity 0) khi no la layer la chua contents (ghi log ro da an gi).
//    Quet lai moi 1.2s de kiem tra/sua theo ten "RSkin.*" — khong trung.
//    Khong gom duoc thanh 1 hang sach thi ghi "no-row" kem dump layer va
//    khong dat gi ca (ket qua probe thuan cho luot quet do).
//  - Kenh log o Cai dat GIU NGUYEN (1.0.1 da chung minh: nguon thang la
//    file prefs bi giu trong container Facebook; CFPreferences chua cho ra
//    gi doc duoc). Doc prefs bang file thang + log Documents giu nguyen.

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import "RSShared.h"

#pragma mark - Trang thai toan cuc

static BOOL gEnabled = YES;
static BOOL gDebugLog = YES;
static BOOL gLayer1Disabled = NO;
static BOOL gScannerDisabled = NO;
static long gReplaceCount = 0;        // phien nay: so lan lop 1 thay hinh
static long gImageHookFireCount = 0;  // phien nay: so lan moc anh khop
static long gLayerPlaceCount = 0;     // phien nay: so lan dat layer RSkin
static int gPickerDumps = 0;          // phien nay: so lan dump probe view
static int gLayerDumps = 0;           // phien nay: so lan dump cay layer
static BOOL gPickerDumpArmed = YES;
static dispatch_queue_t gLogQueue = NULL;
static NSMutableSet<NSString *> *gSeenImageNames = nil;
static NSMutableDictionary<NSString *, UIImage *> *gSkinCache = nil;
static __thread BOOL gInImageHook = NO;

// Trang thai ben vung (luu o Documents/FBReactionSkin-state.plist, cong bo
// qua CFPreferences cho trang Cai dat doc).
static long gStatStartups = 0;
static long gStatImageHookHits = 0;
static long gStatImageReplaces = 0;
static long gStatDumpCount = 0;
static long gStatLayerDumpCount = 0;
static NSMutableDictionary<NSString *, NSNumber *> *gStatLayerCounts = nil;
static double gHandledClearTime = 0;
static double gPendingClearTime = 0;

// Theo doi container reaction (chi cham tren luong chinh, trong scanTick).
static NSString *gLastLayerSignature = nil;
static NSInteger gLastLabelKindCount = -1;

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
    gStatLayerDumpCount = [state[RS_KEY_STAT_LAYER_DUMP_COUNT] longValue];
    gHandledClearTime = [state[RS_KEY_CLEAR_REQUEST_TIME] doubleValue];
    NSDictionary *counts = state[RS_KEY_STAT_LAYER_COUNTS];
    if (![counts isKindOfClass:[NSDictionary class]]) {
        counts = state[RS_KEY_STAT_OVERLAY_COUNTS]; // tuong thich 1.0.1 tro ve truoc
    }
    if ([counts isKindOfClass:[NSDictionary class]]) {
        gStatLayerCounts = [counts mutableCopy];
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
    // sandbox Facebook — giu nguyen hanh vi cac ban truoc).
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
    gStatLayerDumpCount = 0;
    [gStatLayerCounts removeAllObjects];
    gReplaceCount = 0;
    gLayerPlaceCount = 0;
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

#pragma mark - Quan ly quet (probe view + probe/skin tang LAYER)

@interface RSManager : NSObject
@property (nonatomic, assign) BOOL started;
+ (instancetype)shared;
- (NSArray<UIWindow *> *)allWindows;
- (NSDictionary<NSString *, NSString *> *)labelToKey;
- (NSArray<NSString *> *)typeOrder;
- (void)startScanner;
- (void)startFlushTimer;
- (void)flushTick;
- (void)scanTick;
- (void)scanView:(UIView *)view depth:(int)depth inControl:(BOOL)inControl foundKeys:(NSMutableSet<NSString *> *)foundKeys labelled:(NSMutableArray<NSDictionary *> *)labelled container:(UIView * _Nullable * _Nullable)container others:(NSMutableArray<UIView *> *)others;
- (BOOL)isContainerParent:(UIView *)parent;
- (void)processContainer:(UIView *)container labelKinds:(NSInteger)labelKinds;
- (void)processOtherContainer:(UIView *)view;
- (NSString *)layerSignatureForLayer:(CALayer *)layer;
- (void)appendSignatureForLayer:(CALayer *)layer depth:(int)depth into:(NSMutableString *)sig;
- (void)dumpLayerTree:(CALayer *)layer rootLabel:(NSString *)rootLabel;
- (void)dumpLayer:(CALayer *)layer depth:(int)depth lines:(NSMutableArray<NSString *> *)lines budget:(int *)budget;
- (NSString *)contentsClassOfLayer:(CALayer *)layer;
- (void)collectCandidatesInLayer:(CALayer *)layer containerLayer:(CALayer *)containerLayer depth:(int)depth into:(NSMutableArray<NSDictionary *> *)into;
- (NSArray<NSDictionary *> * _Nullable)iconRowInContainerLayer:(CALayer *)containerLayer;
- (void)attemptLayerSkinOnContainer:(UIView *)container;
- (BOOL)placeSkinForType:(NSString *)type onIconLayer:(CALayer *)iconLayer containerLayer:(CALayer *)containerLayer;
- (void)dumpProbeWithLabelled:(NSArray<NSDictionary *> *)labelled;
- (void)dumpView:(UIView *)view depth:(int)depth lines:(NSMutableArray<NSString *> *)lines budget:(int *)budget;
- (void)logSuperviewChainOfView:(UIView *)view key:(NSString *)key label:(NSString *)label;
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
    static long lastFlushedSum = -1;
    long sum = gStatStartups + gStatImageHookHits + gStatImageReplaces
             + gStatDumpCount + gStatLayerDumpCount + gLayerPlaceCount;
    if (!gCFDirty && sum == lastFlushedSum) return;
    lastFlushedSum = sum;
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.dateFormat = @"HH:mm:ss dd/MM/yyyy";
    NSDictionary<NSString *, id> *snap = @{
        RS_KEY_STAT_STARTUPS: @(gStatStartups),
        RS_KEY_STAT_IMAGE_HOOK_HITS: @(gStatImageHookHits),
        RS_KEY_STAT_IMAGE_REPLACES: @(gStatImageReplaces),
        RS_KEY_STAT_DUMP_COUNT: @(gStatDumpCount),
        RS_KEY_STAT_LAYER_DUMP_COUNT: @(gStatLayerDumpCount),
        RS_KEY_STAT_LAYER_COUNTS: gStatLayerCounts ? [gStatLayerCounts copy] : @{},
        RS_KEY_STAT_OVERLAY_COUNTS: gStatLayerCounts ? [gStatLayerCounts copy] : @{},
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

- (NSArray<NSString *> *)typeOrder {
    return @[@"like", @"love", @"care", @"haha", @"wow", @"sad", @"angry"];
}

#pragma mark Quet cay view — chi de DINH VI container, khong phu hinh nua

// View cha truc tiep cua view nhan co phai la container da biet tu log
// 1.0.1 khong: UIView ngang 300–360, cao 0, nam truc tiep duoi
// FBNewsFeedView, layer co nhieu sublayer (15 o phien do).
- (BOOL)isContainerParent:(UIView *)parent {
    if (!parent) return NO;
    CGFloat w = parent.bounds.size.width;
    if (w < 300 || w > 360) return NO;
    if (![NSStringFromClass([parent.superview class]) isEqualToString:@"FBNewsFeedView"]) return NO;
    return YES;
}

- (void)scanView:(UIView *)view depth:(int)depth inControl:(BOOL)inControl foundKeys:(NSMutableSet<NSString *> *)foundKeys labelled:(NSMutableArray<NSDictionary *> *)labelled container:(UIView * _Nullable * _Nullable)container others:(NSMutableArray<UIView *> *)others {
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
            // Dinh vi container: view cha [1] cua view nhan.
            if (container && !*container && [self isContainerParent:view.superview]) {
                *container = view.superview;
            }
        }
    }
    // Ung vien container phu cho probe: view ngang 300–360 ma layer co
    // 10–20 sublayer (khay dang mo co the la 1 view khac container chinh).
    if (others && view.bounds.size.width >= 300 && view.bounds.size.width <= 360) {
        NSUInteger subs = view.layer.sublayers.count;
        if (subs >= 10 && subs <= 20 && view != (container ? *container : nil)) {
            if (![others containsObject:view] && others.count < 3) {
                [others addObject:view];
            }
        }
    }
    BOOL childInControl = inControl || selfIsControl;
    for (UIView *sub in view.subviews) {
        [self scanView:sub depth:depth + 1 inControl:childInControl foundKeys:foundKeys labelled:labelled container:container others:others];
    }
}

- (void)scanTick {
    if (gScannerDisabled) return;
    @try {
        if (!gEnabled) return;
        NSMutableSet<NSString *> *found = [NSMutableSet set];
        NSMutableArray<NSDictionary *> *labelled = [NSMutableArray array];
        NSMutableArray<UIView *> *others = [NSMutableArray array];
        UIView *container = nil;
        for (UIWindow *win in [self allWindows]) {
            if (win.hidden) continue;
            [self scanView:win depth:0 inControl:NO foundKeys:found labelled:labelled container:&container others:others];
        }
        if (found.count >= 4 && gPickerDumpArmed && gPickerDumps < 3) {
            gPickerDumpArmed = NO;
            gPickerDumps++;
            gStatDumpCount++;
            RSLog(@"probe: nghi ngo cum reaction (%lu loai: %@) — dump view lan %d (chuoi superview + moi cua so)",
                  (unsigned long)found.count, [[found allObjects] componentsJoinedByString:@","], gPickerDumps);
            [self dumpProbeWithLabelled:labelled];
        }
        if (found.count == 0) gPickerDumpArmed = YES;
        // Xu ly container: probe cay layer + thu thay hinh o tang layer.
        if (container) {
            [self processContainer:container labelKinds:(NSInteger)found.count];
        } else {
            gLastLabelKindCount = (NSInteger)found.count;
        }
        // Container phu: chi dump probe (khong dat hinh) de tim khay dang mo.
        for (UIView *other in others) {
            if (other == container) continue;
            [self processOtherContainer:other];
        }
    } @catch (NSException *e) {
        gScannerDisabled = YES;
        RSLogAlways(@"scanner: LOI %@ — da tat scanner de bao ve Facebook", e.name);
    }
}

#pragma mark Probe cay LAYER cua container

- (NSString *)contentsClassOfLayer:(CALayer *)layer {
    @try {
        id contents = layer.contents;
        if (!contents) return @"-";
        return NSStringFromClass([contents class]) ?: @"?";
    } @catch (NSException *e) {
        return @"(loi doc contents)";
    }
}

- (void)dumpLayer:(CALayer *)layer depth:(int)depth lines:(NSMutableArray<NSString *> *)lines budget:(int *)budget {
    if (!layer || *budget <= 0 || depth > 4) return;
    (*budget)--;
    NSMutableString *indent = [NSMutableString string];
    for (int i = 0; i < depth; i++) [indent appendString:@"  "];
    NSString *name = layer.name ?: @"";
    [lines addObject:[NSString stringWithFormat:@"%@%@ name='%@' frame=%@ bounds=%@ contents=%@ sublayers=%lu hidden=%d opacity=%.2f z=%.1f",
                      indent, NSStringFromClass([layer class]), name,
                      NSStringFromCGRect(layer.frame), NSStringFromCGRect(layer.bounds),
                      [self contentsClassOfLayer:layer],
                      (unsigned long)layer.sublayers.count,
                      layer.hidden ? 1 : 0, layer.opacity, layer.zPosition]];
    for (CALayer *sub in layer.sublayers) {
        [self dumpLayer:sub depth:depth + 1 lines:lines budget:budget];
    }
}

- (void)dumpLayerTree:(CALayer *)layer rootLabel:(NSString *)rootLabel {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    int budget = 200;
    [self dumpLayer:layer depth:0 lines:lines budget:&budget];
    gLayerDumps++;
    gStatLayerDumpCount++;
    RSLog(@"probe-layer: cay layer cua %@ (%lu dong):\n%@",
          rootLabel, (unsigned long)lines.count,
          [lines componentsJoinedByString:@"\n"]);
}

- (void)appendSignatureForLayer:(CALayer *)layer depth:(int)depth into:(NSMutableString *)sig {
    if (!layer || depth > 3) return;
    CGRect f = layer.frame;
    [sig appendFormat:@"|%@:%.0f,%.0f,%.0f,%.0f:%@:%lu",
     NSStringFromClass([layer class]), f.origin.x, f.origin.y,
     f.size.width, f.size.height,
     layer.contents ? @"c" : @"-", (unsigned long)layer.sublayers.count];
    for (CALayer *sub in layer.sublayers) {
        [self appendSignatureForLayer:sub depth:depth + 1 into:sig];
    }
}

- (NSString *)layerSignatureForLayer:(CALayer *)layer {
    NSMutableString *sig = [NSMutableString string];
    [self appendSignatureForLayer:layer depth:0 into:sig];
    return sig;
}

- (void)processContainer:(UIView *)container labelKinds:(NSInteger)labelKinds {
    CALayer *root = container.layer;
    NSString *sig = [self layerSignatureForLayer:root];
    BOOL changed = ![sig isEqualToString:gLastLayerSignature ?: @""];
    BOOL labelStateChanged = (labelKinds >= 4) != (gLastLabelKindCount >= 4);
    if (changed) {
        // Dump co tran: 3 lan dau + cac lan thay doi dang ke, tong tran 8.
        if (gLayerDumps < 8) {
            RSLog(@"probe-layer: container tim thay (view %@ frame %@, layer %lu sublayer) — cau truc layer %@; so loai nhan phien nay=%ld (phien truoc=%ld)",
                  NSStringFromClass([container class]), NSStringFromCGRect(container.frame),
                  (unsigned long)root.sublayers.count,
                  gLastLayerSignature ? @"THAY DOI" : @"lan dau",
                  (long)labelKinds, (long)gLastLabelKindCount);
            [self dumpLayerTree:root rootLabel:[NSString stringWithFormat:@"container (view %@)", NSStringFromClass([container class])]];
        }
        gLastLayerSignature = sig;
    } else if (labelStateChanged) {
        RSLog(@"probe-layer: container khong doi cau truc layer; so loai nhan doi trang thai: %ld -> %ld (khay mo/dong khong lam doi geometry layer cua container nay)",
              (long)gLastLabelKindCount, (long)labelKinds);
    }
    gLastLabelKindCount = labelKinds;
    // Thu thay hinh o tang layer moi luot quet (tu kiem tra trung theo ten).
    [self attemptLayerSkinOnContainer:container];
}

- (void)processOtherContainer:(UIView *)view {
    // Chi dump khi cau truc khac container chinh va chua dump qua nhieu.
    // Dung cung chu ky signature de tranh spam: key theo dia chi view la
    // khong on dinh (CK tai tao view), nen gioi han bang tong so dump.
    if (gLayerDumps >= 8) return;
    static NSTimeInterval lastOtherDump = 0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - lastOtherDump < 10) return;
    lastOtherDump = now;
    RSLog(@"probe-layer: ung vien container phu %@ frame %@ layer %lu sublayer — dump cay layer",
          NSStringFromClass([view class]), NSStringFromCGRect(view.frame),
          (unsigned long)view.layer.sublayers.count);
    [self dumpLayerTree:view.layer rootLabel:[NSString stringWithFormat:@"ung vien phu %@", NSStringFromClass([view class])]];
}

#pragma mark Thu thay hinh o tang LAYER

// Gom ung vien icon tu cay layer cua container: layer co contents, khung
// gan vuong 28–56pt. Frame quy ve he toa do cua containerLayer de xet hang.
- (void)collectCandidatesInLayer:(CALayer *)layer containerLayer:(CALayer *)containerLayer depth:(int)depth into:(NSMutableArray<NSDictionary *> *)into {
    if (!layer || depth > 3) return;
    for (CALayer *sub in layer.sublayers) {
        if (sub.name && [sub.name hasPrefix:@"RSkin."]) continue;
        @try {
            if (sub.contents) {
                CGRect f = sub.frame;
                CGFloat w = f.size.width, h = f.size.height;
                if (w >= 28 && w <= 56 && h >= 28 && h <= 56 && fabs(w - h) <= 8) {
                    CGRect inContainer = [containerLayer convertRect:sub.bounds fromLayer:sub];
                    [into addObject:@{@"layer": sub, @"rect": [NSValue valueWithCGRect:inContainer]}];
                }
            }
        } @catch (NSException *e) {
            (void)e;
        }
        [self collectCandidatesInLayer:sub containerLayer:containerLayer depth:depth + 1 into:into];
    }
}

// Chon 1 hang ngang sach tu cac ung vien: nhom theo tam y (chenh <= 12pt),
// lay nhom dong nhat; nhom phai co >= 7 layer. Tra ve 7 layer dau sap theo x.
- (NSArray<NSDictionary *> * _Nullable)iconRowInContainerLayer:(CALayer *)containerLayer {
    NSMutableArray<NSDictionary *> *all = [NSMutableArray array];
    [self collectCandidatesInLayer:containerLayer containerLayer:containerLayer depth:0 into:all];
    if (all.count < 7) return nil;
    NSArray<NSDictionary *> *best = nil;
    for (NSDictionary *cand in all) {
        CGFloat cy = CGRectGetMidY([cand[@"rect"] CGRectValue]);
        NSMutableArray<NSDictionary *> *row = [NSMutableArray array];
        for (NSDictionary *o in all) {
            CGFloat ocy = CGRectGetMidY([o[@"rect"] CGRectValue]);
            if (fabs(ocy - cy) <= 12) [row addObject:o];
        }
        if (!best || row.count > best.count) best = row;
    }
    if (!best || best.count < 7) return nil;
    NSArray<NSDictionary *> *sorted = [best sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        CGFloat ax = CGRectGetMinX([a[@"rect"] CGRectValue]);
        CGFloat bx = CGRectGetMinX([b[@"rect"] CGRectValue]);
        if (ax < bx) return NSOrderedAscending;
        if (ax > bx) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    return [sorted subarrayWithRange:NSMakeRange(0, 7)];
}

- (void)attemptLayerSkinOnContainer:(UIView *)container {
    CALayer *root = container.layer;
    NSArray<NSDictionary *> *row = [self iconRowInContainerLayer:root];
    if (!row) {
        // Chi ghi no-row khi cau truc vua thay doi (tranh spam moi 1.2s) —
        // processContainer da cap nhat gLastLayerSignature truoc khi goi.
        static NSString *lastNoRowSig = nil;
        NSString *sig = gLastLayerSignature ?: @"";
        if (![sig isEqualToString:lastNoRowSig ?: @""]) {
            lastNoRowSig = sig;
            NSMutableArray<NSString *> *lines = [NSMutableArray array];
            int budget = 200;
            [self dumpLayer:root depth:0 lines:lines budget:&budget];
            RSLog(@"skin-layer: no-row — khong gom duoc hang icon sach (can >=7 layer contents gan vuong 28-56pt cung hang) trong container; dump layer kem theo (%lu dong):\n%@",
                  (unsigned long)lines.count, [lines componentsJoinedByString:@"\n"]);
        }
        return;
    }
    NSArray<NSString *> *order = [self typeOrder];
    for (NSUInteger i = 0; i < row.count; i++) {
        CALayer *icon = row[i][@"layer"];
        NSString *type = order[i];
        [self placeSkinForType:type onIconLayer:icon containerLayer:root];
    }
}

// Dat 1 CALayer RSkin.<type> len tren layer icon goc. Tra ve YES neu vua
// dat moi (NO neu da co san hoac khong dat duoc).
- (BOOL)placeSkinForType:(NSString *)type onIconLayer:(CALayer *)iconLayer containerLayer:(CALayer *)containerLayer {
    CALayer *parent = iconLayer.superlayer;
    if (!parent) return NO;
    NSString *skinName = [NSString stringWithFormat:@"RSkin.%@", type];
    for (CALayer *sib in parent.sublayers) {
        if ([sib.name isEqualToString:skinName]) {
            // Da co lop skin cho loai nay trong cung superlayer: chi can
            // chac chan layer goc (neu la la) dang bi an, roi thoi.
            if (iconLayer.sublayers.count == 0 && iconLayer.contents && iconLayer.opacity != 0) {
                iconLayer.opacity = 0;
                RSLog(@"skin-layer: %@ — da co RSkin san, an lai layer goc %@ frame %@",
                      type, NSStringFromClass([iconLayer class]), NSStringFromCGRect(iconLayer.frame));
            }
            return NO;
        }
    }
    UIImage *img = RSSkinImage(type);
    if (!img) return NO;
    CALayer *skin = [CALayer layer];
    skin.name = skinName;
    skin.contents = (id)img.CGImage;
    skin.contentsGravity = kCAGravityResizeAspect;
    skin.frame = iconLayer.frame;
    CGFloat maxZ = iconLayer.zPosition;
    for (CALayer *sib in parent.sublayers) {
        if (sib.zPosition > maxZ) maxZ = sib.zPosition;
    }
    skin.zPosition = maxZ + 1;
    [parent addSublayer:skin];
    BOOL hidOriginal = NO;
    if (iconLayer.sublayers.count == 0 && iconLayer.contents) {
        iconLayer.opacity = 0;
        hidOriginal = YES;
    }
    gLayerPlaceCount++;
    gStatLayerCounts[type] = @([gStatLayerCounts[type] longValue] + 1);
    CGRect inContainer = [containerLayer convertRect:iconLayer.bounds fromLayer:iconLayer];
    RSLog(@"skin-layer: dat %@ — layer dich: %@ frame(trong superlayer)=%@ frame(trong container)=%@ superlayer=%@ anLayerGoc=%d",
          type, NSStringFromClass([iconLayer class]),
          NSStringFromCGRect(iconLayer.frame), NSStringFromCGRect(inContainer),
          NSStringFromClass([parent class]), hidOriginal ? 1 : 0);
    return YES;
}

#pragma mark Probe view (giu tu 1.0.1 — chi de bo canh, khong phu hinh)

- (void)logSuperviewChainOfView:(UIView *)view key:(NSString *)key label:(NSString *)label {
    NSMutableArray<NSString *> *chain = [NSMutableArray array];
    UIView *cur = view;
    int level = 0;
    while (cur && level < 40) {
        NSString *lbl = [cur.accessibilityLabel isKindOfClass:[NSString class]] ? cur.accessibilityLabel : @"";
        [chain addObject:[NSString stringWithFormat:@"  [%d] %@ f=%@ label='%@'%@",
                          level, NSStringFromClass([cur class]),
                          NSStringFromCGRect(cur.frame), lbl,
                          [cur isKindOfClass:[UIWindow class]] ? @" (WINDOW)" : @""]];
        cur = cur.superview;
        level++;
    }
    RSLog(@"probe-view: '%@' (%@) window=%@ | chuoi superview:\n%@",
          label, key,
          view.window ? NSStringFromClass([view.window class]) : @"(khong co window)",
          [chain componentsJoinedByString:@"\n"]);
}

- (void)dumpProbeWithLabelled:(NSArray<NSDictionary *> *)labelled {
    for (NSDictionary *item in labelled) {
        UIView *v = item[@"view"];
        [self logSuperviewChainOfView:v key:item[@"key"] label:item[@"label"]];
        NSMutableArray<NSString *> *lines = [NSMutableArray array];
        int budget = 120;
        [self dumpView:v depth:0 lines:lines budget:&budget];
        RSLog(@"probe-view: cay con cua '%@' (%@) (%lu dong):\n%@",
              item[@"label"], item[@"key"], (unsigned long)lines.count,
              [lines componentsJoinedByString:@"\n"]);
    }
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
        gStatLayerCounts = [NSMutableDictionary dictionary];
        RSLoadState();
        gStatStartups++;
        RSReloadPrefs();
        RSCheckClearRequest();
        RSLogAlways(@"=== FBReactionSkin %@ khoi dong trong %@ | enabled=%d debugLog=%d ===",
                    RS_VERSION, [[NSBundle mainBundle] bundleIdentifier], gEnabled, gDebugLog);
        RSLogAlways(@"prefs: nguon doc cai dat = %@", RSLastPrefsSource());
        RSLogAlways(@"hooks: UIImage imageNamed x2 da cai (lop 1); scanner se dinh vi container reaction va dump cay LAYER + thu thay hinh o tang layer (1.0.2 — khong con phu hinh len view); nhat ky xem o Cai dat > FBReactionSkin > Nhat ky");
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                        RSPrefsChangedCallback, RS_PREFS_CHANGED_NOTIFICATION,
                                        NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            @try {
                [[RSManager shared] startScanner];
                [[RSManager shared] startFlushTimer];
            } @catch (NSException *e) {
                gScannerDisabled = YES;
                RSLogAlways(@"khoi dong scanner loi %@ — tat scanner", e.name);
            }
        });
    }
}
