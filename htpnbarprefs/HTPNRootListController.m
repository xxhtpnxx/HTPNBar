#import <UIKit/UIKit.h>
#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSTableCell.h>
#import <objc/message.h>
#include <spawn.h>
#import "../HTPNShared.h"
#define HTPN_GLYPH_CLASS HTPNPrefsBatteryGlyph
#import "../HTPNBatteryGlyph.h"
#import "../HTPNNetBadge.h"
#import "../HTPNRingColors.h"

#pragma mark - Tien ich

static NSArray *HTPNGradKeys(void) {
    return @[@"pill0", @"pill1", @"pill2", @"pill3", @"pill4", @"pill5",
             @"textColor", @"signalColor", @"netColor", @"batteryColor", @"speedColor", @"iconColor"];
}

// Moi khoa lien quan den mau (de luu / ap dung "Bo mau cua toi")
static NSArray *HTPNAllColorKeys(void) {
    NSMutableArray *k = [NSMutableArray array];
    for (NSString *g in HTPNGradKeys()) {
        [k addObject:g];
        [k addObject:[g stringByAppendingString:@"B"]];
        [k addObject:[g stringByAppendingString:@"C"]];
        [k addObject:[g stringByAppendingString:@"G"]];
    }
    [k addObjectsFromArray:@[@"borderColor", @"gradDir", @"batteryAuto", @"sigBars", @"sig1", @"sig2", @"sig3", @"sig4",
                             @"wifiBars", @"wifi1", @"wifi2", @"wifi3", @"timeColor", @"timeColorOn", @"weekdayColor",
                             @"sepOn", @"sepColor", @"batBorder", @"batHigh", @"batMid", @"batLow", @"storageText", @"speedPill",
                             @"pctColor", @"pctAuto", @"offBarMode", @"offBarAlpha", @"speedPillText", @"speedSplit", @"speedDown", @"speedUp",
                             @"iconSplit", @"icRotationColor", @"icBluetoothColor", @"icLocationColor", @"icAlarmColor",
                             @"icFocusColor", @"icAirplaneColor", @"icVPNColor", @"icLowPowerColor"]];
    return k;
}

static NSDictionary *HTPNDefaultColors(void) {
    return @{@"textColor": @"#FFFFFF", @"borderColor": @"#FFFFFF",
             @"pill0": @"#1D9E75", @"pill1": @"#E24B4A", @"pill2": @"#1D9E75",
             @"pill3": @"#1D9E75", @"pill4": @"#E24B4A", @"pill5": @"#1D9E75",
             @"signalColor": @"#E24B4A", @"netColor": @"#E24B4A",
             @"batteryColor": @"#5DCAA5", @"speedColor": @"#F09595", @"iconColor": @"#FFFFFF",
             @"sig1": @"#E24B4A", @"sig2": @"#EF9F27", @"sig3": @"#5DCAA5", @"sig4": @"#378ADD",
             @"wifi1": @"#5DCAA5", @"wifi2": @"#378ADD", @"wifi3": @"#7F77DD"};
}

static NSDictionary *HTPNThemes(void) {
    return @{
        @"sample": HTPNDefaultColors(),
        @"pastel": @{@"textColor": @"#26215C", @"borderColor": @"#FFFFFF",
                     @"pill0": @"#AFA9EC", @"pill1": @"#F4C0D1", @"pill2": @"#9FE1CB",
                     @"pill3": @"#B5D4F4", @"pill4": @"#FAC775", @"pill5": @"#C0DD97",
                     @"signalColor": @"#AFA9EC", @"netColor": @"#ED93B1",
                     @"batteryColor": @"#9FE1CB", @"speedColor": @"#ED93B1", @"iconColor": @"#CECBF6"},
        @"mono":   @{@"textColor": @"#FFFFFF", @"borderColor": @"#878787",
                     @"pill0": @"#444444", @"pill1": @"#5E5E5E", @"pill2": @"#444444",
                     @"pill3": @"#444444", @"pill4": @"#5E5E5E", @"pill5": @"#444444",
                     @"signalColor": @"#FFFFFF", @"netColor": @"#FFFFFF",
                     @"batteryColor": @"#FFFFFF", @"speedColor": @"#D1D1D1", @"iconColor": @"#FFFFFF"},
        @"neon":   @{@"textColor": @"#000000", @"borderColor": @"#FFFFFF",
                     @"pill0": @"#00E5FF", @"pill1": @"#FF2D95", @"pill2": @"#39FF14",
                     @"pill3": @"#00E5FF", @"pill4": @"#FF2D95", @"pill5": @"#39FF14",
                     @"signalColor": @"#39FF14", @"netColor": @"#FF2D95",
                     @"batteryColor": @"#00E5FF", @"speedColor": @"#FF2D95", @"iconColor": @"#00E5FF"},
    };
}

// Bo mau ket hop: moi cho la 2 hoac 3 mau
static NSDictionary *HTPNGradThemes(void) {
    NSDictionary *(^make)(NSArray *, NSString *) = ^NSDictionary *(NSArray *sets, NSString *text) {
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        NSArray *keys = HTPNGradKeys();
        for (NSUInteger i = 0; i < keys.count && i < sets.count; i++) {
            NSArray *c = sets[i];
            d[keys[i]] = c[0];
            d[[keys[i] stringByAppendingString:@"B"]] = c[1];
            if (c.count > 2) d[[keys[i] stringByAppendingString:@"C"]] = c[2];
            d[[keys[i] stringByAppendingString:@"G"]] = @(c.count - 1);
        }
        d[@"textColor"] = text;
        d[@"textColorG"] = @0;
        return d;
    };
    NSArray *sunA = @[@"#FF5F6D", @"#FFC371"], *sunB = @[@"#F857A6", @"#FF5858"], *sunC = @[@"#FF8008", @"#FFC837"];
    NSArray *ocA = @[@"#2193B0", @"#6DD5ED"], *ocB = @[@"#1D976C", @"#93F9B9"], *ocC = @[@"#4776E6", @"#8E54E9"];
    NSArray *caA = @[@"#FA709A", @"#FEE140"], *caB = @[@"#C471F5", @"#FA71CD"], *caC = @[@"#43E97B", @"#38F9D7"];
    NSArray *rb = @[@"#FF5F6D", @"#FFC371", @"#43E97B"], *rb2 = @[@"#43E97B", @"#38F9D7", @"#8E54E9"], *rb3 = @[@"#8E54E9", @"#FA71CD", @"#FF5F6D"];
    NSArray *white = @[@"#FFFFFF", @"#FFFFFF"], *dark = @[@"#26215C", @"#26215C"];
    return @{
        @"sunset":  make(@[sunA, sunB, sunC, sunA, sunB, sunC, white, sunA, sunB, sunC, sunA, sunA], @"#FFFFFF"),
        @"ocean":   make(@[ocA, ocB, ocC, ocA, ocB, ocC, white, ocA, ocB, ocC, ocA, ocA], @"#FFFFFF"),
        @"candy":   make(@[caA, caB, caC, caA, caB, caC, dark, caB, caA, caC, caB, caA], @"#26215C"),
        @"rainbow": make(@[rb, rb2, rb3, rb, rb2, rb3, white, rb, rb3, rb2, rb, rb], @"#FFFFFF"),
    };
}

static UIColor *HTPNColorFromHex(NSString *hex) {
    NSString *s = [[hex stringByReplacingOccurrencesOfString:@"#" withString:@""] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    unsigned int x = 0xFFFFFF;
    if (s.length == 6) [[NSScanner scannerWithString:s] scanHexInt:&x];
    return [UIColor colorWithRed:((x >> 16) & 0xFF) / 255.0 green:((x >> 8) & 0xFF) / 255.0 blue:(x & 0xFF) / 255.0 alpha:1];
}

static NSString *HTPNHex(UIColor *c) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) return @"#FFFFFF";
    int R = (int)lround(MIN(1, MAX(0, r)) * 255), G = (int)lround(MIN(1, MAX(0, g)) * 255), B = (int)lround(MIN(1, MAX(0, b)) * 255);
    return [NSString stringWithFormat:@"#%02X%02X%02X", R, G, B];
}

