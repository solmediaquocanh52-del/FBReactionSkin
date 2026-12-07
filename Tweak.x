// Tweak.x — FBReactionSkin 1.0.3 (com.anhdang.fbreactionskin) — BAN CUOI
// Doi HINH 7 reaction co san cua Facebook (Like, Love, Care, Haha, Wow, Sad,
// Angry) sang phong cach Cinematic bong kinh — chi doi phan hien thi tren may
// nay, bam vao van gui dung loai reaction goc len server.
//
// Thay doi 1.0.3 (BAN THU CUOI theo loi anh Quoc — anh khong gui log nua,
// chi phan quyet bang mat 1 cau; thiet ke uu tien thay duoc bang mat ngay
// lan dau va hong vo hai neu truot):
//  - BO HAN huong thay the cach Facebook tu ve (1.0.0 moc ten anh: 0 lan
//    khop; 1.0.0/1.0.1 phu hinh len view nhan 0x0: vo hinh; 1.0.2 dat
//    CALayer RSkin.* len layer icon + an layer goc: van "van loi").
//    1.0.3 KHONG sua bat ky layer/view nao cua Facebook, KHONG an layer
//    goc, KHONG dat RSkin.* nua.
//  - CO CHE MOI — KHAY TU VE PHU LEN KHAY THAT (visual-only cover):
//    khi khay reaction that MO, ve 1 khay cua minh de len dung vi tri
//    khay that: vien kinh toi Cinematic + 7 hinh Cinematic nam dung tam
//    cua 7 icon goc. TOAN BO cover dat userInteractionEnabled = NO nen
//    moi thao tac cham/truot/thả deu xuyen xuong khay that ben duoi —
//    Facebook tu xu ly chon reaction nhu nguyen ban, khong the vo.
//  - PHAT HIEN "khay dang mo" bang 4 dau hieu doc lap (chi can 1 cai ban):
//    D1: quet cay layer moi cua so tim 1 hang ngang >= 6 layer icon co
//        contents, gan vuong 28–64pt, tong rong 260–380, cao <= 80, nam
//        trong 75% tren man hinh -> lay tam icon that.
//    D2: container 334pt da biet (duoi FBNewsFeedView) — cay layer con
//        cua no xuat hien hang icon nhu D1, hoac cau truc layer cua no
//        thay doi dang ke trong luc dang an giu.
//    D3: >= 4 view nhan reaction ma chuoi view cha cho ra khung that
//        260–380 x 30–90 -> dung khung do, tam icon chia deu.
//    D4: dau vet an giu (gesture nhan dien an giu gan tren cua so FB o
//        trang thai Began/Changed) + co container -> hinh hoc du phong:
//        khay rong 334 can giua theo container, nam ngay tren container.
//  - Khi cover dang hien, quet nhanh 0.15s: mat dau hieu 2 luot lien tiep
//    thi an cover; neu 1 layer icon goc to hon >= 1.25 lan cac layer anh
//    em (icon dang duoc chon khi truot) thi phong icon Cinematic tuong
//    ung theo dung ti le va hien ten tieng Viet cua no tren khay.
//  - Moi buoc phat hien/ve deu boc @try/@catch: loi bat ky thi tat cover
//    cho phien do, Facebook chay nguyen ban.
//  - Giu nguyen: log o Cai dat (trinh xem/chia se/xoa), doc prefs bang
//    file thang, log Documents du phong, moc imageNamed (vo hai).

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
static BOOL gCoverTray = YES;
static BOOL gLayer1Disabled = NO;
static BOOL gScannerDisabled = NO;
static BOOL gCoverDisabled = NO;      // loi cover -> tat cover ca phien
static long gReplaceCount = 0;        // phien nay: so lan lop 1 thay hinh
static long gImageHookFireCount = 0;  // phien nay: so lan moc anh khop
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
static long gStatCoverShows = 0;
static NSMutableDictionary<NSString *, NSNumber *> *gStatCoverCounts = nil;
static NSMutableDictionary<NSString *, NSNumber *> *gStatLayerCounts = nil;
static double gHandledClearTime = 0;
static double gPendingClearTime = 0;

// Theo doi container reaction (chi cham tren luong chinh, trong scanTick).
static NSString *gLastLayerSignature = nil;
static NSInteger gLastLabelKindCount = -1;

