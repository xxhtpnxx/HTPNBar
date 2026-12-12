// HTPNBar 1.1 - thanh trang thai tuy chinh
// Thu + gio, ngay duong/am, dung luong trong (hoac toc do mang), so lan sac, nhiet do, do chai pin
// Mau tung o, bo goc, mau song/5G, kieu pin, toc do mang. iOS 15-16 rootless (Dopamine)

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <notify.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <sys/socket.h>
#include <string.h>

#define kDomain       CFSTR("com.htpn.htpnbar")
#define kNotifyUpdate "com.htpn.htpnbar.update"   // cai dat / thong so pin doi
#define kNotifySpeed  "com.htpn.htpnbar.speed"    // toc do mang doi
#define kNotifyPrefs  "com.htpn.htpnbar.prefs"    // trang Cai dat vua luu
#define kFlag         (1ULL << 63)

extern void htpn_lunar(int dd, int mm, int yy, double tz, int *outDay, int *outMonth);

// IOKit (khai bao tay)
typedef mach_port_t io_object_t;
extern CFMutableDictionaryRef IOServiceMatching(const char *name);
extern io_object_t IOServiceGetMatchingService(mach_port_t mainPort, CFDictionaryRef matching);
extern kern_return_t IORegistryEntryCreateCFProperties(io_object_t entry, CFMutableDictionaryRef *properties, CFAllocatorRef allocator, uint32_t options);
extern kern_return_t IOObjectRelease(io_object_t object);

// Class rieng cua Apple (chi khai bao, khong link truc tiep)
@interface _UIStatusBar : UIView @end
@interface _UIStatusBarStringView : UILabel @end
@interface _UIStatusBarSignalView : UIView @end
@interface _UIBatteryView : UIView @end

#pragma mark - Cai dat (chia se qua notify state, app sandbox van doc duoc)

enum {
    S_ENABLED = 0, S_WEEKDAY, S_RADIUS, S_TEXT,
    S_PILL0, S_PILL1, S_PILL2, S_PILL3, S_PILL4, S_PILL5,
    S_SIGNAL, S_NET, S_BATTERY, S_BATMODE, S_BATAUTO,
    S_SPDPOS, S_SPDFMT, S_SPDCOLOR,
    S_PREF_COUNT,
    S_INFO = S_PREF_COUNT,   // dung luong | so lan sac | nhiet do | % pin chai
    S_SPEED,                 // KB/s xuong | KB/s len << 32
    S_COUNT
};

static NSString *const kKeys[S_PREF_COUNT] = {
    @"enabled", @"weekday", @"radius", @"textColor",
    @"pill0", @"pill1", @"pill2", @"pill3", @"pill4", @"pill5",
    @"signalColor", @"netColor", @"batteryColor", @"batteryMode", @"batteryAuto",
    @"speedPos", @"speedFmt", @"speedColor"
};

// batteryMode: 0 = chi hien %, 1 = icon co % ben trong
// speedPos: 0 = tat, 1 = chu nho tren gio, 2 = thay o dung luong. speedFmt: 0 = tong, 1 = xuong va len
static const uint64_t kDefaults[S_PREF_COUNT] = {
    1, 1, 4, 0xFFFFFF,
    0x1D9E75, 0xE24B4A, 0x1D9E75, 0x1D9E75, 0xE24B4A, 0x1D9E75,
    0xE24B4A, 0xE24B4A, 0x5DCAA5, 0, 0,
    1, 0, 0xF09595
};

static uint64_t gS[S_COUNT];
static int gTok[S_COUNT];
static BOOL gIsSB = NO;
static NSHashTable *gBars = nil;
static NSHashTable *gStatusBars = nil;
static char kLeftKey, kRightKey, kSpeedKey, kPctKey;

#define ON (gS[S_ENABLED] != 0)
#define INFO          gS[S_INFO]
#define INFO_VALID    ((INFO >> 52) & 1)
#define INFO_STORAGE  (unsigned)(INFO & 0xFFFF)
#define INFO_CYCLES   (unsigned)((INFO >> 16) & 0xFFFF)
#define INFO_TEMP     (((INFO >> 32) & 0xFFF) / 10.0)
#define INFO_HEALTH   (unsigned)((INFO >> 44) & 0xFF)