static NSArray *HTPNCG(NSArray<UIColor *> *cols) {
    NSMutableArray *m = [NSMutableArray array];
    for (UIColor *c in cols) [m addObject:(id)c.CGColor];
    if (m.count == 1) [m addObject:m[0]];
    return m;
}

// Luu + day thang sang moi app
static void HTPNSave(NSDictionary *values) {
    for (NSString *k in values)
        CFPreferencesSetAppValue((__bridge CFStringRef)k, (__bridge CFPropertyListRef)values[k], kHTPNDomain);
    CFPreferencesAppSynchronize(kHTPNDomain);
    HTPNPublishPrefs();
    notify_post(kHTPNNotifyPrefs);
}

static id HTPNRead(NSString *key) {
    return CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, kHTPNDomain));
}

#define kSavedSetsKey @"savedColorSets"
#define kProfilesKey @"savedProfiles"

static NSDictionary *HTPNProfiles(void) {
    id v = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)kProfilesKey, kHTPNDomain));
    return [v isKindOfClass:NSDictionary.class] ? v : @{};
}

// Chup lai moi cai dat dang co (chi nhung muc da tung chinh, con lai la mac dinh)
static NSDictionary *HTPNSnapshotAll(void) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (int i = 0; i < S_PREF_COUNT; i++) {
        id v = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)kHTPNKeys[i], kHTPNDomain));
        if (v) d[kHTPNKeys[i]] = v;
    }
    return d;
}

// Ap dung mau: xoa het cai dat hien tai roi dat lai theo mau
static void HTPNApplySnapshot(NSDictionary *snap) {
    NSMutableArray *keys = [NSMutableArray array];
    for (int i = 0; i < S_PREF_COUNT; i++) [keys addObject:kHTPNKeys[i]];
    CFPreferencesSetMultiple(NULL, (__bridge CFArrayRef)keys, kHTPNDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    for (NSString *k in snap)
        CFPreferencesSetAppValue((__bridge CFStringRef)k, (__bridge CFPropertyListRef)snap[k], kHTPNDomain);
    CFPreferencesAppSynchronize(kHTPNDomain);
    HTPNPublishPrefs();
    notify_post(kHTPNNotifyPrefs);
}

static NSDictionary *HTPNSavedSets(void) {
    id v = HTPNRead(kSavedSetsKey);
    return [v isKindOfClass:NSDictionary.class] ? v : @{};
}

// Gia tri hien tai cua mot khoa (da luu, hoac mac dinh)
static id HTPNCurrentValue(NSString *key) {
    id v = HTPNRead(key);
    if (v) return v;
    for (int i = 0; i < S_PREF_COUNT; i++) {
        if (![kHTPNKeys[i] isEqualToString:key]) continue;
        uint64_t d = kHTPNDefaults[i];
        BOOL isColor = (d > 0xFF || [key hasSuffix:@"Color"] || [key hasSuffix:@"B"] || [key hasSuffix:@"C"]) && ![key hasPrefix:@"offBar"] && ![key hasSuffix:@"Split"];
        if (isColor && ![key hasSuffix:@"G"] && ![key hasSuffix:@"On"] && ![key hasSuffix:@"Bars"] && ![key isEqualToString:@"gradDir"] && ![key isEqualToString:@"batteryAuto"])
            return [NSString stringWithFormat:@"#%06llX", d];
        return @(d);
    }
    return nil;
}

static NSString *HTPNHexFor(NSString *key) {
    id v = HTPNRead(key);
    if ([v isKindOfClass:NSString.class]) return v;
    if (HTPNDefaultColors()[key]) return HTPNDefaultColors()[key];
    for (int k = 0; k < S_PREF_COUNT; k++)
        if ([kHTPNKeys[k] isEqualToString:key]) return [NSString stringWithFormat:@"#%06llX", kHTPNDefaults[k]];
    return @"#FFFFFF";
}

static NSInteger HTPNCountFor(NSString *key) {
    id v = HTPNRead([key stringByAppendingString:@"G"]);
    NSInteger g = [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : 0;
    return MAX(1, MIN(3, g + 1));
}

static UIImage *HTPNRowIcon(NSString *sf, NSString *hex, CGFloat size) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size)];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [HTPNColorFromHex(hex) setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size, size) cornerRadius:size * 0.24] fill];
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:size * 0.5 weight:UIImageSymbolWeightSemibold];
        UIImage *sym = [[UIImage systemImageNamed:sf withConfiguration:cfg] imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
        if (sym) {
            CGSize s = sym.size;
            [sym drawInRect:CGRectMake((size - s.width) / 2, (size - s.height) / 2, s.width, s.height)];
        }
    }];
}

#pragma mark - Bang chon mau rieng (1-3 mau, khong co ong hut mau)

@interface HTPNColorSheet : UIViewController <UITextFieldDelegate>
@property (nonatomic, assign) BOOL allowGrad;
@property (nonatomic, strong) NSMutableArray<UIColor *> *colors;   // luon 3 phan tu
@property (nonatomic, assign) NSInteger count;                    // 1..3
@property (nonatomic, assign) NSInteger sel;
@property (nonatomic, copy) void (^onSave)(NSArray<UIColor *> *colors, NSInteger count);
@property (nonatomic, strong) UIView *preview;
@property (nonatomic, strong) CAGradientLayer *previewLayer;
@property (nonatomic, strong) UISegmentedControl *countSeg;
@property (nonatomic, strong) NSArray<UIButton *> *stopButtons;
@property (nonatomic, strong) UILabel *selLabel;
@property (nonatomic, strong) UISlider *redSlider, *greenSlider, *blueSlider;
@property (nonatomic, strong) NSMutableArray<UILabel *> *rgbLabels;
@property (nonatomic, strong) UITextField *hexField;
@end

@implementation HTPNColorSheet

- (UILabel *)header:(NSString *)t {
    UILabel *l = [UILabel new];
    l.text = t;
    l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    l.textColor = UIColor.secondaryLabelColor;
    return l;
}

