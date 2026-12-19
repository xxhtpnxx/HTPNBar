// Ve chu 5G / LTE theo kieu: dung chung cho tweak va trang Cai dat (ham inline, khong trung ten)
#pragma once
#import <UIKit/UIKit.h>

static inline NSArray<NSString *> *HTPNNetStyleNames(void) {
    return @[@"Gốc iOS", @"Chữ đậm", @"Ô nền bo tròn", @"Viền bo tròn", @"Số to, chữ nhỏ (5ᴳ)",
             @"Chấm tròn phía trước", @"Ngoặc vuông [5G]", @"Chữ nghiêng", @"Ô nền vuông", @"Gạch chân", @"Nền mờ cùng màu",
             @"5G kèm sóng (đậm)"];
}

// Kieu 11: chu 5G co kem 3 vach song hinh quat (chi khi text co "5G")
static inline BOOL HTPNNetHas5G(NSString *t) {
    return t && [t rangeOfString:@"5G" options:NSCaseInsensitiveSearch].location != NSNotFound;
}

static inline UIFont *HTPNNetFont(NSInteger style, CGFloat fs) {
    UIFont *f = [UIFont systemFontOfSize:fs weight:(style == 1 || style == 11) ? UIFontWeightHeavy : UIFontWeightBold];
    if (style == 7) {
        UIFontDescriptor *d = [f.fontDescriptor fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitBold | UIFontDescriptorTraitItalic];
        if (d) f = [UIFont fontWithDescriptor:d size:fs];
    }
    return f;
}

static inline NSString *HTPNNetText(NSInteger style, NSString *t) {
    return style == 6 ? [NSString stringWithFormat:@"[%@]", t] : t;
}

static inline BOOL HTPNNetIsBright(UIColor *c) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [c getRed:&r green:&g blue:&b alpha:&a];
    return (0.299 * r + 0.587 * g + 0.114 * b) > 0.7;
}

// Kieu 4: tach phan so (to) va phan chu (nho, nang len)
static inline void HTPNNetSplit(NSString *t, NSString **digits, NSString **rest) {
    NSUInteger i = 0;
    while (i < t.length && [t characterAtIndex:i] >= '0' && [t characterAtIndex:i] <= '9') i++;
    if (i == 0 || i == t.length) { *digits = t; *rest = @""; return; }
    *digits = [t substringToIndex:i];
    *rest = [t substringFromIndex:i];
}

static inline CGSize HTPNNetBadgeSize(NSInteger style, NSString *t, CGFloat fs) {
    UIFont *f = HTPNNetFont(style, fs);
    CGSize ts = [HTPNNetText(style, t) sizeWithAttributes:@{NSFontAttributeName: f}];
    ts = CGSizeMake(ceil(ts.width), ceil(ts.height));
    switch (style) {
        case 2: case 3: case 8: case 10: return CGSizeMake(ts.width + 8, ts.height + 1);
        case 4: {
            NSString *d, *r;
            HTPNNetSplit(t, &d, &r);
            CGFloat w = [d sizeWithAttributes:@{NSFontAttributeName: f}].width
                      + [r sizeWithAttributes:@{NSFontAttributeName: [f fontWithSize:fs * 0.62]}].width;
            return CGSizeMake(ceil(w) + 1, ts.height);
        }
        case 5: return CGSizeMake(ts.width + ceil(fs * 0.6), ts.height);
        case 9: return CGSizeMake(ts.width, ts.height + 2);
        case 11: return HTPNNetHas5G(t) ? CGSizeMake(ts.width + 2 + ceil(ts.height * 0.62), ts.height) : ts;
        default: return ts;
    }
}

static inline void HTPNDrawNetBadge(NSInteger style, NSString *t, UIColor *c, CGFloat fs, CGRect r) {
    UIFont *f = HTPNNetFont(style, fs);
    UIColor *onFill = HTPNNetIsBright(c) ? UIColor.blackColor : UIColor.whiteColor;
    UIColor *tc = (style == 2 || style == 8) ? onFill : c;
    NSString *txt = HTPNNetText(style, t);
    NSDictionary *at = @{NSFontAttributeName: f, NSForegroundColorAttributeName: tc};
    CGSize ts = [txt sizeWithAttributes:at];
    CGFloat midY = CGRectGetMidY(r);
    switch (style) {
        case 2: [c setFill]; [[UIBezierPath bezierPathWithRoundedRect:r cornerRadius:r.size.height / 2] fill]; break;
        case 8: [c setFill]; [[UIBezierPath bezierPathWithRoundedRect:r cornerRadius:2] fill]; break;
        case 10: [[c colorWithAlphaComponent:0.25] setFill]; [[UIBezierPath bezierPathWithRoundedRect:r cornerRadius:r.size.height / 2] fill]; break;
        case 3: {
            UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(r, 0.6, 0.6) cornerRadius:r.size.height / 2];
            p.lineWidth = 1.2;
            [c setStroke];
            [p stroke];
            break;
        }
        default: break;
    }
    if (style == 4) {
        NSString *d, *rest;
        HTPNNetSplit(t, &d, &rest);
        NSDictionary *big = @{NSFontAttributeName: f, NSForegroundColorAttributeName: c};
        NSDictionary *small = @{NSFontAttributeName: [f fontWithSize:fs * 0.62], NSForegroundColorAttributeName: c};
        CGSize ds = [d sizeWithAttributes:big];
        [d drawAtPoint:CGPointMake(r.origin.x, midY - ds.height / 2) withAttributes:big];
        [rest drawAtPoint:CGPointMake(r.origin.x + ds.width + 0.5, midY - ds.height / 2 - 0.5) withAttributes:small];
        return;
    }
    if (style == 5) {
        CGFloat dr = fs * 0.18;
        [c setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(r.origin.x + 0.5, midY - dr, dr * 2, dr * 2)] fill];
        [txt drawAtPoint:CGPointMake(CGRectGetMaxX(r) - ts.width, midY - ts.height / 2) withAttributes:at];
        return;
    }
    if (style == 11) {
        CGFloat ty = midY - ts.height / 2;
        [txt drawAtPoint:CGPointMake(r.origin.x, ty) withAttributes:at];
        if (HTPNNetHas5G(t)) {
            CGFloat aR = ts.height * 0.6;
            CGFloat ax = r.origin.x + ts.width + 2;
            CGPoint ac = CGPointMake(ax, ty + aR);     // tam goc duoi-trai -> song toa len goc phai
            CGFloat lw = MAX(1.0, aR * 0.22);
            [c setStroke];
            for (NSInteger i = 0; i < 3; i++) {
                CGFloat rr = lw / 2 + (aR - lw) / 3.0 * (i + 0.5);
                UIBezierPath *ap = [UIBezierPath bezierPathWithArcCenter:ac radius:rr startAngle:-M_PI_2 endAngle:0 clockwise:YES];
                ap.lineWidth = lw;
                ap.lineCapStyle = kCGLineCapRound;
                [ap stroke];
            }
        }
        return;
    }
    CGFloat ty = style == 9 ? r.origin.y : midY - ts.height / 2;
    [txt drawAtPoint:CGPointMake(CGRectGetMidX(r) - ts.width / 2, ty) withAttributes:at];
    if (style == 9) {
        [c setFill];
        UIRectFill(CGRectMake(r.origin.x, CGRectGetMaxY(r) - 1.5, r.size.width, 1.5));
    }
}
