// HTPNBar 1.2 - thanh trang thai tuy chinh (iOS 15-16, rootless)

#import <UIKit/UIKit.h>
#import <CoreLocation/CoreLocation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <dlfcn.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <sys/socket.h>
#include <string.h>
#include <spawn.h>
#include <sys/sysctl.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <time.h>
#import "HTPNShared.h"
#import "HTPNBatteryGlyph.h"
#import "HTPNNetBadge.h"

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
static char kLockTimeKey, kAnchorKey;
static char kLeftKey, kRightKey, kSpeedKey, kPctKey, kGlyphKey, kIconsKey, kIconsSigKey, kShiftKey, kWeekdayKey, kSigGlyphKey, kSepKey, kSigSetKey, kNetBadgeKey, kNetArcsKey;

#define ON (gS[S_ENABLED] != 0)
#define INFO          gS[S_INFO]
#define INFO_VALID    ((INFO >> 52) & 1)
#define INFO_STORAGE  (unsigned)(INFO & 0xFFFF)
#define INFO_CYCLES   (unsigned)((INFO >> 16) & 0xFFFF)
#define INFO_TEMP     (((INFO >> 32) & 0xFFF) / 10.0)
#define INFO_HEALTH   (unsigned)((INFO >> 44) & 0xFF)
#define INFO2         gS[S_INFO2]
#define INFO2_DESIGN  (unsigned)(INFO2 & 0xFFFF)
#define INFO2_CURRENT (unsigned)((INFO2 >> 16) & 0xFFFF)
#define INFO2_VOLT    (unsigned)((INFO2 >> 32) & 0xFFFF)
#define INFO2_AMP     ((int)((INFO2 >> 48) & 0xFFFF) - 32768)
#define INFO3         gS[S_INFO3]
#define INFO3_WATTS   (unsigned)(INFO3 & 0xFFFF)
#define INFO3_AMP     (unsigned)((INFO3 >> 16) & 0xFFFF)
#define INFO3_VOLT    (unsigned)((INFO3 >> 32) & 0xFFFF)

static void HTPNReadAll(void) { for (int i = 0; i < S_COUNT; i++) gS[i] = HTPNGetState(i); }
static void HTPNSetLocal(int i, uint64_t v) { gS[i] = v; HTPNSetState(i, v); }
static char kTimeKey;

// View co dang thuc su hien khong (xet ca cac lop cha toi status bar)
static BOOL HTPNShownIn(UIView *v, UIView *sb) {
    if (!v || v.hidden || !v.window || v.alpha < 0.01) return NO;
    for (UIView *p = v.superview; p && p != sb; p = p.superview)
        if (p.hidden || p.alpha < 0.01) return NO;
    return YES;
}

static UIView *HTPNFindTimeIn(UIView *root) {
    for (UIView *s in root.subviews) {
        if (objc_getAssociatedObject(s, &kTimeKey)) return s;
        UIView *r = HTPNFindTimeIn(s);
        if (r) return r;
    }
    return nil;
}

// Man hinh cua status bar: 0 man hinh chinh, 1 man hinh khoa, 2 trong app
// Man hinh khoa: status bar cua SpringBoard KHONG hien gio (iOS dua gio xuong dong ho lon)
static int HTPNScreenOf(UIView *v) {
    if (!gIsSB) return 2;
    UIView *sb = v;
    Class sbc = objc_getClass("_UIStatusBar");
    while (sb && ![sb isKindOfClass:sbc]) sb = sb.superview;
    for (UIView *p = sb ?: v; p; p = p.superview) {
        NSString *n = NSStringFromClass(p.class);
        if ([n containsString:@"CoverSheet"] || [n containsString:@"DashBoard"] || [n containsString:@"LockScreen"]) return 1;
    }
    if (sb && !HTPNShownIn(HTPNFindTimeIn(sb), sb)) return 1;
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
// Trung tam dieu khien co thanh trang thai rut gon (khong gio/song/wifi) -> de nguyen goc
#define SBON(sb) (ON && !HTPNIsCC(sb))

// Do lech len/xuong (buoc 0.1 diem) cua mot phan tren mot man hinh
// Man hinh khoa / trong app "giong man hinh chinh" thi dung chung vi tri cua man hinh chinh
static int HTPNEffScreen(int screen) {
    if ((screen == 1 && gS[S_LOCKSAME]) || (screen == 2 && gS[S_APPSAME])) return 0;
    return screen;
}

static CGFloat HTPNOffK(int screen, int kind) {
    screen = HTPNEffScreen(screen);
    return (CGFloat)((long long)gS[S_OFF_FIRST + screen * OFF_COUNT + kind] - kHTPNBias) / 10.0;
}
// Do lech trai/phai (buoc 0.1 diem)
static CGFloat HTPNOffXK(int screen, int kind) {
    screen = HTPNEffScreen(screen);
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
static uint64_t gInfo2 = 0;
static uint64_t gInfo3 = 0;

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
            NSNumber *volt = HTPNNum(d, @"Voltage");
            NSNumber *amp = HTPNNum(d, @"InstantAmperage") ?: HTPNNum(d, @"Amperage");
            if (c) cycles = MIN(0xFFFFULL, (uint64_t)c.unsignedIntValue);
            if (t && t.doubleValue > 0) temp = MIN(0xFFFULL, (uint64_t)llround(t.doubleValue / 10.0));
            if (nom && des && des.doubleValue > 0)
                health = MIN(100ULL, (uint64_t)llround(nom.doubleValue * 100.0 / des.doubleValue));
            uint64_t design = des ? MIN(0xFFFFLL, llabs(des.longLongValue)) : 0;
            uint64_t curr   = nom ? MIN(0xFFFFLL, llabs(nom.longLongValue)) : 0;
            uint64_t mv     = volt ? MIN(0xFFFFLL, llabs(volt.longLongValue)) : 0;
            long long a     = amp ? MAX(-32768LL, MIN(32767LL, amp.longLongValue)) : 0;
            gInfo2 = (design & 0xFFFF) | ((curr & 0xFFFF) << 16) | ((mv & 0xFFFF) << 32) | (((uint64_t)(a + 32768) & 0xFFFF) << 48);
            // Cong suat bo sac tu he thong (chinh xac hon tinh V*I tu dong pin)
            uint64_t aw = 0, aa = 0, av = 0;
            NSDictionary *ad = [d[@"AdapterDetails"] isKindOfClass:NSDictionary.class] ? d[@"AdapterDetails"] : nil;
            if (ad) {
                NSNumber *w = HTPNNum(ad, @"Watts");
                NSNumber *ac = HTPNNum(ad, @"Current");
                NSNumber *avn = HTPNNum(ad, @"Voltage") ?: HTPNNum(ad, @"AdapterVoltage");
                aa = ac ? MIN(0xFFFFLL, llabs(ac.longLongValue)) : 0;
                av = avn ? MIN(0xFFFFLL, llabs(avn.longLongValue)) : 0;
                if (w && w.intValue > 0) aw = MIN(0xFFFFLL, (uint64_t)w.unsignedIntValue);
                else if (aa && av) aw = MIN(0xFFFFLL, (uint64_t)llround(av / 1000.0 * aa / 1000.0));
            }
            gInfo3 = (aw & 0xFFFF) | ((aa & 0xFFFF) << 16) | ((av & 0xFFFF) << 32);
        }
        IOObjectRelease(svc);
    }
    uint64_t s = (storage & 0xFFFF) | ((cycles & 0xFFFF) << 16) | ((temp & 0xFFF) << 32)
               | ((health & 0xFF) << 44) | (1ULL << 52);
    if (s == gS[S_INFO] && gInfo2 == gS[S_INFO2] && gInfo3 == gS[S_INFO3]) return;
    HTPNSetLocal(S_INFO, s);
    HTPNSetLocal(S_INFO2, gInfo2);
    HTPNSetLocal(S_INFO3, gInfo3);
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

static NSTimer *gMinuteTimer = nil;

static void HTPNRefreshAll(void);

static void HTPNStopTimers(void) {
    [gMinuteTimer invalidate]; gMinuteTimer = nil;
    [gInfoTimer invalidate]; gInfoTimer = nil;
    [gSpeedTimer invalidate]; gSpeedTimer = nil;
    [gIconTimer invalidate]; gIconTimer = nil;
}

static void HTPNStartTimers(void) {
    HTPNStopTimers();
    HTPNCollect();
    // Doc pin moi 15s (de cong suat sac W cap nhat song hon)
    gInfoTimer = [NSTimer scheduledTimerWithTimeInterval:15 repeats:YES block:^(NSTimer *t) { HTPNCollect(); }];
    gInfoTimer.tolerance = 3;
    // Cam/rut sac hay doi % -> doc lai ngay (vien doi sang W tuc thi)
    UIDevice.currentDevice.batteryMonitoringEnabled = YES;
    static BOOL obs = NO;
    if (!obs) {
        obs = YES;
        for (NSString *nm in @[UIDeviceBatteryStateDidChangeNotification, UIDeviceBatteryLevelDidChangeNotification])
            [[NSNotificationCenter defaultCenter] addObserverForName:nm object:nil queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *n) { HTPNCollect(); }];
    }
    // Moi dau phut ve lai (gio tu hien o man hinh khoa)
    NSTimeInterval now = [NSDate date].timeIntervalSinceReferenceDate;
    NSDate *next = [NSDate dateWithTimeIntervalSinceReferenceDate:floor(now / 60) * 60 + 60.2];
    gMinuteTimer = [[NSTimer alloc] initWithFireDate:next interval:60 repeats:YES block:^(NSTimer *t) {
        if (gS[S_LOCKSAME]) HTPNRefreshAll();
    }];
    gMinuteTimer.tolerance = 0.5;
    [[NSRunLoop mainRunLoop] addTimer:gMinuteTimer forMode:NSRunLoopCommonModes];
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

// Nut quay lai ung dung: "< TenApp" / "‹ TenApp" o goc trai thanh trang thai
static BOOL HTPNIsBackText(NSString *s) {
    if (![s isKindOfClass:NSString.class] || s.length == 0) return NO;
    unichar c = [s characterAtIndex:0];
    // cac dau mui ten trai hay dung: ‹ ◂ ◀ ❮ ⟨ <
    return c == 0x2039 || c == 0x25C2 || c == 0x25C0 || c == 0x276E || c == 0x27E8 || c == '<';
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
        case 2: return UIColor.clearColor;
        case 3: return [UIColor colorWithWhite:1 alpha:a];   // trang mo (chi hop nen toi)
        // mac dinh & kieu 1: mo theo mau -> thay duoc tren moi nen (ke ca nen trang)
        default: return [own colorWithAlphaComponent:MAX(0.3, a)];
    }
}