// Dau vet an giu cua chinh tweak (gesture quan sat, khong chan cham).
static BOOL gLongPressActive = NO;
static CGPoint gTouchPoint = {0, 0};
static UIWindow *gTouchWindow = nil;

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
    gStatCoverShows = [state[RS_KEY_STAT_COVER_SHOWS] longValue];
    gHandledClearTime = [state[RS_KEY_CLEAR_REQUEST_TIME] doubleValue];
    NSDictionary *coverCounts = state[RS_KEY_STAT_COVER_COUNTS];
    if ([coverCounts isKindOfClass:[NSDictionary class]]) {
        gStatCoverCounts = [coverCounts mutableCopy];
    }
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
        id ct = dict[RS_KEY_COVER_TRAY];
        if ([ct isKindOfClass:[NSNumber class]]) gCoverTray = [ct boolValue];
        id c = dict[RS_KEY_CLEAR_REQUEST_TIME];
        if ([c isKindOfClass:[NSNumber class]]) gPendingClearTime = [c doubleValue];
        return;
    }
    // Khong doc duoc file thang: du phong CFPreferences (kem tin cay trong
    // sandbox Facebook — giu nguyen hanh vi cac ban truoc).
    gEnabled = RSBoolPref(RS_KEY_ENABLED, YES);
    gDebugLog = RSBoolPref(RS_KEY_DEBUG_LOG, YES);
    gCoverTray = RSBoolPref(RS_KEY_COVER_TRAY, YES);
    CFPropertyListRef ctv = CFPreferencesCopyAppValue((__bridge CFStringRef)RS_KEY_CLEAR_REQUEST_TIME,
                                                      (__bridge CFStringRef)RS_PREFS_DOMAIN);
    if (ctv) {
        id v = CFBridgingRelease(ctv);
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
    gStatCoverShows = 0;
    [gStatCoverCounts removeAllObjects];
    [gStatLayerCounts removeAllObjects];
    gReplaceCount = 0;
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
    RSLog(@"prefs: da nap lai (enabled=%d debugLog=%d coverTray=%d, nguon=%@)",
          gEnabled, gDebugLog, gCoverTray, RSLastPrefsSource());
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

#pragma mark - Quan ly quet + KHAY TU VE (cover)

@interface RSManager : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, assign) BOOL started;
@property (nonatomic, strong) UIView *coverView;
@property (nonatomic, strong) UIView *coverContent;
@property (nonatomic, strong) UIView *pillView;
@property (nonatomic, strong) NSArray<UIImageView *> *iconViews;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, assign) BOOL coverVisible;
@property (nonatomic, strong) UIWindow *coverWindow;
@property (nonatomic, strong) NSArray<NSValue *> *lastCentres;
@property (nonatomic, assign) CGFloat lastIconSize;
@property (nonatomic, strong) NSArray<CALayer *> *iconLayers;
@property (nonatomic, assign) CGRect lastPillRect;
@property (nonatomic, assign) NSInteger missCount;
@property (nonatomic, assign) NSTimeInterval lastDetection;
@property (nonatomic, strong) NSTimer *fastTimer;
@property (nonatomic, strong) UIView *lastContainer;
@property (nonatomic, strong) NSArray<NSDictionary *> *lastLabelled;
+ (instancetype)shared;
- (NSArray<UIWindow *> *)allWindows;
- (NSDictionary<NSString *, NSString *> *)labelToKey;
- (NSArray<NSString *> *)typeOrder;
- (NSArray<NSString *> *)typeNamesVI;
- (void)startScanner;
- (void)startFlushTimer;
- (void)flushTick;
- (void)scanTick;
- (void)scanView:(UIView *)view depth:(int)depth inControl:(BOOL)inControl foundKeys:(NSMutableSet<NSString *> *)foundKeys labelled:(NSMutableArray<NSDictionary *> *)labelled container:(UIView * _Nullable * _Nullable)container others:(NSMutableArray<UIView *> *)others;
- (BOOL)isContainerParent:(UIView *)parent;
- (void)attachLongPressToWindow:(UIWindow *)window;
- (void)handleLongPress:(UILongPressGestureRecognizer *)recognizer;
- (NSString *)layerSignatureForLayer:(CALayer *)layer;
- (void)appendSignatureForLayer:(CALayer *)layer depth:(int)depth into:(NSMutableString *)sig;
- (void)dumpLayerTree:(CALayer *)layer rootLabel:(NSString *)rootLabel;
- (void)dumpLayer:(CALayer *)layer depth:(int)depth lines:(NSMutableArray<NSString *> *)lines budget:(int *)budget;
- (NSString *)contentsClassOfLayer:(CALayer *)layer;
- (void)dumpProbeWithLabelled:(NSArray<NSDictionary *> *)labelled;
- (void)dumpView:(UIView *)view depth:(int)depth lines:(NSMutableArray<NSString *> *)lines budget:(int *)budget;
- (void)logSuperviewChainOfView:(UIView *)view key:(NSString *)key label:(NSString *)label;
- (BOOL)isCoverLayer:(CALayer *)layer;
- (NSDictionary * _Nullable)rowFromSublayersOfLayer:(CALayer *)parent window:(UIWindow *)window;
- (void)collectRowsInLayer:(CALayer *)layer window:(UIWindow *)window depth:(int)depth into:(NSMutableArray<NSDictionary *> *)into;
- (NSDictionary * _Nullable)detectionWithCentres:(NSArray<NSValue *> *)centres unionRect:(CGRect)unionRect iconSize:(CGFloat)iconSize window:(UIWindow *)window detector:(NSString *)detector iconLayers:(NSArray<CALayer *> * _Nullable)iconLayers;
- (NSDictionary * _Nullable)fallbackFromContainer:(UIView *)container detector:(NSString *)detector;
- (NSDictionary * _Nullable)fallbackFromTouchWithDetector:(NSString *)detector;
- (NSDictionary * _Nullable)detectTrayWithContainer:(UIView * _Nullable)container labelled:(NSArray<NSDictionary *> *)labelled signatureChanged:(BOOL)sigChanged;
- (void)buildCoverIfNeeded;
- (void)layoutCoverWithCentres:(NSArray<NSValue *> *)centres iconSize:(CGFloat)iconSize animate:(BOOL)animate;
- (void)showCoverWithDetection:(NSDictionary *)detection;
- (void)hideCover;
- (void)ensureFastTimer;
- (void)stopFastTimer;
- (void)fastPollTick;
- (void)mirrorSelection;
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
             + gStatDumpCount + gStatLayerDumpCount + gStatCoverShows;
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
        RS_KEY_STAT_COVER_SHOWS: @(gStatCoverShows),
        RS_KEY_STAT_COVER_COUNTS: gStatCoverCounts ? [gStatCoverCounts copy] : @{},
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