- (UIButton *)buttonWithHandler:(void (^)(void))h {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    [b addAction:[UIAction actionWithHandler:^(UIAction *a) { h(); }] forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (UISlider *)sliderTitled:(NSString *)t into:(UIStackView *)stack {
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 10;
    row.alignment = UIStackViewAlignmentCenter;
    UILabel *l = [UILabel new];
    l.text = t;
    l.font = [UIFont systemFontOfSize:14];
    [l.widthAnchor constraintEqualToConstant:72].active = YES;
    UISlider *s = [UISlider new];
    s.minimumValue = 0;
    s.maximumValue = 255;
    UILabel *val = [UILabel new];
    val.font = [UIFont monospacedDigitSystemFontOfSize:14 weight:UIFontWeightSemibold];
    val.textAlignment = NSTextAlignmentRight;
    [val.widthAnchor constraintEqualToConstant:36].active = YES;
    if (!self.rgbLabels) self.rgbLabels = [NSMutableArray array];
    [self.rgbLabels addObject:val];
    __weak typeof(self) ws = self;
    [s addAction:[UIAction actionWithHandler:^(UIAction *a) { [ws slidersChanged]; }] forControlEvents:UIControlEventValueChanged];
    [row addArrangedSubview:l];
    [row addArrangedSubview:s];
    [row addArrangedSubview:val];
    [stack addArrangedSubview:row];
    return s;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    __weak typeof(self) ws = self;
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Huỷ" style:UIBarButtonItemStylePlain target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Lưu" style:UIBarButtonItemStyleDone target:self action:@selector(save)];

    UIScrollView *sv = [UIScrollView new];
    sv.translatesAutoresizingMaskIntoConstraints = NO;
    sv.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:sv];
    UIStackView *st = [UIStackView new];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 12;
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [sv addSubview:st];
    [NSLayoutConstraint activateConstraints:@[
        [sv.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [sv.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor],   // co lai khi ban phim hien
        [sv.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [sv.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [st.topAnchor constraintEqualToAnchor:sv.contentLayoutGuide.topAnchor constant:12],
        [st.bottomAnchor constraintEqualToAnchor:sv.contentLayoutGuide.bottomAnchor constant:-24],
        [st.leadingAnchor constraintEqualToAnchor:sv.frameLayoutGuide.leadingAnchor constant:16],
        [st.trailingAnchor constraintEqualToAnchor:sv.frameLayoutGuide.trailingAnchor constant:-16],
    ]];

    // Xem truoc
    self.preview = [UIView new];
    self.preview.layer.cornerRadius = 12;
    self.preview.layer.masksToBounds = YES;
    [self.preview.heightAnchor constraintEqualToConstant:52].active = YES;
    self.previewLayer = [CAGradientLayer layer];
    self.previewLayer.startPoint = CGPointMake(0, 0.5);
    self.previewLayer.endPoint = CGPointMake(1, 0.5);
    [self.preview.layer addSublayer:self.previewLayer];
    [st addArrangedSubview:self.preview];

    // So mau ket hop
    if (self.allowGrad) {
        self.countSeg = [[UISegmentedControl alloc] initWithItems:@[@"1 màu", @"2 màu kết hợp", @"3 màu kết hợp"]];
        [self.countSeg addAction:[UIAction actionWithHandler:^(UIAction *a) {
            ws.count = ws.countSeg.selectedSegmentIndex + 1;
            if (ws.sel >= ws.count) ws.sel = ws.count - 1;
            [ws refresh];
        }] forControlEvents:UIControlEventValueChanged];
        [st addArrangedSubview:self.countSeg];
    }

    // Chon mau dang chinh (1, 2, 3)
    UIStackView *stops = [UIStackView new];
    stops.axis = UILayoutConstraintAxisHorizontal;
    stops.spacing = 12;
    stops.alignment = UIStackViewAlignmentCenter;
    NSMutableArray *btns = [NSMutableArray array];
    for (NSInteger i = 0; i < 3; i++) {
        UIButton *b = [self buttonWithHandler:^{ ws.sel = i; [ws refresh]; }];
        [b setTitle:[NSString stringWithFormat:@"%ld", (long)i + 1] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
        b.layer.cornerRadius = 20;
        [b.widthAnchor constraintEqualToConstant:40].active = YES;
        [b.heightAnchor constraintEqualToConstant:40].active = YES;
        [stops addArrangedSubview:b];
        [btns addObject:b];
    }
    self.selLabel = [UILabel new];
    self.selLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    [stops addArrangedSubview:self.selLabel];
    self.stopButtons = btns;
    [st addArrangedSubview:stops];

    // Luoi 48 mau
    [st addArrangedSubview:[self header:@"BẢNG MÀU"]];
    NSArray *pal = @[@"#FFFFFF", @"#D1D1D1", @"#878787", @"#5E5E5E", @"#444444", @"#2C2C2C", @"#000000", @"#26215C",
                     @"#FCEBEB", @"#F7C1C1", @"#F09595", @"#E24B4A", @"#A32D2D", @"#FF2D55", @"#FF5F6D", @"#791F1F",
                     @"#FAECE7", @"#F0997B", @"#D85A30", @"#FF8008", @"#FF9500", @"#EF9F27", @"#FFC371", @"#854F0B",
                     @"#FFF6C2", @"#FAC775", @"#FFCC00", @"#FEE140", @"#C0DD97", @"#97C459", @"#639922", @"#39FF14",
                     @"#9FE1CB", @"#5DCAA5", @"#1D9E75", @"#0F6E56", @"#38F9D7", @"#00E5FF", @"#6DD5ED", @"#2193B0",
                     @"#B5D4F4", @"#378ADD", @"#185FA5", @"#4776E6", @"#AFA9EC", @"#7F77DD", @"#8E54E9", @"#FA71CD"];
    for (NSUInteger r = 0; r < pal.count / 8; r++) {
        UIStackView *row = [UIStackView new];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = 6;
        for (NSUInteger c = 0; c < 8; c++) {
            NSString *hex = pal[r * 8 + c];
            UIButton *b = [self buttonWithHandler:^{ ws.colors[ws.sel] = HTPNColorFromHex(hex); [ws refresh]; }];
            b.backgroundColor = HTPNColorFromHex(hex);
            b.layer.cornerRadius = 8;
            b.layer.borderWidth = 0.5;
            b.layer.borderColor = UIColor.separatorColor.CGColor;
            [b.heightAnchor constraintEqualToConstant:34].active = YES;
            [row addArrangedSubview:b];
        }
        [st addArrangedSubview:row];
    }

    // Dai mau ket hop co san
    if (self.allowGrad) {
        [st addArrangedSubview:[self header:@"DẢI MÀU KẾT HỢP CÓ SẴN"]];
        NSArray *grads = @[@[@"#FF5F6D", @"#FFC371"], @[@"#2193B0", @"#6DD5ED"], @[@"#C471F5", @"#FA71CD"],
                           @[@"#43E97B", @"#38F9D7"], @[@"#FA709A", @"#FEE140"], @[@"#4776E6", @"#8E54E9"],
                           @[@"#F857A6", @"#FF5858"], @[@"#1D976C", @"#93F9B9"], @[@"#FF8008", @"#FFC837"],
                           @[@"#FF5F6D", @"#FFC371", @"#43E97B"], @[@"#00E5FF", @"#FF2D95", @"#FEE140"], @[@"#8E54E9", @"#FA71CD", @"#FF5F6D"]];
        for (NSUInteger r = 0; r < grads.count / 4; r++) {
            UIStackView *row = [UIStackView new];
            row.axis = UILayoutConstraintAxisHorizontal;
            row.distribution = UIStackViewDistributionFillEqually;
            row.spacing = 8;
            for (NSUInteger c = 0; c < 4; c++) {
                NSArray *g = grads[r * 4 + c];
                UIButton *b = [self buttonWithHandler:^{
                    for (NSUInteger k = 0; k < g.count; k++) ws.colors[k] = HTPNColorFromHex(g[k]);
                    ws.count = g.count;
                    ws.sel = 0;
                    [ws refresh];
                }];
                b.layer.cornerRadius = 10;
                b.layer.masksToBounds = YES;
                [b.heightAnchor constraintEqualToConstant:36].active = YES;
                CAGradientLayer *gl = [CAGradientLayer layer];
                NSMutableArray *cols = [NSMutableArray array];
                for (NSString *h in g) [cols addObject:HTPNColorFromHex(h)];
                gl.colors = HTPNCG(cols);
                gl.startPoint = CGPointMake(0, 0.5);
                gl.endPoint = CGPointMake(1, 0.5);
                gl.frame = CGRectMake(0, 0, 120, 36);
                [b.layer insertSublayer:gl atIndex:0];
                [row addArrangedSubview:b];
            }
            [st addArrangedSubview:row];
        }
    }

    // Tinh chinh
    [st addArrangedSubview:[self header:@"TINH CHỈNH RGB (0 – 255)"]];
    self.redSlider = [self sliderTitled:@"Đỏ (R)" into:st];
    self.greenSlider = [self sliderTitled:@"Lục (G)" into:st];
    self.blueSlider = [self sliderTitled:@"Lam (B)" into:st];
    self.redSlider.minimumTrackTintColor = UIColor.systemRedColor;
    self.greenSlider.minimumTrackTintColor = UIColor.systemGreenColor;
    self.blueSlider.minimumTrackTintColor = UIColor.systemBlueColor;
    UIStackView *hexRow = [UIStackView new];
    hexRow.axis = UILayoutConstraintAxisHorizontal;
    hexRow.spacing = 10;
    UILabel *hl = [UILabel new];
    hl.text = @"Mã màu";
    hl.font = [UIFont systemFontOfSize:14];
    [hl.widthAnchor constraintEqualToConstant:72].active = YES;
    self.hexField = [UITextField new];
    self.hexField.borderStyle = UITextBorderStyleRoundedRect;
    self.hexField.font = [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightRegular];
    self.hexField.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
    self.hexField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.hexField.returnKeyType = UIReturnKeyDone;
    self.hexField.placeholder = @"#1D9E75";
    self.hexField.delegate = self;
    [hexRow addArrangedSubview:hl];
    [hexRow addArrangedSubview:self.hexField];
    [st insertArrangedSubview:hexRow atIndex:1];   // ngay duoi o xem truoc, khong bi ban phim che

    if (self.count < 1) self.count = 1;
    [self refresh];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.previewLayer.frame = self.preview.bounds;
}

- (void)refresh {
    NSArray *used = [self.colors subarrayWithRange:NSMakeRange(0, self.count)];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.previewLayer.colors = HTPNCG(used);
    [CATransaction commit];
    self.countSeg.selectedSegmentIndex = self.count - 1;
    for (NSInteger i = 0; i < 3; i++) {
        UIButton *b = self.stopButtons[i];
        b.hidden = i >= self.count;
        b.backgroundColor = self.colors[i];
        CGFloat bright = 0;
        [self.colors[i] getHue:NULL saturation:NULL brightness:&bright alpha:NULL];
        [b setTitleColor:bright > 0.7 ? UIColor.blackColor : UIColor.whiteColor forState:UIControlStateNormal];
        b.layer.borderWidth = i == self.sel ? 3 : 0.5;
        b.layer.borderColor = (i == self.sel ? UIColor.systemBlueColor : UIColor.separatorColor).CGColor;
    }
    self.selLabel.text = self.count > 1 ? [NSString stringWithFormat:@"Đang chỉnh màu %ld", (long)self.sel + 1] : @"Màu đang chọn";
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [self.colors[self.sel] getRed:&r green:&g blue:&b alpha:&a];
    CGFloat vals[3] = {r, g, b};
    NSArray *sl = @[self.redSlider, self.greenSlider, self.blueSlider];
    for (int i = 0; i < 3; i++) {
        int v = (int)lround(MIN(1, MAX(0, vals[i])) * 255);
        ((UISlider *)sl[i]).value = v;
        if (i < (int)self.rgbLabels.count) self.rgbLabels[i].text = [NSString stringWithFormat:@"%d", v];
    }
    if (!self.hexField.isFirstResponder) self.hexField.text = HTPNHex(self.colors[self.sel]);
}

- (void)slidersChanged {
    self.colors[self.sel] = [UIColor colorWithRed:roundf(self.redSlider.value) / 255.0 green:roundf(self.greenSlider.value) / 255.0
                                             blue:roundf(self.blueSlider.value) / 255.0 alpha:1];
    [self refresh];
}

// Bam vao o ma mau -> keo bang len toan man hinh
- (void)textFieldDidBeginEditing:(UITextField *)tf {
    UISheetPresentationController *sp = self.navigationController.sheetPresentationController;
    [sp animateChanges:^{ sp.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge; }];
}

- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    NSString *s = [tf.text stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (s.length == 6) self.colors[self.sel] = HTPNColorFromHex(s);
    [tf resignFirstResponder];
    [self refresh];
    return YES;
}

- (void)cancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)save {
    if (self.hexField.isFirstResponder) [self textFieldShouldReturn:self.hexField];
    if (self.onSave) self.onSave([self.colors copy], self.count);
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

#pragma mark - Dong chinh vi tri: nut -/+ buoc 0.1, nut -1/+1

@interface HTPNStepperCell : PSTableCell
@property (nonatomic, strong) UIStepper *stepper;
@property (nonatomic, strong) UILabel *valueLabel;
@property (nonatomic, strong) UIButton *minusButton, *plusButton;
@property (nonatomic, assign) double jumpBy;
@end

@implementation HTPNStepperCell

- (double)prop:(NSString *)k def:(double)d spec:(PSSpecifier *)spec {
    id v = [spec propertyForKey:k];
    return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : d;
}

- (double)prop:(NSString *)k def:(double)d {
    return [self prop:k def:d spec:self.specifier];
}

- (void)setJumpTitles {
    double j = self.jumpBy > 0 ? self.jumpBy : 1;
    NSString *n = j >= 1 ? [NSString stringWithFormat:@"%.0f", j] : [NSString stringWithFormat:@"%.1f", j];
    [self.minusButton setTitle:[@"\u2212" stringByAppendingString:n] forState:UIControlStateNormal];
    [self.plusButton setTitle:[@"+" stringByAppendingString:n] forState:UIControlStateNormal];
}

- (UIButton *)jump:(double)sign {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightSemibold];
    b.frame = CGRectMake(0, 0, 34, 32);
    __weak typeof(self) ws = self;
    [b addAction:[UIAction actionWithHandler:^(UIAction *a) {
        double delta = sign * (ws.jumpBy > 0 ? ws.jumpBy : 1);
        ws.stepper.value = MAX(ws.stepper.minimumValue, MIN(ws.stepper.maximumValue, ws.stepper.value + delta));
        [ws changed];
    }] forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid specifier:(PSSpecifier *)spec {
    if ((self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:rid specifier:spec])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _stepper = [UIStepper new];
        // Mac dinh: vi tri -10..10 buoc 0.1; plist co the dat min / max / step / jump / suffix
        _stepper.minimumValue = [self prop:@"min" def:-10];
        _stepper.maximumValue = [self prop:@"max" def:10];
        _stepper.stepValue = [self prop:@"step" def:0.1];
        _stepper.autorepeat = YES;
        __weak typeof(self) ws = self;
        [_stepper addAction:[UIAction actionWithHandler:^(UIAction *a) { [ws changed]; }] forControlEvents:UIControlEventValueChanged];
        _valueLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 50, 32)];
        _valueLabel.adjustsFontSizeToFitWidth = YES;
        _valueLabel.minimumScaleFactor = 0.6;
        // Cham vao so de go thang gia tri
        _valueLabel.userInteractionEnabled = YES;
        [_valueLabel addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(typeValue)]];
        _valueLabel.font = [UIFont monospacedDigitSystemFontOfSize:17 weight:UIFontWeightSemibold];
        _valueLabel.textAlignment = NSTextAlignmentCenter;

        UIButton *minus = [self jump:-1], *plus = [self jump:1];
        _minusButton = minus;
        _plusButton = plus;
        _jumpBy = 1;
        CGSize ss = _stepper.intrinsicContentSize;
        UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 34 + 50 + 34 + 6 + ss.width, 32)];
        minus.frame = CGRectMake(0, 0, 34, 32);
        _valueLabel.frame = CGRectMake(34, 0, 50, 32);
        plus.frame = CGRectMake(84, 0, 34, 32);
        _stepper.frame = CGRectMake(124, (32 - ss.height) / 2, ss.width, ss.height);
        [box addSubview:minus];
        [box addSubview:_valueLabel];
        [box addSubview:plus];
        [box addSubview:_stepper];
        self.accessoryView = box;
    }
    return self;
}