// Chu toc do co mau rieng cho xuong / len (chi khi kieu "xuong va len")
static NSAttributedString *HTPNSpeedAttr(UIFont *font, UIColor *base) {
    NSString *t = HTPNSpeedText();
    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
    ps.alignment = NSTextAlignmentCenter;
    NSMutableAttributedString *a = [[NSMutableAttributedString alloc] initWithString:t
        attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: base, NSParagraphStyleAttributeName: ps}];
    if (gS[S_SPDSPLIT] && gS[S_SPDFMT] == 1) {
        NSRange up = [t rangeOfString:@"\u2191"];
        if (up.location != NSNotFound) {
            [a addAttribute:NSForegroundColorAttributeName value:HTPNColor(gS[S_SPDDOWN]) range:NSMakeRange(0, up.location)];
            [a addAttribute:NSForegroundColorAttributeName value:HTPNColor(gS[S_SPDUP]) range:NSMakeRange(up.location, t.length - up.location)];
        }
    }
    return a;
}

// Mau theo muc pin: thap (<=20%), vua (<=50%), cao
static UIColor *HTPNLevelColor(void) {
    float lv = UIDevice.currentDevice.batteryLevel;
    if (lv >= 0 && lv <= 0.2f) return HTPNColor(gS[S_BATLOW]);
    if (lv >= 0 && lv <= 0.5f) return HTPNColor(gS[S_BATMID]);
    return HTPNColor(gS[S_BATHIGH]);
}