- (NSArray<NSString *> *)typeNamesVI {
    return @[@"Thích", @"Yêu thích", @"Thương thương", @"Haha", @"Wow", @"Buồn", @"Phẫn nộ"];
}

#pragma mark Quan sat an giu (D4) — gesture cua chinh tweak, khong chan cham

- (void)attachLongPressToWindow:(UIWindow *)window {
    if (!window) return;
    for (UIGestureRecognizer *gr in window.gestureRecognizers) {
        if ([gr isKindOfClass:[UILongPressGestureRecognizer class]]) {
            // Gesture do chinh minh gan: target/selector khong doc truc tiep
            // duoc, nen danh dau bang associated object o lan gan dau.
            if (objc_getAssociatedObject(gr, @selector(attachLongPressToWindow:))) return;
        }
    }
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc]
                                        initWithTarget:self action:@selector(handleLongPress:)];
    lp.minimumPressDuration = 0.35;
    lp.cancelsTouchesInView = NO;
    lp.delaysTouchesBegan = NO;
    lp.delaysTouchesEnded = NO;
    lp.delegate = self;
    objc_setAssociatedObject(lp, @selector(attachLongPressToWindow:), @YES,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [window addGestureRecognizer:lp];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    (void)gestureRecognizer; (void)otherGestureRecognizer;
    return YES;
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)recognizer {
    @try {
        if (recognizer.state == UIGestureRecognizerStateBegan ||
            recognizer.state == UIGestureRecognizerStateChanged) {
            gLongPressActive = YES;
            if ([recognizer.view isKindOfClass:[UIWindow class]]) {
                gTouchWindow = (UIWindow *)recognizer.view;
                gTouchPoint = [recognizer locationInView:recognizer.view];
            }
        } else {
            gLongPressActive = NO;
        }
    } @catch (NSException *e) {
        gLongPressActive = NO;
        (void)e;
    }
}

#pragma mark Quet cay view — dinh vi container + nhan (tin hieu cho D2/D3)

- (BOOL)isContainerParent:(UIView *)parent {
    if (!parent) return NO;
    CGFloat w = parent.bounds.size.width;
    if (w < 300 || w > 360) return NO;
    if (![NSStringFromClass([parent.superview class]) isEqualToString:@"FBNewsFeedView"]) return NO;
    return YES;
}

- (void)scanView:(UIView *)view depth:(int)depth inControl:(BOOL)inControl foundKeys:(NSMutableSet<NSString *> *)foundKeys labelled:(NSMutableArray<NSDictionary *> *)labelled container:(UIView * _Nullable * _Nullable)container others:(NSMutableArray<UIView *> *)others {
    if (!view || depth > 40) return;
    if (view == self.coverView) return; // khong bao gio quet chinh cover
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
            if (container && !*container && [self isContainerParent:view.superview]) {
                *container = view.superview;
            }
        }
    }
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
        if (!gEnabled) {
            if (self.coverVisible) [self hideCover];
            return;
        }
        if (!gCoverTray && self.coverVisible) [self hideCover];
        NSMutableSet<NSString *> *found = [NSMutableSet set];
        NSMutableArray<NSDictionary *> *labelled = [NSMutableArray array];
        NSMutableArray<UIView *> *others = [NSMutableArray array];
        UIView *container = nil;
        for (UIWindow *win in [self allWindows]) {
            if (win.hidden) continue;
            [self attachLongPressToWindow:win];
            [self scanView:win depth:0 inControl:NO foundKeys:found labelled:labelled container:&container others:others];
        }
        self.lastContainer = container;
        self.lastLabelled = labelled;
        if (found.count >= 4 && gPickerDumpArmed && gPickerDumps < 3) {
            gPickerDumpArmed = NO;
            gPickerDumps++;
            gStatDumpCount++;
            RSLog(@"probe: nghi ngo cum reaction (%lu loai: %@) — dump view lan %d",
                  (unsigned long)found.count, [[found allObjects] componentsJoinedByString:@","], gPickerDumps);
            [self dumpProbeWithLabelled:labelled];
        }
        if (found.count == 0) gPickerDumpArmed = YES;
        // Chu ky cua container: chi de biet cau truc layer co thay doi
        // dang ke hay khong (tin hieu D2) + dump cay layer toi da 4 lan.
        BOOL sigChanged = NO;
        if (container) {
            NSString *sig = [self layerSignatureForLayer:container.layer];
            sigChanged = ![sig isEqualToString:gLastLayerSignature ?: @""];
            if (sigChanged) {
                if (gLayerDumps < 4) {
                    RSLog(@"probe-layer: container %@ frame %@ — cau truc layer %@ (nhan=%lu loai)",
                          NSStringFromClass([container class]), NSStringFromCGRect(container.frame),
                          gLastLayerSignature ? @"THAY DOI" : @"lan dau",
                          (unsigned long)found.count);
                    [self dumpLayerTree:container.layer
                             rootLabel:[NSString stringWithFormat:@"container (%@)", NSStringFromClass([container class])]];
                }
                gLastLayerSignature = sig;
            }
            gLastLabelKindCount = (NSInteger)found.count;
        }
        for (UIView *other in others) {
            if (other == container || gLayerDumps >= 4) continue;
            static NSTimeInterval lastOtherDump = 0;
            NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
            if (now - lastOtherDump < 10) continue;
            lastOtherDump = now;
            [self dumpLayerTree:other.layer
                     rootLabel:[NSString stringWithFormat:@"ung vien phu %@", NSStringFromClass([other class])]];
        }
        // Phat hien khay + hien cover (neu bat).
        if (gCoverTray && !gCoverDisabled) {
            NSDictionary *det = [self detectTrayWithContainer:container labelled:labelled signatureChanged:sigChanged];
            if (det) {
                [self showCoverWithDetection:det];
                [self ensureFastTimer];
            }
        }
    } @catch (NSException *e) {
        gScannerDisabled = YES;
        RSLogAlways(@"scanner: LOI %@ — da tat scanner de bao ve Facebook", e.name);
    }
}