- (void)typeValue {
    UIViewController *vc = [self.specifier.target isKindOfClass:UIViewController.class] ? self.specifier.target : nil;
    if (!vc) return;
    double lo = self.stepper.minimumValue, hi = self.stepper.maximumValue;
    BOOL whole = self.stepper.stepValue >= 1;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:self.textLabel.text
        message:[NSString stringWithFormat:@"Nhập số từ %g đến %g", lo, hi] preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
        tf.text = whole ? [NSString stringWithFormat:@"%.0f", [self rounded]] : [NSString stringWithFormat:@"%.1f", [self rounded]];
        tf.clearButtonMode = UITextFieldViewModeAlways;
    }];
    __weak typeof(self) ws = self;
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Xong" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *t = [[a.textFields.firstObject.text stringByReplacingOccurrencesOfString:@"," withString:@"."]
                       stringByReplacingOccurrencesOfString:@"\u2212" withString:@"-"];
        if (t.length == 0) return;
        ws.stepper.value = MAX(lo, MIN(hi, t.doubleValue));
        [ws changed];
    }]];
    [vc presentViewController:a animated:YES completion:nil];
}

- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)spec {
    [super refreshCellContentsWithSpecifier:spec];
    // Doc gioi han tu plist o day (luc tao o, specifier co the chua co)
    self.stepper.minimumValue = [self prop:@"min" def:-10 spec:spec];
    self.stepper.maximumValue = [self prop:@"max" def:10 spec:spec];
    self.stepper.stepValue = [self prop:@"step" def:0.1 spec:spec];
    self.jumpBy = [self prop:@"jump" def:1 spec:spec];
    [self setJumpTitles];
    id v = [spec.target respondsToSelector:@selector(readPreferenceValue:)] ? [spec.target readPreferenceValue:spec] : nil;
    self.stepper.value = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : [self prop:@"default" def:0 spec:spec];
    [self updateLabel];
}

