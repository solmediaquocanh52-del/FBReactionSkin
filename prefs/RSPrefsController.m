// RSPrefsController.m — FBReactionSkin 1.0.3
// Trang Cai dat: cong tac bat/tat + muc NHAT KY nam ngay tai day (khong con
// nut noi trong Facebook nua — yeu cau cua anh Quoc o ban 1.0.1).
// 1.0.3: so lieu chinh la KHAY TU VE (statCoverShows + statCoverCounts theo
// dau hieu D1–D4); so lieu tang layer cua 1.0.2 chi con doc du phong.
//
// Nguon log theo thu tu uu tien:
//  1) CFPreferences mien com.anhdang.fbreactionskin (khoa logLines + cac
//     khoa stat*) — kenh tweak trong Facebook ghi ve (da chung minh voi
//     Messenger o ClownEdit 1.0.3, chua chung minh voi Facebook).
//  2) File CFPreferences bi sandbox giu lai trong container Facebook:
//     Library/Preferences/com.anhdang.fbreactionskin.plist.
//  3) File Documents/FBReactionSkin.log trong container Facebook (tim
//     container bang MCMMetadataIdentifier == com.facebook.Facebook).
// Trang nhat ky luon ghi ro dang hien nguon nao.
#import "RSPrefsController.h"
#import <spawn.h>

extern char **environ;

#define RS_PREFS_DOMAIN_STR @"com.anhdang.fbreactionskin"

#pragma mark - Doc du lieu nhat ky / trang thai

static id RSReadCFValue(NSString *key) {
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                    (__bridge CFStringRef)RS_PREFS_DOMAIN_STR);
    if (!v) return nil;
    return CFBridgingRelease(v);
}

static NSString *RSFacebookContainerPath(void) {
    static NSString *cached = nil;
    static dispatch_once_t once = 0;
    dispatch_once(&once, ^{
        NSString *base = @"/var/mobile/Containers/Data/Application";
        NSArray<NSString *> *entries = [[NSFileManager defaultManager]
                                        contentsOfDirectoryAtPath:base error:nil];
        for (NSString *entry in entries ?: @[]) {
            NSString *dir = [base stringByAppendingPathComponent:entry];
            NSString *metaPath = [dir stringByAppendingPathComponent:
                @".com.apple.mobile_container_manager.metadata.plist"];
            NSDictionary *meta = [NSDictionary dictionaryWithContentsOfFile:metaPath];
            NSString *ident = meta[@"MCMMetadataIdentifier"];
            if ([ident isEqualToString:@"com.facebook.Facebook"]) {
                cached = dir;
                return;
            }
        }
    });
    return cached;
}

static NSDictionary *RSContainerPrefsDict(void) {
    NSString *container = RSFacebookContainerPath();
    if (!container) return nil;
    NSString *path = [container stringByAppendingPathComponent:
        @"Library/Preferences/com.anhdang.fbreactionskin.plist"];
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:path];
    return [dict isKindOfClass:[NSDictionary class]] ? dict : nil;
}

