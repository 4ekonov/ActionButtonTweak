#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <dlfcn.h>
#import <notify.h>
#import <QuartzCore/QuartzCore.h>
#import "ABShared.h"
#import "ABBridge.h"

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)openApplicationWithBundleID:(NSString *)bid;
- (BOOL)openSensitiveURL:(NSURL *)url withOptions:(id)opts;
@end
@interface SBControlCenterController : NSObject
+ (instancetype)sharedInstance;
- (void)presentAnimated:(BOOL)a;
- (void)dismissAnimated:(BOOL)a;
@end
@interface SBApplication : NSObject
- (NSString *)bundleIdentifier;
@end
@interface SpringBoard : UIApplication
- (void)_simulateHomeButtonPress;
- (id)_accessibilityFrontMostApplication;
@end
@interface SBRingerControl : NSObject
- (BOOL)isRingerMuted;
- (void)setRingerMuted:(BOOL)m;
@end
@interface SBVolumeControl : NSObject
@end
@interface SBRingerPillView : UIView
@end
@interface SBRingerHUDViewController : UIViewController
@end
@interface FBSSystemService : NSObject
+ (instancetype)sharedService;
- (void)terminateApplication:(NSString *)bid forReason:(long long)reason andReport:(BOOL)report withDescription:(NSString *)d completion:(id)c;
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
static NSString *gAction = @"silent";
static NSString *gLaunched = nil;
static CFAbsoluteTime gLaunchedT = 0;

static void ABLog(NSString *fmt, ...) NS_FORMAT_FUNCTION(1,2);
static void ABLog(NSString *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    NSString *m = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSString *line = [NSString stringWithFormat:@"%@ %@\n", [NSDate date], m];
    NSString *path = @"/var/mobile/Library/Preferences/actionbtn.log";
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!fh) { [line writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:nil]; return; }
    [fh seekToEndOfFile]; [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]]; [fh closeFile];
}

static dispatch_queue_t ABQueue(void) {
    static dispatch_queue_t q; static dispatch_once_t t;
    dispatch_once(&t, ^{ q = dispatch_queue_create("com.actionbtn.work", DISPATCH_QUEUE_SERIAL); });
    return q;
}
static BOOL ABRu(void) { return [[NSLocale preferredLanguages].firstObject hasPrefix:@"ru"]; }
static UIColor *ABC(int r, int g, int b) { return [UIColor colorWithRed:r/255.0 green:g/255.0 blue:b/255.0 alpha:1]; }

// ---------------- action metadata (HUD icon/title) ----------------
static NSDictionary *ABMeta(void) {
    static NSDictionary *m; static dispatch_once_t t;
    dispatch_once(&t, ^{
        m = @{
          @"focus":      @{@"en":@"Focus",        @"ru":@"Фокусирование", @"on":@[@"moon.fill"], @"off":@[@"moon"], @"c":ABC(140,130,255), @"toggle":@YES},
          @"flashlight": @{@"en":@"Flashlight",   @"ru":@"Фонарик",       @"on":@[@"flashlight.on.fill",@"bolt.fill"], @"off":@[@"flashlight.off.fill",@"bolt.slash"], @"c":ABC(255,204,0), @"toggle":@YES},
          @"vpn":        @{@"en":@"VPN",          @"ru":@"VPN",           @"on":@[@"lock.shield.fill",@"lock.fill"], @"off":@[@"lock.shield",@"lock.open"], @"c":ABC(10,132,255), @"toggle":@YES},
          @"camera":     @{@"en":@"Camera",       @"ru":@"Камера",        @"on":@[@"camera.fill"], @"c":ABC(200,200,205)},
          @"voicememo":  @{@"en":@"Voice Memo",   @"ru":@"Диктофон",      @"on":@[@"waveform"], @"c":ABC(255,59,48)},
          @"music":      @{@"en":@"Shazam",       @"ru":@"Shazam",        @"on":@[@"shazam.logo.fill",@"music.note"], @"c":ABC(10,132,255)},
          @"translate":  @{@"en":@"Translate",    @"ru":@"Перевод",       @"on":@[@"translate",@"character.bubble.fill"], @"c":ABC(10,132,255)},
          @"magnifier":  @{@"en":@"Magnifier",    @"ru":@"Лупа",          @"on":@[@"plus.magnifyingglass"], @"c":ABC(52,199,89)},
          @"controls":   @{@"en":@"Control Center",@"ru":@"Пункт управления",@"on":@[@"switch.2",@"slider.horizontal.3"], @"off":@[@"switch.2",@"slider.horizontal.3"], @"c":ABC(180,180,185), @"toggle":@YES},
          @"shortcut":   @{@"en":@"Shortcut",     @"ru":@"Команда",       @"on":@[@"square.2.layers.3d.fill",@"square.stack.3d.up.fill"], @"c":ABC(255,45,85)},
          @"accessibility":@{@"en":@"Accessibility",@"ru":@"Универсальный доступ",@"on":@[@"accessibility",@"figure.arms.open"], @"c":ABC(10,132,255)},
        };
    });
    return m;
}

