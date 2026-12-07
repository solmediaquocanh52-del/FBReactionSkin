// Tweak.x — FBReactionSkin 1.0.0 (com.anhdang.fbreactionskin)
// Doi HINH 7 reaction co san cua Facebook (Like, Love, Care, Haha, Wow, Sad,
// Angry) sang phong cach Cinematic bong kinh — chi doi phan hien thi tren may
// nay, bam vao van gui dung loai reaction goc len server.
//
// Ban 1.0.0 = PROBE + THU THAY HINH trong cung 1 ban:
//  - Lop 1: moc UIImage imageNamed — ten anh khop tu khoa reaction thi tra
//    anh Cinematic tuong ung, ghi log ten anh + stack (khong lap).
//  - Lop 2: quet dinh ky cay view, view nao co accessibilityLabel KHOP DUNG
//    ten 1 reaction (Anh/Viet) thi phu 1 UIImageView Cinematic len tren.
//  - Probe: khi nghi ngo khay reaction xuat hien (>=4 reaction trong 1 lan
//    quet) thi dump cay view/layer cua cua so do vao log, co tran ngan sach.
// Log: Documents/FBReactionSkin.log trong sandbox Facebook (kenh Documents
// da chung minh voi Facebook tu ClownEdit; ghi bat dong bo qua hang doi rieng,
// tran ~5MB). Nut noi "RS" trong Facebook de xem/chia se/xoa log.
// Moi loi deu bi bat va chi tat lop do — khong duoc lam vang Facebook.

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import "RSShared.h"

#pragma mark - Trang thai toan cuc

static BOOL gEnabled = YES;
static BOOL gDebugLog = YES;
static BOOL gLayer1Disabled = NO;
static BOOL gLayer2Disabled = NO;
static long gReplaceCount = 0;
static long gOverlayCount = 0;
static long gImageHookFireCount = 0;
static int gPickerDumps = 0;
static BOOL gPickerDumpArmed = YES;
static dispatch_queue_t gLogQueue = NULL;
static NSMutableSet<NSString *> *gSeenImageNames = nil;
static NSMutableDictionary<NSString *, UIImage *> *gSkinCache = nil;
static __thread BOOL gInImageHook = NO;

#pragma mark - Log (bat dong bo, ghi them o cuoi file)

static NSString *RSLogFilePath(void) {
    NSArray<NSString *> *dirs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *doc = dirs.firstObject ?: NSTemporaryDirectory();
    return [doc stringByAppendingPathComponent:@"FBReactionSkin.log"];
}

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
                return;
            }
            [handle seekToEndOfFile];
            NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
            if (data) [handle writeData:data];
            [handle closeFile];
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
    gEnabled = RSBoolPref(RS_KEY_ENABLED, YES);
    gDebugLog = RSBoolPref(RS_KEY_DEBUG_LOG, YES);
}

static void RSPrefsChangedCallback(CFNotificationCenterRef center, void *observer,
                                   CFNotificationName name, const void *object,
                                   CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    RSReloadPrefs();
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

#pragma mark - Quan ly quet + nut noi

@interface RSLogViewController : UIViewController
@property (nonatomic, strong) UITextView *textView;
- (void)refreshText;
- (void)shareTapped:(id)sender;
- (void)clearTapped:(id)sender;
- (void)closeTapped:(id)sender;
@end

@interface RSManager : NSObject
@property (nonatomic, strong) UIButton *floatButton;
@property (nonatomic, assign) BOOL started;
+ (instancetype)shared;
- (NSArray<UIWindow *> *)allWindows;
- (NSDictionary<NSString *, NSString *> *)labelToKey;
- (void)startScanner;
- (void)scanTick;
- (void)scanView:(UIView *)view depth:(int)depth inControl:(BOOL)inControl foundKeys:(NSMutableSet<NSString *> *)foundKeys;
- (void)dumpPickerTreeFromWindow:(UIWindow *)window;
- (void)dumpView:(UIView *)view depth:(int)depth lines:(NSMutableArray<NSString *> *)lines budget:(int *)budget;
- (void)attachButtonIfNeeded;
- (void)buttonPanned:(UIPanGestureRecognizer *)gesture;
- (void)buttonTapped:(id)sender;
- (UIViewController *)topViewController;
@end

@implementation RSLogViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"FBReactionSkin 1.0.0";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    UITextView *tv = [[UITextView alloc] initWithFrame:self.view.bounds];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.editable = NO;
    tv.font = [UIFont fontWithName:@"Menlo" size:11.0] ?: [UIFont systemFontOfSize:11.0];
    [self.view addSubview:tv];
    self.textView = tv;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Đóng" style:UIBarButtonItemStylePlain target:self action:@selector(closeTapped:)];
    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithTitle:@"Chia sẻ" style:UIBarButtonItemStylePlain target:self action:@selector(shareTapped:)],
        [[UIBarButtonItem alloc] initWithTitle:@"Xoá log" style:UIBarButtonItemStylePlain target:self action:@selector(clearTapped:)],
    ];
    [self refreshText];
}