// Tra ve dict trang thai da chuan hoa + gan nhan nguon vao statsSource.
static NSDictionary *RSLoadStats(NSString * _Nullable * _Nullable statsSource) {
    NSMutableDictionary *stats = [NSMutableDictionary dictionary];
    // Nguon 1: CFPreferences
    id startups = RSReadCFValue(@"statStartups");
    if ([startups isKindOfClass:[NSNumber class]]) {
        stats[@"startups"] = startups;
        stats[@"imageHookHits"] = RSReadCFValue(@"statImageHookHits") ?: @0;
        stats[@"imageReplaces"] = RSReadCFValue(@"statImageReplaces") ?: @0;
        stats[@"dumpCount"] = RSReadCFValue(@"statDumpCount") ?: @0;
        stats[@"overlayCounts"] = RSReadCFValue(@"statOverlayCounts") ?: @{};
        stats[@"layerCounts"] = RSReadCFValue(@"statLayerCounts") ?: stats[@"overlayCounts"];
        stats[@"layerDumpCount"] = RSReadCFValue(@"statLayerDumpCount") ?: @0;
        stats[@"coverShows"] = RSReadCFValue(@"statCoverShows") ?: @0;
        stats[@"coverCounts"] = RSReadCFValue(@"statCoverCounts") ?: @{};
        stats[@"settingsSource"] = RSReadCFValue(@"statSettingsSource") ?: @"(chua ro)";
        stats[@"updatedAt"] = RSReadCFValue(@"statUpdatedAt") ?: @"";
        if (statsSource) *statsSource = @"CFPreferences";
        return stats;
    }
    // Nguon 2: file CF bi giu trong container Facebook
    NSDictionary *cp = RSContainerPrefsDict();
    if ([cp[@"statStartups"] isKindOfClass:[NSNumber class]]) {
        stats[@"startups"] = cp[@"statStartups"];
        stats[@"imageHookHits"] = cp[@"statImageHookHits"] ?: @0;
        stats[@"imageReplaces"] = cp[@"statImageReplaces"] ?: @0;
        stats[@"dumpCount"] = cp[@"statDumpCount"] ?: @0;
        stats[@"overlayCounts"] = cp[@"statOverlayCounts"] ?: @{};
        stats[@"layerCounts"] = cp[@"statLayerCounts"] ?: stats[@"overlayCounts"];
        stats[@"layerDumpCount"] = cp[@"statLayerDumpCount"] ?: @0;
        stats[@"coverShows"] = cp[@"statCoverShows"] ?: @0;
        stats[@"coverCounts"] = cp[@"statCoverCounts"] ?: @{};
        stats[@"settingsSource"] = cp[@"statSettingsSource"] ?: @"(chua ro)";
        stats[@"updatedAt"] = cp[@"statUpdatedAt"] ?: @"";
        if (statsSource) *statsSource = @"file prefs trong container Facebook";
        return stats;
    }
    // Nguon 3: file state trong Documents cua Facebook
    NSString *container = RSFacebookContainerPath();
    if (container) {
        NSString *statePath = [container stringByAppendingPathComponent:
            @"Documents/FBReactionSkin-state.plist"];
        NSDictionary *state = [NSDictionary dictionaryWithContentsOfFile:statePath];
        if ([state isKindOfClass:[NSDictionary class]] &&
            [state[@"statStartups"] isKindOfClass:[NSNumber class]]) {
            stats[@"startups"] = state[@"statStartups"];
            stats[@"imageHookHits"] = state[@"statImageHookHits"] ?: @0;
            stats[@"imageReplaces"] = state[@"statImageReplaces"] ?: @0;
            stats[@"dumpCount"] = state[@"statDumpCount"] ?: @0;
            stats[@"overlayCounts"] = state[@"statOverlayCounts"] ?: @{};
            stats[@"layerCounts"] = state[@"statLayerCounts"] ?: stats[@"overlayCounts"];
            stats[@"layerDumpCount"] = state[@"statLayerDumpCount"] ?: @0;
            stats[@"coverShows"] = state[@"statCoverShows"] ?: @0;
            stats[@"coverCounts"] = state[@"statCoverCounts"] ?: @{};
            stats[@"settingsSource"] = @"(chi co trong Facebook)";
            stats[@"updatedAt"] = @"";
            if (statsSource) *statsSource = @"file state trong Documents Facebook";
            return stats;
        }
    }
    if (statsSource) *statsSource = @"chua co";
    return stats;
}

// Tra ve noi dung log + gan nhan nguon vao logSource.
static NSString *RSLoadLogText(NSString * _Nullable * _Nullable logSource) {
    // Nguon 1: CFPreferences
    id lines = RSReadCFValue(@"logLines");
    if ([lines isKindOfClass:[NSArray class]] && [lines count] > 0) {
        if (logSource) *logSource = @"CFPreferences (Facebook gui ve)";
        return [lines componentsJoinedByString:@"\n"];
    }
    // Nguon 2: file CF bi giu trong container Facebook
    NSDictionary *cp = RSContainerPrefsDict();
    id clines = cp[@"logLines"];
    if ([clines isKindOfClass:[NSArray class]] && [clines count] > 0) {
        if (logSource) *logSource = @"file prefs trong container Facebook";
        return [clines componentsJoinedByString:@"\n"];
    }
    // Nguon 3: file Documents trong container Facebook
    NSString *container = RSFacebookContainerPath();
    if (container) {
        NSString *logPath = [container stringByAppendingPathComponent:
            @"Documents/FBReactionSkin.log"];
        NSString *text = [NSString stringWithContentsOfFile:logPath
                                                   encoding:NSUTF8StringEncoding
                                                      error:nil];
        if (text.length > 0) {
            if (logSource) *logSource = @"Documents trong container Facebook";
            return text;
        }
    }
    if (logSource) *logSource = @"chua co nguon nao";
    return @"(Chua co log — hay mo Facebook mot lan, an giu nut Like mo khay "
           @"reaction, roi quay lai trang nay.)";
}