// ---------------- stock-like HUD sliding from the top ----------------
static UIWindow *gHudWin;
static UIView *gPill;
static NSUInteger gHudTok;

static UIImage *ABSymImg(NSArray *names, UIColor *tint) {
    for (NSString *n in names) {
        UIImage *i = [UIImage systemImageNamed:n withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold]];
        if (i) return [i imageWithTintColor:tint renderingMode:UIImageRenderingModeAlwaysOriginal];
    }
    return nil;
}

static void ABShowHUD(NSArray *syms, UIColor *tint, NSString *text) {
    dispatch_async(dispatch_get_main_queue(), ^{
        CGRect sb = UIScreen.mainScreen.bounds;
        if (!gHudWin) {
            UIWindowScene *sc = nil;
            for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
                if ([s isKindOfClass:UIWindowScene.class]) { sc = (UIWindowScene *)s; break; }
            gHudWin = sc ? [[UIWindow alloc] initWithWindowScene:sc] : [[UIWindow alloc] initWithFrame:sb];
            gHudWin.frame = sb;
            gHudWin.windowLevel = 100000;
            gHudWin.backgroundColor = UIColor.clearColor;
            gHudWin.userInteractionEnabled = NO;
            UIViewController *vc = [UIViewController new];
            vc.view.backgroundColor = UIColor.clearColor;
            vc.view.userInteractionEnabled = NO;
            gHudWin.rootViewController = vc;
        }
        gHudWin.hidden = NO;
        [gPill removeFromSuperview];

        UILabel *l = [UILabel new];
        l.text = text; l.textColor = UIColor.whiteColor;
        l.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        [l sizeToFit];
        // Stock banner geometry (measured from the system "Silent Mode" pill): ~227 x 49 pt,
        // top edge ~8 pt above the safe area, centered.
        [gHudWin layoutIfNeeded];
        CGFloat safe = gHudWin.safeAreaInsets.top;
        if (safe < 20) safe = (sb.size.height >= 852) ? 48 : ((sb.size.height >= 812) ? 44 : 20);
        CGFloat top = safe - 8;
        CGFloat h = 49;
        CGFloat contentW = 24 + 8 + ceil(l.bounds.size.width);
        CGFloat w = MIN(MAX(227, contentW + 40), sb.size.width - 24);

        UIVisualEffectView *pill = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterialDark]];
        pill.frame = CGRectMake((sb.size.width - w) / 2, top, w, h);
        pill.layer.cornerRadius = h / 2; pill.layer.cornerCurve = kCACornerCurveContinuous; pill.clipsToBounds = YES;
        pill.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        CGFloat sx = (w - contentW) / 2;
        UIImageView *iv = [[UIImageView alloc] initWithImage:ABSymImg(syms, tint)];
        iv.contentMode = UIViewContentModeCenter; iv.frame = CGRectMake(sx, 0, 24, h);
        l.frame = CGRectMake(sx + 32, 0, ceil(l.bounds.size.width) + 2, h);
        [pill.contentView addSubview:iv]; [pill.contentView addSubview:l];
        [gHudWin.rootViewController.view addSubview:pill];
        gPill = pill;

        // animation duration multiplier from the tweak prefs (1 = original speed, 2 = twice as slow = default)
        id kv = ABGet(@"animSpeed");
        CGFloat k = [kv respondsToSelector:@selector(doubleValue)] ? [kv doubleValue] : 2.0;
        k = MAX(0.25, MIN(6.0, k));
        CGFloat inDur = 0.55 * k, outDur = 0.35 * k;

        CGFloat off = -(top + h + 20);
        pill.transform = CGAffineTransformMakeTranslation(0, off);
        [UIView animateWithDuration:inDur delay:0 usingSpringWithDamping:0.75 initialSpringVelocity:0.7 options:0
                         animations:^{ pill.transform = CGAffineTransformIdentity; } completion:nil];

        NSUInteger tok = ++gHudTok;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((inDur + 1.4) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (tok != gHudTok) return;
            [UIView animateWithDuration:outDur delay:0 options:UIViewAnimationOptionCurveEaseIn
                             animations:^{ pill.transform = CGAffineTransformMakeTranslation(0, off); }
                             completion:^(BOOL f) {
                if (tok == gHudTok) { [pill removeFromSuperview]; gHudWin.hidden = YES; }
            }];
        });
    });
}

