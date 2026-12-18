#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import "ABShared.h"

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)openApplicationWithBundleID:(NSString *)bid;
- (BOOL)openSensitiveURL:(NSURL *)url withOptions:(id)opts;
@end
@interface SBControlCenterController : NSObject
+ (instancetype)sharedInstance;
- (void)presentAnimated:(BOOL)a;
@end
@interface DNDModeAssertionDetails : NSObject
+ (instancetype)userRequestedAssertionDetailsWithIdentifier:(NSString *)i modeIdentifier:(NSString *)m lifetime:(id)l;
@end
@interface DNDModeAssertionService : NSObject
+ (instancetype)serviceForClientIdentifier:(NSString *)c;
- (id)takeModeAssertionWithDetails:(id)d error:(NSError **)e;
- (id)activeModeAssertionWithError:(NSError **)e;
- (BOOL)invalidateAllActiveModeAssertionsWithError:(NSError **)e;
@end

static NSDate *gStart;
static BOOL gInternal = NO;

static LSApplicationWorkspace *ABWorkspace(void) {
    return [NSClassFromString(@"LSApplicationWorkspace") defaultWorkspace];
}
static void ABOpenApp(NSString *bid) {
    [ABWorkspace() openApplicationWithBundleID:bid];
}
static void ABOpenURL(NSString *s) {
    NSURL *u = [NSURL URLWithString:s];
    if (u) [ABWorkspace() openSensitiveURL:u withOptions:nil];
}
static void ABToggleFlashlight(void) {
    AVCaptureDevice *d = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
    if (!d.hasTorch) return;
    if ([d lockForConfiguration:nil]) {
        d.torchMode = (d.torchMode == AVCaptureTorchModeOn) ? AVCaptureTorchModeOff : AVCaptureTorchModeOn;
        [d unlockForConfiguration];
    }
}
static void ABToggleFocus(void) {
    Class svcC = NSClassFromString(@"DNDModeAssertionService");
    Class detC = NSClassFromString(@"DNDModeAssertionDetails");
    if (!svcC || !detC) return;
    DNDModeAssertionService *svc = [svcC serviceForClientIdentifier:@"com.apple.donotdisturb.control-center.module"];
    NSError *err = nil;
    if ([svc activeModeAssertionWithError:&err]) {
        [svc invalidateAllActiveModeAssertionsWithError:&err];
    } else {
        id det = [detC userRequestedAssertionDetailsWithIdentifier:@"com.apple.control-center.manual-toggle"
                                                    modeIdentifier:@"com.apple.donotdisturb.mode.default"
                                                          lifetime:nil];
        [svc takeModeAssertionWithDetails:det error:&err];
    }
}

static void ABPerform(NSString *a) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy] impactOccurred];
        if      ([a isEqualToString:@"focus"])         ABToggleFocus();
        else if ([a isEqualToString:@"camera"])        ABOpenApp(@"com.apple.camera");
        else if ([a isEqualToString:@"flashlight"])    ABToggleFlashlight();
        else if ([a isEqualToString:@"voicememo"])     ABOpenApp(@"com.apple.VoiceMemos");
        else if ([a isEqualToString:@"music"])         ABOpenURL(@"shazam://shazam");
        else if ([a isEqualToString:@"translate"])     ABOpenApp(@"com.apple.Translate");
        else if ([a isEqualToString:@"magnifier"])     ABOpenApp(@"com.apple.Magnifier");
        else if ([a isEqualToString:@"controls"])      [[NSClassFromString(@"SBControlCenterController") sharedInstance] presentAnimated:YES];
        else if ([a isEqualToString:@"accessibility"]) ABOpenURL(@"prefs:root=ACCESSIBILITY");
        else if ([a isEqualToString:@"shortcut"]) {
            NSString *n = ABGet(@"shortcutName");
            if ([n isKindOfClass:NSString.class] && n.length) {
                NSString *enc = [n stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet];
                ABOpenURL([@"shortcuts://run-shortcut?name=" stringByAppendingString:enc]);
            }
        }
    });
}

static void ABHandle(BOOL muted, void (^orig)(BOOL)) {
    NSString *act = ABAction();
    // ignore the initial state sync at boot/respring
    if (gInternal || [[NSDate date] timeIntervalSinceDate:gStart] < 8.0 || [act isEqualToString:@"silent"]) {
        orig(muted);
        return;
    }
    if (muted == ABTriggerOnMuted() && ![act isEqualToString:@"none"]) ABPerform(act);
    // never actually mute the phone when the switch is bound to something else
    gInternal = YES; orig(NO); gInternal = NO;
}

// ---- NOTE: selector names differ between iOS versions. Verify on your device (see README). ----
%hook SBRingerControl
- (void)setRingerMuted:(BOOL)muted {
    ABHandle(muted, ^(BOOL m){ %orig(m); });
}
%end

%ctor { gStart = [NSDate date]; }
