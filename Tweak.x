// HTPNBar 1.2 - thanh trang thai tuy chinh (iOS 15-16, rootless)

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <dlfcn.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <sys/socket.h>
#include <string.h>
#import "HTPNShared.h"

extern void htpn_lunar(int dd, int mm, int yy, double tz, int *outDay, int *outMonth);

// IOKit (khai bao tay)
typedef mach_port_t io_object_t;
extern CFMutableDictionaryRef IOServiceMatching(const char *name);
extern io_object_t IOServiceGetMatchingService(mach_port_t mainPort, CFDictionaryRef matching);
extern kern_return_t IORegistryEntryCreateCFProperties(io_object_t entry, CFMutableDictionaryRef *properties, CFAllocatorRef allocator, uint32_t options);
extern kern_return_t IOObjectRelease(io_object_t object);

@interface _UIStatusBar : UIView @end
@interface _UIStatusBarStringView : UILabel @end
@interface _UIStatusBarSignalView : UIView @end
@interface _UIBatteryView : UIView @end

static uint64_t gS[S_COUNT];
static BOOL gIsSB = NO;
static NSHashTable *gBars = nil;
static NSHashTable *gStatusBars = nil;
static char kLeftKey, kRightKey, kSpeedKey, kPctKey, kGlyphKey, kIconsKey, kIconsSigKey, kTimeKey, kShiftKey, kWeekdayKey, kSigGlyphKey, kSepKey, kSigSetKey;

#define ON (gS[S_ENABLED] != 0)
#define INFO          gS[S_INFO]
#define INFO_VALID    ((INFO >> 52) & 1)
#define INFO_STORAGE  (unsigned)(INFO & 0xFFFF)
#define INFO_CYCLES   (unsigned)((INFO >> 16) & 0xFFFF)
#define INFO_TEMP     (((INFO >> 32) & 0xFFF) / 10.0)
#define INFO_HEALTH   (unsigned)((INFO >> 44) & 0xFF)

static void HTPNReadAll(void) { for (int i = 0; i < S_COUNT; i++) gS[i] = HTPNGetState(i); }
static void HTPNSetLocal(int i, uint64_t v) { gS[i] = v; HTPNSetState(i, v); }
// Man hinh cua status bar: 0 man hinh chinh, 1 man hinh khoa, 2 trong app
static int HTPNScreenOf(UIView *v) {
    if (!gIsSB) return 2;
    for (UIView *p = v; p; p = p.superview) {
        NSString *n = NSStringFromClass(p.class);
        if ([n containsString:@"CoverSheet"] || [n containsString:@"DashBoard"]) return 1;
    }
    return 0;
}
// Thanh trang thai trong Trung tam dieu khien: bo cuc khac -> de nguyen nhu iOS
static BOOL HTPNIsCC(UIView *v) {
    if (!gIsSB || !v) return NO;
    for (UIView *p = v; p; p = p.superview) {
        NSString *n = NSStringFromClass(p.class);
        if ([n hasPrefix:@"CCUI"] || [n containsString:@"ControlCenter"]) return YES;
    }
    return NO;
}
#define SBON(sb) (ON && !HTPNIsCC(sb))

// Do lech len/xuong (buoc 0.1 diem) cua mot phan tren mot man hinh
static CGFloat HTPNOffK(int screen, int kind) {
    return (CGFloat)((long long)gS[S_OFF_FIRST + screen * OFF_COUNT + kind] - kHTPNBias) / 10.0;
}
// Do lech trai/phai (buoc 0.1 diem)
static CGFloat HTPNOffXK(int screen, int kind) {
    return (CGFloat)((long long)gS[S_OFFX_FIRST + screen * OFF_COUNT + kind] - kHTPNBias) / 10.0;
}
static CGFloat HTPNClamp(uint64_t v, CGFloat lo, CGFloat hi) { return MAX(lo, MIN(hi, (CGFloat)v)); }

static UIColor *HTPNColor(uint64_t c) {
    return [UIColor colorWithRed:((c >> 16) & 0xFF) / 255.0 green:((c >> 8) & 0xFF) / 255.0 blue:(c & 0xFF) / 255.0 alpha:1];
}

#pragma mark - Mau ket hop (gradient)

static int HTPNGradCount(int slot) {
    int i = HTPNColorIndex(slot);
    if (i < 0) return 1;
    return (int)MIN(3ULL, gS[S_GRAD0 + i] + 1);
}
static BOOL HTPNGradOn(int slot) { return HTPNGradCount(slot) >= 2; }
static NSArray<UIColor *> *HTPNGradColors(int slot) {
    int i = HTPNColorIndex(slot), n = HTPNGradCount(slot);
    UIColor *a = HTPNColor(gS[slot]);
    if (n < 2 || i < 0) return @[a, a];
    if (n == 2) return @[a, HTPNColor(gS[S_COLB0 + i])];
    return @[a, HTPNColor(gS[S_COLB0 + i]), HTPNColor(gS[S_COLC0 + i])];
}
static NSArray *HTPNCGColors(NSArray<UIColor *> *cols) {
    NSMutableArray *m = [NSMutableArray array];
    for (UIColor *c in cols) [m addObject:(id)c.CGColor];
    return m;
}

static void HTPNGradPoints(CGPoint *a, CGPoint *b) {
    switch (gS[S_GRADDIR]) {
        case 1: *a = CGPointMake(0.5, 0); *b = CGPointMake(0.5, 1); break;
        case 2: *a = CGPointMake(0, 0); *b = CGPointMake(1, 1); break;
        default: *a = CGPointMake(0, 0.5); *b = CGPointMake(1, 0.5); break;
    }
}

static void HTPNApplyGradLayer(CAGradientLayer *g, int slot) {
    g.colors = HTPNCGColors(HTPNGradColors(slot));
    CGPoint p0, p1;
    HTPNGradPoints(&p0, &p1);
    g.startPoint = p0;
    g.endPoint = p1;
}

static void HTPNDrawGradient(CGContextRef ctx, NSArray<UIColor *> *colors, CGRect r) {
    CGPoint p0, p1;
    HTPNGradPoints(&p0, &p1);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *cols = HTPNCGColors(colors);
    CGGradientRef gr = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)cols, NULL);
    CGContextDrawLinearGradient(ctx, gr,
        CGPointMake(r.origin.x + p0.x * r.size.width, r.origin.y + p0.y * r.size.height),
        CGPointMake(r.origin.x + p1.x * r.size.width, r.origin.y + p1.y * r.size.height),
        kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(gr);
    CGColorSpaceRelease(cs);
}

// Mau dung cho chu / cot song: mau don, hoac anh gradient lam "mau hoa van" (co cache de tranh vong lap layout)
static NSMutableDictionary *gPaintCache = nil;
static UIColor *HTPNPaint(int slot, CGSize size) {
    if (!HTPNGradOn(slot) || size.width < 1 || size.height < 1) return HTPNColor(gS[slot]);
    int i = HTPNColorIndex(slot);
    NSString *key = [NSString stringWithFormat:@"%d-%.0f-%.0f-%llx-%llx-%llx-%d-%llu", slot, size.width, size.height,
                     gS[slot], gS[S_COLB0 + i], gS[S_COLC0 + i], HTPNGradCount(slot), gS[S_GRADDIR]];
    if (!gPaintCache) gPaintCache = [NSMutableDictionary dictionary];
    UIColor *c = gPaintCache[key];
    if (c) return c;
    NSArray *cols = HTPNGradColors(slot);
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        HTPNDrawGradient(ctx.CGContext, cols, CGRectMake(0, 0, size.width, size.height));
    }];
    c = [UIColor colorWithPatternImage:img];
    if (gPaintCache.count > 200) [gPaintCache removeAllObjects];
    gPaintCache[key] = c;
    return c;
}

#pragma mark - Phong chu

static UIFontWeight HTPNWeight(uint64_t idx) {
    static const CGFloat w[9] = {-0.8, -0.6, -0.4, 0.0, 0.23, 0.3, 0.4, 0.56, 0.62};   // UltraLight .. Black
    return w[MIN(8ULL, idx)];
}

