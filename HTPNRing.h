// Vong sang quanh Dynamic Island. Chi import MOT lan trong Tweak.x (dung gS, SBON, HTPNScreenOf... cua file do).
// Binh thuong dung yen (khong animation nao chay); chi quay vai giay khi co thong bao, hoac suot luc dang sac.
#pragma once
#import "HTPNRingColors.h"
#include <substrate.h>   // Logos chen khai bao MSHookMessageEx sau file nay nen phai tu khai bao

static char kRingKey;
static BOOL gRingLocked = NO, gRingDim = NO;
static NSUInteger gRingDimGen = 0;
static CFAbsoluteTime gRingBurstEnd = 0;

#define RING_SPIN_SEC   1.6
#define RING_SPIN_TIMES 3
#define RING_DIM_AFTER  30.0

// Chi may co Dynamic Island that
static BOOL HTPNHasIsland(void) {
    static BOOL has = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *m = HTPNSysctlStr("hw.machine");
        has = m && [@[@"iPhone15,2", @"iPhone15,3", @"iPhone15,4", @"iPhone15,5", @"iPhone16,1", @"iPhone16,2"] containsObject:m];
    });
    return has;
}

@interface HTPNRingView : UIView
@property (nonatomic, strong) CALayer *holder;
@property (nonatomic, strong) CALayer *maskLayer;
@property (nonatomic, strong) CAGradientLayer *grad;
@property (nonatomic, copy) NSString *sig;
@end

@implementation HTPNRingView

- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        self.opaque = NO;
        _holder = [CALayer layer];
        _maskLayer = [CALayer layer];
        _grad = [CAGradientLayer layer];
        _grad.type = kCAGradientLayerConic;
        _grad.startPoint = CGPointMake(0.5, 0.5);
        _grad.endPoint = CGPointMake(0.5, 0);
        [_holder addSublayer:_grad];
        _holder.mask = _maskLayer;
        [self.layer addSublayer:_holder];
    }
    return self;
}

// Mat na (vong + quang sang) chi ve lai khi doi kich thuoc / do day
- (void)setIsland:(CGSize)isl width:(CGFloat)w glow:(BOOL)glow palette:(NSInteger)pal {
    NSString *s = [NSString stringWithFormat:@"%.2f-%.2f-%.1f-%d-%ld", isl.width, isl.height, w, (int)glow, (long)pal];
    if ([s isEqualToString:self.sig]) return;
    self.sig = s;
    CGSize size = self.bounds.size;
    CGRect inner = CGRectMake((size.width - isl.width) / 2, (size.height - isl.height) / 2, isl.width, isl.height);
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGRect outer = CGRectInset(inner, -w, -w);
        UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:outer cornerRadius:outer.size.height / 2];
        if (glow) CGContextSetShadowWithColor(c, CGSizeZero, 8, [UIColor colorWithWhite:1 alpha:0.9].CGColor);
        [UIColor.whiteColor setFill];
        [p fill];
        // Khoet phan ben trong (cho Dynamic Island)
        CGContextSetShadowWithColor(c, CGSizeZero, 0, NULL);
        CGContextSetBlendMode(c, kCGBlendModeClear);
        [[UIBezierPath bezierPathWithRoundedRect:inner cornerRadius:inner.size.height / 2] fill];
    }];
    NSMutableArray *cols = [NSMutableArray array];
    for (UIColor *k in HTPNRingColors(pal)) [cols addObject:(id)k.CGColor];
    CGFloat side = ceil(hypot(size.width, size.height));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.holder.frame = self.bounds;
    self.maskLayer.frame = self.bounds;
    self.maskLayer.contentsScale = img.scale;
    self.maskLayer.contents = (id)img.CGImage;
    self.grad.bounds = CGRectMake(0, 0, side, side);
    self.grad.position = CGPointMake(size.width / 2, size.height / 2);
    self.grad.colors = cols;
    [CATransaction commit];
}

- (void)addSpin:(NSString *)key duration:(double)d times:(float)n {
    if ([self.grad animationForKey:key]) return;
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    a.fromValue = @0;
    a.toValue = @(2 * M_PI);
    a.duration = d;
    a.repeatCount = n;
    a.preferredFrameRateRange = CAFrameRateRangeMake(15, 30, 30);   // khong keo man hinh len 120 Hz
    [self.grad addAnimation:a forKey:key];
}

- (void)stopSpin {
    if (self.grad.animationKeys.count) [self.grad removeAllAnimations];
}

@end