- (void)refreshText {
    NSString *status = [NSString stringWithFormat:
        @"FBReactionSkin 1.0.0 — Cinematic\nĐang bật: %@\nGhi log: %@\nLớp 1 (imageNamed): %@ — đã thay %ld lần, hook chạy %ld lần\nLớp 2 (phủ hình theo nhãn): %@ — đã phủ %ld lần\nSố lần dump khay reaction: %d\nFile log: %@\n\n",
        gEnabled ? @"BẬT" : @"TẮT",
        gDebugLog ? @"BẬT" : @"TẮT",
        gLayer1Disabled ? @"ĐÃ TẮT (lỗi)" : @"đang chạy", gReplaceCount, gImageHookFireCount,
        gLayer2Disabled ? @"ĐÃ TẮT (lỗi)" : @"đang chạy", gOverlayCount,
        gPickerDumps, RSLogFilePath()];
    NSString *logText = [NSString stringWithContentsOfFile:RSLogFilePath() encoding:NSUTF8StringEncoding error:nil] ?: @"(chưa có log)";
    // Chi hien 12000 ky tu cuoi cho nhe.
    if (logText.length > 12000) logText = [logText substringFromIndex:logText.length - 12000];
    self.textView.text = [status stringByAppendingString:logText];
}

- (void)shareTapped:(id)sender {
    (void)sender;
    NSString *logText = [NSString stringWithContentsOfFile:RSLogFilePath() encoding:NSUTF8StringEncoding error:nil];
    NSArray *items = nil;
    if (logText.length > 0) {
        items = @[[NSURL fileURLWithPath:RSLogFilePath()]];
    } else {
        items = @[@"FBReactionSkin: chưa có log."];
    }
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:items applicationActivities:nil];
    share.popoverPresentationController.sourceView = self.view;
    [self presentViewController:share animated:YES completion:nil];
}

- (void)clearTapped:(id)sender {
    (void)sender;
    [@"" writeToFile:RSLogFilePath() atomically:NO encoding:NSUTF8StringEncoding error:nil];
    RSLogAlways(@"log: da xoa tu bang RS");
    [self refreshText];
}