// 25 phong; do dam chon rieng (cac phong khong co du do dam se lay muc gan nhat)
static UIFont *HTPNFont(uint64_t kind, CGFloat size, uint64_t weightIdx) {
    UIFontWeight w = HTPNWeight(weightIdx);
    UIFont *base = [UIFont monospacedDigitSystemFontOfSize:size weight:w];
    switch (kind) {
        case 0: return base;
        case 1: case 3: {
            UIFontDescriptor *d = [base.fontDescriptor fontDescriptorWithDesign:kind == 1 ? UIFontDescriptorSystemDesignRounded : UIFontDescriptorSystemDesignSerif];
            return d ? [UIFont fontWithDescriptor:d size:size] : base;
        }
        case 2: return [UIFont monospacedSystemFontOfSize:size weight:w];
        default: break;
    }
    static NSArray *families = nil;
    if (!families) families = @[@"", @"", @"", @"", @"Avenir Next", @"Futura", @"Chalkboard SE", @"Menlo", @"Georgia", @"Marker Felt",
                                @"Helvetica Neue", @"Arial Rounded MT Bold", @"Gill Sans", @"Optima", @"Didot", @"Baskerville",
                                @"Noteworthy", @"Copperplate", @"American Typewriter", @"Courier New", @"Trebuchet MS", @"Verdana",
                                @"Snell Roundhand", @"Bradley Hand", @"Rockwell"];
    if (kind >= families.count) return base;
    UIFontDescriptor *d = [UIFontDescriptor fontDescriptorWithFontAttributes:@{
        UIFontDescriptorFamilyAttribute: families[kind],
        UIFontDescriptorTraitsAttribute: @{UIFontWeightTrait: @(w)}}];
    UIFont *f = [UIFont fontWithDescriptor:d size:size];
    if (![f.familyName isEqualToString:families[kind]]) return base;   // may khong co phong nay
    return f;
}

#pragma mark - SpringBoard: thu thap so lieu

static NSNumber *HTPNNum(NSDictionary *d, NSString *key) {
    id v = d[key];
    return [v isKindOfClass:NSNumber.class] ? v : nil;
}

static CFAbsoluteTime gLastStorageScan = 0;
static uint64_t gStorageGB = 0;

static void HTPNCollect(void) {
    uint64_t storage = 0, cycles = 0, temp = 0, health = 0;
    // Dung luong: chi quet lai sau so phut da chon (1-240)
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    double every = MAX(1, MIN(240, (double)gS[S_STORAGEMIN])) * 60.0;
    if (gLastStorageScan == 0 || now - gLastStorageScan >= every - 5) {
        NSDictionary *fs = [[NSFileManager defaultManager] attributesOfFileSystemForPath:@"/private/var" error:nil];
        NSNumber *freeSize = HTPNNum(fs, NSFileSystemFreeSize);
        if (freeSize) gStorageGB = MIN(0xFFFFULL, freeSize.unsignedLongLongValue / 1000000000ULL);
        gLastStorageScan = now;
    }
    storage = gStorageGB;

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
    if (s == gS[S_INFO]) return;
    HTPNSetLocal(S_INFO, s);
    notify_post(kHTPNNotifyUpdate);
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
    if (speed == gS[S_SPEED]) return;
    HTPNSetLocal(S_SPEED, speed);
    notify_post(kHTPNNotifySpeed);
}

static id HTPNGet(id obj, NSString *key) {
    if (!obj) return nil;
    SEL s = NSSelectorFromString(key);
    if (![obj respondsToSelector:s]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(obj, s);
}

static BOOL HTPNGetBool(id obj, NSString *key) {
    if (!obj) return NO;
    SEL s = NSSelectorFromString(key);
    if (![obj respondsToSelector:s]) return NO;
    return ((BOOL (*)(id, SEL))objc_msgSend)(obj, s);
}

static BOOL HTPNEntryOn(id data, NSString *key) {
    id e = HTPNGet(data, key);
    if (!e) return NO;
    if ([e respondsToSelector:@selector(isEnabled)]) return ((BOOL (*)(id, SEL))objc_msgSend)(e, @selector(isEnabled));
    return YES;
}

static void HTPNCollectIcons(void) {
    id data = nil;
    for (UIView *sb in gStatusBars.allObjects) {
        data = HTPNGet(sb, @"currentData") ?: HTPNGet(sb, @"currentAggregatedData");
        if (data) break;
    }
    static dispatch_once_t once;
    dispatch_once(&once, ^{ dlopen("/System/Library/PrivateFrameworks/BluetoothManager.framework/BluetoothManager", RTLD_LAZY); });

    uint64_t m = 0;
    id rot = HTPNGet((id)objc_getClass("SBOrientationLockManager"), @"sharedInstance");
    if (HTPNGetBool(rot, @"isUserLocked") || HTPNEntryOn(data, @"rotationLockEntry")) m |= 1 << 0;
    id bt = HTPNGet((id)objc_getClass("BluetoothManager"), @"sharedInstance");
    if (HTPNGetBool(bt, @"enabled") || HTPNEntryOn(data, @"bluetoothEntry")) m |= 1 << 1;
    if (HTPNEntryOn(data, @"locationEntry")) m |= 1 << 2;
    if (HTPNEntryOn(data, @"alarmEntry")) m |= 1 << 3;
    if (HTPNEntryOn(data, @"quietModeEntry") || HTPNEntryOn(data, @"doNotDisturbEntry") || HTPNEntryOn(data, @"focusEntry")) m |= 1 << 4;
    id air = HTPNGet((id)objc_getClass("SBAirplaneModeController"), @"sharedInstance");
    if (HTPNGetBool(air, @"isInAirplaneMode") || HTPNEntryOn(data, @"airplaneModeEntry")) m |= 1 << 5;
    if (HTPNEntryOn(data, @"vpnEntry")) m |= 1 << 6;
    if (NSProcessInfo.processInfo.lowPowerModeEnabled) m |= 1 << 7;

    if (m == gS[S_ICONSTATE]) return;
    HTPNSetLocal(S_ICONSTATE, m);
    notify_post(kHTPNNotifyUpdate);
}

static NSTimer *gInfoTimer = nil, *gSpeedTimer = nil, *gIconTimer = nil;
static BOOL gScreenOff = NO;

static void HTPNStopTimers(void) {
    [gInfoTimer invalidate]; gInfoTimer = nil;
    [gSpeedTimer invalidate]; gSpeedTimer = nil;
    [gIconTimer invalidate]; gIconTimer = nil;
}

static void HTPNStartTimers(void) {
    HTPNStopTimers();
    HTPNCollect();
    gInfoTimer = [NSTimer scheduledTimerWithTimeInterval:60 repeats:YES block:^(NSTimer *t) { HTPNCollect(); }];
    gInfoTimer.tolerance = 10;
    if (!ON) return;
    if (gS[S_SPDPOS] != 0) {
        gLastT = 0;
        HTPNSpeedTick();
        gSpeedTimer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) { HTPNSpeedTick(); }];
        gSpeedTimer.tolerance = 0.3;
    }
    if (gS[S_ICONS_ON]) {
        HTPNCollectIcons();
        gIconTimer = [NSTimer scheduledTimerWithTimeInterval:2 repeats:YES block:^(NSTimer *t) { HTPNCollectIcons(); }];
        gIconTimer.tolerance = 0.5;
    }
}

#pragma mark - Tien ich

static void HTPNSetColorProp(id obj, NSString *name, UIColor *c) {
    SEL g = NSSelectorFromString(name);
    SEL s = NSSelectorFromString([NSString stringWithFormat:@"set%@%@:", [[name substringToIndex:1] uppercaseString], [name substringFromIndex:1]]);
    if (!c || ![obj respondsToSelector:g] || ![obj respondsToSelector:s]) return;
    UIColor *cur = ((id (*)(id, SEL))objc_msgSend)(obj, g);
    if ([cur isEqual:c]) return;
    ((void (*)(id, SEL, id))objc_msgSend)(obj, s, c);
}

static void HTPNSetBoolProp(id obj, NSString *name, BOOL v) {
    SEL g = NSSelectorFromString(name);
    SEL s = NSSelectorFromString([NSString stringWithFormat:@"set%@%@:", [[name substringToIndex:1] uppercaseString], [name substringFromIndex:1]]);
    if (![obj respondsToSelector:g] || ![obj respondsToSelector:s]) return;
    if (((BOOL (*)(id, SEL))objc_msgSend)(obj, g) == v) return;
    ((void (*)(id, SEL, BOOL))objc_msgSend)(obj, s, v);
}

