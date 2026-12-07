// RSPrefsController.m — FBReactionSkin 1.0.0
// Trang Cai dat: cong tac bat/tat + log + respring.
// Nhat ky cua tweak nam trong sandbox cua Facebook (Documents/FBReactionSkin.log)
// nen trang nay khong doc duoc — xem/chia se log bang nut noi RS trong Facebook.
#import "RSPrefsController.h"
#import <spawn.h>

extern char **environ;

@implementation RSPrefsController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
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