static NSString *RSStatusHeader(NSString *logSource, NSDictionary *stats, NSString *statsSource) {
    NSDictionary *coverCounts = [stats[@"coverCounts"] isKindOfClass:[NSDictionary class]]
        ? stats[@"coverCounts"] : @{};
    NSMutableArray<NSString *> *perDetector = [NSMutableArray array];
    for (NSString *k in @[@"D1", @"D2", @"D3", @"D4"]) {
        [perDetector addObject:[NSString stringWithFormat:@"%@:%ld", k, [coverCounts[k] longValue]]];
    }
    NSNumber *enabledVal = RSReadCFValue(@"enabled");
    NSString *enabledText = [enabledVal isKindOfClass:[NSNumber class]]
        ? ([enabledVal boolValue] ? @"BAT" : @"TAT") : @"(mac dinh BAT)";
    NSNumber *coverVal = RSReadCFValue(@"coverTray");
    NSString *coverText = [coverVal isKindOfClass:[NSNumber class]]
        ? ([coverVal boolValue] ? @"BAT" : @"TAT") : @"(mac dinh BAT)";
    return [NSString stringWithFormat:
        @"FBReactionSkin 1.0.3 — trang thai\n"
        @"Cong tac: %@\n"
        @"Khay tu ve: %@\n"
        @"Nguon log dang hien: %@\n"
        @"Nguon trang thai: %@\n"
        @"So lan khoi dong trong Facebook: %@\n"
        @"Moc anh (lop 1): chay %@ lan, da thay hinh %@ lan\n"
        @"Khay tu ve da hien: %@ lan (theo dau hieu: %@)\n"
        @"So lan dump probe: %@\n"
        @"So lan dump cay layer: %@\n"
        @"Nguon doc cai dat trong Facebook: %@\n"
        @"Cap nhat luc: %@\n"
        @"------------------------\n",
        enabledText,
        coverText,
        logSource ?: @"?",
        statsSource ?: @"?",
        stats[@"startups"] ?: @"?",
        stats[@"imageHookHits"] ?: @"?",
        stats[@"imageReplaces"] ?: @"?",
        stats[@"coverShows"] ?: @"?",
        [perDetector componentsJoinedByString:@" "],
        stats[@"dumpCount"] ?: @"?",
        stats[@"layerDumpCount"] ?: @"?",
        stats[@"settingsSource"] ?: @"?",
        stats[@"updatedAt"] ?: @""];
}

static NSString *RSFullLogText(void) {
    NSString *logSource = nil;
    NSString *statsSource = nil;
    NSDictionary *stats = RSLoadStats(&statsSource);
    NSString *body = RSLoadLogText(&logSource);
    return [[RSStatusHeader(logSource, stats, statsSource)
             stringByAppendingString:body]
            stringByAppendingString:@"\n"];
}

static void RSShareText(UIViewController *from, NSString *text) {
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
                     @"FBReactionSkin-log.txt"];
    [text writeToFile:tmp atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSArray *items = @[[NSURL fileURLWithPath:tmp]];
    UIActivityViewController *share = [[UIActivityViewController alloc]
                                       initWithActivityItems:items
                                       applicationActivities:nil];
    share.popoverPresentationController.sourceView = from.view;
    share.popoverPresentationController.sourceRect =
        CGRectMake(from.view.bounds.size.width / 2.0,
                   from.view.bounds.size.height / 2.0, 1, 1);
    [from presentViewController:share animated:YES completion:nil];
}

// Xoa log o phia Cai dat: xoa ngay khoa logLines tren CFPreferences, dat
// clearRequestTime (ca CF lan file plist thang — tweak doc file thang la
// chinh va se tu xoa file Documents khi mo lai Facebook), va thu cat trong
// file Documents trong container Facebook ngay neu co quyen.
// Tra ve YES neu da cat trong duoc file Documents.
static BOOL RSClearLogFromPrefs(void) {
    CFStringRef domain = (__bridge CFStringRef)RS_PREFS_DOMAIN_STR;
    CFPreferencesSetAppValue(CFSTR("logLines"), NULL, domain);
    NSNumber *now = @([[NSDate date] timeIntervalSince1970]);
    CFPreferencesSetAppValue(CFSTR("clearRequestTime"),
                             (__bridge CFNumberRef)now, domain);
    CFPreferencesAppSynchronize(domain);
    NSArray<NSString *> *plistPaths = @[
        @"/var/jb/var/mobile/Library/Preferences/com.anhdang.fbreactionskin.plist",
        @"/var/mobile/Library/Preferences/com.anhdang.fbreactionskin.plist",
        @"/var/jb/Library/Preferences/com.anhdang.fbreactionskin.plist",
        @"/Library/Preferences/com.anhdang.fbreactionskin.plist",
    ];
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *path in plistPaths) {
        if (![fm fileExistsAtPath:path]) continue;
        NSMutableDictionary *dict = [[NSDictionary dictionaryWithContentsOfFile:path]
                                     mutableCopy] ?: [NSMutableDictionary dictionary];
        dict[@"clearRequestTime"] = now;
        [dict writeToFile:path atomically:YES];
    }
    NSString *container = RSFacebookContainerPath();
    if (container) {
        NSString *logPath = [container stringByAppendingPathComponent:
            @"Documents/FBReactionSkin.log"];
        if ([fm fileExistsAtPath:logPath]) {
            return [@"" writeToFile:logPath atomically:NO
                           encoding:NSUTF8StringEncoding error:nil];
        }
    }
    return NO;
}