static void HTPNShift(UIView *v, CGFloat dx, CGFloat dy) {
    CGAffineTransform t = CGAffineTransformMakeTranslation(dx, dy);
    if (!CGAffineTransformEqualToTransform(v.transform, t)) v.transform = t;
}

static BOOL HTPNInStatusBar(UIView *v) {
    static Class sbc = nil;
    if (!sbc) sbc = objc_getClass("_UIStatusBar");
    for (UIView *p = v.superview; p; p = p.superview)
        if ([p isKindOfClass:sbc]) return YES;
    return NO;
}

static void HTPNFindAll(UIView *root, Class cls, NSMutableArray *out) {
    if (!cls) return;
    for (UIView *s in root.subviews) {
        if ([s isKindOfClass:cls]) [out addObject:s];
        HTPNFindAll(s, cls, out);
    }
}

// Icon pin dang thuc su hien (co the co nhieu ban trong status bar)
static UIView *HTPNMainBattery(UIView *sb) {
    NSMutableArray *all = [NSMutableArray array];
    HTPNFindAll(sb, objc_getClass("_UIBatteryView"), all);
    UIView *best = nil;
    for (UIView *v in all) {
        if (v.hidden || !v.window || v.bounds.size.width < 1) continue;
        if (!best || v.bounds.size.width > best.bounds.size.width) best = v;
    }
    return best;
}

static UIView *HTPNFindTime(UIView *root) {
    for (UIView *s in root.subviews) {
        if (objc_getAssociatedObject(s, &kTimeKey)) return s;
        UIView *r = HTPNFindTime(s);
        if (r) return r;
    }
    return nil;
}

#define HTPN_TIME_CUSTOM (gS[S_TIMEFONT] != 0 || gS[S_TIMEWEIGHT] != 5 || gS[S_TIMESIZE] != 0)
#define HTPN_TIME_PT(orig) (gS[S_TIMESIZE] > 0 ? MIN(40, (CGFloat)gS[S_TIMESIZE]) : (orig))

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

// Mau vach chua co song theo cai dat: trang mo / mo theo mau / an
static UIColor *HTPNOffBar(UIColor *own) {
    CGFloat a = MAX(0.1, MIN(0.6, gS[S_OFFALPHA] / 100.0));
    switch (gS[S_OFFMODE]) {
        case 1: return [own colorWithAlphaComponent:a];
        case 2: return UIColor.clearColor;
        default: return [UIColor colorWithWhite:1 alpha:a];
    }
}

// Chu toc do co mau rieng cho xuong / len (chi khi kieu "xuong va len")
static NSAttributedString *HTPNSpeedAttr(UIFont *font, UIColor *base) {
    NSString *t = HTPNSpeedText();
    NSMutableAttributedString *a = [[NSMutableAttributedString alloc] initWithString:t
        attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: base}];
    if (gS[S_SPDSPLIT] && gS[S_SPDFMT] == 1) {
        NSRange up = [t rangeOfString:@"\u2191"];
        if (up.location != NSNotFound) {
            [a addAttribute:NSForegroundColorAttributeName value:HTPNColor(gS[S_SPDDOWN]) range:NSMakeRange(0, up.location)];
            [a addAttribute:NSForegroundColorAttributeName value:HTPNColor(gS[S_SPDUP]) range:NSMakeRange(up.location, t.length - up.location)];
        }
    }
    return a;
}

static UIColor *HTPNBatteryColor(void) {
    if (gS[S_BATAUTO]) {
        float lv = UIDevice.currentDevice.batteryLevel;
        if (lv >= 0 && lv <= 0.2f) return HTPNColor(gS[S_BATLOW]);
        if (lv >= 0 && lv <= 0.5f) return HTPNColor(gS[S_BATMID]);
        return HTPNColor(gS[S_BATHIGH]);
    }
    return HTPNColor(gS[S_BATTERY]);
}

#pragma mark - O mau (pill)

@interface HTPNPill : UIView
@property (nonatomic, strong) UILabel *label;
@end

@implementation HTPNPill
+ (Class)layerClass { return CAGradientLayer.class; }
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        self.layer.masksToBounds = YES;
        _label = [UILabel new];
        _label.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_label];
    }
    return self;
}
@end

@interface HTPNBarView : UIView
@property (nonatomic, assign) BOOL rightSide;
@property (nonatomic, assign) CGFloat pillHeight;
@property (nonatomic, strong) NSArray<HTPNPill *> *pills;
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
            HTPNPill *p = [[HTPNPill alloc] initWithFrame:CGRectZero];
            [self addSubview:p];
            [arr addObject:p];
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
    NSString *third;
    if (gS[S_SPDPOS] == 2) third = HTPNSpeedText();
    else if (INFO_VALID) third = [NSString stringWithFormat:@"%u%@", INFO_STORAGE, gS[S_STORAGEGB] ? @"GB" : @""];
    else third = @"--";
    return @[[NSString stringWithFormat:@"+%02ld/%02ld", (long)c.day, (long)c.month],
             [NSString stringWithFormat:@"-%02d/%02d", ld, lm],
             third];
}

- (void)refresh {
    NSArray<NSString *> *texts = [self texts];
    CGFloat fs = HTPNClamp(gS[S_FONTSIZE], 7, 16);
    CGFloat h = HTPNClamp(gS[S_HEIGHT], 10, 24);
    CGFloat pad = HTPNClamp(gS[S_PADX], 0, 12);
    CGFloat gap = HTPNClamp(gS[S_GAP], 0, 10);
    CGFloat bw = HTPNClamp(gS[S_BORDERW], 0, 3);
    UIFont *font = HTPNFont(gS[S_PILLFONT], fs, gS[S_PILLWEIGHT]);
    CGColorRef border = HTPNColor(gS[S_BORDERC]).CGColor;
    int base = self.rightSide ? S_PILL3 : S_PILL0;
    int scr = HTPNScreenOf(self.superview);
    // Chieu cao hang = o cao nhat; o thap hon canh giua theo chieu doc
    CGFloat rowH = h;
    for (NSUInteger i = 0; i < self.pills.count; i++) {
        uint64_t ch = gS[S_PILLH0 + (self.rightSide ? 3 : 0) + i];
        if (ch > 0) rowH = MAX(rowH, MIN(30, (CGFloat)ch));
    }
    CGFloat x = 0;
    for (NSUInteger i = 0; i < self.pills.count; i++) {
        HTPNPill *p = self.pills[i];
        int idx = (self.rightSide ? 3 : 0) + (int)i;
        uint64_t cw = gS[S_PILLW0 + idx], ch = gS[S_PILLH0 + idx];
        CGFloat ph = ch > 0 ? MAX(6, MIN(30, (CGFloat)ch)) : h;
        UILabel *l = p.label;
        l.text = texts[i];
        l.font = font;
        BOOL speedCell = !self.rightSide && i == 2 && gS[S_SPDPOS] == 2;
        if (speedCell) {
            CAGradientLayer *gl = (CAGradientLayer *)p.layer;
            gl.colors = @[(id)HTPNColor(gS[S_SPEEDPILL]).CGColor, (id)HTPNColor(gS[S_SPEEDPILL]).CGColor];
        } else {
            HTPNApplyGradLayer((CAGradientLayer *)p.layer, base + (int)i);
        }
        p.layer.cornerRadius = MIN(ph / 2, (CGFloat)gS[S_RADIUS]);
        p.layer.borderWidth = bw;
        p.layer.borderColor = border;
        CGFloat w = cw > 0 ? MIN(120, (CGFloat)cw) : ceil([texts[i] sizeWithAttributes:@{NSFontAttributeName: font}].width) + pad * 2;
        l.adjustsFontSizeToFitWidth = YES;
        l.minimumScaleFactor = 0.5;
        int kind = OFF_PILL0 + (self.rightSide ? 3 : 0) + (int)i;
        p.frame = CGRectMake(x + HTPNOffXK(scr, kind), (rowH - ph) / 2 + HTPNOffK(scr, kind), w, ph);
        l.frame = p.bounds;
        if (speedCell) l.attributedText = HTPNSpeedAttr(font, HTPNColor(gS[S_SPDPILLTEXT]));
        else if (!self.rightSide && i == 2) l.textColor = HTPNColor(gS[S_STORAGETEXT]);
        else l.textColor = HTPNPaint(S_TEXT, l.bounds.size);
        x += w + gap;
    }
    self.pillHeight = rowH;
    CGRect f = self.frame;
    f.size = CGSizeMake(MAX(0, x - gap), rowH);
    self.frame = f;
    [self place];
}

