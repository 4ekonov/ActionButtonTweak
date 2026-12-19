#import "ABPrivate.h"
#import "ABShared.h"

@interface ABPassView : UIView
@property (nonatomic, weak) UIView *target;
@end
@implementation ABPassView
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *v = [super hitTest:p withEvent:e];
    return (v == self && CGRectContainsPoint(self.bounds, p)) ? self.target : v;
}
@end

static UIImage *ABSym(NSArray<NSString *> *names, CGFloat size) {
    for (NSString *n in names) {
        UIImage *i = [UIImage systemImageNamed:n withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightMedium]];
        if (i) return [i imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    }
    return nil;
}
static UIColor *RGB(int r, int g, int b) { return [UIColor colorWithRed:r/255. green:g/255. blue:b/255. alpha:1]; }

static const CGFloat kPageW = 220, kCapW = 100, kCapH = 190;

@implementation ABActionPickerController {
    UIScrollView *_scroll; ABPassView *_holder; UIPageControl *_dots;
    UILabel *_title, *_desc; UIButton *_pick; NSArray<NSDictionary *> *_items; NSInteger _cur;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = [[NSLocale preferredLanguages].firstObject hasPrefix:@"ru"] ? @"Кнопка действия" : @"Action Button";
    self.view.backgroundColor = UIColor.blackColor;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    _items = @[
     @{@"id":@"silent",       @"t":@"Silent Mode",    @"d":@"Switch between Silent and Ring for calls and alerts.", @"s":@[@"bell.slash.fill"], @"c":RGB(255,149,0)},
     @{@"id":@"focus",        @"t":@"Focus",          @"d":@"Turn Do Not Disturb on or off.",                       @"s":@[@"moon.fill"], @"c":RGB(88,86,214)},
     @{@"id":@"camera",       @"t":@"Camera",         @"d":@"Quickly open the Camera.",                              @"s":@[@"camera.fill"], @"c":RGB(99,99,102)},
     @{@"id":@"flashlight",   @"t":@"Flashlight",     @"d":@"Turn the flashlight on or off.",                        @"s":@[@"flashlight.on.fill",@"bolt.fill"], @"c":RGB(255,204,0)},
     @{@"id":@"vpn",          @"t":@"VPN",            @"d":@"Turn VPN on or off. Moving the switch back turns it off.", @"s":@[@"lock.shield.fill",@"lock.fill"], @"c":RGB(10,132,255)},
     @{@"id":@"voicememo",    @"t":@"Voice Memo",     @"d":@"Open Voice Memos to record.",                           @"s":@[@"waveform"], @"c":RGB(255,59,48)},
     @{@"id":@"music",        @"t":@"Recognize Music",@"d":@"Identify songs playing around you.",                    @"s":@[@"shazam.logo.fill",@"music.note"], @"c":RGB(10,132,255)},
     @{@"id":@"translate",    @"t":@"Translate",      @"d":@"Translate text and conversations.",                     @"s":@[@"translate",@"character.bubble.fill"], @"c":RGB(10,132,255)},
     @{@"id":@"magnifier",    @"t":@"Magnifier",      @"d":@"Use the camera to magnify things around you.",         @"s":@[@"plus.magnifyingglass"], @"c":RGB(52,199,89)},
     @{@"id":@"controls",     @"t":@"Controls",       @"d":@"Open Control Center.",                                  @"s":@[@"switch.2",@"slider.horizontal.3"], @"c":RGB(142,142,147)},
     @{@"id":@"shortcut",     @"t":@"Shortcut",       @"d":@"Run a shortcut from the Shortcuts app.",               @"s":@[@"square.2.layers.3d.fill",@"square.stack.3d.up.fill"], @"c":RGB(255,45,85)},
     @{@"id":@"accessibility",@"t":@"Accessibility",  @"d":@"Open the Accessibility settings.",                      @"s":@[@"accessibility",@"figure.arms.open"], @"c":RGB(10,132,255)},
     @{@"id":@"none",         @"t":@"No Action",      @"d":@"The switch will do nothing.",                           @"s":@[@"slash.circle",@"circle.slash"], @"c":RGB(72,72,74)},
    ];

    _holder = [ABPassView new]; [self.view addSubview:_holder];
    _scroll = [UIScrollView new];
    _scroll.pagingEnabled = YES; _scroll.clipsToBounds = NO;
    _scroll.showsHorizontalScrollIndicator = NO; _scroll.delegate = self;
    [_holder addSubview:_scroll]; _holder.target = _scroll;

    for (NSUInteger i = 0; i < _items.count; i++) {
        NSDictionary *it = _items[i];
        UIView *page = [[UIView alloc] initWithFrame:CGRectMake(i*kPageW, 0, kPageW, kCapH)];
        page.tag = 100 + i;
        UIView *cap = [[UIView alloc] initWithFrame:CGRectMake((kPageW-kCapW)/2, 0, kCapW, kCapH)];
        cap.backgroundColor = it[@"c"]; cap.layer.cornerRadius = kCapW/2; cap.layer.cornerCurve = kCACornerCurveContinuous;
        cap.layer.borderWidth = 3; cap.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.15].CGColor;
        cap.layer.shadowColor = ((UIColor *)it[@"c"]).CGColor; cap.layer.shadowOpacity = 0.35; cap.layer.shadowRadius = 25; cap.layer.shadowOffset = CGSizeZero;
        UIImageView *iv = [[UIImageView alloc] initWithImage:ABSym(it[@"s"], 44)];
        iv.contentMode = UIViewContentModeCenter; iv.frame = cap.bounds; [cap addSubview:iv];
        [page addSubview:cap]; [_scroll addSubview:page];
    }

    _dots = [UIPageControl new]; _dots.numberOfPages = _items.count; _dots.userInteractionEnabled = NO;
    _title = [UILabel new]; _title.font = [UIFont systemFontOfSize:26 weight:UIFontWeightBold]; _title.textColor = UIColor.whiteColor; _title.textAlignment = NSTextAlignmentCenter;
    _desc = [UILabel new]; _desc.font = [UIFont systemFontOfSize:14]; _desc.textColor = [UIColor colorWithWhite:1 alpha:0.6]; _desc.textAlignment = NSTextAlignmentCenter; _desc.numberOfLines = 0;
    _pick = [UIButton buttonWithType:UIButtonTypeSystem];
    [_pick setTitle:@"Choose a Shortcut…" forState:UIControlStateNormal];
    [_pick addTarget:self action:@selector(chooseShortcut) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in @[_dots,_title,_desc,_pick]) [self.view addSubview:v];

    NSString *saved = ABAction(); _cur = 0;
    for (NSUInteger i = 0; i < _items.count; i++) if ([_items[i][@"id"] isEqual:saved]) _cur = i;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, top = self.view.safeAreaInsets.top + 80;
    _holder.frame = CGRectMake(0, top, w, kCapH);
    _scroll.frame = CGRectMake((w-kPageW)/2, 0, kPageW, kCapH);
    _scroll.contentSize = CGSizeMake(kPageW*_items.count, kCapH);
    _scroll.contentOffset = CGPointMake(kPageW*_cur, 0);
    CGFloat y = top + kCapH + 30;
    _dots.frame = CGRectMake(0, y, w, 20);
    _title.frame = CGRectMake(20, y+30, w-40, 34);
    _desc.frame = CGRectMake(50, y+68, w-100, 60);
    _pick.frame = CGRectMake(0, y+130, w, 36);
    [self refresh];
}