- (double)rounded {
    double step = self.stepper.stepValue > 0 ? self.stepper.stepValue : 0.1;
    return round(self.stepper.value / step) * step;
}

- (void)updateLabel {
    double d = [self rounded];
    BOOL whole = self.stepper.stepValue >= 1;
    NSString *suffix = [self.specifier propertyForKey:@"suffix"] ?: @"";
    NSString *num = whole ? [NSString stringWithFormat:@"%.0f", d] : (fabs(d) < 0.05 ? @"0.0" : [NSString stringWithFormat:@"%.1f", d]);
    self.valueLabel.text = [num stringByAppendingString:suffix];
    self.valueLabel.textColor = (!whole && fabs(d) < 0.05) ? UIColor.secondaryLabelColor : UIColor.labelColor;
}

- (void)changed {
    double d = [self rounded];
    self.stepper.value = d;
    [self updateLabel];
    PSSpecifier *spec = self.specifier;
    if ([spec.target respondsToSelector:@selector(setPreferenceValue:specifier:)])
        [spec.target setPreferenceValue:@(d) specifier:spec];
}

@end

#pragma mark - Lop chung

@interface HTPNBaseController : PSListController
- (PSSpecifier *)buttonNamed:(NSString *)name action:(SEL)action props:(NSDictionary *)props;
@end

@implementation HTPNBaseController

- (PSSpecifier *)buttonNamed:(NSString *)name action:(SEL)action props:(NSDictionary *)props {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:name target:self set:NULL get:NULL detail:Nil cell:PSButtonCell edit:Nil];
    if ([sp respondsToSelector:@selector(setButtonAction:)])
        ((void (*)(id, SEL, SEL))objc_msgSend)(sp, @selector(setButtonAction:), action);
    [sp setProperty:NSStringFromSelector(action) forKey:@"action"];
    for (NSString *k in props) [sp setProperty:props[k] forKey:k];
    return sp;
}


- (id)readPreferenceValue:(PSSpecifier *)spec {
    NSString *key = [spec propertyForKey:@"key"];
    if (!key) return nil;
    return HTPNRead(key) ?: [spec propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)spec {
    NSString *key = [spec propertyForKey:@"key"];
    if (!key || !value) return;
    HTPNSave(@{key: value});
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [super tableView:tv cellForRowAtIndexPath:ip];
    PSSpecifier *spec = [self specifierAtIndex:[self indexForIndexPath:ip]];
    NSString *ck = [spec propertyForKey:@"colorKey"];
    NSString *sf = [spec propertyForKey:@"sf"];
    if (ck) {
        // O xem truoc: hien dai mau khi dang ket hop
        UIView *sw = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 44, 28)];
        sw.layer.cornerRadius = 7;
        sw.layer.masksToBounds = YES;
        sw.layer.borderWidth = 0.5;
        sw.layer.borderColor = UIColor.separatorColor.CGColor;
        NSInteger n = [HTPNGradKeys() containsObject:ck] ? HTPNCountFor(ck) : 1;
        NSMutableArray *cols = [NSMutableArray arrayWithObject:HTPNColorFromHex(HTPNHexFor(ck))];
        if (n >= 2) [cols addObject:HTPNColorFromHex(HTPNHexFor([ck stringByAppendingString:@"B"]))];
        if (n >= 3) [cols addObject:HTPNColorFromHex(HTPNHexFor([ck stringByAppendingString:@"C"]))];
        CAGradientLayer *gl = [CAGradientLayer layer];
        gl.frame = sw.bounds;
        gl.colors = HTPNCG(cols);
        gl.startPoint = CGPointMake(0, 0.5);
        gl.endPoint = CGPointMake(1, 0.5);
        [sw.layer addSublayer:gl];
        cell.accessoryView = sw;
        cell.textLabel.textColor = UIColor.labelColor;
    } else if ([spec propertyForKey:@"action"]) {
        cell.accessoryView = nil;
    }
    if (sf) cell.imageView.image = HTPNRowIcon(sf, [spec propertyForKey:@"tint"] ?: @"#378ADD", 29);
    if ([spec propertyForKey:@"danger"]) cell.textLabel.textColor = UIColor.systemRedColor;
    return cell;
}

- (void)pickColor:(PSSpecifier *)spec {
    NSString *key = [spec propertyForKey:@"colorKey"];
    if (!key) return;
    BOOL grad = [HTPNGradKeys() containsObject:key];
    HTPNColorSheet *cs = [HTPNColorSheet new];
    cs.title = spec.name;
    cs.allowGrad = grad;
    cs.colors = [@[HTPNColorFromHex(HTPNHexFor(key)),
                   HTPNColorFromHex(HTPNHexFor([key stringByAppendingString:@"B"])),
                   HTPNColorFromHex(HTPNHexFor([key stringByAppendingString:@"C"]))] mutableCopy];
    cs.count = grad ? HTPNCountFor(key) : 1;
    __weak typeof(self) ws = self;
    cs.onSave = ^(NSArray<UIColor *> *cols, NSInteger n) {
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        d[key] = HTPNHex(cols[0]);
        if (grad) {
            d[[key stringByAppendingString:@"B"]] = HTPNHex(cols[1]);
            d[[key stringByAppendingString:@"C"]] = HTPNHex(cols[2]);
            d[[key stringByAppendingString:@"G"]] = @(n - 1);
        }
        HTPNSave(d);
        [ws reloadSpecifiers];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:cs];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    UISheetPresentationController *sp = nav.sheetPresentationController;
    sp.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    sp.prefersGrabberVisible = YES;
    sp.prefersScrollingExpandsWhenScrolledToEdge = YES;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)applyTheme:(PSSpecifier *)spec {
    NSString *name = [spec propertyForKey:@"theme"];
    NSDictionary *t = HTPNThemes()[name] ?: HTPNGradThemes()[name];
    if (!t) return;
    NSMutableDictionary *all = [NSMutableDictionary dictionary];
    for (NSString *k in HTPNGradKeys()) all[[k stringByAppendingString:@"G"]] = @0;
    [all addEntriesFromDictionary:t];
    HTPNSave(all);
    [self reloadSpecifiers];
}