static UIColor *HTPNBatteryColor(void) {
    if (gS[S_BATAUTO]) return HTPNLevelColor();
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

// Cong suat sac (W): uu tien cong suat bo sac tu he thong; neu khong co thi tinh V*I tu pin (chan gia tri phi ly)
static double HTPNChargeWatts(void) {
    if (INFO3_WATTS > 0) return (double)INFO3_WATTS;
    if (INFO2_VOLT > 0 && INFO2_AMP != 0) {
        double vi = INFO2_VOLT / 1000.0 * abs(INFO2_AMP) / 1000.0;
        if (vi > 0 && vi <= 60) return vi;   // iPhone thuc te <= ~45W, >60W la doc sai
    }
    return 0;
}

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

- (NSArray<NSString *> *)texts { return [self textsRight:self.rightSide]; }

- (NSArray<NSString *> *)textsRight:(BOOL)rightSide {
    if (rightSide) {
        if (!INFO_VALID) return @[@"⚡--", @"--°C", @"-- %"];
        // Dang sac: vien "so lan sac" doi thanh cong suat sac (W); rut sac thi ve lai so lan sac
        UIDeviceBatteryState bst = UIDevice.currentDevice.batteryState;
        BOOL charging = (INFO2_AMP > 0) || bst == UIDeviceBatteryStateCharging || bst == UIDeviceBatteryStateFull;
        double w = HTPNChargeWatts();
        NSString *first;
        if (charging && w > 0)
            first = [NSString stringWithFormat:@"⚡%.0fW", w];   // W nguyen cho gon, khoi thut sau Dynamic Island
        else
            first = [NSString stringWithFormat:@"⚡%u", INFO_CYCLES];
        return @[first,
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
    // 6 o bang nhau: dung ngang / cao chung (tu vua o dai nhat neu bat)
    BOOL equal = gS[S_PILLEQ] != 0;
    CGFloat eqW = MAX(10, MIN(120, (CGFloat)gS[S_PILLEQW])), eqH = MAX(8, MIN(30, (CGFloat)gS[S_PILLEQH]));
    if (equal && gS[S_PILLEQAUTO]) {
        CGFloat m = 0;
        for (NSString *t in [[self textsRight:NO] arrayByAddingObjectsFromArray:[self textsRight:YES]])
            m = MAX(m, ceil([t sizeWithAttributes:@{NSFontAttributeName: font}].width) + pad * 2);
        eqW = m;
    }
    if (equal) h = eqH;
    // Chieu cao hang = o cao nhat; o thap hon canh giua theo chieu doc
    CGFloat rowH = h;
    for (NSUInteger i = 0; i < self.pills.count; i++) {
        uint64_t ch = equal ? 0 : gS[S_PILLH0 + (self.rightSide ? 3 : 0) + i];
        if (ch > 0) rowH = MAX(rowH, MIN(30, (CGFloat)ch));
    }
    CGFloat x = 0;
    for (NSUInteger i = 0; i < self.pills.count; i++) {
        HTPNPill *p = self.pills[i];
        int idx = (self.rightSide ? 3 : 0) + (int)i;
        uint64_t cw = equal ? (uint64_t)eqW : gS[S_PILLW0 + idx], ch = equal ? 0 : gS[S_PILLH0 + idx];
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
        // Chu luon nam giua o (ca khi thu nho cho vua o hep)
        l.textAlignment = NSTextAlignmentCenter;
        l.baselineAdjustment = UIBaselineAdjustmentAlignCenters;
        l.numberOfLines = 1;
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

#pragma mark - Cot song / Wi-Fi tu ve: moi vach mot mau

@interface HTPNSignalGlyph : UIView
@property (nonatomic, assign) BOOL wifi;
@property (nonatomic, assign) BOOL secondary;   // SIM2: ve o vuong ngan bang nhau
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
        // Thanh day hon (khe ho nho), bo goc tron -> giong song goc iOS
        CGFloat gap = 1.0, bw = (w - gap * (n - 1)) / n;
        CGFloat cr = MIN(1.3, bw * 0.22);          // bo nhe
        for (NSInteger i = 0; i < n; i++) {
            // SIM2: moi o vuong ngan bang nhau; SIM1: cao dan theo muc song
            CGFloat bh = self.secondary ? MIN(h, bw) : h * (0.45 + 0.55 * i / MAX(1, n - 1));
            UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(i * (bw + gap), h - bh, bw, bh) cornerRadius:cr];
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
    // Khi thanh trang thai chua co kich thuoc (dang chuyen app / xoay may) thi
    // bo qua lan layout nay, tranh tinh ra toa do am lam icon nhay sang trai roi mat
    BOOL show = SBON(sb) && gS[S_ICONS_ON] && sb.bounds.size.height >= 44 && sb.bounds.size.width >= 60;
    box.hidden = !show;
    if (!show) return;

    CGFloat size = HTPNClamp(gS[S_ICONSIZE], 6, 16);
    // Tinh trang thai icon ngay trong tien trinh hien tai (moi app deu co currentData)
    // de icon khong phu thuoc vao SpringBoard dong bo sang -> het canh "bat ma khong hien"
    id data = HTPNGet(sb, @"currentData") ?: HTPNGet(sb, @"currentAggregatedData");
    uint64_t raw = 0;
    if (HTPNEntryOn(data, @"rotationLockEntry")) raw |= 1 << 0;
    if (HTPNEntryOn(data, @"bluetoothEntry")) raw |= 1 << 1;
    if (HTPNEntryOn(data, @"locationEntry")) raw |= 1 << 2;
    if (HTPNEntryOn(data, @"alarmEntry")) raw |= 1 << 3;
    if (HTPNEntryOn(data, @"quietModeEntry") || HTPNEntryOn(data, @"doNotDisturbEntry") || HTPNEntryOn(data, @"focusEntry")) raw |= 1 << 4;
    if (HTPNEntryOn(data, @"airplaneModeEntry")) raw |= 1 << 5;
    if (HTPNEntryOn(data, @"vpnEntry")) raw |= 1 << 6;
    if (NSProcessInfo.processInfo.lowPowerModeEnabled) raw |= 1 << 7;
    // Trong SpringBoard bo sung nguon chinh xac hon cho vai icon
    if (gIsSB) {
        if (HTPNGetBool(HTPNGet((id)objc_getClass("SBOrientationLockManager"), @"sharedInstance"), @"isUserLocked")) raw |= 1 << 0;
        if (HTPNGetBool(HTPNGet((id)objc_getClass("BluetoothManager"), @"sharedInstance"), @"enabled")) raw |= 1 << 1;
        if (HTPNGetBool(HTPNGet((id)objc_getClass("SBAirplaneModeController"), @"sharedInstance"), @"isInAirplaneMode")) raw |= 1 << 5;
    }
    uint64_t mask = 0;
    for (int bit = 0; bit < 8; bit++)
        if (((raw >> bit) & 1) && gS[S_IC_ROT + bit]) mask |= 1ULL << bit;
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

// Khung goc cua view (bo qua transform minh da dat)
static CGRect HTPNRawRect(UIView *v, UIView *to) {
    CGRect b = v.bounds;
    CGRect r = CGRectMake(v.center.x - b.size.width / 2, v.center.y - b.size.height / 2, b.size.width, b.size.height);
    return [v.superview convertRect:r toView:to];
}

static UIView *HTPNStatusBarOf(UIView *v) {
    static Class sbc = nil;
    if (!sbc) sbc = objc_getClass("_UIStatusBar");
    for (UIView *p = v.superview; p; p = p.superview)
        if ([p isKindOfClass:sbc]) return p;
    return nil;
}

// Ghi nho view tu ve de an het truoc moi lan ve lai (tranh sot hinh cu khi iOS go bieu tuong)
static void HTPNTrack(UIView *sb, UIView *v) {
    NSHashTable *set = objc_getAssociatedObject(sb, &kSigSetKey);
    if (!set) {
        set = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(sb, &kSigSetKey, set, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [set addObject:v];
}

#pragma mark - Chu 5G tu ve theo kieu

@interface HTPNNetBadgeView : UIView
@property (nonatomic, assign) NSInteger style;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, assign) CGFloat fs;
@end

@implementation HTPNNetBadgeView
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.opaque = NO;
        self.backgroundColor = UIColor.clearColor;
        self.userInteractionEnabled = NO;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}
- (void)drawRect:(CGRect)rect {
    if (self.text.length) HTPNDrawNetBadge(self.style, self.text, self.color ?: UIColor.whiteColor, self.fs, self.bounds);
}
@end

// Chu 5G: kieu 1..10 thi an chu goc va ve ban rieng tai cho do
static void HTPNUpdateNetBadge(UILabel *l) {
    UIView *sb = HTPNStatusBarOf(l);
    HTPNNetBadgeView *b = objc_getAssociatedObject(l, &kNetBadgeKey);
    NSInteger st = (NSInteger)gS[S_NETSTYLE];
    BOOL want = sb && SBON(sb) && st > 0 && st < (NSInteger)HTPNNetStyleNames().count && !gS[S_NETHIDE] && HTPNIsNetType(l.text);
    if (!want) {
        if (b) b.hidden = YES;
        return;
    }
    if (!b) {
        b = [[HTPNNetBadgeView alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(l, &kNetBadgeKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (b.superview != sb) [sb addSubview:b];
    HTPNTrack(sb, b);
    BOOL visible = !l.hidden && l.window != nil;
    for (UIView *p = l.superview; visible && p && p != sb; p = p.superview)
        if (p.hidden || p.alpha < 0.01) visible = NO;
    if (l.layer.opacity != 0) l.layer.opacity = 0;
    b.hidden = !visible;
    b.style = st;
    b.text = l.text;
    b.color = HTPNColor(gS[S_NET]);
    b.fs = gS[S_NETSIZE] > 0 ? MIN(24, (CGFloat)gS[S_NETSIZE]) : MAX(9, l.font.pointSize);
    CGSize sz = HTPNNetBadgeSize(st, l.text, b.fs);
    CGRect r = HTPNRawRect(l, sb);
    int scr = HTPNScreenOf(sb);
    CGFloat dx = [objc_getAssociatedObject(sb, &kShiftKey) doubleValue];
    // Canh phai theo chu goc de khong lan sang pin / Wi-Fi
    b.frame = CGRectMake(CGRectGetMaxX(r) - sz.width - dx + HTPNOffXK(scr, OFF_NET),
                         CGRectGetMidY(r) - sz.height / 2 + HTPNOffK(scr, OFF_NET), sz.width, sz.height);
    [b setNeedsDisplay];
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
    HTPNTrack(sb, g);
    // Kiem tra an/hien qua MOI lop cha toi status bar (iOS an Wi-Fi / song o lop cha phia tren).
    // Bo qua opacity cua chinh view nay vi minh tu lam mo no.
    BOOL visible = !v.hidden && v.window != nil;
    for (UIView *p = v.superview; visible && p && p != sb; p = p.superview)
        if (p.hidden || p.alpha < 0.01) visible = NO;
    if (v.layer.opacity != 0) v.layer.opacity = 0;
    g.hidden = !visible;
    g.wifi = wifi;
    // SIM2 = cum song di dong nam DUOI (2 SIM xep chong doc); cum tren la SIM1 giu nguyen
    BOOL secondary = NO;
    if (!wifi) {
        NSMutableArray *sigs = [NSMutableArray array];
        HTPNFindAll(sb, objc_getClass("_UIStatusBarSignalView"), sigs);
        NSInteger cells = 0; CGFloat myY = [v convertPoint:CGPointZero toView:sb].y, maxY = -1e9;
        for (UIView *s in sigs) {
            if (HTPNIsWifiView(s)) continue;
            cells++;
            CGFloat sy = [s convertPoint:CGPointZero toView:sb].y;
            if (sy > maxY) maxY = sy;
        }
        if (cells >= 2 && myY >= maxY - 0.5) secondary = YES;
    }
    g.secondary = secondary;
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
                HTPNUpdateNetBadge(l);
                if (gS[S_NETSIZE] > 0 && fabs(l.font.pointSize - MIN(24, (CGFloat)gS[S_NETSIZE])) > 0.01)
                    l.font = [l.font fontWithSize:MIN(24, (CGFloat)gS[S_NETSIZE])];
                HTPNShift(v, -dx + HTPNOffXK(scr, OFF_NET), HTPNOffK(scr, OFF_NET));
            } else if (objc_getAssociatedObject(v, &kTimeKey)) {
                HTPNShift(v, tdx + HTPNOffXK(scr, OFF_TIME), HTPNOffK(scr, OFF_TIME));
                if (gS[S_TIMECOLORON]) {
                    UIColor *c = HTPNColor(gS[S_TIMECOLOR]);
                    if (![l.textColor isEqual:c]) l.textColor = c;
                }
            } else if ([l.text isKindOfClass:NSString.class] && l.text.length > 0 && ![l.text containsString:@"%"]) {
                // Chu con lai (khong phai gio, 5G, % pin) nam ben trai thanh trang thai:
                // - Man hinh khoa (scr==1): ten nha mang (Viettel...) -> an theo S_HIDECARRIER
                // - Trong app / man hinh chinh: nut quay lai ung dung (ten app truoc) -> an theo S_HIDEBACK
                UIView *sbv = HTPNStatusBarOf(v);
                CGRect fr = sbv ? HTPNRawRect(v, sbv) : v.frame;
                // Nut quay lai nam ben trai; co dau mui ten thi chac chan la no, du o dau
                BOOL leftSide = (!sbv || CGRectGetMidX(fr) < sbv.bounds.size.width * 0.6) || HTPNIsBackText(l.text);
                float want = 1;
                if (scr == 1) { if (gS[S_HIDECARRIER]) want = 0; }
                else if (leftSide && gS[S_HIDEBACK]) want = 0;                 // chu ben trai trong app = nut quay lai
                if (l.layer.opacity != want) l.layer.opacity = want;
                if (HTPN_TIME_CUSTOM) {
                    UIFont *t = HTPNFont(gS[S_TIMEFONT], HTPN_TIME_PT(l.font.pointSize), gS[S_TIMEWEIGHT]);
                    if (![l.font.fontName isEqual:t.fontName] || fabs(l.font.pointSize - t.pointSize) > 0.01) l.font = t;
                }
            } else if ([l.text isKindOfClass:NSString.class] && [l.text containsString:@"%"]) {
                // Chu "%" pin goc (hay hien rieng trong Control Center): an di khi
                // dang dung kieu pin tuy chinh de khong bi lap voi chu % cua minh
                float want = gS[S_BATMODE] != 1 ? 0 : 1;
                if (l.layer.opacity != want) l.layer.opacity = want;
            }
        }
        HTPNWalk(v, dx, scr, tdx);
    }
}


static BOOL HTPNTimeVisible(UIView *tv) {
    return tv && tv.window && !tv.hidden && tv.alpha > 0.01;
}

// Cum [Thu][|][Gio]: thu va dau | la nhan rieng; tra ve so diem day gio sang phai de ca cum van can giua
static CGFloat HTPNUpdateWeekday(UIView *sb, int scr, UIView *tv) {
    UILabel *l = HTPNAssocLabel(sb, &kWeekdayKey);
    UILabel *sep = HTPNAssocLabel(sb, &kSepKey);
    BOOL show = SBON(sb) && gS[S_WEEKDAY] && tv && !tv.hidden && sb.bounds.size.height >= 44;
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

// Man hinh khoa "giong man hinh chinh": tu hien gio tai cho gio cua man hinh chinh (iOS da an gio o day)
static UILabel *HTPNUpdateLockTime(UIView *sb, int scr) {
    UILabel *l = HTPNAssocLabel(sb, &kLockTimeKey);
    UIView *tv = HTPNFindTime(sb);
    BOOL show = SBON(sb) && gS[S_LOCKSAME] && scr == 1 && sb.bounds.size.height >= 44;
    l.hidden = !show;
    if (!show) return nil;
    UILabel *t = (UILabel *)tv;
    UIFont *f = (t && t.font) ? t.font : [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    if (HTPN_TIME_CUSTOM) f = HTPNFont(gS[S_TIMEFONT], HTPN_TIME_PT(f.pointSize), gS[S_TIMEWEIGHT]);
    static NSDateFormatter *df = nil;
    if (!df) { df = [NSDateFormatter new]; df.dateFormat = @"H:mm"; }
    l.font = f;
    l.textColor = gS[S_TIMECOLORON] ? HTPNColor(gS[S_TIMECOLOR]) : UIColor.whiteColor;
    l.text = [df stringFromDate:[NSDate date]];
    l.transform = CGAffineTransformIdentity;
    [l sizeToFit];
    CGSize sz = l.bounds.size;
    // Dat ngay tren hang o ben trai nhu man hinh chinh (khong bam dong ho goc da bi iOS an, vi no o qua cao)
    UIView *left = objc_getAssociatedObject(sb, &kLeftKey);
    CGFloat rowTop = (left && !left.hidden) ? CGRectGetMinY(left.frame) : sb.bounds.size.height - 16;
    CGFloat cx = (left && !left.hidden) ? CGRectGetMidX(left.frame) : 60;
    if (tv) cx = CGRectGetMidX(HTPNRawRect(tv, sb));
    l.frame = CGRectMake(cx - sz.width / 2, rowTop - sz.height - 1, sz.width, sz.height);
    return l;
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
    UIView *tv = objc_getAssociatedObject(sb, &kAnchorKey);
    CGFloat y;
    CGFloat cx = 60;
    if (tv && !tv.hidden) {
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

    BOOL hasGlyph = mode >= 2 && mode < [HTPNBatteryGlyph styleCount];
    BOOL textInside = [HTPNBatteryGlyph textInsideStyle:mode];
    BOOL showLabel = !(textInside && !charging);

    // Thu tu tu trai sang phai: [icon pin][chu %], ca cum canh phai theo icon goc
    CGSize ls = CGSizeZero;
    if (showLabel) {
        l.hidden = NO;
        l.font = HTPNFont(gS[S_PILLFONT], 13, gS[S_PILLWEIGHT]);
        // Dang sac: tia set ve TRONG vien pin (ben duoi), khong con ghep vao chu %
        l.text = textInside ? @"\u26A1" : [NSString stringWithFormat:@"%d%%", (int)lroundf(lv * 100)];
        [l sizeToFit];
        ls = l.bounds.size;
        // Dang sac: chu % doi mau theo mau vien pin (= mau ruot)
        l.textColor = charging ? c : (gS[S_PCTAUTO] ? HTPNLevelColor() : HTPNColor(gS[S_PCTCOLOR]));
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
        g.charging = charging && !textInside;    // ve tia set trong vien pin khi sac
        g.borderColor = c;                        // vien = mau ruot
        g.gradColors = HTPNGradColors(S_BATTERY);
        g.grad = !autoColor && HTPNGradOn(S_BATTERY);
        CGPoint gp0, gp1;
        HTPNGradPoints(&gp0, &gp1);
        g.gradStart = gp0;
        g.gradEnd = gp1;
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

static void HTPNInstallGestures(UIView *sb);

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
    UIView *tv = HTPNFindTime(sb);
    UILabel *lockTime = HTPNUpdateLockTime(sb, scr);
    UIView *anchor = HTPNTimeVisible(tv) ? tv : lockTime;
    objc_setAssociatedObject(sb, &kAnchorKey, anchor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGFloat tdx = HTPNUpdateWeekday(sb, scr, anchor);
    if (lockTime) HTPNShift(lockTime, tdx + HTPNOffXK(scr, OFF_TIME), HTPNOffK(scr, OFF_TIME));
    for (UIView *g in [objc_getAssociatedObject(sb, &kSigSetKey) allObjects]) g.hidden = YES;
    if (SBON(sb)) HTPNWalk(sb, shift, scr, tdx);
    HTPNUpdateSpeedLabel(sb);
    HTPNUpdateIcons(sb);
    HTPNInstallGestures(sb);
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

#pragma mark - Cu chi

// Goi ham khong tham so / 1 tham so (chi khi ham ton tai)
static BOOL HTPNSend(id o, NSString *name) {
    SEL s = NSSelectorFromString(name);
    if (!o || ![o respondsToSelector:s]) return NO;
    ((void (*)(id, SEL))objc_msgSend)(o, s);
    return YES;
}
static BOOL HTPNSendBool(id o, NSString *name, BOOL v) {
    SEL s = NSSelectorFromString(name);
    if (!o || ![o respondsToSelector:s]) return NO;
    ((void (*)(id, SEL, BOOL))objc_msgSend)(o, s, v);
    return YES;
}
static BOOL HTPNSendObj(id o, NSString *name, id v) {
    SEL s = NSSelectorFromString(name);
    if (!o || ![o respondsToSelector:s]) return NO;
    ((void (*)(id, SEL, id))objc_msgSend)(o, s, v);
    return YES;
}
static BOOL HTPNSendLL(id o, NSString *name, long long v) {
    SEL s = NSSelectorFromString(name);
    if (!o || ![o respondsToSelector:s]) return NO;
    ((void (*)(id, SEL, long long))objc_msgSend)(o, s, v);
    return YES;
}
static id HTPNShared(const char *cls) { return HTPNGet((id)objc_getClass(cls), @"sharedInstance"); }

static void HTPNOpenApp(NSString *bid) {
    id ws = HTPNGet((id)objc_getClass("LSApplicationWorkspace"), @"defaultWorkspace");
    SEL s = NSSelectorFromString(@"openApplicationWithBundleID:");
    if (ws && [ws respondsToSelector:s]) ((BOOL (*)(id, SEL, id))objc_msgSend)(ws, s, bid);
}

static void HTPNSetPref(NSString *key, id value) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, kHTPNDomain);
    CFPreferencesAppSynchronize(kHTPNDomain);
    HTPNPublishPrefs();
    notify_post(kHTPNNotifyPrefs);
}

// Chuyen lan luot qua cac "Mau cai dat cua toi"
static void HTPNNextProfile(void) {
    CFPreferencesAppSynchronize(kHTPNDomain);
    NSDictionary *all = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("savedProfiles"), kHTPNDomain));
    if (![all isKindOfClass:NSDictionary.class] || all.count == 0) return;
    NSArray *names = [all.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    static NSUInteger idx = NSUIntegerMax;
    idx = (idx + 1) % names.count;
    NSDictionary *snap = all[names[idx]];
    for (int i = 0; i < S_PREF_COUNT; i++)
        CFPreferencesSetAppValue((__bridge CFStringRef)kHTPNKeys[i], NULL, kHTPNDomain);
    for (NSString *k in snap)
        CFPreferencesSetAppValue((__bridge CFStringRef)k, (__bridge CFPropertyListRef)snap[k], kHTPNDomain);
    CFPreferencesAppSynchronize(kHTPNDomain);
    HTPNPublishPrefs();
    notify_post(kHTPNNotifyPrefs);
}

static NSString *HTPNLunarText(void) {
    NSDateComponents *c = [[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian]
        components:NSCalendarUnitDay | NSCalendarUnitMonth | NSCalendarUnitYear fromDate:[NSDate date]];
    int ld = 0, lm = 0;
    htpn_lunar((int)c.day, (int)c.month, (int)c.year, 7.0, &ld, &lm);
    return [NSString stringWithFormat:@"%02d/%02d", ld, lm];
}

// Hanh dong (thu tu phai khop danh sach trong trang Cai dat)
static void HTPNPerform(NSInteger a) {
    UIApplication *app = UIApplication.sharedApplication;
    switch (a) {
        case 1: {   // chup man hinh: di dung duong cua to hop phim cung (de tweak khac nhan ra)
            BOOL done = NO;
            Class actCls = objc_getClass("SBCombinationHardwareButtonActions");
            SEL take = NSSelectorFromString(@"performTakeScreenshotAction");
            if (actCls && [actCls instancesRespondToSelector:take]) {
                id btn = HTPNGet(app, @"combinationHardwareButton") ?: HTPNGet(HTPNShared("SBHardwareButtonService"), @"combinationHardwareButton");
                id actions = HTPNGet(btn, @"actions") ?: HTPNGet(btn, @"_actions");
                if (![actions isKindOfClass:actCls]) actions = [[actCls alloc] init];
                done = HTPNSend(actions, @"performTakeScreenshotAction");
            }
            if (!done) {
                id m = HTPNGet(app, @"screenshotManager");
                if (!HTPNSendObj(m, @"saveScreenshotsWithCompletion:", nil)) HTPNSend(m, @"saveScreenshots");
            }
            break;
        }
        case 2:     // khoa man hinh
            if (!HTPNSend(app, @"_simulateLockButtonPress")) {
                id lm = HTPNShared("SBLockScreenManager");
                SEL s = NSSelectorFromString(@"lockUIFromSource:withOptions:");
                if ([lm respondsToSelector:s]) ((void (*)(id, SEL, int, id))objc_msgSend)(lm, s, 1, nil);
            }
            break;
        case 3: {   // den pin
            id fc = HTPNShared("SBUIFlashlightController");
            SEL lvSel = NSSelectorFromString(@"level");
            NSUInteger lv = [fc respondsToSelector:lvSel] ? ((NSUInteger (*)(id, SEL))objc_msgSend)(fc, lvSel) : 0;
            if (lv > 0) { if (!HTPNSendObj(fc, @"turnFlashlightOffForReason:", @"HTPNBar")) HTPNSendLL(fc, @"setLevel:", 0); }
            else { if (!HTPNSendObj(fc, @"turnFlashlightOnForReason:", @"HTPNBar")) HTPNSendLL(fc, @"setLevel:", 1); }
            break;
        }
        case 4: {   // Wi-Fi
            id w = HTPNShared("SBWiFiManager");
            HTPNSendBool(w, @"setWiFiEnabled:", !HTPNGetBool(w, @"wiFiEnabled"));
            break;
        }
        case 5: {   // Bluetooth
            dlopen("/System/Library/PrivateFrameworks/BluetoothManager.framework/BluetoothManager", RTLD_LAZY);
            id bt = HTPNShared("BluetoothManager");
            BOOL on = HTPNGetBool(bt, @"enabled");
            HTPNSendBool(bt, @"setPowered:", !on);
            HTPNSendBool(bt, @"setEnabled:", !on);
            break;
        }
        case 6: {   // khoa xoay
            id o = HTPNShared("SBOrientationLockManager");
            if (HTPNGetBool(o, @"isUserLocked")) HTPNSend(o, @"unlock"); else HTPNSend(o, @"lock");
            break;
        }
        case 7: {   // im lang
            id rc = HTPNGet(app, @"ringerControl");
            HTPNSendBool(rc, @"setRingerMuted:", !HTPNGetBool(rc, @"isRingerMuted"));
            break;
        }
        case 8:     // Trung tam dieu khien
            HTPNSendBool(HTPNShared("SBControlCenterController"), @"presentAnimated:", YES);
            break;
        case 9: {   // Trung tam thong bao
            id cs = HTPNShared("SBCoverSheetPresentationManager");
            SEL s = NSSelectorFromString(@"setCoverSheetPresented:animated:withCompletion:");
            if ([cs respondsToSelector:s]) ((void (*)(id, SEL, BOOL, BOOL, id))objc_msgSend)(cs, s, YES, YES, nil);
            break;
        }
        case 10:    // respring
            if (!HTPNSendBool(HTPNShared("FBSystemService"), @"exitAndRelaunch:", YES)) {
                pid_t pid;
                const char *args[] = {"killall", "SpringBoard", NULL};
                posix_spawn(&pid, "/var/jb/usr/bin/killall", NULL, NULL, (char *const *)args, NULL);
            }
            break;
        case 11:
            [app openURL:[NSURL URLWithString:@"prefs:root=HTPNBar"] options:@{} completionHandler:nil];
            break;
        case 12: HTPNNextProfile(); break;
        case 13: HTPNSetPref(@"enabled", @(!ON)); break;
        case 14: {  // may bay
            id am = HTPNShared("SBAirplaneModeController");
            HTPNSendBool(am, @"setInAirplaneMode:", !HTPNGetBool(am, @"isInAirplaneMode"));
            break;
        }
        case 15: {  // nguon dien thap
            dlopen("/System/Library/PrivateFrameworks/LowPowerMode.framework/LowPowerMode", RTLD_LAZY);
            id pm = HTPNShared("_PMLowPowerMode");
            SEL s = NSSelectorFromString(@"setPowerMode:fromSource:");
            BOOL on = NSProcessInfo.processInfo.lowPowerModeEnabled;
            if ([pm respondsToSelector:s]) ((void (*)(id, SEL, long long, id))objc_msgSend)(pm, s, on ? 0 : 1, @"SpringBoard");
            break;
        }
        case 16: case 17: {
            CGFloat b = UIScreen.mainScreen.brightness + (a == 16 ? 0.1 : -0.1);
            UIScreen.mainScreen.brightness = MAX(0, MIN(1, b));
            break;
        }
        case 18: HTPNSend(HTPNShared("SBVolumeControl"), @"increaseVolume"); break;
        case 19: HTPNSend(HTPNShared("SBVolumeControl"), @"decreaseVolume"); break;
        case 20: {
            id mc = HTPNShared("SBMediaController");
            if (!HTPNSendLL(mc, @"togglePlayPauseForEventSource:", 0)) HTPNSend(mc, @"togglePlayPause");
            break;
        }
        case 21: case 22: {
            id mc = HTPNShared("SBMediaController");
            SEL s = NSSelectorFromString(@"changeTrack:eventSource:");
            if ([mc respondsToSelector:s]) ((BOOL (*)(id, SEL, int, long long))objc_msgSend)(mc, s, a == 21 ? 1 : -1, 0);
            else HTPNSendLL(mc, @"changeTrack:", a == 21 ? 1 : -1);
            break;
        }
        case 23: {  // da nhiem
            id sw = HTPNShared("SBMainSwitcherViewController");
            SEL s = NSSelectorFromString(@"toggleMainSwitcherNoninteractivelyWithSource:animated:");
            if ([sw respondsToSelector:s]) ((BOOL (*)(id, SEL, long long, BOOL))objc_msgSend)(sw, s, 1, YES);
            break;
        }
        case 24: HTPNSend(app, @"_simulateHomeButtonPress"); break;
        case 25: UIPasteboard.generalPasteboard.string = [@"Âm lịch " stringByAppendingString:HTPNLunarText()]; break;
        case 26: {
            float lv = UIDevice.currentDevice.batteryLevel;
            UIPasteboard.generalPasteboard.string = [NSString stringWithFormat:@"Pin %d%% · %u lần sạc · %.1f°C · độ chai %u%%",
                (int)lroundf(MAX(0, lv) * 100), INFO_CYCLES, INFO_TEMP, INFO_HEALTH];
            break;
        }
        case 27: {
            NSDateFormatter *df = [NSDateFormatter new];
            df.locale = [NSLocale localeWithLocaleIdentifier:@"vi_VN"];
            df.dateFormat = @"EEEE, dd/MM/yyyy";
            UIPasteboard.generalPasteboard.string = [NSString stringWithFormat:@"%@ (âm lịch %@)", [df stringFromDate:[NSDate date]], HTPNLunarText()];
            break;
        }
        case 44:   // Xoa RAM = respring (cach giai phong RAM dang tin cay tren iOS)
            if (!HTPNSendBool(HTPNShared("FBSystemService"), @"exitAndRelaunch:", YES)) {
                pid_t pid;
                const char *args[] = {"killall", "SpringBoard", NULL};
                posix_spawn(&pid, "/var/jb/usr/bin/killall", NULL, NULL, (char *const *)args, NULL);
            }
            break;
        case 45: {  // Xoa cache (gioi han quyen mobile + sandbox): don cache truy cap duoc
            [[NSURLCache sharedURLCache] removeAllCachedResponses];
            NSFileManager *fm = NSFileManager.defaultManager;
            NSString *tmp = NSTemporaryDirectory();
            for (NSString *f in [fm contentsOfDirectoryAtPath:tmp error:nil])
                [fm removeItemAtPath:[tmp stringByAppendingPathComponent:f] error:nil];
            NSString *base = @"/var/mobile/Containers/Data/Application";
            for (NSString *u in [fm contentsOfDirectoryAtPath:base error:nil]) {
                NSString *c = [NSString stringWithFormat:@"%@/%@/Library/Caches", base, u];
                for (NSString *f in [fm contentsOfDirectoryAtPath:c error:nil])
                    [fm removeItemAtPath:[c stringByAppendingPathComponent:f] error:nil];
            }
            if (gS[S_HAPTIC]) { UIImpactFeedbackGenerator *h = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium]; [h impactOccurred]; }
            break;
        }
        default: {
            NSArray *apps = @[@"com.apple.camera", @"com.apple.mobileslideshow", @"com.apple.mobilecal", @"com.apple.Preferences",
                              @"com.apple.calculator", @"com.apple.mobilenotes", @"com.apple.mobiletimer", @"com.apple.mobilesafari",
                              @"com.apple.MobileSMS", @"com.apple.mobilephone", @"com.facebook.Facebook", @"com.facebook.Messenger",
                              @"vn.com.vng.zingalo", @"com.tigisoftware.Filza", @"org.coolstar.SileoStore"];
            NSInteger i = a - 28;
            if (i >= 0 && i < (NSInteger)apps.count) HTPNOpenApp(apps[i]);
            break;
        }
    }
}

#pragma mark - Bang thong tin

#define ACT_INFO 43

static NSString *HTPNMarketingName(NSString *mid) {
    static NSDictionary *m = nil;
    if (!m) m = @{@"iPhone14,2": @"iPhone 13 Pro", @"iPhone14,3": @"iPhone 13 Pro Max",
                  @"iPhone14,4": @"iPhone 13 mini", @"iPhone14,5": @"iPhone 13",
                  @"iPhone14,6": @"iPhone SE 3", @"iPhone14,7": @"iPhone 14", @"iPhone14,8": @"iPhone 14 Plus",
                  @"iPhone15,2": @"iPhone 14 Pro", @"iPhone15,3": @"iPhone 14 Pro Max",
                  @"iPhone15,4": @"iPhone 15", @"iPhone15,5": @"iPhone 15 Plus",
                  @"iPhone16,1": @"iPhone 15 Pro", @"iPhone16,2": @"iPhone 15 Pro Max"};
    return m[mid] ?: mid;
}

static NSString *HTPNChipName(NSString *mid) {
    static NSDictionary *m = nil;
    if (!m) m = @{@"iPhone14,2": @"A15 Bionic", @"iPhone14,3": @"A15 Bionic", @"iPhone14,4": @"A15 Bionic",
                  @"iPhone14,5": @"A15 Bionic", @"iPhone14,6": @"A15 Bionic", @"iPhone14,7": @"A15 Bionic",
                  @"iPhone14,8": @"A15 Bionic", @"iPhone15,2": @"A16 Bionic", @"iPhone15,3": @"A16 Bionic",
                  @"iPhone15,4": @"A16 Bionic", @"iPhone15,5": @"A16 Bionic",
                  @"iPhone16,1": @"A17 Pro", @"iPhone16,2": @"A17 Pro"};
    return m[mid];
}

static NSString *HTPNSysctlStr(const char *name) {
    size_t len = 0;
    if (sysctlbyname(name, NULL, &len, NULL, 0) != 0 || len == 0) return nil;
    char *buf = malloc(len);
    NSString *r = nil;
    if (sysctlbyname(name, buf, &len, NULL, 0) == 0) r = [NSString stringWithUTF8String:buf];
    free(buf);
    return r;
}

static NSString *HTPNUptimeString(void) {
    struct timeval bt; size_t sz = sizeof bt;
    int mib[2] = {CTL_KERN, KERN_BOOTTIME};
    if (sysctl(mib, 2, &bt, &sz, NULL, 0) != 0 || bt.tv_sec == 0) return @"—";
    long up = (long)(time(NULL) - bt.tv_sec);
    long d = up / 86400, h = (up % 86400) / 3600, mn = (up % 3600) / 60;
    if (d > 0) return [NSString stringWithFormat:@"%ld ngày %ld giờ", d, h];
    if (h > 0) return [NSString stringWithFormat:@"%ld giờ %ld phút", h, mn];
    return [NSString stringWithFormat:@"%ld phút", mn];
}

static NSString *HTPNBootTimeString(void) {
    struct timeval bt; size_t sz = sizeof bt;
    int mib[2] = {CTL_KERN, KERN_BOOTTIME};
    if (sysctl(mib, 2, &bt, &sz, NULL, 0) != 0 || bt.tv_sec == 0) return @"—";
    NSDateFormatter *df = [NSDateFormatter new];
    df.dateFormat = @"dd/MM HH:mm";
    return [df stringFromDate:[NSDate dateWithTimeIntervalSince1970:bt.tv_sec]];
}

static NSString *HTPNIPv4(const char *prefix) {
    struct ifaddrs *list = NULL;
    if (getifaddrs(&list) != 0) return @"—";
    NSString *ip = nil;
    for (struct ifaddrs *i = list; i; i = i->ifa_next) {
        if (!i->ifa_addr || i->ifa_addr->sa_family != AF_INET) continue;
        if (strncmp(i->ifa_name, prefix, strlen(prefix)) != 0) continue;
        char buf[INET_ADDRSTRLEN];
        inet_ntop(AF_INET, &((struct sockaddr_in *)i->ifa_addr)->sin_addr, buf, sizeof buf);
        ip = [NSString stringWithUTF8String:buf];
        break;
    }
    freeifaddrs(list);
    return ip ?: @"—";
}

static NSString *HTPNStorageString(void) {
    NSDictionary *fs = [[NSFileManager defaultManager] attributesOfFileSystemForPath:@"/private/var" error:nil];
    NSNumber *freeB = HTPNNum(fs, NSFileSystemFreeSize), *totB = HTPNNum(fs, NSFileSystemSize);
    if (!freeB) return @"—";
    double fg = freeB.doubleValue / 1e9, tg = totB ? totB.doubleValue / 1e9 : 0;
    if (tg > 0) return [NSString stringWithFormat:@"%.0f GB / %.0f GB", fg, tg];
    return [NSString stringWithFormat:@"%.0f GB", fg];
}

static UIColor *HTPNDimW(CGFloat a) { return [UIColor colorWithWhite:1 alpha:a]; }

// ===== Thoi tiet 7 ngay (open-meteo, mien phi, khong can key) =====
static NSString *HTPNWxEmoji(int code) {
    if (code == 0) return @"☀️";
    if (code <= 3) return @"⛅️";
    if (code == 45 || code == 48) return @"🌫";
    if (code >= 51 && code <= 57) return @"🌦";
    if (code >= 61 && code <= 67) return @"🌧";
    if (code >= 71 && code <= 77) return @"🌨";
    if (code >= 80 && code <= 82) return @"🌦";
    if (code >= 85 && code <= 86) return @"🌨";
    if (code >= 95) return @"⛈";
    return @"☁️";
}

@interface HTPNWeather : NSObject <CLLocationManagerDelegate>
@property (nonatomic, strong) CLLocationManager *loc;
@property (nonatomic, strong) NSDictionary *data;   // {cur, curCode, days:[{wd,emoji,max,min}]}
@property (nonatomic, strong) NSDate *time;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, copy) void (^onUpdate)(void);
+ (instancetype)shared;
- (void)refresh;
@end

@implementation HTPNWeather
+ (instancetype)shared {
    static HTPNWeather *s; static dispatch_once_t o;
    dispatch_once(&o, ^{ s = [HTPNWeather new]; });
    return s;
}
- (void)refresh {
    if (self.data && self.time && [[NSDate date] timeIntervalSinceDate:self.time] < 1800) {
        if (self.onUpdate) self.onUpdate();   // con moi (<30 phut)
        return;
    }
    if (self.loading) return;
    self.loading = YES;
    // Uu tien vi tri chinh xac neu san co; khong thi dinh vi theo IP (khong can quyen)
    if (!self.loc) {
        self.loc = [CLLocationManager new];
        self.loc.delegate = self;
        self.loc.desiredAccuracy = kCLLocationAccuracyKilometer;
    }
    @try { [self.loc requestWhenInUseAuthorization]; } @catch (__unused id e) {}
    CLLocation *last = self.loc.location;
    if (last && last.horizontalAccuracy > 0)
        [self fetchForLat:last.coordinate.latitude lon:last.coordinate.longitude];
    else
        [self fetchIP];
}
- (void)fetchIP {
    NSURL *u = [NSURL URLWithString:@"https://ipwho.is/?fields=latitude,longitude,success"];
    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSDictionary *j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        NSNumber *lat = [j isKindOfClass:NSDictionary.class] ? j[@"latitude"] : nil;
        NSNumber *lon = [j isKindOfClass:NSDictionary.class] ? j[@"longitude"] : nil;
        if (lat && lon) {
            [self fetchForLat:lat.doubleValue lon:lon.doubleValue];
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{ self.loading = NO; if (self.onUpdate) self.onUpdate(); });
        }
    }];
    [t resume];
}
- (void)locationManager:(CLLocationManager *)m didUpdateLocations:(NSArray<CLLocation *> *)locs {
    CLLocation *l = locs.lastObject;
    if (l) [self fetchForLat:l.coordinate.latitude lon:l.coordinate.longitude];
    else self.loading = NO;
}
- (void)locationManager:(CLLocationManager *)m didFailWithError:(NSError *)e {
    self.loading = NO;
    if (self.onUpdate) self.onUpdate();
}
- (void)fetchForLat:(double)lat lon:(double)lon {
    NSString *u = [NSString stringWithFormat:@"https://api.open-meteo.com/v1/forecast?latitude=%.3f&longitude=%.3f&current=temperature_2m,weather_code&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=7", lat, lon];
    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithURL:[NSURL URLWithString:u] completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSDictionary *j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        NSMutableDictionary *out = nil;
        if ([j isKindOfClass:NSDictionary.class]) {
            NSDictionary *cur = j[@"current"], *day = j[@"daily"];
            NSArray *codes = day[@"weather_code"], *maxs = day[@"temperature_2m_max"], *mins = day[@"temperature_2m_min"], *times = day[@"time"];
            if (codes.count) {
                out = [NSMutableDictionary dictionary];
                out[@"cur"] = @([cur[@"temperature_2m"] doubleValue]);
                out[@"curCode"] = @([cur[@"weather_code"] intValue]);
                NSMutableArray *days = [NSMutableArray array];
                NSDateFormatter *in = [NSDateFormatter new]; in.dateFormat = @"yyyy-MM-dd";
                NSArray *wd = @[@"CN", @"T2", @"T3", @"T4", @"T5", @"T6", @"T7"];
                NSCalendar *cal = [NSCalendar currentCalendar];
                for (NSUInteger i = 0; i < codes.count; i++) {
                    NSString *wdl = @"";
                    NSDate *dt = times.count > i ? [in dateFromString:times[i]] : nil;
                    if (dt) { NSInteger w = [cal component:NSCalendarUnitWeekday fromDate:dt]; wdl = wd[(w - 1) % 7]; }
                    [days addObject:@{ @"wd": i == 0 ? @"Nay" : wdl,
                                       @"emoji": HTPNWxEmoji([codes[i] intValue]),
                                       @"max": @([maxs[i] doubleValue]),
                                       @"min": @([mins[i] doubleValue]) }];
                }
                out[@"days"] = days;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.loading = NO;
            if (out) { self.data = out; self.time = [NSDate date]; }
            if (self.onUpdate) self.onUpdate();
        });
    }];
    [t resume];
}
@end

@interface HTPNInfoPanel : NSObject
@end

static UIWindow *gInfoWindow = nil;
static NSMutableArray<UIView *> *gInfoTabs = nil;
static UIStackView *gWeatherCol = nil;

@implementation HTPNInfoPanel

+ (UILabel *)lbl:(NSString *)t size:(CGFloat)sz color:(UIColor *)c weight:(UIFontWeight)w mono:(BOOL)mono {
    UILabel *l = [UILabel new];
    l.text = t;
    l.font = mono ? [UIFont monospacedDigitSystemFontOfSize:sz weight:w] : [UIFont systemFontOfSize:sz weight:w];
    l.textColor = c;
    return l;
}

+ (UIView *)row:(NSString *)name value:(NSString *)val {
    UIView *r = [UIView new];
    UILabel *l = [self lbl:name size:13 color:HTPNDimW(0.72) weight:UIFontWeightRegular mono:NO];
    UILabel *v = [self lbl:val ?: @"—" size:13 color:UIColor.whiteColor weight:UIFontWeightMedium mono:YES];
    v.textAlignment = NSTextAlignmentRight;
    l.translatesAutoresizingMaskIntoConstraints = NO;
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [r addSubview:l]; [r addSubview:v];
    UIView *line = [UIView new];
    line.backgroundColor = HTPNDimW(0.07);
    line.translatesAutoresizingMaskIntoConstraints = NO;
    [r addSubview:line];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:r.leadingAnchor],
        [l.centerYAnchor constraintEqualToAnchor:r.centerYAnchor],
        [v.trailingAnchor constraintEqualToAnchor:r.trailingAnchor],
        [v.centerYAnchor constraintEqualToAnchor:r.centerYAnchor],
        [v.leadingAnchor constraintGreaterThanOrEqualToAnchor:l.trailingAnchor constant:8],
        [r.heightAnchor constraintEqualToConstant:34],
        [line.leadingAnchor constraintEqualToAnchor:r.leadingAnchor],
        [line.trailingAnchor constraintEqualToAnchor:r.trailingAnchor],
        [line.bottomAnchor constraintEqualToAnchor:r.bottomAnchor],
        [line.heightAnchor constraintEqualToConstant:0.5],
    ]];
    return r;
}