#pragma mark Probe cay LAYER (chi doc — khong sua layer cua Facebook)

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

#pragma mark Probe view (giu tu 1.0.1 — chi de bo canh noi bo)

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

#pragma mark - Phat hien khay (D1–D4) — CHI DOC, khong sua gi cua Facebook

// Layer co thuoc cay layer cua cover cua minh khong (tranh tu phat hien
// chinh khay gia cua minh).
- (BOOL)isCoverLayer:(CALayer *)layer {
    if (!self.coverView) return NO;
    CALayer *target = self.coverView.layer;
    CALayer *cur = layer;
    int guard = 0;
    while (cur && guard < 40) {
        if (cur == target) return YES;
        cur = cur.superlayer;
        guard++;
    }
    return NO;
}

// Xet truc tiep cac sublayer cua 1 layer cha: co thanh 1 hang icon khong.
// Tra ve dict: rawCentres (tam theo toa do cua so), union (cua so),
// iconSize, iconLayers (sap theo x, khop rawCentres), window.
- (NSDictionary * _Nullable)rowFromSublayersOfLayer:(CALayer *)parent window:(UIWindow *)window {
    if (!parent || !window) return nil;
    NSMutableArray<NSDictionary *> *cands = [NSMutableArray array];
    for (CALayer *sub in parent.sublayers) {
        if ([self isCoverLayer:sub]) continue;
        @try {
            if (sub.hidden || sub.opacity <= 0.05 || !sub.contents) continue;
            CGRect f = sub.frame;
            CGFloat w = f.size.width, h = f.size.height;
            if (w < 26 || w > 76 || h < 26 || h > 68) continue;
            if (fabs(w - h) > fmax(10.0, 0.35 * h)) continue;
            [cands addObject:@{@"layer": sub, @"frame": [NSValue valueWithCGRect:f]}];
        } @catch (NSException *e) {
            (void)e;
        }
    }
    if (cands.count < 6) return nil;
    NSArray<NSDictionary *> *best = nil;
    for (NSDictionary *seed in cands) {
        CGFloat cy = CGRectGetMidY([seed[@"frame"] CGRectValue]);
        NSMutableArray<NSDictionary *> *row = [NSMutableArray array];
        for (NSDictionary *o in cands) {
            if (fabs(CGRectGetMidY([o[@"frame"] CGRectValue]) - cy) <= 12) [row addObject:o];
        }
        if (!best || row.count > best.count) best = row;
    }
    if (!best || best.count < 6) return nil;
    CGRect unionParent = CGRectNull;
    CGFloat sizeSum = 0;
    for (NSDictionary *o in best) {
        CGRect f = [o[@"frame"] CGRectValue];
        unionParent = CGRectIsNull(unionParent) ? f : CGRectUnion(unionParent, f);
        sizeSum += f.size.height;
    }
    if (unionParent.size.width < 260 || unionParent.size.width > 380) return nil;
    if (unionParent.size.height > 80) return nil;
    CGRect winUnion = [window.layer convertRect:unionParent fromLayer:parent];
    if (CGRectGetMidY(winUnion) >= window.bounds.size.height * 0.75) return nil;
    NSArray<NSDictionary *> *sorted = [best sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        CGFloat ax = CGRectGetMinX([a[@"frame"] CGRectValue]);
        CGFloat bx = CGRectGetMinX([b[@"frame"] CGRectValue]);
        if (ax < bx) return NSOrderedAscending;
        if (ax > bx) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    NSMutableArray<NSValue *> *centres = [NSMutableArray array];
    NSMutableArray<CALayer *> *layers = [NSMutableArray array];
    for (NSDictionary *o in sorted) {
        CGRect f = [o[@"frame"] CGRectValue];
        CGPoint c = CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f));
        CGPoint wc = [window.layer convertPoint:c fromLayer:parent];
        [centres addObject:[NSValue valueWithCGPoint:wc]];
        [layers addObject:o[@"layer"]];
    }
    CGFloat iconSize = sizeSum / (CGFloat)best.count;
    if (iconSize < 30) iconSize = 30;
    if (iconSize > 60) iconSize = 60;
    return @{@"rawCentres": centres,
             @"union": [NSValue valueWithCGRect:winUnion],
             @"iconSize": @(iconSize),
             @"iconLayers": layers,
             @"window": window};
}

- (void)collectRowsInLayer:(CALayer *)layer window:(UIWindow *)window depth:(int)depth into:(NSMutableArray<NSDictionary *> *)into {
    if (!layer || depth > 6 || into.count >= 6) return;
    if ([self isCoverLayer:layer]) return;
    NSDictionary *row = [self rowFromSublayersOfLayer:layer window:window];
    if (row) [into addObject:row];
    for (CALayer *sub in layer.sublayers) {
        [self collectRowsInLayer:sub window:window depth:depth + 1 into:into];
    }
}

