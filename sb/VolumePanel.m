// Expanded volume panel (Android style): long-press the volume bar -> sliders for Media / Ringer+Notifications / Alarm
// and a Sound/Silent switch. Sliders never change the ringer mode by themselves.
#import <UIKit/UIKit.h>
#import "ABShared.h"
#import "ABBridge.h"

@interface AVSystemController : NSObject
+ (instancetype)sharedAVSystemController;
- (BOOL)getVolume:(float *)v forCategory:(NSString *)c;
- (BOOL)setVolumeTo:(float)v forCategory:(NSString *)c;
@end

static BOOL ABRu(void) { return [[NSLocale preferredLanguages].firstObject hasPrefix:@"ru"]; }

static UIImage *ABSym(NSArray *names) {
    for (NSString *n in names) {
        UIImage *i = [UIImage systemImageNamed:n withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold]];
        if (i) return [i imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    }
    return nil;
}

static UIWindow *ABMakeWindow(CGRect f) {
    UIWindowScene *sc = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class]) { sc = (UIWindowScene *)s; break; }
    UIWindow *w = sc ? [[UIWindow alloc] initWithWindowScene:sc] : [[UIWindow alloc] initWithFrame:f];
    w.frame = f; w.windowLevel = 100001; w.backgroundColor = UIColor.clearColor;
    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = UIColor.clearColor;
    w.rootViewController = vc;
    return w;
}

// ---------------- slider row ----------------
@interface ABSliderRow : UIView
@property (nonatomic) float value;
@property (nonatomic, copy) void (^onChange)(float);
- (instancetype)initWithIcon:(NSArray *)syms title:(NSString *)t;
@end
@implementation ABSliderRow {
    UILabel *_cap; UIView *_track, *_fill; UIImageView *_icon;
}
- (instancetype)initWithIcon:(NSArray *)syms title:(NSString *)t {
    if ((self = [super initWithFrame:CGRectZero])) {
        _cap = [UILabel new]; _cap.text = t;
        _cap.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        _cap.textColor = [UIColor colorWithWhite:1 alpha:0.6];
        _track = [UIView new]; _track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.18]; _track.clipsToBounds = YES;
        _fill = [UIView new]; _fill.backgroundColor = [UIColor colorWithRed:10/255.0 green:132/255.0 blue:1 alpha:1];
        _icon = [[UIImageView alloc] initWithImage:ABSym(syms)]; _icon.contentMode = UIViewContentModeCenter;
        [_track addSubview:_fill]; [_track addSubview:_icon];
        [self addSubview:_cap]; [self addSubview:_track];
        [_track addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(touch:)]];
        [_track addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(touch:)]];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    _cap.frame = CGRectMake(6, 0, w - 12, 16);
    _track.frame = CGRectMake(0, 20, w, 40);
    _track.layer.cornerRadius = 20;
    _icon.frame = CGRectMake(10, 0, 28, 40);
    _fill.frame = CGRectMake(0, 0, w * _value, 40);
}
- (void)setValue:(float)v { _value = MAX(0, MIN(1, v)); [self setNeedsLayout]; }
- (void)touch:(UIGestureRecognizer *)g {
    CGFloat w = _track.bounds.size.width; if (w <= 0) return;
    self.value = [g locationInView:_track].x / w;
    [self layoutIfNeeded];
    if (self.onChange) self.onChange(_value);
}
@end

// ---------------- panel + strip ----------------
static UIWindow *gStripWin, *gPanelWin;
static NSTimer *gStripTimer, *gIdleTimer;
static void ABDismissPanel(void);

static void ABBumpIdle(void) {
    [gIdleTimer invalidate];
    gIdleTimer = [NSTimer scheduledTimerWithTimeInterval:4.0 repeats:NO block:^(NSTimer *t){ ABDismissPanel(); }];
}

static void ABDismissPanel(void) {
    [gIdleTimer invalidate]; gIdleTimer = nil;
    UIWindow *w = gPanelWin; if (!w) return;
    gPanelWin = nil;
    UIView *card = [w.rootViewController.view viewWithTag:77];
    [UIView animateWithDuration:0.25 animations:^{
        card.transform = CGAffineTransformMakeTranslation(-(card.bounds.size.width + 30), 0);
        w.rootViewController.view.backgroundColor = UIColor.clearColor;
    } completion:^(BOOL f){ w.hidden = YES; }];
}

@interface ABPanelHelper : NSObject
+ (instancetype)shared;
- (void)longPress:(UILongPressGestureRecognizer *)g;
- (void)tapOutside:(UITapGestureRecognizer *)g;
@end