+ (UIView *)chip:(NSString *)name value:(NSString *)val color:(UIColor *)vc {
    UIView *c = [UIView new];
    c.backgroundColor = HTPNDimW(0.06);
    c.layer.cornerRadius = 12;
    UILabel *l = [self lbl:name size:11 color:HTPNDimW(0.5) weight:UIFontWeightRegular mono:NO];
    UILabel *v = [self lbl:val size:16 color:vc weight:UIFontWeightSemibold mono:YES];
    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:@[l, v]];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 3;
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [c addSubview:st];
    [NSLayoutConstraint activateConstraints:@[
        [st.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:11],
        [st.trailingAnchor constraintLessThanOrEqualToAnchor:c.trailingAnchor constant:-11],
        [st.topAnchor constraintEqualToAnchor:c.topAnchor constant:9],
        [st.bottomAnchor constraintEqualToAnchor:c.bottomAnchor constant:-9],
    ]];
    return c;
}

+ (UIView *)pinTab {
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 8;

    float lv = UIDevice.currentDevice.batteryLevel;
    int pct = lv >= 0 ? (int)lroundf(lv * 100) : 0;
    BOOL charging = UIDevice.currentDevice.batteryState == UIDeviceBatteryStateCharging || UIDevice.currentDevice.batteryState == UIDeviceBatteryStateFull;
    UIColor *ring = HTPNBatteryColor();

    UIView *head = [UIView new];
    CGFloat R = 38, SW = 8, C = R + SW;
    UIView *ringBox = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 2 * C, 2 * C)];
    CAShapeLayer *track = [CAShapeLayer layer];
    track.path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(C, C) radius:R startAngle:0 endAngle:2 * M_PI clockwise:YES].CGPath;
    track.strokeColor = HTPNDimW(0.1).CGColor; track.fillColor = nil; track.lineWidth = SW;
    [ringBox.layer addSublayer:track];
    CAShapeLayer *prog = [CAShapeLayer layer];
    prog.path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(C, C) radius:R startAngle:-M_PI_2 endAngle:-M_PI_2 + 2 * M_PI * (pct / 100.0) clockwise:YES].CGPath;
    prog.strokeColor = ring.CGColor; prog.fillColor = nil; prog.lineWidth = SW; prog.lineCap = kCALineCapRound;
    [ringBox.layer addSublayer:prog];
    UILabel *pctL = [self lbl:[NSString stringWithFormat:@"%d", pct] size:22 color:UIColor.whiteColor weight:UIFontWeightBold mono:YES];
    pctL.frame = CGRectMake(0, C - 18, 2 * C, 24); pctL.textAlignment = NSTextAlignmentCenter;
    [ringBox addSubview:pctL];
    ringBox.translatesAutoresizingMaskIntoConstraints = NO;
    [head addSubview:ringBox];

    NSString *statusTxt = charging ? @"Đang sạc" : @"Dùng pin";
    if (INFO2_AMP != 0) statusTxt = INFO2_AMP > 0 ? @"Đang sạc" : @"Đang xả";
    UILabel *st1 = [self lbl:statusTxt size:15 color:UIColor.whiteColor weight:UIFontWeightSemibold mono:NO];
    NSString *vaTxt = @"";
    if (INFO2_VOLT > 0) vaTxt = [NSString stringWithFormat:@"%d mA · %.2f V", abs(INFO2_AMP), INFO2_VOLT / 1000.0];
    UILabel *st2 = [self lbl:vaTxt size:12 color:HTPNDimW(0.6) weight:UIFontWeightRegular mono:YES];
    UIStackView *sts = [[UIStackView alloc] initWithArrangedSubviews:@[st1, st2]];
    sts.axis = UILayoutConstraintAxisVertical; sts.spacing = 4; sts.alignment = UIStackViewAlignmentLeading;
    sts.translatesAutoresizingMaskIntoConstraints = NO;
    [head addSubview:sts];
    [NSLayoutConstraint activateConstraints:@[
        [ringBox.widthAnchor constraintEqualToConstant:2 * C],
        [ringBox.heightAnchor constraintEqualToConstant:2 * C],
        [ringBox.leadingAnchor constraintEqualToAnchor:head.leadingAnchor],
        [ringBox.topAnchor constraintEqualToAnchor:head.topAnchor constant:4],
        [ringBox.bottomAnchor constraintEqualToAnchor:head.bottomAnchor constant:-10],
        [sts.leadingAnchor constraintEqualToAnchor:ringBox.trailingAnchor constant:16],
        [sts.centerYAnchor constraintEqualToAnchor:ringBox.centerYAnchor],
    ]];
    [col addArrangedSubview:head];

    // Du lieu dung luong
    unsigned design = INFO2_DESIGN, curMax = INFO2_CURRENT;
    unsigned health = INFO_HEALTH;
    if (!health && design && curMax) health = (unsigned)lround(curMax * 100.0 / design);
    unsigned remainNow = curMax ? (unsigned)lround(curMax * MAX(0, lv)) : 0;   // mAh con lai theo % hien tai
    unsigned lostMah = (design && curMax && design >= curMax) ? (design - curMax) : 0;  // mAh mat do chai
    NSString *dash = @"—";
    #define MAHV(x) ((x) > 0 ? [NSString stringWithFormat:@"%u mAh", (x)] : dash)

    UIView *g1 = [self chip:@"Sức khỏe pin" value:INFO_VALID || health ? [NSString stringWithFormat:@"%u%%", health] : dash color:ring];
    UIView *g2 = [self chip:@"Lần sạc" value:INFO_VALID ? [NSString stringWithFormat:@"%u", INFO_CYCLES] : dash color:UIColor.whiteColor];
    UIView *g3 = [self chip:@"Dung lượng gốc" value:MAHV(design) color:UIColor.whiteColor];
    UIView *g4 = [self chip:@"Tối đa sau chai" value:MAHV(curMax) color:ring];
    UIView *g5 = [self chip:@"Còn lại hiện tại" value:MAHV(remainNow) color:UIColor.whiteColor];
    UIView *g6 = [self chip:@"Hao do chai" value:MAHV(lostMah) color:HTPNColor(0xEF9F27)];
    UIView *g7 = [self chip:@"Nhiệt độ" value:INFO_VALID ? [NSString stringWithFormat:@"%.1f°", INFO_TEMP] : dash color:HTPNColor(0xEF9F27)];
    NSString *vv = INFO2_VOLT > 0 ? [NSString stringWithFormat:@"%.2f V", INFO2_VOLT / 1000.0] : dash;
    UIView *g8 = [self chip:@"Điện áp" value:vv color:UIColor.whiteColor];
    UIDeviceBatteryState pbst = UIDevice.currentDevice.batteryState;
    BOOL chg = INFO2_AMP > 0 || pbst == UIDeviceBatteryStateCharging || pbst == UIDeviceBatteryStateFull;
    double watts = HTPNChargeWatts();
    NSString *wStr = watts > 0 ? [NSString stringWithFormat:@"%.1f W", watts] : dash;
    UIView *g9 = [self chip:(chg ? @"Công suất sạc" : @"Công suất") value:wStr color:(chg ? ring : UIColor.whiteColor)];
    NSString *aStr = INFO2_AMP != 0 ? [NSString stringWithFormat:@"%d mA", abs(INFO2_AMP)] : dash;
    UIView *g10 = [self chip:@"Dòng" value:aStr color:UIColor.whiteColor];
    UIStackView *r1 = [[UIStackView alloc] initWithArrangedSubviews:@[g1, g2]];
    UIStackView *r2 = [[UIStackView alloc] initWithArrangedSubviews:@[g3, g4]];
    UIStackView *r3 = [[UIStackView alloc] initWithArrangedSubviews:@[g5, g6]];
    UIStackView *r4 = [[UIStackView alloc] initWithArrangedSubviews:@[g7, g8]];
    UIStackView *r5 = [[UIStackView alloc] initWithArrangedSubviews:@[g9, g10]];
    for (UIStackView *rr in @[r1, r2, r3, r4, r5]) { rr.spacing = 8; rr.distribution = UIStackViewDistributionFillEqually; }
    [col addArrangedSubview:r1];
    [col addArrangedSubview:r2];
    [col addArrangedSubview:r3];
    [col addArrangedSubview:r4];
    [col addArrangedSubview:r5];
    #undef MAHV
    return col;
}