static void HTPNRegisterTokens(void) {
    for (int i = 0; i < S_COUNT; i++) {
        char name[64];
        snprintf(name, sizeof name, "com.htpn.htpnbar.s.%d", i);
        if (notify_register_check(name, &gTok[i]) != NOTIFY_STATUS_OK) gTok[i] = -1;
    }
}

static void HTPNReadAll(void) {
    for (int i = 0; i < S_COUNT; i++) {
        uint64_t v = 0;
        if (gTok[i] >= 0) notify_get_state(gTok[i], &v);
        if (v & kFlag) gS[i] = v & ~kFlag;
        else gS[i] = i < S_PREF_COUNT ? kDefaults[i] : 0;
    }
}

static void HTPNSet(int i, uint64_t v) {
    gS[i] = v;
    if (gTok[i] >= 0) notify_set_state(gTok[i], v | kFlag);
}

static UIColor *HTPNColor(uint64_t c) {
    return [UIColor colorWithRed:((c >> 16) & 0xFF) / 255.0 green:((c >> 8) & 0xFF) / 255.0 blue:(c & 0xFF) / 255.0 alpha:1];
}

#pragma mark - SpringBoard: doc cai dat, thu thap so lieu

static uint64_t HTPNParse(id v, uint64_t def) {
    if ([v isKindOfClass:NSString.class]) {
        NSString *s = [(NSString *)v stringByReplacingOccurrencesOfString:@"#" withString:@""];
        unsigned int x = 0;
        if (s.length == 6 && [[NSScanner scannerWithString:s] scanHexInt:&x]) return x;
        return def;
    }
    if ([v isKindOfClass:NSNumber.class]) return (uint64_t)MAX(0LL, llround([v doubleValue]));
    return def;
}

static void HTPNPublishPrefs(void) {
    CFPreferencesAppSynchronize(kDomain);
    for (int i = 0; i < S_PREF_COUNT; i++) {
        id v = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)kKeys[i], kDomain));
        HTPNSet(i, HTPNParse(v, kDefaults[i]));
    }
    notify_post(kNotifyUpdate);
}

static NSNumber *HTPNNum(NSDictionary *d, NSString *key) {
    id v = d[key];
    return [v isKindOfClass:NSNumber.class] ? v : nil;
}

static void HTPNCollect(void) {
    uint64_t storage = 0, cycles = 0, temp = 0, health = 0;

    NSDictionary *fs = [[NSFileManager defaultManager] attributesOfFileSystemForPath:@"/private/var" error:nil];
    NSNumber *freeSize = HTPNNum(fs, NSFileSystemFreeSize);
    if (freeSize) storage = MIN(0xFFFFULL, freeSize.unsignedLongLongValue / 1000000000ULL);

    io_object_t svc = IOServiceGetMatchingService(0, IOServiceMatching("AppleSmartBattery"));
    if (svc) {
        CFMutableDictionaryRef props = NULL;
        if (IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS && props) {
            NSDictionary *d = (__bridge_transfer NSDictionary *)props;
            NSNumber *c   = HTPNNum(d, @"CycleCount");
            NSNumber *t   = HTPNNum(d, @"Temperature");
            NSNumber *nom = HTPNNum(d, @"NominalChargeCapacity") ?: HTPNNum(d, @"AppleRawMaxCapacity");
            NSNumber *des = HTPNNum(d, @"DesignCapacity");
            if (c) cycles = MIN(0xFFFFULL, (uint64_t)c.unsignedIntValue);
            if (t && t.doubleValue > 0) temp = MIN(0xFFFULL, (uint64_t)llround(t.doubleValue / 10.0));
            if (nom && des && des.doubleValue > 0)
                health = MIN(100ULL, (uint64_t)llround(nom.doubleValue * 100.0 / des.doubleValue));
        }
        IOObjectRelease(svc);
    }

    uint64_t s = (storage & 0xFFFF) | ((cycles & 0xFFFF) << 16) | ((temp & 0xFFF) << 32)
               | ((health & 0xFF) << 44) | (1ULL << 52);
    if (s == gS[S_INFO]) return;          // khong doi -> khong bao cac app
    HTPNSet(S_INFO, s);
    notify_post(kNotifyUpdate);
}