// ---------------- low-level actions ----------------
static LSApplicationWorkspace *ABWorkspace(void) {
    return [NSClassFromString(@"LSApplicationWorkspace") defaultWorkspace];
}
static void ABOpenApp(NSString *bid) {            // call only from ABQueue (never main thread: it blocks)
    gLaunched = bid; gLaunchedT = CFAbsoluteTimeGetCurrent();
    [ABWorkspace() openApplicationWithBundleID:bid];
}
static void ABOpenURL(NSString *s, NSString *bid) { // call only from ABQueue
    NSURL *u = [NSURL URLWithString:s];
    gLaunched = bid; gLaunchedT = CFAbsoluteTimeGetCurrent();
    if (u) [ABWorkspace() openSensitiveURL:u withOptions:nil];
}
static BOOL ABCanDetectFront(void) {
    return [UIApplication.sharedApplication respondsToSelector:@selector(_accessibilityFrontMostApplication)];
}
static NSString *ABFrontBundle(void) {   // main thread; nil = home screen (or unknown)
    SpringBoard *sb = (SpringBoard *)UIApplication.sharedApplication;
    if (![sb respondsToSelector:@selector(_accessibilityFrontMostApplication)]) return nil;
    return [(SBApplication *)[sb _accessibilityFrontMostApplication] bundleIdentifier];
}
static void ABPressHome(void) {
    SpringBoard *sb = (SpringBoard *)UIApplication.sharedApplication;
    if ([sb respondsToSelector:@selector(_simulateHomeButtonPress)]) { [sb _simulateHomeButtonPress]; return; }
    id ui = [NSClassFromString(@"SBUIController") sharedInstance];
    for (NSString *n in @[@"clickedMenuButton", @"handleHomeButtonSinglePressUp"]) {
        SEL sel = NSSelectorFromString(n);
        if ([ui respondsToSelector:sel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            [ui performSelector:sel];
#pragma clang diagnostic pop
            return;
        }
    }
}
static void ABTerminate(NSString *bid) {
    Class c = NSClassFromString(@"FBSSystemService");
    ABLog(@"terminate %@ (service=%d)", bid, c != nil);
    [[c sharedService] terminateApplication:bid forReason:1 andReport:NO withDescription:@"ActionButton" completion:nil];
}
// Switch moved back: send the launched app away (Home first, then force-close if it is still there).
static void ABGoHomeIfFrontmost(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString *bid = gLaunched;
        if (!bid) { ABLog(@"close: nothing launched"); return; }
        BOOL canDetect = ABCanDetectFront();
        NSString *front = ABFrontBundle();
        ABLog(@"close: launched=%@ front=%@ canDetect=%d", bid, front, canDetect);
        gLaunched = nil;
        if (canDetect && front && ![front isEqualToString:bid]) return;           // user already moved elsewhere
        if (canDetect && !front) {                                               // home screen: app may still be launching
            if (CFAbsoluteTimeGetCurrent() - gLaunchedT < 3.0) ABTerminate(bid);
            return;
        }
        ABPressHome();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            NSString *f2 = ABFrontBundle();
            ABLog(@"close: after home front=%@", f2);
            if (!canDetect || [f2 isEqualToString:bid]) ABTerminate(bid);          // Home did nothing -> force close
        });
    });
}
static void ABSetFlashlight(BOOL on) {
    AVCaptureDevice *d = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
    if (!d.hasTorch) return;
    if ([d lockForConfiguration:nil]) {
        d.torchMode = on ? AVCaptureTorchModeOn : AVCaptureTorchModeOff;
        [d unlockForConfiguration];
    }
}
static void ABSetFocus(BOOL on) {
    Class svcC = NSClassFromString(@"DNDModeAssertionService");
    Class detC = NSClassFromString(@"DNDModeAssertionDetails");
    if (!svcC || !detC) return;
    DNDModeAssertionService *svc = [svcC serviceForClientIdentifier:@"com.apple.donotdisturb.control-center.module"];
    NSError *err = nil;
    if (on) {
        if ([svc activeModeAssertionWithError:&err]) return;
        id det = [detC userRequestedAssertionDetailsWithIdentifier:@"com.apple.control-center.manual-toggle"
                                                    modeIdentifier:@"com.apple.donotdisturb.mode.default"
                                                          lifetime:nil];
        [svc takeModeAssertionWithDetails:det error:&err];
    } else {
        [svc invalidateAllActiveModeAssertionsWithError:&err];
    }
}