+ (UIView *)deviceTab {
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    NSString *mid = HTPNSysctlStr("hw.machine") ?: @"—";
    CGSize px = [UIScreen mainScreen].nativeBounds.size;
    double ram = NSProcessInfo.processInfo.physicalMemory / 1073741824.0;
    [col addArrangedSubview:[self row:@"Thiết bị" value:HTPNMarketingName(mid)]];
    [col addArrangedSubview:[self row:@"Tên máy" value:UIDevice.currentDevice.name]];
    [col addArrangedSubview:[self row:@"Hệ điều hành" value:[@"iOS " stringByAppendingString:UIDevice.currentDevice.systemVersion]]];
    if (HTPNChipName(mid)) [col addArrangedSubview:[self row:@"Chip" value:HTPNChipName(mid)]];
    [col addArrangedSubview:[self row:@"RAM" value:[NSString stringWithFormat:@"%.0f GB", ram]]];
    [col addArrangedSubview:[self row:@"Màn hình" value:[NSString stringWithFormat:@"%.0f×%.0f", px.width, px.height]]];
    [col addArrangedSubview:[self row:@"Dung lượng" value:HTPNStorageString()]];
    [col addArrangedSubview:[self row:@"Bật máy lúc" value:HTPNBootTimeString()]];
    [col addArrangedSubview:[self row:@"Đã bật" value:HTPNUptimeString()]];
    return col;
}