- (void)place {
    UIView *sb = self.superview;
    if (!sb) return;
    CGRect b = sb.bounds;
    self.hidden = !SBON(sb) || b.size.height < 44;
    if (self.hidden) return;
    CGFloat w = self.frame.size.width;
    CGFloat h = self.pillHeight > 0 ? self.pillHeight : 14;
    CGFloat margin = HTPNClamp(gS[S_MARGIN], 0, 60);
    CGFloat x = self.rightSide ? b.size.width - margin - w : margin;
    CGFloat y = b.size.height - h - 1;
    self.frame = CGRectMake(x, y, w, h);
}

@end

#pragma mark - Icon pin tu ve

// style: 2 ngang vien, 3 ngang % trong, 4 doc vien, 5 doc manh, 6 vong tron
@interface HTPNBatteryGlyph : UIView
@property (nonatomic, assign) NSInteger style;
@property (nonatomic, assign) CGFloat level;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, strong) UIColor *borderColor;
@property (nonatomic, strong) NSArray<UIColor *> *gradColors;
@property (nonatomic, assign) BOOL grad;
@property (nonatomic, strong) UIColor *textColor;
@property (nonatomic, strong) UIFont *font;
+ (CGSize)sizeForStyle:(NSInteger)style;
@end

@implementation HTPNBatteryGlyph

// 2..16: kieu icon pin tu ve
+ (CGSize)sizeForStyle:(NSInteger)style {
    switch (style) {
        case 2:  return CGSizeMake(25, 12);   // ngang vien
        case 3:  return CGSizeMake(31, 14);   // ngang % trong
        case 4:  return CGSizeMake(9, 15);    // doc vien
        case 5:  return CGSizeMake(6, 15);    // doc manh
        case 6:  return CGSizeMake(17, 17);   // vong tron % trong
        case 7:  return CGSizeMake(24, 11);   // ngang bo tron dac
        case 8:  return CGSizeMake(28, 12);   // ngang 5 vach
        case 9:  return CGSizeMake(31, 10);   // ngang 10 vach nho
        case 10: return CGSizeMake(11, 16);   // doc 4 vach
        case 11: return CGSizeMake(14, 14);   // vong tron manh
        case 12: return CGSizeMake(22, 13);   // nua vong (dong ho)
        case 13: return CGSizeMake(13, 13);   // cham tron day dan
        case 14: return CGSizeMake(26, 5);    // thanh manh
        case 15: return CGSizeMake(15, 14);   // trai tim
        case 16: return CGSizeMake(11, 16);   // tia set
        default: return CGSizeZero;
    }
}

- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.opaque = NO;
        self.backgroundColor = UIColor.clearColor;
        self.userInteractionEnabled = NO;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)drawText:(NSString *)t inRect:(CGRect)r size:(CGFloat)size {
    UIFont *f = self.font ? [self.font fontWithSize:size] : [UIFont boldSystemFontOfSize:size];
    NSDictionary *a = @{NSFontAttributeName: f, NSForegroundColorAttributeName: self.textColor ?: UIColor.whiteColor};
    CGSize s = [t sizeWithAttributes:a];
    [t drawAtPoint:CGPointMake(CGRectGetMidX(r) - s.width / 2, CGRectGetMidY(r) - s.height / 2) withAttributes:a];
}

// To mau hinh: mau don, hoac 2-3 mau ket hop cat theo hinh
- (void)paint:(UIBezierPath *)p stroke:(BOOL)stroke {
    UIColor *c = self.color ?: UIColor.whiteColor;
    if (!self.grad || self.gradColors.count < 2) {
        if (stroke) { [c setStroke]; [p stroke]; } else { [c setFill]; [p fill]; }
        return;
    }
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSaveGState(ctx);
    if (stroke) {
        CGContextAddPath(ctx, p.CGPath);
        CGContextSetLineWidth(ctx, p.lineWidth);
        CGContextSetLineCap(ctx, (CGLineCap)p.lineCapStyle);
        CGContextReplacePathWithStrokedPath(ctx);
        CGContextClip(ctx);
    } else {
        [p addClip];
    }
    HTPNDrawGradient(ctx, self.gradColors, self.bounds);
    CGContextRestoreGState(ctx);
}

// Vien pin (net vien, dau pin) va phan chua day (mo)
- (UIColor *)edge { return self.borderColor ?: [(self.color ?: UIColor.whiteColor) colorWithAlphaComponent:0.45]; }
- (UIColor *)dim { return [(self.borderColor ?: self.color ?: UIColor.whiteColor) colorWithAlphaComponent:0.3]; }

// Hinh nen mo + phan day theo muc pin (ngang: trai->phai, doc: duoi->tren)
- (void)fillShape:(UIBezierPath *)shape level:(CGFloat)lv vertical:(BOOL)vertical {
    [[self dim] setFill];
    [shape fill];
    CGRect b = shape.bounds, part = b;
    if (vertical) { part.size.height = b.size.height * lv; part.origin.y = CGRectGetMaxY(b) - part.size.height; }
    else part.size.width = b.size.width * lv;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSaveGState(ctx);
    [shape addClip];
    [self paint:[UIBezierPath bezierPathWithRect:part] stroke:NO];
    CGContextRestoreGState(ctx);
}

- (void)segments:(NSInteger)n inRect:(CGRect)r level:(CGFloat)lv vertical:(BOOL)vertical {
    CGFloat gap = 1.5;
    NSInteger on = lv <= 0 ? 0 : (NSInteger)ceil(lv * n);
    for (NSInteger i = 0; i < n; i++) {
        CGRect seg;
        if (vertical) {
            CGFloat h = (r.size.height - gap * (n - 1)) / n;
            seg = CGRectMake(r.origin.x, CGRectGetMaxY(r) - (i + 1) * h - i * gap, r.size.width, h);
        } else {
            CGFloat w = (r.size.width - gap * (n - 1)) / n;
            seg = CGRectMake(r.origin.x + i * (w + gap), r.origin.y, w, r.size.height);
        }
        UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:seg cornerRadius:1];
        if (i < on) [self paint:p stroke:NO];
        else { [[self dim] setFill]; [p fill]; }
    }
}

- (void)arcFrom:(CGFloat)a0 sweep:(CGFloat)sweep center:(CGPoint)c radius:(CGFloat)r width:(CGFloat)lw level:(CGFloat)lv {
    UIBezierPath *track = [UIBezierPath bezierPathWithArcCenter:c radius:r startAngle:a0 endAngle:a0 + sweep clockwise:YES];
    track.lineWidth = lw;
    track.lineCapStyle = kCGLineCapRound;
    [[self dim] setStroke];
    [track stroke];
    if (lv <= 0) return;
    UIBezierPath *arc = [UIBezierPath bezierPathWithArcCenter:c radius:r startAngle:a0 endAngle:a0 + sweep * lv clockwise:YES];
    arc.lineWidth = lw;
    arc.lineCapStyle = kCGLineCapRound;
    [self paint:arc stroke:YES];
}