// VPN through SystemConfiguration (resolved at runtime, no link-time dependency)
typedef const void *SCRef;
typedef SCRef (*FnPrefsCreate)(CFAllocatorRef, CFStringRef, CFStringRef);
typedef CFArrayRef (*FnSvcAll)(SCRef);
typedef SCRef (*FnSvcIface)(SCRef);
typedef CFStringRef (*FnIfType)(SCRef);
typedef CFStringRef (*FnSvcID)(SCRef);
typedef SCRef (*FnConnCreate)(CFAllocatorRef, CFStringRef, void *, void *);
typedef int (*FnConnStatus)(SCRef);
typedef Boolean (*FnConnStart)(SCRef, CFDictionaryRef, Boolean);
typedef Boolean (*FnConnStop)(SCRef, Boolean);

static BOOL ABSetVPN(BOOL on) {
    void *h = dlopen("/System/Library/Frameworks/SystemConfiguration.framework/SystemConfiguration", RTLD_NOW);
    if (!h) return NO;
    FnPrefsCreate PrefsCreate = (FnPrefsCreate)dlsym(h, "SCPreferencesCreate");
    FnSvcAll      SvcAll      = (FnSvcAll)dlsym(h, "SCNetworkServiceCopyAll");
    FnSvcIface    SvcIface    = (FnSvcIface)dlsym(h, "SCNetworkServiceGetInterface");
    FnIfType      IfType      = (FnIfType)dlsym(h, "SCNetworkInterfaceGetInterfaceType");
    FnSvcID       SvcID       = (FnSvcID)dlsym(h, "SCNetworkServiceGetServiceID");
    FnConnCreate  ConnCreate  = (FnConnCreate)dlsym(h, "SCNetworkConnectionCreateWithServiceID");
    FnConnStatus  ConnStatus  = (FnConnStatus)dlsym(h, "SCNetworkConnectionGetStatus");
    FnConnStart   ConnStart   = (FnConnStart)dlsym(h, "SCNetworkConnectionStart");
    FnConnStop    ConnStop    = (FnConnStop)dlsym(h, "SCNetworkConnectionStop");
    if (!PrefsCreate || !SvcAll || !SvcIface || !IfType || !SvcID || !ConnCreate || !ConnStatus || !ConnStart || !ConnStop) return NO;

    SCRef prefs = PrefsCreate(NULL, CFSTR("ActionButton"), NULL);
    if (!prefs) return NO;
    CFArrayRef svcs = SvcAll(prefs);
    BOOL found = NO;
    if (svcs) {
        for (CFIndex i = 0; i < CFArrayGetCount(svcs); i++) {
            SCRef svc = CFArrayGetValueAtIndex(svcs, i);
            SCRef ifc = SvcIface(svc);
            CFStringRef type = ifc ? IfType(ifc) : NULL;
            if (!type || !CFEqual(type, CFSTR("VPN"))) continue;
            SCRef conn = ConnCreate(NULL, SvcID(svc), NULL, NULL);
            if (!conn) continue;
            found = YES;
            int st = ConnStatus(conn); // 0 disconnected, 2 connected, 3 connecting
            if (on) { if (st == 0) ConnStart(conn, NULL, true); CFRelease(conn); break; }
            else if (st == 2 || st == 3) ConnStop(conn, true);
            CFRelease(conn);
        }
        CFRelease(svcs);
    }
    CFRelease(prefs);
    return found;
}

