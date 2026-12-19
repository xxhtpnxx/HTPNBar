// Ve icon pin: dung chung cho tweak (thanh trang thai) va trang Cai dat (xem truoc)
#pragma once
#import <UIKit/UIKit.h>

#ifndef HTPN_GLYPH_CLASS
#define HTPN_GLYPH_CLASS HTPNBatteryGlyph
#endif

// style: 0 chi % va 1 icon iOS khong ve o day; 2..21 la icon tu ve
@interface HTPN_GLYPH_CLASS : UIView
@property (nonatomic, assign) NSInteger style;
@property (nonatomic, assign) CGFloat level;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, strong) UIColor *borderColor;
@property (nonatomic, strong) NSArray<UIColor *> *gradColors;
@property (nonatomic, assign) BOOL grad;
@property (nonatomic, assign) CGPoint gradStart;
@property (nonatomic, assign) CGPoint gradEnd;
@property (nonatomic, strong) UIColor *textColor;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic, assign) BOOL charging;   // dang sac: ve tia set trong vien pin
+ (CGSize)sizeForStyle:(NSInteger)style;
+ (BOOL)textInsideStyle:(NSInteger)style;
+ (NSInteger)styleCount;
+ (NSArray<NSString *> *)styleNames;
@end