static uint64_t gLastIn = 0, gLastOut = 0;
static CFAbsoluteTime gLastT = 0;

static void HTPNSpeedTick(void) {
    struct ifaddrs *list = NULL;
    if (getifaddrs(&list) != 0) return;
    uint64_t in = 0, out = 0;
    for (struct ifaddrs *i = list; i; i = i->ifa_next) {
        if (!i->ifa_addr || i->ifa_addr->sa_family != AF_LINK || !i->ifa_data) continue;
        if (!(i->ifa_flags & IFF_UP)) continue;
        if (strncmp(i->ifa_name, "en", 2) == 0 || strncmp(i->ifa_name, "pdp_ip", 6) == 0) {
            struct if_data *d = (struct if_data *)i->ifa_data;
            in += d->ifi_ibytes;
            out += d->ifi_obytes;
        }
    }
    freeifaddrs(list);

    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    uint64_t speed = 0;
    if (gLastT > 0 && now > gLastT) {
        double dt = now - gLastT;
        uint64_t dIn  = in  >= gLastIn  ? in  - gLastIn  : 0;
        uint64_t dOut = out >= gLastOut ? out - gLastOut : 0;
        uint64_t down = MIN(0x7FFFFFFFULL, (uint64_t)(dIn / dt / 1024.0));
        uint64_t up   = MIN(0x7FFFFFFFULL, (uint64_t)(dOut / dt / 1024.0));
        speed = down | (up << 32);
    }
    gLastIn = in; gLastOut = out; gLastT = now;
    if (speed == gS[S_SPEED]) return;     // mang dung yen -> khong bao
    HTPNSet(S_SPEED, speed);
    notify_post(kNotifySpeed);
}

static NSTimer *gInfoTimer = nil, *gSpeedTimer = nil;
static BOOL gScreenOff = NO;

static void HTPNStopTimers(void) {
    [gInfoTimer invalidate]; gInfoTimer = nil;
    [gSpeedTimer invalidate]; gSpeedTimer = nil;
}

static void HTPNStartTimers(void) {
    HTPNStopTimers();
    HTPNCollect();
    gInfoTimer = [NSTimer scheduledTimerWithTimeInterval:60 repeats:YES block:^(NSTimer *t) { HTPNCollect(); }];
    gInfoTimer.tolerance = 10;
    if (ON && gS[S_SPDPOS] != 0) {
        gLastT = 0;
        HTPNSpeedTick();
        gSpeedTimer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) { HTPNSpeedTick(); }];
        gSpeedTimer.tolerance = 0.3;
    }
}

#pragma mark - Tien ich hien thi

static void HTPNSetColorProp(id obj, NSString *name, UIColor *c) {
    SEL g = NSSelectorFromString(name);
    SEL s = NSSelectorFromString([NSString stringWithFormat:@"set%@%@:", [[name substringToIndex:1] uppercaseString], [name substringFromIndex:1]]);
    if (!c || ![obj respondsToSelector:g] || ![obj respondsToSelector:s]) return;
    UIColor *cur = ((id (*)(id, SEL))objc_msgSend)(obj, g);
    if ([cur isEqual:c]) return;          // tranh vong lap layout
    ((void (*)(id, SEL, id))objc_msgSend)(obj, s, c);
}

static void HTPNSetBoolProp(id obj, NSString *name, BOOL v) {
    SEL g = NSSelectorFromString(name);
    SEL s = NSSelectorFromString([NSString stringWithFormat:@"set%@%@:", [[name substringToIndex:1] uppercaseString], [name substringFromIndex:1]]);
    if (![obj respondsToSelector:g] || ![obj respondsToSelector:s]) return;
    if (((BOOL (*)(id, SEL))objc_msgSend)(obj, g) == v) return;
    ((void (*)(id, SEL, BOOL))objc_msgSend)(obj, s, v);
}