// Chuan hoa 1 phat hien: du 7 tam thi giu nguyen (kem layer icon neu du 7),
// thieu/du thi noi suy 7 tam chia deu theo chieu rong union.
- (NSDictionary * _Nullable)detectionWithCentres:(NSArray<NSValue *> *)centres unionRect:(CGRect)unionRect iconSize:(CGFloat)iconSize window:(UIWindow *)window detector:(NSString *)detector iconLayers:(NSArray<CALayer *> * _Nullable)iconLayers {
    if (!window || CGRectIsNull(unionRect) || CGRectIsEmpty(unionRect)) return nil;
    NSArray<NSValue *> *useCentres = centres;
    NSArray<CALayer *> *useLayers = iconLayers ?: @[];
    if (centres.count != 7) {
        NSMutableArray<NSValue *> *even = [NSMutableArray array];
        CGFloat cy = CGRectGetMidY(unionRect);
        CGFloat first = CGRectGetMinX(unionRect) + iconSize / 2.0;
        CGFloat last = CGRectGetMaxX(unionRect) - iconSize / 2.0;
        if (last <= first) return nil;
        for (int i = 0; i < 7; i++) {
            CGFloat x = first + (last - first) * (CGFloat)i / 6.0;
            [even addObject:[NSValue valueWithCGPoint:CGPointMake(x, cy)]];
        }
        useCentres = even;
        useLayers = @[];
    } else if (useLayers.count != 7) {
        useLayers = @[];
    }
    return @{@"centres": useCentres,
             @"union": [NSValue valueWithCGRect:unionRect],
             @"iconSize": @(iconSize),
             @"window": window,
             @"detector": detector,
             @"iconLayers": useLayers};
}

// Hinh hoc du phong tu container da biet (dung cho ca D2 lan D4).
- (NSDictionary * _Nullable)fallbackFromContainer:(UIView *)container detector:(NSString *)detector {
    if (!container || !container.window) return nil;
    CGRect crect = [container convertRect:container.bounds toView:nil];
    if (CGRectIsEmpty(crect)) return nil;
    CGFloat pillW = 334, pillH = 56;
    CGFloat x = CGRectGetMinX(crect) + (crect.size.width - pillW) / 2.0;
    CGFloat y = CGRectGetMinY(crect) - pillH - 10;
    if (y < 44) y = CGRectGetMinY(crect) + 14;
    CGRect unionRect = CGRectMake(x, y, pillW, pillH);
    CGFloat iconSize = 40;
    NSMutableArray<NSValue *> *centres = [NSMutableArray array];
    CGFloat first = x + 30, last = x + pillW - 30;
    for (int i = 0; i < 7; i++) {
        CGFloat cx = first + (last - first) * (CGFloat)i / 6.0;
        [centres addObject:[NSValue valueWithCGPoint:CGPointMake(cx, y + pillH / 2.0)]];
    }
    return [self detectionWithCentres:centres unionRect:unionRect iconSize:iconSize
                               window:container.window detector:detector iconLayers:@[]];
}

- (NSDictionary * _Nullable)fallbackFromTouchWithDetector:(NSString *)detector {
    UIWindow *win = gTouchWindow;
    if (!win) return nil;
    CGFloat pillW = 334, pillH = 56;
    CGFloat x = gTouchPoint.x - pillW / 2.0;
    CGFloat maxX = win.bounds.size.width - pillW - 8;
    if (x < 8) x = 8;
    if (x > maxX) x = maxX;
    CGFloat y = gTouchPoint.y - pillH - 20;
    if (y < 44) y = gTouchPoint.y + 24;
    CGRect unionRect = CGRectMake(x, y, pillW, pillH);
    CGFloat iconSize = 40;
    NSMutableArray<NSValue *> *centres = [NSMutableArray array];
    CGFloat first = x + 30, last = x + pillW - 30;
    for (int i = 0; i < 7; i++) {
        CGFloat cx = first + (last - first) * (CGFloat)i / 6.0;
        [centres addObject:[NSValue valueWithCGPoint:CGPointMake(cx, y + pillH / 2.0)]];
    }
    return [self detectionWithCentres:centres unionRect:unionRect iconSize:iconSize
                               window:win detector:detector iconLayers:@[]];
}