+ (UIView *)netTab {
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 8;
    unsigned down = (unsigned)(gS[S_SPEED] & 0x7FFFFFFF), up = (unsigned)((gS[S_SPEED] >> 32) & 0x7FFFFFFF);
    UIView *g1 = [self chip:@"Tải xuống" value:HTPNFmtKB(down) color:HTPNColor(0x5DCAA5)];
    UIView *g2 = [self chip:@"Tải lên" value:HTPNFmtKB(up) color:HTPNColor(0xF09595)];
    UIStackView *r1 = [[UIStackView alloc] initWithArrangedSubviews:@[g1, g2]];
    r1.spacing = 8; r1.distribution = UIStackViewDistributionFillEqually;
    [col addArrangedSubview:r1];
    UIStackView *rows = [UIStackView new];
    rows.axis = UILayoutConstraintAxisVertical;
    [rows addArrangedSubview:[self row:@"Wi‑Fi (IP)" value:HTPNIPv4("en0")]];
    [rows addArrangedSubview:[self row:@"Di động (IP)" value:HTPNIPv4("pdp_ip0")]];
    [col addArrangedSubview:rows];
    return col;
}

+ (void)dismiss {
    UIWindow *w = gInfoWindow;
    if (!w) return;
    [UIView animateWithDuration:0.22 animations:^{ w.alpha = 0; } completion:^(BOOL f) {
        w.hidden = YES;
        gInfoWindow = nil;
        gInfoTabs = nil;
        gWeatherCol = nil;
        [HTPNWeather shared].onUpdate = nil;
    }];
}