static BOOL HTPNInStatusBar(UIView *v) {
    static Class sbc = nil;
    if (!sbc) sbc = objc_getClass("_UIStatusBar");
    for (UIView *p = v.superview; p; p = p.superview)
        if ([p isKindOfClass:sbc]) return YES;
    return NO;
}

static UIView *HTPNFind(UIView *root, Class cls) {
    if (!cls) return nil;
    for (UIView *s in root.subviews) {
        if ([s isKindOfClass:cls]) return s;
        UIView *r = HTPNFind(s, cls);
        if (r) return r;
    }
    return nil;
}

static BOOL HTPNIsTime(NSString *s) {
    if (![s isKindOfClass:NSString.class]) return NO;
    NSUInteger n = s.length;
    if (n < 4 || n > 5 || [s characterAtIndex:n - 3] != ':') return NO;
    for (NSUInteger i = 0; i < n; i++) {
        unichar ch = [s characterAtIndex:i];
        if (i != n - 3 && (ch < '0' || ch > '9')) return NO;
    }
    return YES;
}

static BOOL HTPNIsNetType(NSString *s) {
    static NSSet *types = nil;
    if (!types) types = [NSSet setWithArray:@[@"5G", @"5G+", @"5GE", @"5G UW", @"5G UC", @"LTE", @"LTE+", @"4G", @"4G+", @"3G", @"2G", @"E"]];
    return [s isKindOfClass:NSString.class] && [types containsObject:s];
}

static NSString *HTPNWeekday(void) {
    NSInteger wd = [[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian] component:NSCalendarUnitWeekday fromDate:[NSDate date]];
    return wd == 1 ? @"CN" : [NSString stringWithFormat:@"Th %ld", (long)wd];
}

static NSString *HTPNFmtKB(unsigned kb) {
    return kb < 1024 ? [NSString stringWithFormat:@"%uK", kb] : [NSString stringWithFormat:@"%.1fM", kb / 1024.0];
}

static NSString *HTPNSpeedText(void) {
    unsigned down = (unsigned)(gS[S_SPEED] & 0x7FFFFFFF);
    unsigned up   = (unsigned)((gS[S_SPEED] >> 32) & 0x7FFFFFFF);
    if (gS[S_SPDFMT] == 1) return [NSString stringWithFormat:@"↓%@ ↑%@", HTPNFmtKB(down), HTPNFmtKB(up)];
    return HTPNFmtKB(down + up);
}

static UIColor *HTPNBatteryColor(void) {
    if (gS[S_BATAUTO]) {
        float lv = UIDevice.currentDevice.batteryLevel;
        if (lv >= 0 && lv <= 0.2f) return HTPNColor(0xE24B4A);
        if (lv >= 0 && lv <= 0.5f) return HTPNColor(0xEF9F27);
        return HTPNColor(0x5DCAA5);
    }
    return HTPNColor(gS[S_BATTERY]);
}

#pragma mark - O mau (pill)

@interface HTPNBarView : UIView
@property (nonatomic, assign) BOOL rightSide;
@property (nonatomic, strong) NSArray<UILabel *> *pills;
- (instancetype)initRight:(BOOL)right;
- (void)refresh;
- (void)place;
@end

@implementation HTPNBarView

- (instancetype)initRight:(BOOL)right {
    if ((self = [super initWithFrame:CGRectZero])) {
        _rightSide = right;
        self.userInteractionEnabled = NO;
        NSMutableArray *arr = [NSMutableArray array];
        for (int i = 0; i < 3; i++) {
            UILabel *l = [UILabel new];
            l.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightBold];
            l.textAlignment = NSTextAlignmentCenter;
            l.layer.masksToBounds = YES;
            [self addSubview:l];
            [arr addObject:l];
        }
        _pills = arr;
        [self refresh];
    }
    return self;
}