// ---------------- state-based dispatcher ----------------
// on == YES : switch is in the "trigger" position -> activate
// on == NO  : switch moved back                   -> deactivate
static void ABApply(NSString *act, BOOL on) {
    ABLog(@"apply act=%@ on=%d", act, on);
    NSDictionary *m = ABMeta()[act];
    if (!m) return;
    BOOL toggle = [m[@"toggle"] boolValue];
    NSString *title = ABRu() ? m[@"ru"] : m[@"en"];

    dispatch_async(dispatch_get_main_queue(), ^{
        if (toggle || on) [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy] impactOccurred];
    });
    if (toggle) {
        NSString *state = on ? (ABRu() ? @" — вкл." : @" On") : (ABRu() ? @" — выкл." : @" Off");
        ABShowHUD(on ? m[@"on"] : m[@"off"], m[@"c"], [title stringByAppendingString:state]);
    } else if (on) {
        ABShowHUD(m[@"on"], m[@"c"], title);
    }

    dispatch_async(ABQueue(), ^{
        if      ([act isEqualToString:@"flashlight"]) ABSetFlashlight(on);
        else if ([act isEqualToString:@"focus"])      ABSetFocus(on);
        else if ([act isEqualToString:@"vpn"]) {
            if (!ABSetVPN(on))
                ABShowHUD(@[@"exclamationmark.triangle.fill"], ABC(255,159,10), ABRu() ? @"VPN не настроен" : @"No VPN configured");
        }
        else if ([act isEqualToString:@"controls"]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                SBControlCenterController *cc = [NSClassFromString(@"SBControlCenterController") sharedInstance];
                if (on) [cc presentAnimated:YES]; else [cc dismissAnimated:YES];
            });
        }
        else if ([act isEqualToString:@"shortcut"]) {
            NSString *n = ABGet(@"shortcutName");
            if (on && [n isKindOfClass:NSString.class] && n.length) {
                NSString *enc = [n stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet];
                ABOpenURL([@"shortcuts://run-shortcut?name=" stringByAppendingString:enc], @"com.apple.shortcuts");
            }
        }
        else {
            NSString *bid = nil;
            if      ([act isEqualToString:@"camera"])    bid = @"com.apple.camera";
            else if ([act isEqualToString:@"voicememo"]) bid = @"com.apple.VoiceMemos";
            else if ([act isEqualToString:@"translate"]) bid = @"com.apple.Translate";
            else if ([act isEqualToString:@"magnifier"]) bid = @"com.apple.Magnifier";
            if (on) {
                if (bid) ABOpenApp(bid);
                else if ([act isEqualToString:@"music"])         ABOpenURL(@"shazam://shazam", @"com.shazam.Shazam");
                else if ([act isEqualToString:@"accessibility"]) ABOpenURL(@"prefs:root=ACCESSIBILITY", @"com.apple.Preferences");
            } else {
                ABGoHomeIfFrontmost();
            }
        }
    });
}

// ---------------- switch detection ----------------
static int gLastApplied = -1;          // last applied switch state (1 = muted position)
static CFAbsoluteTime gLastT = 0;
static BOOL gHookMuted = NO;
static CFAbsoluteTime gHookT = 0;
static BOOL gHwMuted = NO;             // real position of the physical switch
static BOOL gZeroMuted = YES;          // learned: does ringerstate==0 mean "muted"?

static BOOL ABSystemHUDSuppressed(void) { return ![gAction isEqualToString:@"silent"]; }

static void ABSwitchChanged(BOOL muted, NSString *src) {
    int v = muted ? 1 : 0;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    ABLog(@"event src=%@ muted=%d (last=%d)", src, v, gLastApplied);
    // several sources report the same flip: collapse duplicates that arrive within 0.4 s
    if (gLastApplied == v && now - gLastT < 0.4) return;
    gLastApplied = v; gLastT = now; gHwMuted = muted;
    if ([[NSDate date] timeIntervalSinceDate:gStart] < 8.0) return;   // ignore sync at boot/respring
    NSString *act = ABAction();
    gAction = act;
    if ([act isEqualToString:@"silent"] || [act isEqualToString:@"none"]) return;
    ABApply(act, muted == ABTriggerOnMuted());
}

// state reported by SpringBoard (0/1); mapping to "muted" is learned from the setter hook
static void ABRingerStateEvent(uint64_t st, NSString *src) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (CFAbsoluteTimeGetCurrent() - gHookT < 0.6) gZeroMuted = ((st == 0) == gHookMuted);
        ABSwitchChanged((st == 0) == gZeroMuted, src);
    });
}

// ---- NOTE: selector names differ between iOS versions. Verify on your device (see README). ----
static __weak id gRinger = nil;        // SBRingerControl instance (captured from hooks)
static BOOL gPanelInternal = NO;       // change comes from the volume panel -> not an Action Button event
static BOOL gSoftSilent = NO;          // "Silent" chosen in the panel while the switch is bound to an action
static BOOL gReadReal = NO;