- (void)refresh {
    NSDictionary *it = _items[_cur];
    _dots.currentPage = _cur; _title.text = it[@"t"]; _desc.text = it[@"d"];
    _pick.hidden = ![it[@"id"] isEqual:@"shortcut"];
    NSString *n = ABGet(@"shortcutName");
    if (!_pick.hidden) [_pick setTitle:(n.length ? [NSString stringWithFormat:@"Shortcut: %@", n] : @"Choose a Shortcut…") forState:UIControlStateNormal];
}

- (void)scrollViewDidScroll:(UIScrollView *)sv {
    for (UIView *p in sv.subviews) {
        if (p.tag < 100) continue;
        CGFloat d = fabs(p.center.x - (sv.contentOffset.x + kPageW/2)) / kPageW;
        p.alpha = 1 - 0.65*MIN(1, d);
        CGFloat s = 1 - 0.12*MIN(1, d); p.transform = CGAffineTransformMakeScale(s, s);
    }
    NSInteger idx = MAX(0, MIN((NSInteger)_items.count-1, (NSInteger)lround(sv.contentOffset.x / kPageW)));
    if (idx != _cur) {
        _cur = idx; ABSet(@"action", _items[idx][@"id"]); [self refresh];
        [[UISelectionFeedbackGenerator new] selectionChanged];
    }
}

- (void)chooseShortcut {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Shortcut name" message:@"Exact name of the shortcut in the Shortcuts app" preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf){ tf.text = ABGet(@"shortcutName"); tf.autocorrectionType = UITextAutocorrectionTypeNo; }];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){ ABSet(@"shortcutName", a.textFields.firstObject.text ?: @""); [self refresh]; }]];
    [self presentViewController:a animated:YES completion:nil];
}
@end
