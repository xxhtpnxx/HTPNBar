TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = rootless
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = HTPNBar
HTPNBar_FILES = Tweak.x Lunar.c HTPNBatteryGlyph.m
HTPNBar_CFLAGS = -fobjc-arc -Wno-error
HTPNBar_FRAMEWORKS = UIKit IOKit CoreLocation

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += htpnbarprefs
include $(THEOS_MAKE_PATH)/aggregate.mk