+ (UIView *)wxDayRow:(NSDictionary *)d {
    UIView *r = [UIView new];
    UILabel *wd = [self lbl:d[@"wd"] size:13 color:HTPNDimW(0.8) weight:UIFontWeightMedium mono:NO];
    UILabel *em = [self lbl:d[@"emoji"] size:17 color:UIColor.whiteColor weight:UIFontWeightRegular mono:NO];
    UILabel *mx = [self lbl:[NSString stringWithFormat:@"%.0f°", [d[@"max"] doubleValue]] size:13 color:UIColor.whiteColor weight:UIFontWeightSemibold mono:YES];
    UILabel *mn = [self lbl:[NSString stringWithFormat:@"%.0f°", [d[@"min"] doubleValue]] size:13 color:HTPNDimW(0.5) weight:UIFontWeightRegular mono:YES];
    for (UILabel *l in @[wd, em, mx, mn]) l.translatesAutoresizingMaskIntoConstraints = NO;
    [r addSubview:wd]; [r addSubview:em]; [r addSubview:mx]; [r addSubview:mn];
    [NSLayoutConstraint activateConstraints:@[
        [wd.leadingAnchor constraintEqualToAnchor:r.leadingAnchor],
        [wd.centerYAnchor constraintEqualToAnchor:r.centerYAnchor],
        [em.centerXAnchor constraintEqualToAnchor:r.centerXAnchor],
        [em.centerYAnchor constraintEqualToAnchor:r.centerYAnchor],
        [mn.trailingAnchor constraintEqualToAnchor:r.trailingAnchor],
        [mn.centerYAnchor constraintEqualToAnchor:r.centerYAnchor],
        [mx.trailingAnchor constraintEqualToAnchor:mn.leadingAnchor constant:-10],
        [mx.centerYAnchor constraintEqualToAnchor:r.centerYAnchor],
        [r.heightAnchor constraintEqualToConstant:30],
    ]];
    return r;
}

+ (void)populateWeather {
    UIStackView *col = gWeatherCol;
    if (!col) return;
    for (UIView *v in [col.arrangedSubviews copy]) { [col removeArrangedSubview:v]; [v removeFromSuperview]; }
    HTPNWeather *wx = [HTPNWeather shared];
    if (!wx.data) {
        UILabel *l = [self lbl:(wx.loading ? @"Đang tải thời tiết…" : @"Chưa lấy được thời tiết (cần quyền vị trí)") size:13 color:HTPNDimW(0.6) weight:UIFontWeightRegular mono:NO];
        l.textAlignment = NSTextAlignmentCenter; l.numberOfLines = 0;
        [col addArrangedSubview:l];
        return;
    }
    UIView *head = [UIView new];
    UILabel *emo = [self lbl:HTPNWxEmoji([wx.data[@"curCode"] intValue]) size:36 color:UIColor.whiteColor weight:UIFontWeightRegular mono:NO];
    UILabel *t = [self lbl:[NSString stringWithFormat:@"%.0f°C", [wx.data[@"cur"] doubleValue]] size:30 color:UIColor.whiteColor weight:UIFontWeightBold mono:YES];
    UILabel *sub = [self lbl:@"Hiện tại" size:11 color:HTPNDimW(0.5) weight:UIFontWeightRegular mono:NO];
    UIStackView *ts = [[UIStackView alloc] initWithArrangedSubviews:@[t, sub]];
    ts.axis = UILayoutConstraintAxisVertical; ts.spacing = 1; ts.alignment = UIStackViewAlignmentLeading;
    emo.translatesAutoresizingMaskIntoConstraints = NO; ts.translatesAutoresizingMaskIntoConstraints = NO;
    [head addSubview:emo]; [head addSubview:ts];
    [NSLayoutConstraint activateConstraints:@[
        [emo.leadingAnchor constraintEqualToAnchor:head.leadingAnchor],
        [emo.centerYAnchor constraintEqualToAnchor:head.centerYAnchor],
        [ts.leadingAnchor constraintEqualToAnchor:emo.trailingAnchor constant:12],
        [ts.centerYAnchor constraintEqualToAnchor:head.centerYAnchor],
        [head.topAnchor constraintEqualToAnchor:head.topAnchor],
        [head.heightAnchor constraintEqualToConstant:52],
    ]];
    [col addArrangedSubview:head];
    for (NSDictionary *d in wx.data[@"days"]) [col addArrangedSubview:[self wxDayRow:d]];
}

+ (UIView *)weatherTab {
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 6;
    gWeatherCol = col;
    [self populateWeather];
    [HTPNWeather shared].onUpdate = ^{ [HTPNInfoPanel populateWeather]; };
    [[HTPNWeather shared] refresh];
    return col;
}

+ (void)switchTab:(UIButton *)b {
    NSInteger idx = b.tag;
    for (UIView *v in b.superview.subviews)
        if ([v isKindOfClass:UIButton.class]) {
            v.backgroundColor = v.tag == idx ? HTPNDimW(0.14) : UIColor.clearColor;
            [(UIButton *)v setTitleColor:v.tag == idx ? UIColor.whiteColor : HTPNDimW(0.55) forState:UIControlStateNormal];
        }
    for (NSUInteger i = 0; i < gInfoTabs.count; i++) gInfoTabs[i].hidden = (NSInteger)i != idx;
}