// Thu lan luot D1 -> D2 -> D3 -> D4; tra ve phat hien dau tien ban duoc.
- (NSDictionary * _Nullable)detectTrayWithContainer:(UIView * _Nullable)container labelled:(NSArray<NSDictionary *> *)labelled signatureChanged:(BOOL)sigChanged {
    @try {
        // D1: hang layer icon o bat ky cua so nao.
        NSDictionary *bestD1 = nil;
        for (UIWindow *win in [self allWindows]) {
            if (win.hidden) continue;
            NSMutableArray<NSDictionary *> *rows = [NSMutableArray array];
            [self collectRowsInLayer:win.layer window:win depth:0 into:rows];
            for (NSDictionary *row in rows) {
                if (!bestD1) { bestD1 = row; continue; }
                NSUInteger bc = [bestD1[@"rawCentres"] count];
                NSUInteger rc = [row[@"rawCentres"] count];
                if (rc == 7 && bc != 7) bestD1 = row;
                else if (rc > bc && bc != 7) bestD1 = row;
            }
        }
        if (bestD1) {
            return [self detectionWithCentres:bestD1[@"rawCentres"]
                                        unionRect:[bestD1[@"union"] CGRectValue]
                                     iconSize:[bestD1[@"iconSize"] doubleValue]
                                       window:bestD1[@"window"]
                                     detector:@"D1"
                                  iconLayers:bestD1[@"iconLayers"]];
        }
        // D2: scoped trong container da biet.
        if (container && container.window) {
            NSMutableArray<NSDictionary *> *rows = [NSMutableArray array];
            [self collectRowsInLayer:container.layer window:container.window depth:0 into:rows];
            if (rows.count > 0) {
                NSDictionary *row = rows.firstObject;
                return [self detectionWithCentres:row[@"rawCentres"]
                                            unionRect:[row[@"union"] CGRectValue]
                                         iconSize:[row[@"iconSize"] doubleValue]
                                           window:row[@"window"]
                                         detector:@"D2"
                                      iconLayers:row[@"iconLayers"]];
            }
            if (sigChanged && gLongPressActive) {
                NSDictionary *fb = [self fallbackFromContainer:container detector:@"D2"];
                if (fb) return fb;
            }
        }
        // D3: cum nhan co hinh hoc that tu chuoi view cha.
        if (labelled.count >= 4) {
            NSMutableDictionary<NSString *, NSDictionary *> *groups = [NSMutableDictionary dictionary];
            for (NSDictionary *item in labelled) {
                UIView *v = item[@"view"];
                if (!v || !v.window) continue;
                UIView *cur = v;
                for (int level = 0; level < 8 && cur; level++) {
                    CGRect r = [cur convertRect:cur.bounds toView:nil];
                    if (r.size.width >= 260 && r.size.width <= 380 &&
                        r.size.height >= 30 && r.size.height <= 90) {
                        NSString *k = [NSString stringWithFormat:@"%.0f,%.0f,%.0f,%.0f",
                                       r.origin.x, r.origin.y, r.size.width, r.size.height];
                        NSDictionary *g = groups[k];
                        if (g) {
                            groups[k] = @{@"rect": g[@"rect"], @"window": g[@"window"],
                                           @"count": @([g[@"count"] intValue] + 1)};
                        } else {
                            groups[k] = @{@"rect": [NSValue valueWithCGRect:r],
                                           @"window": v.window, @"count": @1};
                        }
                    }
                    cur = cur.superview;
                }
            }
            for (NSString *k in groups) {
                NSDictionary *g = groups[k];
                if ([g[@"count"] intValue] >= 4) {
                    CGRect r = [g[@"rect"] CGRectValue];
                    CGFloat iconSize = r.size.height - 14;
                    if (iconSize < 30) iconSize = 30;
                    if (iconSize > 56) iconSize = 56;
                    NSMutableArray<NSValue *> *centres = [NSMutableArray array];
                    CGFloat first = CGRectGetMinX(r) + r.size.height / 2.0;
                    CGFloat last = CGRectGetMaxX(r) - r.size.height / 2.0;
                    for (int i = 0; i < 7; i++) {
                        CGFloat cx = first + (last - first) * (CGFloat)i / 6.0;
                        [centres addObject:[NSValue valueWithCGPoint:CGPointMake(cx, CGRectGetMidY(r))]];
                    }
                    NSDictionary *det = [self detectionWithCentres:centres unionRect:r iconSize:iconSize
                                                            window:g[@"window"] detector:@"D3" iconLayers:@[]];
                    if (det) return det;
                }
            }
        }
        // D4: an giu + container/diem cham -> hinh hoc du phong.
        if (gLongPressActive) {
            if (container) {
                NSDictionary *fb = [self fallbackFromContainer:container detector:@"D4"];
                if (fb) return fb;
            }
            NSDictionary *fb = [self fallbackFromTouchWithDetector:@"D4"];
            if (fb) return fb;
        }
    } @catch (NSException *e) {
        RSLog(@"detect: LOI %@ — bo qua luot phat hien nay", e.name);
    }
    return nil;
}

#pragma mark - Cover: dung, bo tri, hien/an, quet nhanh, guong chon

- (void)buildCoverIfNeeded {
    if (self.coverView) return;
    UIView *cover = [[UIView alloc] initWithFrame:CGRectZero];
    cover.userInteractionEnabled = NO;
    cover.backgroundColor = [UIColor clearColor];
    cover.accessibilityIdentifier = @"RSCoverTray";
    cover.hidden = YES;
    UIView *content = [[UIView alloc] initWithFrame:CGRectZero];
    content.userInteractionEnabled = NO;
    content.backgroundColor = [UIColor clearColor];
    UIView *pill = [[UIView alloc] initWithFrame:CGRectZero];
    pill.userInteractionEnabled = NO;
    pill.backgroundColor = [UIColor colorWithWhite:0.04 alpha:0.88];
    pill.layer.borderWidth = 1.0;
    pill.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
    pill.layer.shadowColor = [UIColor blackColor].CGColor;
    pill.layer.shadowOpacity = 0.35;
    pill.layer.shadowRadius = 12.0;
    pill.layer.shadowOffset = CGSizeMake(0, 4);
    NSMutableArray<UIImageView *> *icons = [NSMutableArray array];
    for (NSString *type in [self typeOrder]) {
        UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectZero];
        iv.userInteractionEnabled = NO;
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.image = RSSkinImage(type);
        [icons addObject:iv];
    }
    UILabel *name = [[UILabel alloc] initWithFrame:CGRectZero];
    name.userInteractionEnabled = NO;
    name.textColor = [UIColor whiteColor];
    name.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    name.textAlignment = NSTextAlignmentCenter;
    name.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.75];
    name.layer.cornerRadius = 12.0;
    name.clipsToBounds = YES;
    name.hidden = YES;
    [content addSubview:pill];
    for (UIImageView *iv in icons) [content addSubview:iv];
    [content addSubview:name];
    [cover addSubview:content];
    self.coverView = cover;
    self.coverContent = content;
    self.pillView = pill;
    self.iconViews = icons;
    self.nameLabel = name;
    RSLog(@"cover: da dung khay tu ve — userInteractionEnabled=NO cho cover va moi view con (cham xuyen xuong khay that)");
}