// Ve mac dinh nhung GIU bo mau va mau cai dat da luu
- (void)resetAll {
    HTPNApplySnapshot(@{});
    [self reloadSpecifiers];
}

// SpringBoard cho vong sang quay thu vai vong
- (void)testRing {
    notify_post(kHTPNNotifyRing);
}

- (void)respring {
    pid_t pid;
    const char *args[] = {"killall", "SpringBoard", NULL};
    posix_spawn(&pid, "/var/jb/usr/bin/killall", NULL, NULL, (char *const *)args, NULL);
}

@end

#pragma mark - Trang con (doc plist theo muc)

@interface HTPNSubController : HTPNBaseController
@end

@implementation HTPNSubController
- (NSArray *)specifiers {
    if (!_specifiers) {
        NSString *pl = [self.specifier propertyForKey:@"plist"];
        NSMutableArray *specs = pl ? [[self loadSpecifiersFromPlistName:pl target:self] mutableCopy] : [NSMutableArray array];
        if ([pl isEqualToString:@"Colors"]) {
            NSMutableArray *mine = [NSMutableArray array];
            PSSpecifier *grp = [PSSpecifier groupSpecifierWithName:@"Bộ màu của tôi"];
            [grp setProperty:@"Lưu toàn bộ màu đang chỉnh (ô, chữ, giờ, sóng, Wi‑Fi, pin) thành một bộ để chọn lại sau. Chạm vào một bộ để áp dụng hoặc xoá." forKey:@"footerText"];
            [mine addObject:grp];
            NSArray *names = [HTPNSavedSets().allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
            for (NSString *n in names) [mine addObject:[self buttonNamed:n action:@selector(savedTapped:) props:@{@"savedName": n, @"sf": @"paintpalette.fill", @"tint": @"#7F77DD"}]];
            [mine addObject:[self buttonNamed:@"Lưu bộ màu hiện tại…" action:@selector(saveCurrentSet:) props:@{@"sf": @"plus", @"tint": @"#1D9E75"}]];
            NSIndexSet *at = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, mine.count)];
            [specs insertObjects:mine atIndexes:at];
        }
        _specifiers = specs;
    }
    return _specifiers;
}

- (void)saveCurrentSet:(PSSpecifier *)spec {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Lưu bộ màu" message:@"Đặt tên cho bộ màu đang chỉnh"
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Ví dụ: Xanh đêm";
        tf.text = [NSString stringWithFormat:@"Bộ màu %lu", (unsigned long)HTPNSavedSets().count + 1];
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    __weak typeof(self) ws = self;
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *name = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (name.length == 0) return;
        NSMutableDictionary *set = [NSMutableDictionary dictionary];
        for (NSString *k in HTPNAllColorKeys()) { id v = HTPNCurrentValue(k); if (v) set[k] = v; }
        NSMutableDictionary *all = [HTPNSavedSets() mutableCopy];
        all[name] = set;
        HTPNSave(@{kSavedSetsKey: all});
        [ws reloadSpecifiers];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)savedTapped:(PSSpecifier *)spec {
    NSString *name = [spec propertyForKey:@"savedName"];
    NSDictionary *set = HTPNSavedSets()[name];
    if (!set) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:name message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) ws = self;
    [a addAction:[UIAlertAction actionWithTitle:@"Áp dụng bộ màu này" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        HTPNSave(set);
        [ws reloadSpecifiers];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Ghi đè bằng màu hiện tại" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSMutableDictionary *cur = [NSMutableDictionary dictionary];
        for (NSString *k in HTPNAllColorKeys()) { id v = HTPNCurrentValue(k); if (v) cur[k] = v; }
        NSMutableDictionary *all = [HTPNSavedSets() mutableCopy];
        all[name] = cur;
        HTPNSave(@{kSavedSetsKey: all});
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Xoá bộ màu" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        NSMutableDictionary *all = [HTPNSavedSets() mutableCopy];
        [all removeObjectForKey:name];
        HTPNSave(@{kSavedSetsKey: all});
        [ws reloadSpecifiers];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}
@end

#pragma mark - Chon kieu pin co hinh xem truoc

@interface HTPNBatteryPicker : HTPNBaseController
@end

@implementation HTPNBatteryPicker

- (NSArray *)specifiers {
    if (!_specifiers) {
        NSMutableArray *a = [NSMutableArray array];
        PSSpecifier *g = [PSSpecifier groupSpecifierWithName:@"Chọn kiểu pin"];
        [g setProperty:@"Mỗi dòng xem trước ở mức 15% và 85%, theo màu pin và màu viền đang dùng. Khi đang sạc sẽ có thêm ⚡." forKey:@"footerText"];
        [a addObject:g];
        NSArray *names = [HTPNPrefsBatteryGlyph styleNames];
        for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
            PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:names[i] target:self set:NULL get:NULL detail:Nil cell:PSButtonCell edit:Nil];
            if ([sp respondsToSelector:@selector(setButtonAction:)])
                ((void (*)(id, SEL, SEL))objc_msgSend)(sp, @selector(setButtonAction:), @selector(selectStyle:));
            [sp setProperty:@"selectStyle:" forKey:@"action"];
            [sp setProperty:@(i) forKey:@"styleIndex"];
            [a addObject:sp];
        }
        _specifiers = a;
    }
    return _specifiers;
}