+ (void)show {
    if (gInfoWindow) { [self dismiss]; return; }
    UIDevice.currentDevice.batteryMonitoringEnabled = YES;

    UIWindowScene *scene = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class] && s.activationState == UISceneActivationStateForegroundActive) { scene = (UIWindowScene *)s; break; }
    UIWindow *w = scene ? [[UIWindow alloc] initWithWindowScene:scene] : [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    w.windowLevel = UIWindowLevelStatusBar + 100;
    w.backgroundColor = UIColor.clearColor;
    UIViewController *vc = [UIViewController new];
    w.rootViewController = vc;
    gInfoWindow = w;

    UIView *dim = [[UIView alloc] initWithFrame:vc.view.bounds];
    dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    [dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)]];
    [vc.view addSubview:dim];

    CGFloat width = MIN(360, vc.view.bounds.size.width - 24);
    UIScrollView *card = [UIScrollView new];
    card.backgroundColor = [UIColor colorWithRed:0.07 green:0.07 blue:0.12 alpha:0.98];
    card.layer.cornerRadius = 22;
    card.showsVerticalScrollIndicator = NO;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [vc.view addSubview:card];
    CGFloat top = vc.view.safeAreaInsets.top > 0 ? vc.view.safeAreaInsets.top : 44;
    [NSLayoutConstraint activateConstraints:@[
        [card.topAnchor constraintEqualToAnchor:vc.view.topAnchor constant:top - 6],
        [card.centerXAnchor constraintEqualToAnchor:vc.view.centerXAnchor],
        [card.widthAnchor constraintEqualToConstant:width],
        [card.heightAnchor constraintLessThanOrEqualToAnchor:vc.view.heightAnchor multiplier:0.8],
    ]];

    UIStackView *content = [UIStackView new];
    content.axis = UILayoutConstraintAxisVertical;
    content.spacing = 12;
    content.layoutMargins = UIEdgeInsetsMake(14, 16, 18, 16);
    content.layoutMarginsRelativeArrangement = YES;
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [content.topAnchor constraintEqualToAnchor:card.topAnchor],
        [content.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
        [content.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [content.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        [content.widthAnchor constraintEqualToAnchor:card.widthAnchor],
    ]];
    // Cho the (scroll view) cao vua noi dung, bi gioi han boi rang buoc <=0.8 man hinh o tren
    NSLayoutConstraint *cardH = [card.heightAnchor constraintEqualToAnchor:content.heightAnchor];
    cardH.priority = 999;
    cardH.active = YES;

    UIView *tabBar = [UIView new];
    tabBar.backgroundColor = HTPNDimW(0.05);
    tabBar.layer.cornerRadius = 12;
    UIStackView *tabRow = [UIStackView new];
    tabRow.distribution = UIStackViewDistributionFillEqually;
    tabRow.spacing = 6;
    tabRow.translatesAutoresizingMaskIntoConstraints = NO;
    [tabBar addSubview:tabRow];
    [NSLayoutConstraint activateConstraints:@[
        [tabRow.topAnchor constraintEqualToAnchor:tabBar.topAnchor constant:4],
        [tabRow.bottomAnchor constraintEqualToAnchor:tabBar.bottomAnchor constant:-4],
        [tabRow.leadingAnchor constraintEqualToAnchor:tabBar.leadingAnchor constant:4],
        [tabRow.trailingAnchor constraintEqualToAnchor:tabBar.trailingAnchor constant:-4],
    ]];
    NSArray *titles = @[@"Pin", @"Máy", @"Mạng", @"Thời tiết"];
    for (NSUInteger i = 0; i < titles.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        [b setTitle:titles[i] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        b.titleLabel.adjustsFontSizeToFitWidth = YES;
        b.titleLabel.minimumScaleFactor = 0.8;
        b.tag = i;
        b.layer.cornerRadius = 9;
        [b setTitleColor:i == 0 ? UIColor.whiteColor : HTPNDimW(0.55) forState:UIControlStateNormal];
        b.backgroundColor = i == 0 ? HTPNDimW(0.14) : UIColor.clearColor;
        [b.heightAnchor constraintEqualToConstant:32].active = YES;
        [b addTarget:self action:@selector(switchTab:) forControlEvents:UIControlEventTouchUpInside];
        [tabRow addArrangedSubview:b];
    }
    [content addArrangedSubview:tabBar];

    gInfoTabs = [NSMutableArray array];
    UIView *pin = [self pinTab], *dev = [self deviceTab], *net = [self netTab], *wx = [self weatherTab];
    for (UIView *t in @[pin, dev, net, wx]) { [gInfoTabs addObject:t]; [content addArrangedSubview:t]; }
    dev.hidden = YES; net.hidden = YES; wx.hidden = YES;

    UIStackView *actions = [UIStackView new];
    actions.spacing = 8; actions.distribution = UIStackViewDistributionFillEqually;
    for (NSString *t in @[@"Sao chép", @"Đóng"]) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        [b setTitle:t forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        [b setTitleColor:HTPNDimW(0.85) forState:UIControlStateNormal];
        b.backgroundColor = HTPNDimW(0.06);
        b.layer.cornerRadius = 10;
        [b.heightAnchor constraintEqualToConstant:38].active = YES;
        [b addTarget:self action:[t isEqualToString:@"Đóng"] ? @selector(dismiss) : @selector(copyInfo) forControlEvents:UIControlEventTouchUpInside];
        [actions addArrangedSubview:b];
    }
    [content addArrangedSubview:actions];

    w.alpha = 0;
    w.hidden = NO;
    [w makeKeyAndVisible];
    card.transform = CGAffineTransformMakeTranslation(0, -20);
    [UIView animateWithDuration:0.26 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0.4 options:0 animations:^{
        w.alpha = 1;
        card.transform = CGAffineTransformIdentity;
    } completion:nil];
}

+ (void)copyInfo {
    float lv = UIDevice.currentDevice.batteryLevel;
    NSString *s = [NSString stringWithFormat:@"Pin %d%% · độ chai %u%% · %u lần sạc · %.1f°C\nMáy %@ · iOS %@ · trống %@",
        lv >= 0 ? (int)lroundf(lv * 100) : 0, INFO_HEALTH, INFO_CYCLES, INFO_TEMP,
        HTPNMarketingName(HTPNSysctlStr("hw.machine") ?: @"—"), UIDevice.currentDevice.systemVersion, HTPNStorageString()];
    UIPasteboard.generalPasteboard.string = s;
    [self dismiss];
}

@end

static void HTPNDispatch(NSInteger a) {
    if (a <= 0) return;
    if (gS[S_HAPTIC]) {
        UIImpactFeedbackGenerator *h = [[UIImpactFeedbackGenerator alloc] initWithStyle:gS[S_HAPTIC] >= 2 ? UIImpactFeedbackStyleMedium : UIImpactFeedbackStyleLight];
        [h impactOccurred];
    }
    // Bang thong tin phai hien ngay trong tien trinh dang chay (de noi tren app hien thoi)
    if (a == ACT_INFO) { [HTPNInfoPanel show]; return; }
    if (gIsSB) { HTPNPerform(a); return; }
    // Trong app: nho SpringBoard lam
    static int tok = -1;
    if (tok < 0) notify_register_check(kHTPNNotifyAction, &tok);
    if (tok >= 0) notify_set_state(tok, (uint64_t)a);
    notify_post(kHTPNNotifyAction);
}

@interface HTPNGestureTarget : NSObject
@property (nonatomic, weak) UIView *sb;
@property (nonatomic, strong) UITapGestureRecognizer *tap, *dbl;
@property (nonatomic, strong) UILongPressGestureRecognizer *hold;
@property (nonatomic, strong) UISwipeGestureRecognizer *swL, *swR;
@end

@implementation HTPNGestureTarget
- (BOOL)leftSide:(UIGestureRecognizer *)g {
    return [g locationInView:self.sb].x < self.sb.bounds.size.width / 2;
}
- (void)onTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded) return;
    // Uu tien cham trung o
    CGPoint pt = [g locationInView:self.sb];
    for (int side = 0; side < 2; side++) {
        HTPNBarView *bar = objc_getAssociatedObject(self.sb, side ? &kRightKey : &kLeftKey);
        if (!bar || bar.hidden) continue;
        for (NSUInteger i = 0; i < bar.pills.count; i++) {
            HTPNPill *p = bar.pills[i];
            CGRect f = CGRectInset([p convertRect:p.bounds toView:self.sb], -3, -3);
            uint64_t act = gS[S_GPILL0 + side * 3 + i];
            if (act && CGRectContainsPoint(f, pt)) { HTPNDispatch((NSInteger)act); return; }
        }
    }
    HTPNDispatch((NSInteger)gS[[self leftSide:g] ? S_GL_TAP : S_GR_TAP]);
}
- (void)onDouble:(UITapGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateEnded) HTPNDispatch((NSInteger)gS[[self leftSide:g] ? S_GL_DBL : S_GR_DBL]);
}
- (void)onHold:(UILongPressGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan) HTPNDispatch((NSInteger)gS[[self leftSide:g] ? S_GL_LONG : S_GR_LONG]);
}
- (void)onSwipe:(UISwipeGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded) return;
    BOOL left = [self leftSide:g];
    BOOL toLeft = g.direction == UISwipeGestureRecognizerDirectionLeft;
    HTPNDispatch((NSInteger)gS[left ? (toLeft ? S_GL_SWL : S_GL_SWR) : (toLeft ? S_GR_SWL : S_GR_SWR)]);
}
@end

static char kGestKey;

// Gan cu chi vao status bar (khong chan cac thao tac goc cua iOS)
static void HTPNInstallGestures(UIView *sb) {
    BOOL on = gS[S_GESTON] && !HTPNIsCC(sb) && sb.bounds.size.height >= 44;
    HTPNGestureTarget *t = objc_getAssociatedObject(sb, &kGestKey);
    if (!t) {
        if (!on) return;
        t = [HTPNGestureTarget new];
        t.sb = sb;
        t.dbl = [[UITapGestureRecognizer alloc] initWithTarget:t action:@selector(onDouble:)];
        t.dbl.numberOfTapsRequired = 2;
        t.tap = [[UITapGestureRecognizer alloc] initWithTarget:t action:@selector(onTap:)];
        [t.tap requireGestureRecognizerToFail:t.dbl];
        t.hold = [[UILongPressGestureRecognizer alloc] initWithTarget:t action:@selector(onHold:)];
        t.hold.minimumPressDuration = 0.5;
        t.swL = [[UISwipeGestureRecognizer alloc] initWithTarget:t action:@selector(onSwipe:)];
        t.swL.direction = UISwipeGestureRecognizerDirectionLeft;
        t.swR = [[UISwipeGestureRecognizer alloc] initWithTarget:t action:@selector(onSwipe:)];
        t.swR.direction = UISwipeGestureRecognizerDirectionRight;
        for (UIGestureRecognizer *g in @[t.dbl, t.tap, t.hold, t.swL, t.swR]) {
            g.cancelsTouchesInView = NO;
            g.delaysTouchesBegan = NO;
            g.delaysTouchesEnded = NO;
            [sb addGestureRecognizer:g];
        }
        objc_setAssociatedObject(sb, &kGestKey, t, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    BOOL anyPill = NO;
    for (int i = 0; i < 6; i++) if (gS[S_GPILL0 + i]) anyPill = YES;
    // Cu chi nao khong gan hanh dong thi tat, de khong lam cham / chan thao tac goc
    t.tap.enabled  = on && (gS[S_GL_TAP] || gS[S_GR_TAP] || anyPill);
    t.dbl.enabled  = on && (gS[S_GL_DBL] || gS[S_GR_DBL]);
    t.hold.enabled = on && (gS[S_GL_LONG] || gS[S_GR_LONG]);
    t.swL.enabled  = on && (gS[S_GL_SWL] || gS[S_GR_SWL]);
    t.swR.enabled  = on && (gS[S_GL_SWR] || gS[S_GR_SWR]);
    if (on) sb.userInteractionEnabled = YES;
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
    if (ON && HTPNIsNetType(text)) {
        [self setTextColor:[self textColor]];
        HTPNUpdateNetBadge((UILabel *)self);
    }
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
        // Khong chay trong app extension (.appex) - mấy tiến trình nền không có thanh trạng thái
        NSString *bpath = NSBundle.mainBundle.bundlePath;
        if ([bpath hasSuffix:@".appex"] || [bpath containsString:@".appex/"]) return;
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
            // Hanh dong cu chi gui tu app
            int t5 = 0;
            notify_register_dispatch(kHTPNNotifyAction, &t5, dispatch_get_main_queue(), ^(int t) {
                uint64_t a = 0;
                notify_get_state(t, &a);
                HTPNPerform((NSInteger)a);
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