- (NSArray<NSString *> *)texts {
    if (self.rightSide) {
        if (!INFO_VALID) return @[@"⚡--", @"--°C", @"-- %"];
        return @[[NSString stringWithFormat:@"⚡%u", INFO_CYCLES],
                 [NSString stringWithFormat:@"%.1f°C", INFO_TEMP],
                 [NSString stringWithFormat:@"%u %%", INFO_HEALTH]];
    }
    NSDateComponents *c = [[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian]
        components:NSCalendarUnitDay | NSCalendarUnitMonth | NSCalendarUnitYear fromDate:[NSDate date]];
    int ld = 0, lm = 0;
    htpn_lunar((int)c.day, (int)c.month, (int)c.year, 7.0, &ld, &lm);
    NSString *third = gS[S_SPDPOS] == 2 ? HTPNSpeedText()
                    : (INFO_VALID ? [NSString stringWithFormat:@"%u", INFO_STORAGE] : @"--");
    return @[[NSString stringWithFormat:@"+%02ld/%02ld", (long)c.day, (long)c.month],
             [NSString stringWithFormat:@"-%02d/%02d", ld, lm],
             third];
}

- (void)refresh {
    NSArray<NSString *> *texts = [self texts];
    UIColor *textColor = HTPNColor(gS[S_TEXT]);
    CGFloat radius = MIN(7, gS[S_RADIUS]);
    int base = self.rightSide ? S_PILL3 : S_PILL0;
    CGFloat x = 0;
    for (NSUInteger i = 0; i < self.pills.count; i++) {
        UILabel *l = self.pills[i];
        l.text = texts[i];
        l.textColor = textColor;
        l.backgroundColor = HTPNColor(gS[base + i]);
        l.layer.cornerRadius = radius;
        CGFloat w = ceil([texts[i] sizeWithAttributes:@{NSFontAttributeName: l.font}].width) + 8;
        l.frame = CGRectMake(x, 0, w, 14);
        x += w + 3;
    }
    CGRect f = self.frame;
    f.size = CGSizeMake(MAX(0, x - 3), 14);
    self.frame = f;
    [self place];
}

- (void)place {
    UIView *sb = self.superview;
    if (!sb) return;
    CGRect b = sb.bounds;
    self.hidden = !ON || b.size.height < 44;
    if (self.hidden) return;
    CGFloat w = self.frame.size.width;
    CGFloat x = self.rightSide ? b.size.width - 22 - w : 22;
    self.frame = CGRectMake(x, b.size.height - 15, w, 14);
}

@end

#pragma mark - Ap dung vao status bar