- (NSInteger)currentStyle {
    id v = HTPNRead(@"batteryMode");
    return [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : 0;
}

- (UIColor *)colorForLevel:(CGFloat)lv {
    id autoOn = HTPNRead(@"batteryAuto");
    if ([autoOn respondsToSelector:@selector(boolValue)] && [autoOn boolValue]) {
        if (lv <= 0.2) return HTPNColorFromHex(HTPNHexFor(@"batLow"));
        if (lv <= 0.5) return HTPNColorFromHex(HTPNHexFor(@"batMid"));
        return HTPNColorFromHex(HTPNHexFor(@"batHigh"));
    }
    return HTPNColorFromHex(HTPNHexFor(@"batteryColor"));
}

// Anh xem truoc: 2 muc pin tren nen toi giong thanh trang thai
- (UIImage *)previewForStyle:(NSInteger)st {
    const CGFloat k = 1.5, H = 34, gap = 14;
    NSArray *levels = @[@0.15, @0.85];
    UIFont *pf = [UIFont monospacedDigitSystemFontOfSize:13 * k * 0.8 weight:UIFontWeightSemibold];
    BOOL inside = [HTPNPrefsBatteryGlyph textInsideStyle:st];
    CGSize gs = [HTPNPrefsBatteryGlyph sizeForStyle:st];
    if (st == 1) gs = CGSizeMake(27, 13);
    CGFloat unitW = 0;
    for (NSNumber *n in levels) {
        CGFloat w = (st >= 1 ? gs.width * k : 0);
        if (!inside && st != 1) w += (st >= 2 ? 4 : 0) + [[NSString stringWithFormat:@"%d%%", (int)lround(n.doubleValue * 100)] sizeWithAttributes:@{NSFontAttributeName: pf}].width;
        unitW = MAX(unitW, w);
    }
    CGSize size = CGSizeMake(16 + unitW * 2 + gap, H);
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [[UIColor colorWithWhite:0.1 alpha:1] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size.width, size.height) cornerRadius:8] fill];
        CGFloat x = 8;
        for (NSNumber *n in levels) {
            CGFloat lv = n.doubleValue;
            UIColor *c = [self colorForLevel:lv];
            CGFloat ux = x;
            if (st == 1) {
                UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightRegular];
                UIImage *img = [[UIImage systemImageNamed:lv < 0.5 ? @"battery.25" : @"battery.100" withConfiguration:cfg] imageWithTintColor:c renderingMode:UIImageRenderingModeAlwaysOriginal];
                [img drawInRect:CGRectMake(ux, (H - img.size.height) / 2, img.size.width, img.size.height)];
            } else if (st >= 2) {
                HTPNPrefsBatteryGlyph *g = [[HTPNPrefsBatteryGlyph alloc] initWithFrame:CGRectMake(0, 0, gs.width, gs.height)];
                g.style = st;
                g.level = lv;
                g.color = c;
                g.borderColor = HTPNColorFromHex(HTPNHexFor(@"batBorder"));
                g.textColor = st == 6 ? c : HTPNColorFromHex(HTPNHexFor(@"textColor"));
                g.font = [UIFont boldSystemFontOfSize:9];
                CGContextSaveGState(ctx.CGContext);
                CGContextTranslateCTM(ctx.CGContext, ux, (H - gs.height * k) / 2);
                CGContextScaleCTM(ctx.CGContext, k, k);
                [g drawRect:g.bounds];
                CGContextRestoreGState(ctx.CGContext);
                ux += gs.width * k + 4;
            }
            if (!inside && st != 1) {
                NSString *t = [NSString stringWithFormat:@"%d%%", (int)lround(lv * 100)];
                id pa = HTPNRead(@"pctAuto");
                UIColor *pc = ([pa respondsToSelector:@selector(boolValue)] && [pa boolValue])
                    ? (lv <= 0.2 ? HTPNColorFromHex(HTPNHexFor(@"batLow")) : lv <= 0.5 ? HTPNColorFromHex(HTPNHexFor(@"batMid")) : HTPNColorFromHex(HTPNHexFor(@"batHigh")))
                    : HTPNColorFromHex(HTPNHexFor(@"pctColor"));
                NSDictionary *at = @{NSFontAttributeName: pf, NSForegroundColorAttributeName: pc};
                CGSize ts = [t sizeWithAttributes:at];
                [t drawAtPoint:CGPointMake(ux, (H - ts.height) / 2) withAttributes:at];
            }
            x += unitW + gap;
        }
    }];
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [super tableView:tv cellForRowAtIndexPath:ip];
    PSSpecifier *spec = [self specifierAtIndex:[self indexForIndexPath:ip]];
    NSNumber *idx = [spec propertyForKey:@"styleIndex"];
    if (idx) {
        cell.imageView.image = [self previewForStyle:idx.integerValue];
        cell.accessoryView = nil;
        cell.accessoryType = idx.integerValue == [self currentStyle] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        cell.textLabel.textColor = UIColor.labelColor;
        cell.textLabel.numberOfLines = 2;
        cell.textLabel.font = [UIFont systemFontOfSize:15];
    }
    return cell;
}

- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    PSSpecifier *spec = [self specifierAtIndex:[self indexForIndexPath:ip]];
    if ([spec propertyForKey:@"styleIndex"]) return 56;
    return [super tableView:tv heightForRowAtIndexPath:ip];
}

- (void)selectStyle:(PSSpecifier *)spec {
    NSNumber *idx = [spec propertyForKey:@"styleIndex"];
    if (!idx) return;
    HTPNSave(@{@"batteryMode": idx});
    [self reloadSpecifiers];
}

@end

#pragma mark - Chon kieu chu 5G co hinh xem truoc

@interface HTPNNetPicker : HTPNBaseController
@end

@implementation HTPNNetPicker

- (NSArray *)specifiers {
    if (!_specifiers) {
        NSMutableArray *a = [NSMutableArray array];
        PSSpecifier *g = [PSSpecifier groupSpecifierWithName:@"Chọn kiểu chữ 5G"];
        [g setProperty:@"Xem trước với 5G và LTE theo màu 5G đang dùng. Cỡ chữ và vị trí vẫn chỉnh ở chỗ cũ." forKey:@"footerText"];
        [a addObject:g];
        NSArray *names = HTPNNetStyleNames();
        for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
            PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:names[i] target:self set:NULL get:NULL detail:Nil cell:PSButtonCell edit:Nil];
            if ([sp respondsToSelector:@selector(setButtonAction:)])
                ((void (*)(id, SEL, SEL))objc_msgSend)(sp, @selector(setButtonAction:), @selector(selectStyle:));
            [sp setProperty:@"selectStyle:" forKey:@"action"];
            [sp setProperty:@(i) forKey:@"netIndex"];
            [a addObject:sp];
        }
        _specifiers = a;
    }
    return _specifiers;
}

- (NSInteger)currentStyle {
    id v = HTPNRead(@"netStyle");
    return [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : 0;
}

- (UIImage *)previewForStyle:(NSInteger)st {
    UIColor *c = HTPNColorFromHex(HTPNHexFor(@"netColor"));
    const CGFloat fs = 15, H = 34, gap = 14;
    NSArray *texts = @[@"5G", @"LTE"];
    CGFloat w = 16 + gap;
    for (NSString *t in texts) w += st == 0 ? [t sizeWithAttributes:@{NSFontAttributeName: [UIFont systemFontOfSize:fs weight:UIFontWeightSemibold]}].width
                                            : HTPNNetBadgeSize(st, t, fs).width;
    CGSize size = CGSizeMake(ceil(w), H);
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [[UIColor colorWithWhite:0.1 alpha:1] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size.width, size.height) cornerRadius:8] fill];
        CGFloat x = 8;
        for (NSString *t in texts) {
            if (st == 0) {
                NSDictionary *at = @{NSFontAttributeName: [UIFont systemFontOfSize:fs weight:UIFontWeightSemibold], NSForegroundColorAttributeName: c};
                CGSize ts = [t sizeWithAttributes:at];
                [t drawAtPoint:CGPointMake(x, (H - ts.height) / 2) withAttributes:at];
                x += ts.width + gap;
            } else {
                CGSize bs = HTPNNetBadgeSize(st, t, fs);
                HTPNDrawNetBadge(st, t, c, fs, CGRectMake(x, (H - bs.height) / 2, bs.width, bs.height));
                x += bs.width + gap;
            }
        }
    }];
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [super tableView:tv cellForRowAtIndexPath:ip];
    PSSpecifier *spec = [self specifierAtIndex:[self indexForIndexPath:ip]];
    NSNumber *idx = [spec propertyForKey:@"netIndex"];
    if (idx) {
        cell.imageView.image = [self previewForStyle:idx.integerValue];
        cell.accessoryView = nil;
        cell.accessoryType = idx.integerValue == [self currentStyle] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        cell.textLabel.textColor = UIColor.labelColor;
        cell.textLabel.numberOfLines = 2;
        cell.textLabel.font = [UIFont systemFontOfSize:15];
    }
    return cell;
}

- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    PSSpecifier *spec = [self specifierAtIndex:[self indexForIndexPath:ip]];
    if ([spec propertyForKey:@"netIndex"]) return 52;
    return [super tableView:tv heightForRowAtIndexPath:ip];
}

- (void)selectStyle:(PSSpecifier *)spec {
    NSNumber *idx = [spec propertyForKey:@"netIndex"];
    if (!idx) return;
    HTPNSave(@{@"netStyle": idx});
    [self reloadSpecifiers];
}

@end

#pragma mark - Chon bo mau vong sang co hinh xem truoc

@interface HTPNRingPicker : HTPNBaseController
@end

@implementation HTPNRingPicker

