#import "HTPNBatteryGlyph.h"

static void HTPNGlyphGradient(CGContextRef ctx, NSArray<UIColor *> *colors, CGRect r, CGPoint p0, CGPoint p1) {
    if (CGPointEqualToPoint(p0, p1)) { p0 = CGPointMake(0, 0.5); p1 = CGPointMake(1, 0.5); }
    NSMutableArray *cols = [NSMutableArray array];
    for (UIColor *c in colors) [cols addObject:(id)c.CGColor];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGGradientRef gr = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)cols, NULL);
    CGContextDrawLinearGradient(ctx, gr,
        CGPointMake(r.origin.x + p0.x * r.size.width, r.origin.y + p0.y * r.size.height),
        CGPointMake(r.origin.x + p1.x * r.size.width, r.origin.y + p1.y * r.size.height),
        kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(gr);
    CGColorSpaceRelease(cs);
}


@implementation HTPN_GLYPH_CLASS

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
        case 17: return CGSizeMake(27, 13);   // iOS 16 % trong
        case 18: return CGSizeMake(26, 11);   // vien nang manh
        case 19: return CGSizeMake(26, 12);   // ngang 3 khoi
        case 20: return CGSizeMake(17, 17);   // tron day dan % trong
        case 21: return CGSizeMake(13, 21);   // pin dung % trong
        default: return CGSizeZero;
    }
}

+ (BOOL)textInsideStyle:(NSInteger)style {
    return style == 3 || style == 6 || style == 17 || style == 20 || style == 21;
}

+ (NSInteger)styleCount { return 22; }

+ (NSArray<NSString *> *)styleNames {
    return @[@"Chỉ %", @"Icon gốc iOS", @"Ngang · viền", @"Ngang · % trong", @"Dọc · viền", @"Dọc · mảnh",
             @"Vòng tròn · % trong", @"Ngang · bo tròn đặc", @"Ngang · 5 vạch", @"Ngang · 10 vạch nhỏ", @"Dọc · 4 vạch",
             @"Vòng tròn mảnh", @"Nửa vòng (đồng hồ)", @"Chấm tròn đầy dần", @"Thanh mảnh", @"Trái tim", @"Tia sét",
             @"Kiểu iOS 16 · % trong", @"Viên nang mỏng", @"Ngang · 3 khối", @"Tròn đầy dần · % trong", @"Pin đứng · % trong"];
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
    HTPNGlyphGradient(ctx, self.gradColors, self.bounds, self.gradStart, self.gradEnd);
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
        case 17: {
            // Giong iOS 16: than pin dac, phan con lai xam, so % trang dam o giua
            CGRect body = CGRectMake(0, 0, w - 3, h);
            [dim setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(w - 2, h / 2 - 2.25, 2, 4.5) cornerRadius:1] fill];
            [self fillShape:[UIBezierPath bezierPathWithRoundedRect:body cornerRadius:4] level:lv vertical:NO];
            [self drawText:pct inRect:body size:h - 3];
            break;
        }
        case 18: {
            // Vien nang manh: vien 1pt bo tron, ruot cach vien 1.5pt
            CGRect body = CGRectMake(0.5, 0.5, w - 3.5, h - 1);
            UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:body cornerRadius:body.size.height / 2];
            p.lineWidth = 1;
            [dim setStroke];
            [p stroke];
            [dim setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(w - 2.3, h / 2 - 1.75, 1.8, 3.5) cornerRadius:0.9] fill];
            CGRect in = CGRectInset(body, 1.8, 1.8);
            in.size.width = MAX(in.size.height, in.size.width * lv);
            if (lv > 0) [self paint:[UIBezierPath bezierPathWithRoundedRect:in cornerRadius:in.size.height / 2] stroke:NO];
            break;
        }
        case 19: {
            CGRect body = CGRectMake(0.5, 0.5, w - 3.5, h - 1);
            UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:body cornerRadius:3];
            p.lineWidth = 1;
            [dim setStroke];
            [p stroke];
            [dim setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(w - 2.5, h / 2 - 2, 2, 4) cornerRadius:1] fill];
            [self segments:3 inRect:CGRectInset(body, 2, 2) level:lv vertical:NO];
            break;
        }
        case 20:
            [self fillShape:[UIBezierPath bezierPathWithOvalInRect:CGRectInset(b, 0.5, 0.5)] level:lv vertical:YES];
            [self drawText:pct inRect:b size:lv >= 1 ? 6.5 : 7.5];
            break;
        case 21: {
            [dim setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(w * 0.3, 0, w * 0.4, 2) cornerRadius:1] fill];
            CGRect body = CGRectMake(0, 2.5, w, h - 2.5);
            [self fillShape:[UIBezierPath bezierPathWithRoundedRect:body cornerRadius:3] level:lv vertical:YES];
            [self drawText:pct inRect:body size:lv >= 1 ? 6 : 7];
            break;
        }
        default: break;
    }
    // Dang sac: ve tia set CHINH GIUA than pin theo dung khung tung kieu
    if (self.charging && self.style != 16) {        // kieu 16 ban than da la tia set
        CGRect body;
        switch (self.style) {
            case 4: case 5: case 10:                 // pin DOC, num o tren
                body = CGRectMake(0.5, 2, w - 1, h - 2.5); break;
            case 21:                                 // pin doc, num o tren (full rong)
                body = CGRectMake(0, 2.5, w, h - 2.5); break;
            case 17:                                 // ngang dac
                body = CGRectMake(0, 0, w - 3, h); break;
            case 2: case 3: case 7: case 8: case 9: case 18: case 19:  // ngang, num ben phai
                body = CGRectMake(0.5, 0.5, w - 3.5, h - 1); break;
            default:                                 // tron / oval / giot / tim...
                body = b; break;
        }
        CGFloat cx = CGRectGetMidX(body), cy = CGRectGetMidY(body);
        CGFloat bh = body.size.height * 0.82, bw = bh * 0.6;
        if (bw > body.size.width * 0.85) { bw = body.size.width * 0.85; bh = bw / 0.6; }
        CGFloat x0 = cx - bw / 2, y0 = cy - bh / 2;
        CGFloat nx[6] = {0.52, 0.08, 0.40, 0.30, 0.90, 0.56};
        CGFloat ny[6] = {0.00, 0.56, 0.56, 1.00, 0.40, 0.40};
        UIBezierPath *p = [UIBezierPath bezierPath];
        for (int i = 0; i < 6; i++) {
            CGPoint pt = CGPointMake(x0 + nx[i] * bw, y0 + ny[i] * bh);
            if (i == 0) [p moveToPoint:pt]; else [p addLineToPoint:pt];
        }
        [p closePath];
        [UIColor.whiteColor setFill];
        [p fill];
        [[UIColor colorWithWhite:0 alpha:0.28] setStroke];
        p.lineWidth = 0.4;
        [p stroke];
    }
}

@end

