TARGET := iphone:clang:latest:15.0
ARCHS := arm64 arm64e
INSTALL_TARGET_PROCESSES := Facebook

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := FBReactionSkin
FBReactionSkin_FILES := Tweak.x RSShared.m
FBReactionSkin_FRAMEWORKS := UIKit Foundation CoreFoundation
FBReactionSkin_CFLAGS := -fobjc-arc

SUBPROJECTS += prefs

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/aggregate.mk
