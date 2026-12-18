include $(THEOS)/makefiles/common.mk
TWEAK_NAME = ActionBtnSettings
ActionBtnSettings_FILES = Tweak.xm ABActionPickerController.m
ActionBtnSettings_CFLAGS = -fobjc-arc -I.. -Wno-error -Wno-deprecated-declarations
ActionBtnSettings_FRAMEWORKS = UIKit QuartzCore
ActionBtnSettings_LDFLAGS = -Wl,-undefined,dynamic_lookup
include $(THEOS_MAKE_PATH)/tweak.mk