- (void)layoutCoverWithCentres:(NSArray<NSValue *> *)centres iconSize:(CGFloat)iconSize animate:(BOOL)animate {
    if (!self.coverView || centres.count != 7) return;
    CGFloat minCx = CGFLOAT_MAX, maxCx = -CGFLOAT_MAX, sumY = 0;
    for (NSValue *v in centres) {
        CGPoint c = [v CGPointValue];
        if (c.x < minCx) minCx = c.x;
        if (c.x > maxCx) maxCx = c.x;
        sumY += c.y;
    }
    CGFloat cy = sumY / 7.0;
    CGRect pill = CGRectMake(minCx - iconSize / 2.0 - 10,
                             cy - iconSize / 2.0 - 8,
                             (maxCx - minCx) + iconSize + 20,
                             iconSize + 16);
    self.lastPillRect = pill;
    self.coverContent.frame = self.coverView.bounds;
    self.pillView.frame = pill;
    self.pillView.layer.cornerRadius = pill.size.height / 2.0;
    for (NSUInteger i = 0; i < 7; i++) {
        CGPoint c = [centres[i] CGPointValue];
        UIImageView *iv = self.iconViews[i];
        iv.transform = CGAffineTransformIdentity;
        iv.frame = CGRectMake(c.x - iconSize / 2.0, c.y - iconSize / 2.0, iconSize, iconSize);
    }
    self.nameLabel.hidden = YES;
    if (animate) {
        self.coverContent.alpha = 0.0;
        self.coverContent.transform = CGAffineTransformMakeScale(0.95, 0.95);
        [UIView animateWithDuration:0.12 animations:^{
            self.coverContent.alpha = 1.0;
            self.coverContent.transform = CGAffineTransformIdentity;
        }];
    }
}

- (void)showCoverWithDetection:(NSDictionary *)detection {
    if (gCoverDisabled || !gCoverTray || !gEnabled) return;
    @try {
        UIWindow *window = detection[@"window"];
        NSArray<NSValue *> *centres = detection[@"centres"];
        CGFloat iconSize = [detection[@"iconSize"] doubleValue];
        if (!window || centres.count != 7) return;
        [self buildCoverIfNeeded];
        if (self.coverView.superview != window) {
            [self.coverView removeFromSuperview];
            self.coverView.frame = window.bounds;
            [window addSubview:self.coverView];
            self.coverWindow = window;
        }
        [window bringSubviewToFront:self.coverView];
        BOOL wasVisible = self.coverVisible;
        self.lastCentres = centres;
        self.lastIconSize = iconSize;
        NSArray *layers = detection[@"iconLayers"];
        self.iconLayers = [layers isKindOfClass:[NSArray class]] ? layers : @[];
        [self layoutCoverWithCentres:centres iconSize:iconSize animate:!wasVisible];
        self.missCount = 0;
        self.lastDetection = [NSDate timeIntervalSinceReferenceDate];
        if (!wasVisible) {
            self.coverView.hidden = NO;
            self.coverVisible = YES;
            NSString *detector = detection[@"detector"] ?: @"?";
            gStatCoverShows++;
            gStatCoverCounts[detector] = @([gStatCoverCounts[detector] longValue] + 1);
            RSLog(@"cover: HIEN (dau hieu %@, iconSize %.0f, pill %@)", detector, iconSize,
                  NSStringFromCGRect(self.lastPillRect));
        }
    } @catch (NSException *e) {
        gCoverDisabled = YES;
        [self hideCover];
        RSLogAlways(@"cover: LOI %@ — da tat cover cho phien nay de bao ve Facebook", e.name);
    }
}

- (void)hideCover {
    if (!self.coverView) { self.coverVisible = NO; return; }
    self.coverView.hidden = YES;
    self.coverVisible = NO;
    for (UIImageView *iv in self.iconViews) iv.transform = CGAffineTransformIdentity;
    self.nameLabel.hidden = YES;
}

- (void)ensureFastTimer {
    if (self.fastTimer && [self.fastTimer isValid]) return;
    self.fastTimer = [NSTimer scheduledTimerWithTimeInterval:0.15 target:self
                                                    selector:@selector(fastPollTick)
                                                    userInfo:nil repeats:YES];
}

- (void)stopFastTimer {
    [self.fastTimer invalidate];
    self.fastTimer = nil;
}