static void HTPNUpdateRing(UIView *sb, int scr) {
    HTPNRingView *v = objc_getAssociatedObject(sb, &kRingKey);
    CGSize b = sb.bounds.size;
    BOOL show = SBON(sb) && gS[S_RINGON] && HTPNHasIsland() && scr != 1 && !gRingLocked && !gScreenOff
             && b.height >= 44 && b.width >= 300 && b.width <= 500          // bo qua may xoay ngang / chua co kich thuoc
             && !NSProcessInfo.processInfo.lowPowerModeEnabled;
    if (!show) {
        if (v) { [v stopSpin]; v.hidden = YES; }
        return;
    }
    if (!v) {
        v = [[HTPNRingView alloc] initWithFrame:CGRectZero];
        [sb insertSubview:v atIndex:0];
        objc_setAssociatedObject(sb, &kRingKey, v, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // Dynamic Island luc nghi: 126 x 37 diem, cach mep tren 11 diem (doi theo che do Phong to man hinh)
    CGFloat ns = UIScreen.mainScreen.nativeScale, z = ns > 0 ? 3.0 / ns : 1;
    #define RING_ADJ(i) ((CGFloat)((long long)gS[i] - kHTPNBias) / 10.0)
    CGSize isl = CGSizeMake(MAX(40, 126 * z + RING_ADJ(S_RINGDW)), MAX(20, 37 * z + RING_ADJ(S_RINGDH)));
    CGFloat w = MAX(1, MIN(5, gS[S_RINGW] / 10.0)), pad = w + 14;
    CGPoint mid = CGPointMake(b.width / 2 + RING_ADJ(S_RINGX), (11 + 18.5) * z + RING_ADJ(S_RINGY));
    #undef RING_ADJ
    CGRect f = CGRectMake(mid.x - isl.width / 2 - pad, mid.y - isl.height / 2 - pad, isl.width + 2 * pad, isl.height + 2 * pad);
    if (!CGRectEqualToRect(v.frame, f)) v.frame = f;
    [v setIsland:isl width:w glow:gS[S_RINGGLOW] != 0 palette:(NSInteger)MIN(3ULL, gS[S_RINGPAL])];
    v.hidden = NO;

    BOOL motion = !UIAccessibilityIsReduceMotionEnabled();
    BOOL charge = motion && gS[S_RINGCHARGE] && UIDevice.currentDevice.batteryState == UIDeviceBatteryStateCharging;
    BOOL burst = CFAbsoluteTimeGetCurrent() < gRingBurstEnd;
    if (charge) [v addSpin:@"charge" duration:4 times:HUGE_VALF];
    else if ([v.grad animationForKey:@"charge"]) [v.grad removeAnimationForKey:@"charge"];
    CGFloat a = MAX(0.2, MIN(1, gS[S_RINGALPHA] / 100.0));
    if (burst) a = 1;
    else if (gRingDim && gS[S_RINGDIM] && !charge) a *= 0.5;
    if (fabs(v.alpha - a) > 0.01) v.alpha = a;
}

static void HTPNRingUpdateAll(void) {
    for (UIView *sb in gStatusBars.allObjects) HTPNUpdateRing(sb, HTPNScreenOf(sb));
}

// Sang lai binh thuong, roi tu mo bot sau 30 giay (do luu hinh OLED)
static void HTPNRingWake(void) {
    gRingDim = NO;
    NSUInteger gen = ++gRingDimGen;
    HTPNRingUpdateAll();
    if (!gS[S_RINGON] || !gS[S_RINGDIM] || !HTPNHasIsland()) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(RING_DIM_AFTER * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gen != gRingDimGen) return;
        gRingDim = YES;
        HTPNRingUpdateAll();
    });
}

// Quay vai vong roi dung (goi tren luong chinh)
static void HTPNRingBurst(void) {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now < gRingBurstEnd || !gS[S_RINGON] || gRingLocked || gScreenOff) return;
    gRingBurstEnd = now + RING_SPIN_SEC * RING_SPIN_TIMES;
    HTPNRingWake();
    if (!UIAccessibilityIsReduceMotionEnabled())
        for (UIView *sb in gStatusBars.allObjects) {
            HTPNRingView *v = objc_getAssociatedObject(sb, &kRingKey);
            if (v && !v.hidden && ![v.grad animationForKey:@"charge"]) [v addSpin:@"burst" duration:RING_SPIN_SEC times:RING_SPIN_TIMES];
        }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((RING_SPIN_SEC * RING_SPIN_TIMES + 0.1) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ HTPNRingUpdateAll(); });
}

static void HTPNRingNotified(void) {
    dispatch_async(dispatch_get_main_queue(), ^{ if (gS[S_RINGNOTIF]) HTPNRingBurst(); });
}

static void (*HTPNOrigPublish)(id, SEL, id, unsigned long long) = NULL;
static void HTPNHookPublish(id self, SEL _cmd, id bulletin, unsigned long long dest) {
    HTPNOrigPublish(self, _cmd, bulletin, dest);
    HTPNRingNotified();
}

// Chay mot lan trong SpringBoard
static void HTPNRingSetup(void) {
    if (!HTPNHasIsland()) return;
    // Thong bao moi: chi hook khi ham ton tai va dung so tham so
    Class bb = objc_getClass("BBServer");
    SEL pub = sel_registerName("publishBulletin:destinations:");
    Method m = bb ? class_getInstanceMethod(bb, pub) : NULL;
    if (m && method_getNumberOfArguments(m) == 4)
        MSHookMessageEx(bb, pub, (IMP)HTPNHookPublish, (IMP *)&HTPNOrigPublish);

    static int tLock = 0, tTest = 0;
    notify_register_dispatch("com.apple.springboard.lockstate", &tLock, dispatch_get_main_queue(), ^(int t) {
        uint64_t s = 0;
        notify_get_state(t, &s);
        gRingLocked = s != 0;
        if (gRingLocked) HTPNRingUpdateAll(); else HTPNRingWake();
    });
    uint64_t s = 0;
    if (notify_get_state(tLock, &s) == NOTIFY_STATUS_OK) gRingLocked = s != 0;
    // Nut "Xem thu" trong Cai dat
    notify_register_dispatch(kHTPNNotifyRing, &tTest, dispatch_get_main_queue(), ^(int t) { HTPNRingBurst(); });
    [NSNotificationCenter.defaultCenter addObserverForName:NSProcessInfoPowerStateDidChangeNotification object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) { HTPNRingUpdateAll(); }];
}