- (void)closeTapped:(id)sender {
    (void)sender;
    [self dismissViewControllerAnimated:YES completion:nil];
}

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
        [self attachButtonIfNeeded];
        if (!gEnabled) return;
        NSMutableSet<NSString *> *found = [NSMutableSet set];
        UIWindow *fullest = nil;
        NSUInteger fullestCount = 0;
        for (UIWindow *win in [self allWindows]) {
            if (win.hidden) continue;
            NSUInteger before = found.count;
            [self scanView:win depth:0 inControl:NO foundKeys:found];
            NSUInteger got = found.count - before;
            if (got > fullestCount) { fullestCount = got; fullest = win; }
        }
        if (found.count >= 4 && gPickerDumpArmed && gPickerDumps < 3 && fullest) {
            gPickerDumpArmed = NO;
            gPickerDumps++;
            RSLog(@"probe: nghi ngo khay reaction (%lu loai: %@) — dump cay view lan %d",
                  (unsigned long)found.count, [[found allObjects] componentsJoinedByString:@","], gPickerDumps);
            [self dumpPickerTreeFromWindow:fullest];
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

- (void)scanView:(UIView *)view depth:(int)depth inControl:(BOOL)inControl foundKeys:(NSMutableSet<NSString *> *)foundKeys {
    if (!view || depth > 40) return;
    BOOL selfIsControl = [view isKindOfClass:[UIControl class]];
    NSString *label = view.accessibilityLabel;
    if (!inControl && [label isKindOfClass:[NSString class]] && label.length > 0) {
        NSString *norm = [[label stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
        NSString *key = [self labelToKey][norm];
        if (key) {
            [foundKeys addObject:key];
            if (!CGRectIsEmpty(view.bounds)) {
                UIView *existing = [view viewWithTag:987651];
                if (!existing) {
                    UIImage *img = RSSkinImage(key);
                    if (img) {
                        UIImageView *overlay = [[UIImageView alloc] initWithImage:img];
                        overlay.tag = 987651;
                        overlay.frame = view.bounds;
                        overlay.contentMode = UIViewContentModeScaleAspectFit;
                        overlay.userInteractionEnabled = NO;
                        overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                        [view addSubview:overlay];
                        gOverlayCount++;
                        RSLog(@"overlay: phu %@ len %@ (label '%@', frame %@)",
                              key, NSStringFromClass([view class]), label,
                              NSStringFromCGRect(view.frame));
                    }
                } else {
                    existing.frame = view.bounds;
                }
            }
        }
    }
    BOOL childInControl = inControl || selfIsControl;
    for (UIView *sub in view.subviews) {
        if (sub.tag == 987651) continue;
        [self scanView:sub depth:depth + 1 inControl:childInControl foundKeys:foundKeys];
    }
}

- (void)dumpPickerTreeFromWindow:(UIWindow *)window {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    int budget = 220;
    [self dumpView:window depth:0 lines:lines budget:&budget];
    RSLog(@"probe: cay view cua so %@ (%lu dong):\n%@", NSStringFromClass([window class]),
          (unsigned long)lines.count, [lines componentsJoinedByString:@"\n"]);
}

- (void)dumpView:(UIView *)view depth:(int)depth lines:(NSMutableArray<NSString *> *)lines budget:(int *)budget {
    if (!view || *budget <= 0 || depth > 9) return;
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
    id contents = view.layer.contents;
    NSString *contentsInfo = contents
        ? [NSString stringWithFormat:@" contents=%@", NSStringFromClass([contents class])]
        : @" contents=-";
    [lines addObject:[NSString stringWithFormat:@"%@%@ f=%@ label='%@' layer=%@ sublayers=%lu%@%@",
                      indent, NSStringFromClass([view class]), NSStringFromCGRect(view.frame),
                      label, NSStringFromClass([view.layer class]),
                      (unsigned long)view.layer.sublayers.count, contentsInfo, extra]];
    for (UIView *sub in view.subviews) {
        [self dumpView:sub depth:depth + 1 lines:lines budget:budget];
    }
}

- (void)attachButtonIfNeeded {
    UIWindow *target = nil;
    for (UIWindow *win in [self allWindows]) {
        if (win.isKeyWindow) { target = win; break; }
        if (!target && win.windowLevel == UIWindowLevelNormal) target = win;
    }
    if (!target) return;
    if (self.floatButton && self.floatButton.window == target) return;
    if (!self.floatButton) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(0, 0, 52, 52);
        [b setTitle:@"RS" forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:15.0];
        [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        b.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.55];
        b.layer.cornerRadius = 26.0;
        b.layer.borderWidth = 1.0;
        b.layer.borderColor = [UIColor whiteColor].CGColor;
        b.alpha = 0.8;
        [b addTarget:self action:@selector(buttonTapped:) forControlEvents:UIControlEventTouchUpInside];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(buttonPanned:)];
        [b addGestureRecognizer:pan];
        self.floatButton = b;
        RSLog(@"nut RS: da tao");
    }
    [self.floatButton removeFromSuperview];
    CGFloat x = target.bounds.size.width - 62.0;
    CGFloat y = target.bounds.size.height * 0.45;
    self.floatButton.frame = CGRectMake(x, y, 52, 52);
    [target addSubview:self.floatButton];
    [target bringSubviewToFront:self.floatButton];
}

- (void)buttonPanned:(UIPanGestureRecognizer *)gesture {
    UIView *v = gesture.view;
    if (!v) return;
    CGPoint t = [gesture translationInView:v.superview];
    v.center = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    [gesture setTranslation:CGPointZero inView:v.superview];
}

- (void)buttonTapped:(id)sender {
    (void)sender;
    @try {
        UIViewController *top = [self topViewController];
        if (!top) return;
        RSLogViewController *vc = [[RSLogViewController alloc] init];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        nav.modalPresentationStyle = UIModalPresentationFullScreen;
        [top presentViewController:nav animated:YES completion:nil];
    } @catch (NSException *e) {
        RSLogAlways(@"nut RS: mo bang loi %@", e.name);
    }
}

- (UIViewController *)topViewController {
    UIWindow *key = nil;
    for (UIWindow *win in [self allWindows]) {
        if (win.isKeyWindow) { key = win; break; }
    }
    if (!key) key = [self allWindows].firstObject;
    UIViewController *top = key.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if ([top isKindOfClass:[UINavigationController class]]) {
        top = ((UINavigationController *)top).visibleViewController ?: top;
    }
    return top;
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
    if (img) gReplaceCount++;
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
        RSReloadPrefs();
        RSLogAlways(@"=== FBReactionSkin %@ khoi dong trong %@ | enabled=%d debugLog=%d ===",
                    RS_VERSION, [[NSBundle mainBundle] bundleIdentifier], gEnabled, gDebugLog);
        RSLogAlways(@"prefs: nguon doc cai dat = %@", RSLastPrefsSource());
        RSLogAlways(@"hooks: UIImage imageNamed x2 da cai (lop 1); scanner lop 2 se chay sau khi app active");
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                        RSPrefsChangedCallback, RS_PREFS_CHANGED_NOTIFICATION,
                                        NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            @try {
                [[RSManager shared] startScanner];
            } @catch (NSException *e) {
                gLayer2Disabled = YES;
                RSLogAlways(@"khoi dong scanner loi %@ — tat lop 2", e.name);
            }
        });
    }
}