- (void)drawRect:(CGRect)rect {
    UIColor *dim = [self edge];
    CGFloat lv = MAX(0, MIN(1, self.level));
    CGRect b = self.bounds;
    CGFloat w = b.size.width, h = b.size.height;
    NSString *pct = [NSString stringWithFormat:@"%d", (int)lround(lv * 100)];
    switch (self.style) {
        case 2: case 3: case 7: case 8: case 9: {
            CGRect body = CGRectMake(0.5, 0.5, w - 3.5, h - 1);
            [dim setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(w - 2.5, h / 2 - 2, 2, 4) cornerRadius:1] fill];
            if (self.style == 2) {
                UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:body cornerRadius:3];
                p.lineWidth = 1;
                [dim setStroke];
                [p stroke];
                CGRect in = CGRectInset(body, 2, 2);
                in.size.width *= lv;
                [self paint:[UIBezierPath bezierPathWithRoundedRect:in cornerRadius:1.5] stroke:NO];
            } else if (self.style == 3) {
                [self fillShape:[UIBezierPath bezierPathWithRoundedRect:body cornerRadius:4] level:lv vertical:NO];
                [self drawText:pct inRect:body size:h - 4];
            } else if (self.style == 7) {
                [self fillShape:[UIBezierPath bezierPathWithRoundedRect:body cornerRadius:body.size.height / 2] level:lv vertical:NO];
            } else {
                UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:body cornerRadius:3];
                p.lineWidth = 1;
                [dim setStroke];
                [p stroke];
                [self segments:self.style == 8 ? 5 : 10 inRect:CGRectInset(body, 2, 2) level:lv vertical:NO];
            }
            break;
        }
        case 4: case 5: case 10: {
            [dim setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(w * 0.25, 0, w * 0.5, 1.5) cornerRadius:0.75] fill];
            CGRect body = CGRectMake(0.5, 2, w - 1, h - 2.5);
            UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:body cornerRadius:self.style == 5 ? 1.5 : 2];
            p.lineWidth = 1;
            [dim setStroke];
            [p stroke];
            if (self.style == 10) {
                [self segments:4 inRect:CGRectInset(body, 1.5, 1.5) level:lv vertical:YES];
            } else {
                CGRect in = CGRectInset(body, self.style == 4 ? 1.5 : 1, 1.5);
                CGFloat fh = in.size.height * lv;
                in.origin.y += in.size.height - fh;
                in.size.height = fh;
                [self paint:[UIBezierPath bezierPathWithRoundedRect:in cornerRadius:1] stroke:NO];
            }
            break;
        }
        case 6:
            [self arcFrom:-M_PI_2 sweep:2 * M_PI center:CGPointMake(w / 2, h / 2) radius:MIN(w, h) / 2 - 1.5 width:2 level:lv];
            [self drawText:pct inRect:b size:lv >= 1 ? 6 : 7];
            break;
        case 11:
            [self arcFrom:-M_PI_2 sweep:2 * M_PI center:CGPointMake(w / 2, h / 2) radius:MIN(w, h) / 2 - 1 width:1.5 level:lv];
            break;
        case 12:
            [self arcFrom:M_PI sweep:M_PI center:CGPointMake(w / 2, h - 1.5) radius:MIN(w / 2, h) - 2 width:2.5 level:lv];
            break;
        case 13:
            [self fillShape:[UIBezierPath bezierPathWithOvalInRect:CGRectInset(b, 0.5, 0.5)] level:lv vertical:YES];
            break;
        case 14:
            [self fillShape:[UIBezierPath bezierPathWithRoundedRect:b cornerRadius:h / 2] level:lv vertical:NO];
            break;
        case 15: {
            UIBezierPath *p = [UIBezierPath bezierPath];
            [p moveToPoint:CGPointMake(w / 2, h)];
            [p addCurveToPoint:CGPointMake(0, h * 0.3) controlPoint1:CGPointMake(w * 0.1, h * 0.75) controlPoint2:CGPointMake(0, h * 0.5)];
            [p addArcWithCenter:CGPointMake(w * 0.25, h * 0.28) radius:w * 0.25 startAngle:M_PI endAngle:0 clockwise:YES];
            [p addArcWithCenter:CGPointMake(w * 0.75, h * 0.28) radius:w * 0.25 startAngle:M_PI endAngle:0 clockwise:YES];
            [p addCurveToPoint:CGPointMake(w / 2, h) controlPoint1:CGPointMake(w, h * 0.5) controlPoint2:CGPointMake(w * 0.9, h * 0.75)];
            [p closePath];
            [self fillShape:p level:lv vertical:YES];
            break;
        }
        case 16: {
            CGFloat pts[][2] = {{0.62, 0}, {0.08, 0.56}, {0.45, 0.56}, {0.35, 1}, {0.92, 0.42}, {0.55, 0.42}, {0.72, 0}};
            UIBezierPath *p = [UIBezierPath bezierPath];
            for (int i = 0; i < 7; i++) {
                CGPoint pt = CGPointMake(pts[i][0] * w, pts[i][1] * h);
                if (i == 0) [p moveToPoint:pt]; else [p addLineToPoint:pt];
            }
            [p closePath];
            [self fillShape:p level:lv vertical:YES];
            break;
        }
        default: break;
    }
}

@end

#pragma mark - Cot song / Wi-Fi tu ve: moi vach mot mau

@interface HTPNSignalGlyph : UIView
@property (nonatomic, assign) BOOL wifi;
@property (nonatomic, assign) NSInteger bars;
@property (nonatomic, assign) NSInteger active;
@property (nonatomic, strong) NSArray<UIColor *> *colors;
@end

@implementation HTPNSignalGlyph

- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.opaque = NO;
        self.backgroundColor = UIColor.clearColor;
        self.userInteractionEnabled = NO;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (UIColor *)colorAt:(NSInteger)i on:(BOOL)on {
    UIColor *c = i < (NSInteger)self.colors.count ? self.colors[i] : UIColor.whiteColor;
    return on ? c : HTPNOffBar(c);
}

- (void)drawRect:(CGRect)rect {
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    if (!self.wifi) {
        NSInteger n = MAX(1, MIN(4, self.bars));
        CGFloat gap = 1.5, bw = (w - gap * (n - 1)) / n;
        for (NSInteger i = 0; i < n; i++) {
            CGFloat bh = h * (0.35 + 0.65 * i / MAX(1, n - 1));
            UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(i * (bw + gap), h - bh, bw, bh) cornerRadius:MIN(1.2, bw / 2)];
            [[self colorAt:i on:i < self.active] setFill];
            [p fill];
        }
        return;
    }
    // Wi-Fi: 3 vong quat; vong trong cung la hinh quat
    NSInteger n = MAX(1, MIN(3, self.bars));
    CGPoint c = CGPointMake(w / 2, h - 0.5);
    CGFloat R = MIN(h - 0.5, w / 1.42), a0 = -M_PI * 0.75, a1 = -M_PI * 0.25;
    CGFloat band = R / (n * 1.0 + (n - 1) * 0.35), gap = band * 0.35;
    for (NSInteger i = 0; i < n; i++) {
        CGFloat r0 = i * (band + gap), r1 = r0 + band;
        UIBezierPath *p = [UIBezierPath bezierPath];
        if (i == 0) {
            [p moveToPoint:c];
            [p addArcWithCenter:c radius:r1 startAngle:a0 endAngle:a1 clockwise:YES];
        } else {
            [p addArcWithCenter:c radius:r1 startAngle:a0 endAngle:a1 clockwise:YES];
            [p addArcWithCenter:c radius:r0 startAngle:a1 endAngle:a0 clockwise:NO];
        }
        [p closePath];
        [[self colorAt:i on:i < self.active] setFill];
        [p fill];
    }
}

@end

#pragma mark - Icon trang thai

static UIImage *HTPNBluetoothImage(CGFloat h) {
    CGFloat w = h * 0.62;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, h)];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGFloat lw = MAX(1, h * 0.12);
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = lw;
        p.lineCapStyle = kCGLineCapRound;
        p.lineJoinStyle = kCGLineJoinRound;
        CGFloat x0 = lw, x1 = w - lw, xm = w / 2;
        [p moveToPoint:CGPointMake(x0, h * 0.28)];
        [p addLineToPoint:CGPointMake(x1, h * 0.70)];
        [p addLineToPoint:CGPointMake(xm, h - lw)];
        [p addLineToPoint:CGPointMake(xm, lw)];
        [p addLineToPoint:CGPointMake(x1, h * 0.30)];
        [p addLineToPoint:CGPointMake(x0, h * 0.72)];
        [UIColor.blackColor setStroke];
        [p stroke];
    }];
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

static UIImage *HTPNIconImage(int bit, CGFloat size) {
    if (bit == 1) return HTPNBluetoothImage(size);
    static NSArray *names = nil;
    if (!names) names = @[@"lock.rotation", @"", @"location.fill", @"alarm.fill", @"moon.fill", @"airplane", @"lock.shield.fill", @"bolt.fill"];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightSemibold];
    UIImage *sym = [UIImage systemImageNamed:names[bit] withConfiguration:cfg];
    if (!sym) return nil;
    // Ve ra anh bitmap de dung lam mat na (anh SF Symbol co the khong co CGImage)
    UIImage *black = [sym imageWithTintColor:UIColor.blackColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:sym.size];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [black drawInRect:CGRectMake(0, 0, sym.size.width, sym.size.height)];
    }];
}

