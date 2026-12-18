TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = HTPNBarPrefs
HTPNBarPrefs_FILES = HTPNRootListController.m HTPNBatteryGlyphPrefs.m
HTPNBarPrefs_FRAMEWORKS = UIKit
HTPNBarPrefs_PRIVATE_FRAMEWORKS = Preferences
HTPNBarPrefs_INSTALL_PATH = /Library/PreferenceBundles
HTPNBarPrefs_CFLAGS = -fobjc-arc -Wno-error

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/HTPNBarPrefs.plist$(ECHO_END)