- (void)fastPollTick {
    if (gCoverDisabled) {
        [self hideCover];
        [self stopFastTimer];
        return;
    }
    @try {
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        NSDictionary *det = nil;
        if (gEnabled && gCoverTray) {
            det = [self detectTrayWithContainer:self.lastContainer
                                       labelled:self.lastLabelled ?: @[]
                               signatureChanged:NO];
        }
        if (det) {
            self.missCount = 0;
            self.lastDetection = now;
            if (!self.coverVisible) {
                [self showCoverWithDetection:det];
            } else {
                // Chi bo tri lai khi hinh hoc doi dang ke (> 3pt) de
                // tranh rung khay.
                NSArray<NSValue *> *newCentres = det[@"centres"];
                BOOL changed = (newCentres.count != self.lastCentres.count);
                if (!changed && newCentres.count > 0 && self.lastCentres.count > 0) {
                    CGPoint a = [newCentres.firstObject CGPointValue];
                    CGPoint b = [self.lastCentres.firstObject CGPointValue];
                    CGPoint a2 = [newCentres.lastObject CGPointValue];
                    CGPoint b2 = [self.lastCentres.lastObject CGPointValue];
                    if (fabs(a.x - b.x) > 3 || fabs(a.y - b.y) > 3 ||
                        fabs(a2.x - b2.x) > 3 || fabs(a2.y - b2.y) > 3) changed = YES;
                }
                if (changed) {
                    self.lastCentres = newCentres;
                    self.lastIconSize = [det[@"iconSize"] doubleValue];
                    NSArray *layers = det[@"iconLayers"];
                    self.iconLayers = [layers isKindOfClass:[NSArray class]] ? layers : @[];
                    [self layoutCoverWithCentres:newCentres
                                        iconSize:self.lastIconSize animate:NO];
                }
                if (self.coverWindow) {
                    [self.coverWindow bringSubviewToFront:self.coverView];
                }
                [self mirrorSelection];
            }
        } else {
            self.missCount++;
            if (self.missCount >= 2 && self.coverVisible) {
                [self hideCover];
                RSLog(@"cover: AN (mat dau hieu %ld luot quet nhanh)", (long)self.missCount);
            }
        }
        if (!self.coverVisible && self.lastDetection > 0 &&
            now - self.lastDetection > 10) {
            [self stopFastTimer];
        }
    } @catch (NSException *e) {
        gCoverDisabled = YES;
        [self hideCover];
        [self stopFastTimer];
        RSLogAlways(@"cover: LOI quet nhanh %@ — da tat cover cho phien nay", e.name);
    }
}

// Guong trang thai chon: icon goc nao dang to hon >= 1.25 lan cac layer
// anh em thi icon Cinematic tuong ung phong theo + hien ten tieng Viet.
- (void)mirrorSelection {
    NSArray<CALayer *> *layers = self.iconLayers;
    if (!layers || layers.count != 7 || self.lastCentres.count != 7) {
        for (UIImageView *iv in self.iconViews) iv.transform = CGAffineTransformIdentity;
        self.nameLabel.hidden = YES;
        return;
    }
    NSMutableArray<NSNumber *> *widths = [NSMutableArray array];
    for (CALayer *layer in layers) {
        @try {
            CALayer *pres = [layer presentationLayer];
            CGRect f = pres ? pres.frame : layer.frame;
            [widths addObject:@(f.size.width)];
        } @catch (NSException *e) {
            [widths addObject:@0];
        }
    }
    NSArray<NSNumber *> *sorted = [widths sortedArrayUsingSelector:@selector(compare:)];
    CGFloat median = [sorted[3] doubleValue];
    NSUInteger maxIdx = 0;
    CGFloat maxW = 0;
    for (NSUInteger i = 0; i < widths.count; i++) {
        if ([widths[i] doubleValue] > maxW) {
            maxW = [widths[i] doubleValue];
            maxIdx = i;
        }
    }
    if (median > 0 && maxW >= 1.25 * median) {
        CGFloat scale = maxW / median;
        if (scale > 1.5) scale = 1.5;
        for (NSUInteger i = 0; i < self.iconViews.count; i++) {
            self.iconViews[i].transform = (i == maxIdx)
                ? CGAffineTransformMakeScale(scale, scale)
                : CGAffineTransformIdentity;
        }
        CGPoint c = [self.lastCentres[maxIdx] CGPointValue];
        self.nameLabel.text = [self typeNamesVI][maxIdx];
        CGFloat lw = 120, lh = 24;
        CGFloat lx = c.x - lw / 2.0;
        CGFloat maxLx = self.coverView.bounds.size.width - lw - 4;
        if (lx < 4) lx = 4;
        if (lx > maxLx) lx = maxLx;
        CGFloat ly = CGRectGetMinY(self.lastPillRect) - lh - 6;
        if (ly < 2) ly = CGRectGetMaxY(self.lastPillRect) + 6;
        self.nameLabel.frame = CGRectMake(lx, ly, lw, lh);
        self.nameLabel.hidden = NO;
    } else {
        for (UIImageView *iv in self.iconViews) iv.transform = CGAffineTransformIdentity;
        self.nameLabel.hidden = YES;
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
        gStatCoverCounts = [NSMutableDictionary dictionary];
        gStatLayerCounts = [NSMutableDictionary dictionary];
        RSLoadState();
        gStatStartups++;
        RSReloadPrefs();
        RSCheckClearRequest();
        RSLogAlways(@"=== FBReactionSkin %@ khoi dong trong %@ | enabled=%d debugLog=%d coverTray=%d ===",
                    RS_VERSION, [[NSBundle mainBundle] bundleIdentifier], gEnabled, gDebugLog, gCoverTray);
        RSLogAlways(@"prefs: nguon doc cai dat = %@", RSLastPrefsSource());
        RSLogAlways(@"hooks: UIImage imageNamed x2 da cai (lop 1); scanner + 4 dau hieu phat hien khay (D1 hang layer / D2 container / D3 cum nhan / D4 an giu) se hien KHAY TU VE phu len khay that khi khay mo (1.0.3 — khay chi de nhin, userInteractionEnabled=NO, cham xuyen xuong khay that; khong sua layer/view cua Facebook); nhat ky xem o Cai dat > FBReactionSkin > Nhat ky");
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
