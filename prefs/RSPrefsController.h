// RSPrefsController.h — FBReactionSkin 1.0.3
#import <UIKit/UIKit.h>
#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>

@interface RSPrefsController : PSListController
- (void)respringTapped:(id)sender;
- (void)showLogTapped:(id)sender;
- (void)shareLogTapped:(id)sender;
- (void)clearLogTapped:(id)sender;
@end