- (NSArray *)specifiers {
    if (!_specifiers) {
        NSMutableArray *a = [NSMutableArray array];
        PSSpecifier *g = [PSSpecifier groupSpecifierWithName:@"Chọn bộ màu"];
        [g setProperty:@"Nếu hay dùng app nền trắng, nên chọn Cầu vồng rực hoặc tăng độ sáng để dễ thấy hơn." forKey:@"footerText"];
        [a addObject:g];
        NSArray *names = HTPNRingNames();
        for (NSInteger i = 0; i < (NSInteger)names.count; i++)
            [a addObject:[self buttonNamed:names[i] action:@selector(selectRing:) props:@{@"ringIndex": @(i)}]];
        _specifiers = a;
    }
    return _specifiers;
}

- (UIImage *)previewFor:(NSInteger)idx {
    CGSize size = CGSizeMake(96, 40);
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [[UIColor colorWithWhite:0.16 alpha:1] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size.width, size.height) cornerRadius:10] fill];
        CGRect o = CGRectMake(12, 9, 72, 22);
        CGContextSaveGState(ctx.CGContext);
        [[UIBezierPath bezierPathWithRoundedRect:o cornerRadius:11] addClip];
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gr = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)HTPNCG(HTPNRingColors(idx)), NULL);
        CGContextDrawLinearGradient(ctx.CGContext, gr, CGPointMake(CGRectGetMinX(o), 0), CGPointMake(CGRectGetMaxX(o), 0), 0);
        CGGradientRelease(gr);
        CGColorSpaceRelease(cs);
        CGContextRestoreGState(ctx.CGContext);
        [UIColor.blackColor setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectInset(o, 2.5, 2.5) cornerRadius:8.5] fill];
    }];
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [super tableView:tv cellForRowAtIndexPath:ip];
    PSSpecifier *spec = [self specifierAtIndex:[self indexForIndexPath:ip]];
    NSNumber *idx = [spec propertyForKey:@"ringIndex"];
    if (idx) {
        id cur = HTPNRead(@"ringPalette");
        NSInteger now = [cur respondsToSelector:@selector(integerValue)] ? [cur integerValue] : 0;
        cell.imageView.image = [self previewFor:idx.integerValue];
        cell.accessoryView = nil;
        cell.accessoryType = idx.integerValue == now ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        cell.textLabel.textColor = UIColor.labelColor;
    }
    return cell;
}

- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    PSSpecifier *spec = [self specifierAtIndex:[self indexForIndexPath:ip]];
    if ([spec propertyForKey:@"ringIndex"]) return 56;
    return [super tableView:tv heightForRowAtIndexPath:ip];
}

- (void)selectRing:(PSSpecifier *)spec {
    NSNumber *idx = [spec propertyForKey:@"ringIndex"];
    if (!idx) return;
    HTPNSave(@{@"ringPalette": idx});
    [self reloadSpecifiers];
}

@end

#pragma mark - Trang chinh

@interface HTPNRootListController : HTPNBaseController
@end

@implementation HTPNRootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        NSMutableArray *specs = [[self loadSpecifiersFromPlistName:@"Root" target:self] mutableCopy];
        // "Mau cai dat cua toi" dat truoc nhom "Khac" (3 dong cuoi)
        NSMutableArray *mine = [NSMutableArray array];
        PSSpecifier *grp = [PSSpecifier groupSpecifierWithName:@"Mẫu cài đặt của tôi"];
        [grp setProperty:@"Lưu toàn bộ cài đặt hiện tại (màu, kích thước, vị trí, phông, kiểu pin, biểu tượng…) thành một mẫu. Chạm vào mẫu để áp dụng, ghi đè hoặc xoá." forKey:@"footerText"];
        [mine addObject:grp];
        NSArray *names = [HTPNProfiles().allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        for (NSString *n in names)
            [mine addObject:[self buttonNamed:n action:@selector(profileTapped:) props:@{@"profileName": n, @"sf": @"square.stack.3d.up.fill", @"tint": @"#7F77DD"}]];
        [mine addObject:[self buttonNamed:@"Lưu cài đặt hiện tại thành mẫu…" action:@selector(saveProfile:) props:@{@"sf": @"plus", @"tint": @"#1D9E75"}]];
        NSUInteger at = specs.count >= 3 ? specs.count - 3 : specs.count;
        [specs insertObjects:mine atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(at, mine.count)]];
        _specifiers = specs;
    }
    return _specifiers;
}

- (void)saveProfile:(PSSpecifier *)spec {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Lưu mẫu cài đặt" message:@"Đặt tên cho mẫu"
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [NSString stringWithFormat:@"Mẫu %lu", (unsigned long)HTPNProfiles().count + 1];
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    __weak typeof(self) ws = self;
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *name = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (name.length == 0) return;
        NSMutableDictionary *all = [HTPNProfiles() mutableCopy];
        all[name] = HTPNSnapshotAll();
        HTPNSave(@{kProfilesKey: all});
        [ws reloadSpecifiers];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)profileTapped:(PSSpecifier *)spec {
    NSString *name = [spec propertyForKey:@"profileName"];
    NSDictionary *snap = HTPNProfiles()[name];
    if (!snap) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:name message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) ws = self;
    [a addAction:[UIAlertAction actionWithTitle:@"Áp dụng mẫu này" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        HTPNApplySnapshot(snap);
        [ws reloadSpecifiers];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Ghi đè bằng cài đặt hiện tại" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSMutableDictionary *all = [HTPNProfiles() mutableCopy];
        all[name] = HTPNSnapshotAll();
        HTPNSave(@{kProfilesKey: all});
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Xoá mẫu" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        NSMutableDictionary *all = [HTPNProfiles() mutableCopy];
        [all removeObjectForKey:name];
        HTPNSave(@{kProfilesKey: all});
        [ws reloadSpecifiers];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

- (UIView *)headerView {
    UIView *wrap = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 375, 158)];
    wrap.autoresizingMask = UIViewAutoresizingFlexibleWidth;

    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(16, 12, 343, 134)];
    card.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    card.layer.cornerRadius = 18;
    card.layer.masksToBounds = YES;
    CAGradientLayer *bg = [CAGradientLayer layer];
    bg.frame = CGRectMake(0, 0, 1200, 134);
    bg.colors = HTPNCG(@[HTPNColorFromHex(@"#3D33DB"), HTPNColorFromHex(@"#8E54E9")]);
    bg.startPoint = CGPointMake(0, 0);
    bg.endPoint = CGPointMake(0.4, 1);
    [card.layer addSublayer:bg];
    [wrap addSubview:card];

    UIImageView *icon = [[UIImageView alloc] initWithImage:HTPNRowIcon(@"rectangle.topthird.inset.filled", @"#378ADD", 64)];
    icon.frame = CGRectMake(16, 16, 64, 64);
    [card addSubview:icon];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(94, 16, 240, 36)];
    title.text = @"HTPNBar";
    title.font = [UIFont systemFontOfSize:30 weight:UIFontWeightHeavy];
    title.textColor = UIColor.whiteColor;
    [card addSubview:title];

    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(94, 52, 240, 40)];
    sub.text = @"Lịch âm · Pin · Mạng · Biểu tượng · Màu sắc";
    sub.numberOfLines = 2;
    sub.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    sub.textColor = [UIColor colorWithWhite:1 alpha:0.9];
    sub.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [card addSubview:sub];

    UILabel *dev = [[UILabel alloc] initWithFrame:CGRectMake(16, 98, 300, 22)];
    dev.text = [NSString stringWithFormat:@"%@ · iOS %@", UIDevice.currentDevice.model, UIDevice.currentDevice.systemVersion];
    dev.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightRegular];
    dev.textColor = [UIColor colorWithWhite:1 alpha:0.85];
    [card addSubview:dev];
    return wrap;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    if ([self respondsToSelector:@selector(table)]) {
        UITableView *tv = ((UITableView * (*)(id, SEL))objc_msgSend)(self, @selector(table));
        tv.tableHeaderView = [self headerView];
    }
}

@end