static void ABShowPanel(void) {
    if (gPanelWin) return;
    gStripWin.hidden = YES;
    CGRect sb = UIScreen.mainScreen.bounds;
    gPanelWin = ABMakeWindow(sb);
    UIView *root = gPanelWin.rootViewController.view;
    root.backgroundColor = [UIColor colorWithWhite:0 alpha:0.25];
    [root addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:[ABPanelHelper shared] action:@selector(tapOutside:)]];

    NSArray *defs = @[
        @{@"cat":@"Audio/Video", @"en":@"Media",                 @"ru":@"Мультимедиа",          @"sym":@[@"speaker.wave.2.fill"]},
        @{@"cat":@"Ringtone",    @"en":@"Ringer & notifications", @"ru":@"Звонок и уведомления", @"sym":@[@"bell.fill"]},
        @{@"cat":@"Alarm",       @"en":@"Alarm",                  @"ru":@"Будильник",            @"sym":@[@"alarm.fill"]},
    ];
    id asc = [NSClassFromString(@"AVSystemController") sharedAVSystemController];
    NSMutableArray<ABSliderRow *> *rows = [NSMutableArray array];
    for (NSDictionary *d in defs) {
        float v = 0;
        if (![asc getVolume:&v forCategory:d[@"cat"]]) continue;      // category not available on this iOS -> skip row
        ABSliderRow *r = [[ABSliderRow alloc] initWithIcon:d[@"sym"] title:(ABRu() ? d[@"ru"] : d[@"en"])];
        r.value = v;
        NSString *cat = d[@"cat"];
        r.onChange = ^(float nv) { [asc setVolumeTo:nv forCategory:cat]; ABBumpIdle(); };   // only the volume, never the mode
        [rows addObject:r];
    }

    CGFloat pad = 16, rowH = 60, gap = 12, segH = 36;
    CGFloat w = MIN(300, sb.size.width - 24);
    CGFloat h = pad + rows.count * (rowH + gap) + segH + pad;
    UIVisualEffectView *card = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterialDark]];
    card.tag = 77;
    card.frame = CGRectMake(12, (sb.size.height - h) / 2, w, h);
    card.layer.cornerRadius = 28; card.layer.cornerCurve = kCACornerCurveContinuous; card.clipsToBounds = YES;
    card.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    CGFloat y = pad;
    for (ABSliderRow *r in rows) {
        r.frame = CGRectMake(pad, y, w - 2 * pad, rowH);
        [card.contentView addSubview:r]; y += rowH + gap;
    }
    UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[ABRu() ? @"Со звуком" : @"Sound", ABRu() ? @"Без звука" : @"Silent"]];
    seg.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    seg.frame = CGRectMake(pad, y, w - 2 * pad, segH);
    seg.selectedSegmentIndex = ABPanelRingerMuted() ? 1 : 0;
    __weak UISegmentedControl *wseg = seg;
    [seg addAction:[UIAction actionWithHandler:^(UIAction *a) {
        ABPanelSetRingerMuted(wseg.selectedSegmentIndex == 1);          // the only thing that changes the mode
        ABBumpIdle();
    }] forControlEvents:UIControlEventValueChanged];
    [card.contentView addSubview:seg];
    [root addSubview:card];

    gPanelWin.hidden = NO;
    card.transform = CGAffineTransformMakeTranslation(-(w + 30), 0);
    [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0.6 options:0
                     animations:^{ card.transform = CGAffineTransformIdentity; } completion:nil];
    ABBumpIdle();
}

@implementation ABPanelHelper
+ (instancetype)shared { static ABPanelHelper *h; static dispatch_once_t t; dispatch_once(&t, ^{ h = [ABPanelHelper new]; }); return h; }
- (void)longPress:(UILongPressGestureRecognizer *)g { if (g.state == UIGestureRecognizerStateBegan) ABShowPanel(); }
- (void)tapOutside:(UITapGestureRecognizer *)g {
    UIView *card = [gPanelWin.rootViewController.view viewWithTag:77];
    if (!CGRectContainsPoint(card.frame, [g locationInView:gPanelWin.rootViewController.view])) ABDismissPanel();
}
@end

void ABShowVolumeStrip(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        id on = ABGet(@"volPanel");
        if ([on respondsToSelector:@selector(boolValue)] && ![on boolValue]) return;
        if (gPanelWin) return;
        CGRect sb = UIScreen.mainScreen.bounds;
        CGFloat h = 260;
        if (!gStripWin) {
            gStripWin = ABMakeWindow(CGRectMake(0, (sb.size.height - h) / 2 - 20, 70, h));
            UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[ABPanelHelper shared] action:@selector(longPress:)];
            lp.minimumPressDuration = 0.35;
            [gStripWin.rootViewController.view addGestureRecognizer:lp];
        }
        gStripWin.hidden = NO;
        [gStripTimer invalidate];
        gStripTimer = [NSTimer scheduledTimerWithTimeInterval:3.5 repeats:NO block:^(NSTimer *t){ gStripWin.hidden = YES; }];
    });
}

void ABVolumePanelInit(void) {
    // extra trigger besides the SBVolumeControl hooks
    [[NSNotificationCenter defaultCenter] addObserverForName:@"AVSystemController_SystemVolumeDidChangeNotification"
                                                      object:nil queue:NSOperationQueue.mainQueue
                                                  usingBlock:^(NSNotification *n) {
        NSString *cat = n.userInfo[@"AVSystemController_AudioCategoryNotificationParameter"];
        if (!cat || [cat isEqualToString:@"Audio/Video"]) ABShowVolumeStrip();
    }];
}