static id ABRingerObj(void) {
    id r = gRinger;
    if (!r) {
        Class c = NSClassFromString(@"SBRingerControl");
        if ([c respondsToSelector:@selector(sharedInstance)]) r = [c performSelector:@selector(sharedInstance)];
    }
    return r;
}
extern "C" BOOL ABPanelRingerMuted(void) {
    id r = ABRingerObj(); if (!r) return gSoftSilent;
    gReadReal = YES; BOOL m = [(SBRingerControl *)r isRingerMuted]; gReadReal = NO;
    return m;
}
extern "C" void ABPanelSetRingerMuted(BOOL m) {
    id r = ABRingerObj(); if (!r) return;
    gPanelInternal = YES; gSoftSilent = m;
    [(SBRingerControl *)r setRingerMuted:m];
    gPanelInternal = NO;
}

%hook SBRingerControl
- (void)setRingerMuted:(BOOL)muted {
    gRinger = self;
    if (gPanelInternal) { %orig(muted); return; }
    ABLog(@"setter muted=%d action=%@", muted, gAction);
    gHookMuted = muted; gHookT = CFAbsoluteTimeGetCurrent();
    gHwMuted = muted;
    if ([gAction isEqualToString:@"silent"]) { %orig(muted); }
    else                                      { %orig(gSoftSilent ? YES : NO); }   // keep the phone's mode as chosen in the panel
    ABSwitchChanged(muted, @"setter");
}
// While the switch is bound to an action, tell the system the REAL switch position,
// so it keeps calling setRingerMuted: on every flip (including the flip back).
- (BOOL)isRingerMuted {
    gRinger = self;
    if (!gReadReal && ABSystemHUDSuppressed()) return gHwMuted;
    return %orig;
}
%end

%hook SBVolumeControl
- (void)increaseVolume { %orig; ABShowVolumeStrip(); }
- (void)decreaseVolume { %orig; ABShowVolumeStrip(); }
%end

// hide the stock "Silent Mode" banner while the switch is bound to another action
%hook SpringBoard
- (void)_updateRingerState:(int)state withVisuals:(BOOL)visuals updatePreferenceRegistration:(BOOL)reg {
    ABLog(@"updateRingerState state=%d visuals=%d", state, visuals);
    ABRingerStateEvent((uint64_t)state, @"update");
    %orig(state, ABSystemHUDSuppressed() ? NO : visuals, reg);
}
%end
%hook SBRingerPillView
- (void)didMoveToWindow { %orig; if (ABSystemHUDSuppressed()) self.hidden = YES; }
- (void)layoutSubviews  { %orig; if (ABSystemHUDSuppressed()) self.alpha = 0; }
%end
%hook SBRingerHUDViewController
- (void)viewWillAppear:(BOOL)a        { %orig; if (ABSystemHUDSuppressed()) self.view.alpha = 0; }
- (void)viewDidLayoutSubviews         { %orig; if (ABSystemHUDSuppressed()) self.view.alpha = 0; }
%end

static int gToken;
static int gPollLast = -1;
static dispatch_source_t gPollTimer;
static void ABStartPolling(void) {
    gPollTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(gPollTimer, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), 300 * NSEC_PER_MSEC, 50 * NSEC_PER_MSEC);
    dispatch_source_set_event_handler(gPollTimer, ^{
        if (!ABSystemHUDSuppressed()) { gPollLast = -1; return; }
        uint64_t st = 0; notify_get_state(gToken, &st);
        if (gPollLast == -1) { gPollLast = (int)st; return; }
        if ((int)st != gPollLast) { gPollLast = (int)st; ABLog(@"poll ringerstate=%llu", st); ABRingerStateEvent(st, @"poll"); }
    });
    dispatch_resume(gPollTimer);
}

static void ABReload(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef ui) {
    gAction = ABAction();
}

%ctor {
    gStart = [NSDate date];
    gAction = ABAction();
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, ABReload,
        CFSTR("com.actionbtn.tweak/changed"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);

    // Independent switch detection: SpringBoard posts this on every physical flip, even if the setter above isn't called.
    notify_register_dispatch("com.apple.springboard.ringerstate", &gToken, dispatch_get_main_queue(), ^(int t) {
        uint64_t st = 0; notify_get_state(t, &st);
        ABLog(@"notify ringerstate=%llu", st);
        ABRingerStateEvent(st, @"notify");
    });
    ABStartPolling();
    ABVolumePanelInit();
    ABLog(@"ActionButton SpringBoard part loaded, action=%@", gAction);
}