static void HTPNUpdateIcons(UIView *sb) {
    UIView *box = objc_getAssociatedObject(sb, &kIconsKey);
    if (!box) {
        box = [UIView new];
        box.userInteractionEnabled = NO;
        [sb addSubview:box];
        objc_setAssociatedObject(sb, &kIconsKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    BOOL show = SBON(sb) && gS[S_ICONS_ON] && sb.bounds.size.height >= 44;
    box.hidden = !show;
    if (!show) return;

    CGFloat size = HTPNClamp(gS[S_ICONSIZE], 6, 16);
    uint64_t mask = 0;
    for (int bit = 0; bit < 8; bit++)
        if (((gS[S_ICONSTATE] >> bit) & 1) && gS[S_IC_ROT + bit]) mask |= 1ULL << bit;
    NSMutableString *sig = [NSMutableString stringWithFormat:@"%llx-%llx-%llx-%llx-%llu-%llu-%g-%llu", mask, gS[S_ICONCOLOR], gS[S_COLB11],
                     gS[S_COLC11], gS[S_GRAD11], gS[S_GRADDIR], size, gS[S_ICSPLIT]];
    for (int i = 0; i < 8; i++) [sig appendFormat:@"-%llx", gS[S_ICC0 + i]];
    if (![objc_getAssociatedObject(sb, &kIconsSigKey) isEqual:sig]) {
        objc_setAssociatedObject(sb, &kIconsSigKey, sig, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        for (UIView *v in box.subviews.copy) [v removeFromSuperview];
        CGFloat x = 0, h = size + 1;
        for (int bit = 0; bit < 8; bit++) {
            if (!((mask >> bit) & 1)) continue;
            UIImage *img = HTPNIconImage(bit, size);
            if (!img) continue;
            CGFloat w = img.size.height > 0 ? img.size.width * h / img.size.height : h;
            UIView *iv = [[UIView alloc] initWithFrame:CGRectMake(x, 0, w, h)];
            CAGradientLayer *gl = [CAGradientLayer layer];
            gl.frame = iv.bounds;
            if (gS[S_ICSPLIT]) {
                CGColorRef one = HTPNColor(gS[S_ICC0 + bit]).CGColor;
                gl.colors = @[(__bridge id)one, (__bridge id)one];
            } else {
                HTPNApplyGradLayer(gl, S_ICONCOLOR);
            }
            CALayer *m = [CALayer layer];
            m.frame = gl.bounds;
            m.contents = (id)img.CGImage;
            m.contentsGravity = kCAGravityResizeAspect;
            m.contentsScale = img.scale;
            gl.mask = m;
            [iv.layer addSublayer:gl];
            [box addSubview:iv];
            x += w + 3;
        }
        box.bounds = CGRectMake(0, 0, MAX(0, x - 3), h);
    }
    CGSize s = box.bounds.size;
    CGFloat margin = HTPNClamp(gS[S_MARGIN], 0, 60);
    int iscr = HTPNScreenOf(sb);
    box.frame = CGRectMake(sb.bounds.size.width - margin - s.width + HTPNOffXK(iscr, OFF_ICONS), 2 + HTPNOffK(iscr, OFF_ICONS), s.width, s.height);
}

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
    UIView *owner = bv.superview;
    while (owner && ![owner isKindOfClass:objc_getClass("_UIStatusBar")]) owner = owner.superview;
    if (!SBON(owner)) { if (bv.layer.opacity != 1) bv.layer.opacity = 1; return; }
    if (gS[S_BATMODE] != 1) {                     // moi kieu tru "icon iOS" deu an icon goc
        if (bv.layer.opacity != 0) bv.layer.opacity = 0;
        return;
    }
    bv.layer.opacity = 1;
    UIColor *c = HTPNBatteryColor();
    HTPNSetBoolProp(bv, @"showsPercentage", YES);
    HTPNSetColorProp(bv, @"fillColor", c);
    HTPNSetColorProp(bv, @"bodyColor", [c colorWithAlphaComponent:0.4]);
    HTPNSetColorProp(bv, @"pinColor", [c colorWithAlphaComponent:0.4]);
    int bscr = HTPNScreenOf(bv);
    HTPNShift(bv, HTPNOffXK(bscr, OFF_BATT), HTPNOffK(bscr, OFF_BATT));
}

// dx: so diem day cum song / Wi-Fi / 5G sang trai de nhuong cho pin (khong de pin de len)
static NSInteger HTPNIntProp(id obj, NSString *name, NSInteger def) {
    SEL s = NSSelectorFromString(name);
    if (![obj respondsToSelector:s]) return def;
    return ((NSInteger (*)(id, SEL))objc_msgSend)(obj, s);
}

static BOOL HTPNIsWifiView(UIView *v) {
    return [NSStringFromClass(v.class) rangeOfString:@"Wifi" options:NSCaseInsensitiveSearch].location != NSNotFound;
}

static UIView *HTPNStatusBarOf(UIView *v) {
    static Class sbc = nil;
    if (!sbc) sbc = objc_getClass("_UIStatusBar");
    for (UIView *p = v.superview; p; p = p.superview)
        if ([p isKindOfClass:sbc]) return p;
    return nil;
}

// Cot song / Wi-Fi: khi bat "moi vach mot mau" thi an hinh goc va ve ban rieng
static void HTPNUpdateSignalGlyph(UIView *v) {
    UIView *sb = HTPNStatusBarOf(v);
    HTPNSignalGlyph *g = objc_getAssociatedObject(v, &kSigGlyphKey);
    BOOL wifi = HTPNIsWifiView(v);
    BOOL perBar = sb && SBON(sb) && gS[wifi ? S_WIFIBARS : S_SIGBARS];
    if (!perBar) {
        if (g) g.hidden = YES;
        if (v.layer.opacity == 0) v.layer.opacity = 1;
        return;
    }
    if (!g) {
        g = [[HTPNSignalGlyph alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(v, &kSigGlyphKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (g.superview != sb) [sb addSubview:g];
    NSHashTable *set = objc_getAssociatedObject(sb, &kSigSetKey);
    if (!set) {
        set = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(sb, &kSigSetKey, set, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [set addObject:g];
    // Kiem tra an/hien qua MOI lop cha toi status bar (iOS an Wi-Fi / song o lop cha phia tren).
    // Bo qua opacity cua chinh view nay vi minh tu lam mo no.
    BOOL visible = !v.hidden && v.window != nil;
    for (UIView *p = v.superview; visible && p && p != sb; p = p.superview)
        if (p.hidden || p.alpha < 0.01) visible = NO;
    if (v.layer.opacity != 0) v.layer.opacity = 0;
    g.hidden = !visible;
    g.wifi = wifi;
    g.bars = HTPNIntProp(v, @"numberOfBars", wifi ? 3 : 4);
    g.active = HTPNIntProp(v, @"numberOfActiveBars", g.bars);
    g.colors = wifi ? @[HTPNColor(gS[S_WIFI1]), HTPNColor(gS[S_WIFI2]), HTPNColor(gS[S_WIFI3])]
                    : @[HTPNColor(gS[S_SIG1]), HTPNColor(gS[S_SIG2]), HTPNColor(gS[S_SIG3]), HTPNColor(gS[S_SIG4])];
    CGFloat dx = [objc_getAssociatedObject(sb, &kShiftKey) doubleValue];
    CGRect b = v.bounds;
    CGRect r = CGRectMake(v.center.x - b.size.width / 2, v.center.y - b.size.height / 2, b.size.width, b.size.height);
    r = [v.superview convertRect:r toView:sb];
    int scr = HTPNScreenOf(sb), k = wifi ? OFF_WIFI : OFF_SIGNAL;
    r.origin.x += -dx + HTPNOffXK(scr, k);
    r.origin.y += HTPNOffK(scr, k);
    g.frame = r;
    [g setNeedsDisplay];
}

// tdx: do lech ngang cua gio de nhuong cho chu "Thu"
static void HTPNWalk(UIView *root, CGFloat dx, int scr, CGFloat tdx) {
    static Class sigCls = nil, strCls = nil, batCls = nil;
    if (!sigCls) sigCls = objc_getClass("_UIStatusBarSignalView");
    if (!strCls) strCls = objc_getClass("_UIStatusBarStringView");
    if (!batCls) batCls = objc_getClass("_UIBatteryView");
    for (UIView *v in root.subviews) {
        if (batCls && [v isKindOfClass:batCls]) {
            HTPNStyleBattery(v);
        } else if (sigCls && [v isKindOfClass:sigCls]) {
            HTPNSetColorProp(v, @"activeColor", HTPNPaint(S_SIGNAL, v.bounds.size));
            HTPNSetColorProp(v, @"inactiveColor", HTPNOffBar(HTPNColor(gS[S_SIGNAL])));
            BOOL wifi = HTPNIsWifiView(v);
            int k = wifi ? OFF_WIFI : OFF_SIGNAL;
            HTPNShift(v, -dx + HTPNOffXK(scr, k), HTPNOffK(scr, k));
            HTPNUpdateSignalGlyph(v);
        } else if (strCls && [v isKindOfClass:strCls]) {
            UILabel *l = (UILabel *)v;
            if (HTPNIsNetType(l.text)) {
                UIColor *c = HTPNPaint(S_NET, l.bounds.size);
                if (![l.textColor isEqual:c]) l.textColor = c;
                float want = gS[S_NETHIDE] ? 0 : 1;
                if (l.layer.opacity != want) l.layer.opacity = want;
                if (gS[S_NETSIZE] > 0 && fabs(l.font.pointSize - MIN(24, (CGFloat)gS[S_NETSIZE])) > 0.01)
                    l.font = [l.font fontWithSize:MIN(24, (CGFloat)gS[S_NETSIZE])];
                HTPNShift(v, -dx + HTPNOffXK(scr, OFF_NET), HTPNOffK(scr, OFF_NET));
            } else if (objc_getAssociatedObject(v, &kTimeKey)) {
                HTPNShift(v, tdx + HTPNOffXK(scr, OFF_TIME), HTPNOffK(scr, OFF_TIME));
                if (gS[S_TIMECOLORON]) {
                    UIColor *c = HTPNColor(gS[S_TIMECOLOR]);
                    if (![l.textColor isEqual:c]) l.textColor = c;
                }
            } else if (scr == 1) {
                // Man hinh khoa: chu con lai thuong la ten nha mang (Viettel...)
                float want = gS[S_HIDECARRIER] ? 0 : 1;
                if (l.layer.opacity != want) l.layer.opacity = want;
                if (HTPN_TIME_CUSTOM) {
                    UIFont *t = HTPNFont(gS[S_TIMEFONT], HTPN_TIME_PT(l.font.pointSize), gS[S_TIMEWEIGHT]);
                    if (![l.font.fontName isEqual:t.fontName] || fabs(l.font.pointSize - t.pointSize) > 0.01) l.font = t;
                }
            }
        }
        HTPNWalk(v, dx, scr, tdx);
    }
}

// Khung goc cua view (bo qua transform minh da dat)
static CGRect HTPNRawRect(UIView *v, UIView *to) {
    CGRect b = v.bounds;
    CGRect r = CGRectMake(v.center.x - b.size.width / 2, v.center.y - b.size.height / 2, b.size.width, b.size.height);
    return [v.superview convertRect:r toView:to];
}

static BOOL HTPNTimeVisible(UIView *tv) {
    return tv && tv.window && !tv.hidden && tv.alpha > 0.01;
}

// Cum [Thu][|][Gio]: thu va dau | la nhan rieng; tra ve so diem day gio sang phai de ca cum van can giua
static CGFloat HTPNUpdateWeekday(UIView *sb, int scr) {
    UILabel *l = HTPNAssocLabel(sb, &kWeekdayKey);
    UILabel *sep = HTPNAssocLabel(sb, &kSepKey);
    UIView *tv = HTPNFindTime(sb);
    BOOL show = SBON(sb) && gS[S_WEEKDAY] && HTPNTimeVisible(tv) && sb.bounds.size.height >= 44;
    BOOL showSep = show && gS[S_SEPON];
    l.hidden = !show;
    sep.hidden = !showSep;
    if (!show) return 0;
    UILabel *t = (UILabel *)tv;
    l.font = gS[S_WDSIZE] > 0 ? [t.font fontWithSize:MIN(30, (CGFloat)gS[S_WDSIZE])] : t.font;
    l.textColor = HTPNColor(gS[S_WDCOLOR]);
    l.text = HTPNWeekday();
    [l sizeToFit];
    CGSize s = l.bounds.size, ss = CGSizeZero;
    if (showSep) {
        sep.font = gS[S_SEPSIZE] > 0 ? [t.font fontWithSize:MIN(30, (CGFloat)gS[S_SEPSIZE])] : t.font;
        sep.textColor = HTPNColor(gS[S_SEPCOLOR]);
        sep.text = @"|";
        [sep sizeToFit];
        ss = sep.bounds.size;
    }
    CGFloat gap = 4;
    CGFloat extra = s.width + gap + (showSep ? ss.width + gap : 0);
    CGFloat half = extra / 2;
    CGRect r = HTPNRawRect(tv, sb);
    CGFloat x = r.origin.x - half, midY = CGRectGetMidY(r);
    l.frame = CGRectMake(x + HTPNOffXK(scr, OFF_WEEKDAY), midY - s.height / 2 + HTPNOffK(scr, OFF_WEEKDAY), s.width, s.height);
    if (showSep)
        sep.frame = CGRectMake(x + s.width + gap + HTPNOffXK(scr, OFF_SEP), midY - ss.height / 2 + HTPNOffK(scr, OFF_SEP), ss.width, ss.height);
    return half;
}

static void HTPNUpdateSpeedLabel(UIView *sb) {
    UILabel *l = HTPNAssocLabel(sb, &kSpeedKey);
    BOOL show = SBON(sb) && gS[S_SPDPOS] == 1 && sb.bounds.size.height >= 44;
    l.hidden = !show;
    if (!show) return;
    CGFloat spSize = gS[S_SPDSIZE] > 0 ? MIN(24, (CGFloat)gS[S_SPDSIZE]) : MAX(8, HTPNClamp(gS[S_FONTSIZE], 7, 16) - 1);
    l.font = HTPNFont(gS[S_PILLFONT], spSize, gS[S_PILLWEIGHT]);
    l.text = HTPNSpeedText();
    [l sizeToFit];
    CGSize s = l.bounds.size;
    if (gS[S_SPDSPLIT] && gS[S_SPDFMT] == 1) l.attributedText = HTPNSpeedAttr(l.font, HTPNColor(gS[S_SPDCOLOR]));
    else l.textColor = HTPNPaint(S_SPDCOLOR, s);
    // Dat chinh giua phia tren gio de khong bi goc man hinh cat
    UIView *tv = HTPNFindTime(sb);
    CGFloat y;
    CGFloat cx = 60;
    if (HTPNTimeVisible(tv)) {
        CGRect r = HTPNRawRect(tv, sb);
        cx = CGRectGetMidX(r);
        y = MAX(0, CGRectGetMinY(r) - s.height + 1);
    } else {
        // Khong co gio (man hinh khoa): dat giua khoang trong phia tren hang o ben trai
        UIView *left = objc_getAssociatedObject(sb, &kLeftKey);
        CGFloat bottom = left && !left.hidden ? CGRectGetMinY(left.frame) : sb.bounds.size.height - 16;
        if (left && !left.hidden) cx = CGRectGetMidX(left.frame);
        y = MAX(0, (bottom - s.height) / 2 + 4);
    }
    y += HTPNOffK(HTPNScreenOf(sb), OFF_SPEED);
    l.frame = CGRectMake(MAX(4, cx - s.width / 2) + HTPNOffXK(HTPNScreenOf(sb), OFF_SPEED), y, s.width, s.height);
}

// Ve pin, tra ve so diem bi lan sang trai so voi icon goc (de day cum song sang trai)
static CGFloat HTPNUpdateBattery(UIView *sb) {
    UILabel *l = HTPNAssocLabel(sb, &kPctKey);
    HTPNBatteryGlyph *g = objc_getAssociatedObject(sb, &kGlyphKey);
    if (!g) {
        g = [[HTPNBatteryGlyph alloc] initWithFrame:CGRectZero];
        [sb addSubview:g];
        objc_setAssociatedObject(sb, &kGlyphKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIView *bv = HTPNMainBattery(sb);
    float lv = UIDevice.currentDevice.batteryLevel;
    NSInteger mode = (NSInteger)gS[S_BATMODE];
    if (!SBON(sb) || mode == 1 || !bv || lv < 0) { l.hidden = YES; g.hidden = YES; return 0; }

    BOOL autoColor = gS[S_BATAUTO] != 0;
    UIColor *c = HTPNBatteryColor();
    BOOL charging = UIDevice.currentDevice.batteryState == UIDeviceBatteryStateCharging;
    CGRect r = [bv.superview convertRect:bv.frame toView:sb];
    int scr = HTPNScreenOf(sb);
    CGFloat right = CGRectGetMaxX(r), midY = CGRectGetMidY(r);
    CGFloat used = 0;

    BOOL hasGlyph = mode >= 2 && mode <= 16;
    BOOL textInside = mode == 3 || mode == 6;
    BOOL showLabel = !(textInside && !charging);

    // Thu tu tu trai sang phai: [icon pin][chu %], ca cum canh phai theo icon goc
    CGSize ls = CGSizeZero;
    if (showLabel) {
        l.hidden = NO;
        l.font = HTPNFont(gS[S_PILLFONT], 13, gS[S_PILLWEIGHT]);
        l.text = textInside ? @"\u26A1" : [NSString stringWithFormat:@"%@%d%%", charging ? @"\u26A1" : @"", (int)lroundf(lv * 100)];
        [l sizeToFit];
        ls = l.bounds.size;
        l.textColor = autoColor ? c : HTPNPaint(S_BATTERY, ls);
        l.frame = CGRectMake(right - ls.width + HTPNOffXK(scr, OFF_PCT), midY - ls.height / 2 + HTPNOffK(scr, OFF_PCT), ls.width, ls.height);
        right -= ls.width + 3;
        used += ls.width + 3;
    } else {
        l.hidden = YES;
    }
    if (hasGlyph) {
        CGSize gs = [HTPNBatteryGlyph sizeForStyle:mode];
        g.hidden = NO;
        g.style = mode;
        g.level = lv;
        g.color = c;
        g.borderColor = HTPNColor(gS[S_BATBORDER]);
        g.gradColors = HTPNGradColors(S_BATTERY);
        g.grad = !autoColor && HTPNGradOn(S_BATTERY);
        g.textColor = mode == 6 ? c : HTPNColor(gS[S_TEXT]);
        g.font = HTPNFont(gS[S_PILLFONT], 9, gS[S_PILLWEIGHT]);
        g.frame = CGRectMake(right - gs.width + HTPNOffXK(scr, OFF_BATT), midY - gs.height / 2 + HTPNOffK(scr, OFF_BATT), gs.width, gs.height);
        [g setNeedsDisplay];
        used += gs.width + 3;
    } else {
        g.hidden = YES;
    }
    used -= 3;
    return MAX(0, ceil(used - r.size.width));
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
        // Muc pin co the chua co ngay khi vua bat theo doi
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ HTPNRefreshAll(); });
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
        [left refresh];
        [right refresh];
    }
    [left place];
    [right place];
    int scr = HTPNScreenOf(sb);
    CGFloat shift = HTPNUpdateBattery(sb);
    objc_setAssociatedObject(sb, &kShiftKey, @(shift), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGFloat tdx = HTPNUpdateWeekday(sb, scr);
    for (UIView *g in [objc_getAssociatedObject(sb, &kSigSetKey) allObjects]) g.hidden = YES;
    if (SBON(sb)) HTPNWalk(sb, shift, scr, tdx);
    HTPNUpdateSpeedLabel(sb);
    HTPNUpdateIcons(sb);
}

static void HTPNRefreshAll(void) {
    for (HTPNBarView *v in gBars.allObjects) [v refresh];
    for (UIView *sb in gStatusBars.allObjects) HTPNLayoutStatusBar(sb);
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
    if (isTime) objc_setAssociatedObject(self, &kTimeKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    %orig(text);
    if (isTime) {
        static NSInteger lastDay = -1;
        NSInteger day = [[NSCalendar currentCalendar] component:NSCalendarUnitDay fromDate:[NSDate date]];
        if (day != lastDay) {
            lastDay = day;
            for (HTPNBarView *v in gBars.allObjects) if (!v.rightSide) [v refresh];
        }
        if (ON && HTPN_TIME_CUSTOM) [self setFont:[self font]];
    }
    if (ON && HTPNIsNetType(text)) [self setTextColor:[self textColor]];
}
- (void)setTextColor:(UIColor *)c {
    if (ON && HTPNIsNetType([self text])) c = HTPNPaint(S_NET, [self bounds].size);
    else if (ON && gS[S_TIMECOLORON] && objc_getAssociatedObject(self, &kTimeKey)) c = HTPNColor(gS[S_TIMECOLOR]);
    %orig(c);
}
- (void)setFont:(UIFont *)f {
    if (ON && HTPN_TIME_CUSTOM && f && objc_getAssociatedObject(self, &kTimeKey))
        f = HTPNFont(gS[S_TIMEFONT], HTPN_TIME_PT(f.pointSize), gS[S_TIMEWEIGHT]);
    else if (ON && f && gS[S_NETSIZE] > 0 && HTPNIsNetType([self text]))
        f = [f fontWithSize:MIN(24, (CGFloat)gS[S_NETSIZE])];
    %orig(f);
}
%end
%end

%group SignalGroup
%hook _UIStatusBarSignalView
- (void)setActiveColor:(UIColor *)c {
    if (ON) c = HTPNPaint(S_SIGNAL, [self bounds].size);
    %orig(c);
}
- (void)setInactiveColor:(UIColor *)c {
    if (ON) c = HTPNOffBar(HTPNColor(gS[S_SIGNAL]));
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
- (void)didMoveToWindow {
    %orig;
    HTPNStyleBattery((UIView *)self);
}
%end
%end

static void (*HTPNOrigSetActive)(id, SEL, NSInteger) = NULL;
static void HTPNHookSetActive(id self, SEL _cmd, NSInteger n) {
    HTPNOrigSetActive(self, _cmd, n);
    HTPNUpdateSignalGlyph((UIView *)self);
}

%ctor {
    @autoreleasepool {
        gIsSB = [NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"];
        gBars = [NSHashTable weakObjectsHashTable];
        gStatusBars = [NSHashTable weakObjectsHashTable];

        if (gIsSB) HTPNPublishPrefs();
        HTPNReadAll();

        int t1 = 0, t2 = 0;
        notify_register_dispatch(kHTPNNotifyUpdate, &t1, dispatch_get_main_queue(), ^(int t) {
            HTPNReadAll();
            HTPNRefreshAll();
        });
        notify_register_dispatch(kHTPNNotifySpeed, &t2, dispatch_get_main_queue(), ^(int t) {
            gS[S_SPEED] = HTPNGetState(S_SPEED);
            HTPNRefreshSpeed();
        });

        if (objc_getClass("_UIStatusBar")) %init(StatusBarGroup);
        if (objc_getClass("_UIStatusBarStringView")) %init(StringGroup);
        if (objc_getClass("_UIStatusBarSignalView")) %init(SignalGroup);
        if (objc_getClass("_UIBatteryView")) %init(BatteryGroup);
        Class sigCls = objc_getClass("_UIStatusBarSignalView");
        SEL setActive = sel_registerName("setNumberOfActiveBars:");
        if (sigCls && class_getInstanceMethod(sigCls, setActive))
            MSHookMessageEx(sigCls, setActive, (IMP)HTPNHookSetActive, (IMP *)&HTPNOrigSetActive);

        if (gIsSB) {
            int t3 = 0, t4 = 0;
            // Trang Cai dat da tu day cai dat sang -> SpringBoard chi can doc lai va bat/tat timer
            notify_register_dispatch(kHTPNNotifyPrefs, &t3, dispatch_get_main_queue(), ^(int t) {
                HTPNReadAll();
                gLastStorageScan = 0;
                if (!gScreenOff) HTPNStartTimers();
            });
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
