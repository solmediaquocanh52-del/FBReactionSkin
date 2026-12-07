TARGET := iphone:clang:latest:15.0
ARCHS := arm64 arm64e

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME := FBReactionSkinPrefs
FBReactionSkinPrefs_FILES := RSPrefsController.m
FBReactionSkinPrefs_FRAMEWORKS := UIKit
FBReactionSkinPrefs_INSTALL_PATH := /Library/PreferenceBundles
FBReactionSkinPrefs_CFLAGS := -fobjc-arc
FBReactionSkinPrefs_LDFLAGS := -undefined dynamic_lookup

include $(THEOS_MAKE_PATH)/bundle.mk

after-stage::
	@mkdir -p "$(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences"
	@cp entry.plist "$(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/FBReactionSkin.plist" && echo "FBReactionSkinPrefs: da copy entry vao PreferenceLoader" || echo "FBReactionSkinPrefs: CANH BAO - copy entry that bai"