static UILabel *HTPNAssocLabel(UIView *sb, void *key) {
    UILabel *l = objc_getAssociatedObject(sb, key);
    if (!l) {
        l = [UILabel new];
        l.userInteractionEnabled = NO;
        [sb addSubview:l];
        objc_setAssociatedObject(sb, key, l, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return l;
}

static void HTPNStyleBattery(UIView *bv) {
    if (!bv || !HTPNInStatusBar(bv)) return;
    if (!ON) { bv.layer.opacity = 1; return; }
    if (gS[S_BATMODE] == 0) { bv.layer.opacity = 0; return; }   // an icon, dung chu %
    bv.layer.opacity = 1;
    UIColor *c = HTPNBatteryColor();
    HTPNSetBoolProp(bv, @"showsPercentage", YES);               // % nam trong icon (iOS 16)
    HTPNSetColorProp(bv, @"fillColor", c);
    HTPNSetColorProp(bv, @"bodyColor", [c colorWithAlphaComponent:0.4]);
    HTPNSetColorProp(bv, @"pinColor", [c colorWithAlphaComponent:0.4]);
}

static void HTPNWalk(UIView *root) {
    static Class sigCls = nil, strCls = nil;
    if (!sigCls) sigCls = objc_getClass("_UIStatusBarSignalView");
    if (!strCls) strCls = objc_getClass("_UIStatusBarStringView");
    for (UIView *v in root.subviews) {
        if (sigCls && [v isKindOfClass:sigCls]) {
            UIColor *c = HTPNColor(gS[S_SIGNAL]);
            HTPNSetColorProp(v, @"activeColor", c);
            HTPNSetColorProp(v, @"inactiveColor", [c colorWithAlphaComponent:0.3]);
        } else if (strCls && [v isKindOfClass:strCls] && HTPNIsNetType(((UILabel *)v).text)) {
            UIColor *c = HTPNColor(gS[S_NET]);
            if (![((UILabel *)v).textColor isEqual:c]) ((UILabel *)v).textColor = c;
        }
        HTPNWalk(v);
    }
}

static void HTPNUpdateSpeedLabel(UIView *sb) {
    UILabel *l = HTPNAssocLabel(sb, &kSpeedKey);
    BOOL show = ON && gS[S_SPDPOS] == 1 && sb.bounds.size.height >= 44;
    l.hidden = !show;
    if (!show) return;
    l.font = [UIFont monospacedDigitSystemFontOfSize:10 weight:UIFontWeightBold];
    l.textColor = HTPNColor(gS[S_SPDCOLOR]);
    l.text = HTPNSpeedText();
    [l sizeToFit];
    CGRect f = l.frame;
    f.origin = CGPointMake(28, 1);
    l.frame = f;
}

static void HTPNUpdatePct(UIView *sb) {
    UILabel *l = HTPNAssocLabel(sb, &kPctKey);
    UIView *bv = HTPNFind(sb, objc_getClass("_UIBatteryView"));
    float lv = UIDevice.currentDevice.batteryLevel;
    if (!ON || gS[S_BATMODE] != 0 || !bv || bv.hidden || lv < 0) { l.hidden = YES; return; }
    l.hidden = NO;
    l.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightSemibold];
    l.textColor = HTPNBatteryColor();
    l.text = [NSString stringWithFormat:@"%d%%", (int)lroundf(lv * 100)];
    [l sizeToFit];
    CGRect r = [bv convertRect:bv.bounds toView:sb];
    CGSize s = l.bounds.size;
    l.frame = CGRectMake(CGRectGetMaxX(r) - s.width, CGRectGetMidY(r) - s.height / 2, s.width, s.height);
}

static void HTPNRefreshAll(void);

static void HTPNLayoutStatusBar(UIView *sb) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        UIDevice.currentDevice.batteryMonitoringEnabled = YES;
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:UIDeviceBatteryLevelDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *n) { HTPNRefreshAll(); }];
        [nc addObserverForName:UIDeviceBatteryStateDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *n) { HTPNRefreshAll(); }];
    });

    [gStatusBars addObject:sb];
    HTPNBarView *left = objc_getAssociatedObject(sb, &kLeftKey);
    HTPNBarView *right = objc_getAssociatedObject(sb, &kRightKey);
    if (!left) {
        left = [[HTPNBarView alloc] initRight:NO];
        right = [[HTPNBarView alloc] initRight:YES];
        [sb addSubview:left];
        [sb addSubview:right];
        objc_setAssociatedObject(sb, &kLeftKey, left, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(sb, &kRightKey, right, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [gBars addObject:left];
        [gBars addObject:right];
    }
    [left place];
    [right place];
    HTPNUpdateSpeedLabel(sb);
    HTPNUpdatePct(sb);
    if (ON) HTPNWalk(sb);
}

static void HTPNRefreshAll(void) {
    for (HTPNBarView *v in gBars.allObjects) [v refresh];
    for (UIView *sb in gStatusBars.allObjects) {
        HTPNStyleBattery(HTPNFind(sb, objc_getClass("_UIBatteryView")));
        HTPNLayoutStatusBar(sb);
    }
}

static void HTPNRefreshSpeed(void) {
    for (UIView *sb in gStatusBars.allObjects) HTPNUpdateSpeedLabel(sb);
    if (gS[S_SPDPOS] == 2)
        for (HTPNBarView *v in gBars.allObjects) if (!v.rightSide) [v refresh];
}

#pragma mark - Hook

%group StatusBarGroup
%hook _UIStatusBar
- (void)layoutSubviews {
    %orig;
    HTPNLayoutStatusBar((UIView *)self);
}
%end
%end

%group StringGroup
%hook _UIStatusBarStringView
- (void)setText:(NSString *)text {
    BOOL isTime = HTPNIsTime(text);
    if (ON && gS[S_WEEKDAY] && isTime) text = [NSString stringWithFormat:@"%@ %@", HTPNWeekday(), text];
    %orig(text);
    if (isTime) {
        // Qua ngay moi -> cap nhat o ngay duong/am
        static NSInteger lastDay = -1;
        NSInteger day = [[NSCalendar currentCalendar] component:NSCalendarUnitDay fromDate:[NSDate date]];
        if (day != lastDay) {
            lastDay = day;
            for (HTPNBarView *v in gBars.allObjects) if (!v.rightSide) [v refresh];
        }
    }
    if (ON && HTPNIsNetType(text)) [self setTextColor:[self textColor]];
}
- (void)setTextColor:(UIColor *)c {
    if (ON && HTPNIsNetType([self text])) c = HTPNColor(gS[S_NET]);
    %orig(c);
}
%end
%end

%group SignalGroup
%hook _UIStatusBarSignalView
- (void)setActiveColor:(UIColor *)c {
    if (ON) c = HTPNColor(gS[S_SIGNAL]);
    %orig(c);
}
- (void)setInactiveColor:(UIColor *)c {
    if (ON) c = [HTPNColor(gS[S_SIGNAL]) colorWithAlphaComponent:0.3];
    %orig(c);
}
%end
%end

%group BatteryGroup
%hook _UIBatteryView
- (void)layoutSubviews {
    %orig;
    HTPNStyleBattery((UIView *)self);
}
%end
%end

%ctor {
    @autoreleasepool {
        gIsSB = [NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"];
        gBars = [NSHashTable weakObjectsHashTable];
        gStatusBars = [NSHashTable weakObjectsHashTable];

        HTPNRegisterTokens();
        if (gIsSB) HTPNPublishPrefs();
        HTPNReadAll();

        int t1 = 0, t2 = 0;
        notify_register_dispatch(kNotifyUpdate, &t1, dispatch_get_main_queue(), ^(int t) {
            HTPNReadAll();
            HTPNRefreshAll();
        });
        notify_register_dispatch(kNotifySpeed, &t2, dispatch_get_main_queue(), ^(int t) {
            uint64_t v = 0;
            if (gTok[S_SPEED] >= 0) notify_get_state(gTok[S_SPEED], &v);
            gS[S_SPEED] = v & ~kFlag;
            HTPNRefreshSpeed();
        });

        // Chi hook class nao ton tai -> tranh safe mode
        if (objc_getClass("_UIStatusBar")) %init(StatusBarGroup);
        if (objc_getClass("_UIStatusBarStringView")) %init(StringGroup);
        if (objc_getClass("_UIStatusBarSignalView")) %init(SignalGroup);
        if (objc_getClass("_UIBatteryView")) %init(BatteryGroup);

        if (gIsSB) {
            int t3 = 0, t4 = 0;
            notify_register_dispatch(kNotifyPrefs, &t3, dispatch_get_main_queue(), ^(int t) {
                HTPNPublishPrefs();
                if (!gScreenOff) HTPNStartTimers();
            });
            // Tat man hinh -> dung moi timer; bat lai -> cap nhat ngay
            notify_register_dispatch("com.apple.springboard.hasBlankedScreen", &t4, dispatch_get_main_queue(), ^(int t) {
                uint64_t s = 0;
                notify_get_state(t, &s);
                gScreenOff = s != 0;
                if (gScreenOff) HTPNStopTimers();
                else HTPNStartTimers();
            });
            dispatch_async(dispatch_get_main_queue(), ^{ HTPNStartTimers(); });
        }
    }
}