#pragma mark - Trang xem log (UITextView cuon)

@interface RSLogPageController : UIViewController
@property (nonatomic, strong) UITextView *textView;
- (void)reloadText;
- (void)shareTapped:(id)sender;
- (void)clearTapped:(id)sender;
@end

@implementation RSLogPageController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Nhật ký FBReactionSkin";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    UITextView *tv = [[UITextView alloc] initWithFrame:self.view.bounds];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.editable = NO;
    tv.font = [UIFont fontWithName:@"Menlo" size:11.0] ?: [UIFont systemFontOfSize:11.0];
    [self.view addSubview:tv];
    self.textView = tv;
    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithTitle:@"Chia sẻ" style:UIBarButtonItemStylePlain target:self action:@selector(shareTapped:)],
        [[UIBarButtonItem alloc] initWithTitle:@"Xoá" style:UIBarButtonItemStylePlain target:self action:@selector(clearTapped:)],
    ];
    [self reloadText];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadText];
}

- (void)reloadText {
    self.textView.text = RSFullLogText();
}

- (void)shareTapped:(id)sender {
    (void)sender;
    RSShareText(self, RSFullLogText());
}

- (void)clearTapped:(id)sender {
    (void)sender;
    BOOL truncated = RSClearLogFromPrefs();
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"FBReactionSkin"
                         message:truncated
            ? @"Đã xoá log (kể cả file trong Facebook)."
            : @"Đã xoá log ở kênh Cài đặt. File log trong Facebook sẽ tự xoá khi mở lại Facebook."
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
    [self reloadText];
}

@end

#pragma mark - Controller chinh

@implementation RSPrefsController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

// Cap nhat dong chu thich cua nhom NHAT KY bang trang thai that moi lan
// trang Cai dat hien len (nguon log, so lan khoi dong, so lan dat layer).
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    @try {
        NSString *logSource = nil;
        NSString *statsSource = nil;
        NSDictionary *stats = RSLoadStats(&statsSource);
        (void)RSLoadLogText(&logSource);
        NSString *footer = [NSString stringWithFormat:
            @"Nhật ký do Facebook gửi về trang này — không còn nút nổi trong "
            @"Facebook. Nguồn log: %@. Khởi động: %@ lần, khay tự vẽ đã hiện: "
            @"%@ lần, dump probe: %@ lần, dump cây layer: %@ lần. Bấm Xem "
            @"nhật ký để đọc, Chia sẻ log để gửi, Xoá log để dọn.",
            logSource ?: @"?", stats[@"startups"] ?: @"?",
            stats[@"coverShows"] ?: @"?",
            stats[@"dumpCount"] ?: @"?", stats[@"layerDumpCount"] ?: @"?"];
        PSSpecifier *logGroup = nil;
        for (PSSpecifier *spec in [self specifiers]) {
            if ([[spec propertyForKey:@"id"] isEqualToString:@"logGroup"]) {
                logGroup = spec;
                break;
            }
        }
        if (logGroup) {
            [logGroup setProperty:footer forKey:@"footerText"];
            [self reloadSpecifier:logGroup];
        }
    } @catch (NSException *e) {
        (void)e; // Khong doc duoc trang thai thi giu chu thich tinh trong plist.
    }
}

- (void)showLogTapped:(id)sender {
    (void)sender;
    RSLogPageController *page = [[RSLogPageController alloc] init];
    [self.navigationController pushViewController:page animated:YES];
}

- (void)shareLogTapped:(id)sender {
    (void)sender;
    RSShareText(self, RSFullLogText());
}

- (void)clearLogTapped:(id)sender {
    (void)sender;
    BOOL truncated = RSClearLogFromPrefs();
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"FBReactionSkin"
                         message:truncated
            ? @"Đã xoá log (kể cả file trong Facebook)."
            : @"Đã xoá log ở kênh Cài đặt. File log trong Facebook sẽ tự xoá khi mở lại Facebook."
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)respringTapped:(id)sender {
    (void)sender;
    NSArray<NSString *> *candidates = @[@"/var/jb/usr/bin/sbreload", @"/usr/bin/sbreload"];
    for (NSString *path in candidates) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:path]) {
            const char *argv[] = { [path fileSystemRepresentation], NULL };
            pid_t pid = 0;
            posix_spawn(&pid, [path fileSystemRepresentation], NULL, NULL,
                        (char *const *)argv, environ);
            return;
        }
    }
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"FBReactionSkin"
                         message:@"Không tìm thấy sbreload — hãy respring bằng công cụ jailbreak của anh."
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
