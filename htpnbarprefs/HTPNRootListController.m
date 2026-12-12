#import <UIKit/UIKit.h>
#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <objc/message.h>
#include <spawn.h>
#import "../HTPNShared.h"

#pragma mark - Tien ich

static NSDictionary *HTPNDefaultColors(void) {
    return @{@"textColor": @"#FFFFFF", @"borderColor": @"#FFFFFF",
             @"pill0": @"#1D9E75", @"pill1": @"#E24B4A", @"pill2": @"#1D9E75",
             @"pill3": @"#1D9E75", @"pill4": @"#E24B4A", @"pill5": @"#1D9E75",
             @"signalColor": @"#E24B4A", @"netColor": @"#E24B4A",
             @"batteryColor": @"#5DCAA5", @"speedColor": @"#F09595", @"iconColor": @"#FFFFFF"};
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

static UIColor *HTPNColorFromHex(NSString *hex) {
    NSString *s = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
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

// Luu + day thang sang moi app (khong cho SpringBoard doc lai -> het loi mau khong doi)
static void HTPNSave(NSDictionary *values) {
    for (NSString *k in values)
        CFPreferencesSetAppValue((__bridge CFStringRef)k, (__bridge CFPropertyListRef)values[k], kHTPNDomain);
    CFPreferencesAppSynchronize(kHTPNDomain);
    HTPNPublishPrefs();
    notify_post(kHTPNNotifyPrefs);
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

#pragma mark - Lop chung

@interface HTPNBaseController : PSListController <UIColorPickerViewControllerDelegate>
@property (nonatomic, copy) NSString *editingKey;
@end

@implementation HTPNBaseController

- (id)readPreferenceValue:(PSSpecifier *)spec {
    NSString *key = [spec propertyForKey:@"key"];
    if (!key) return nil;
    id v = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, kHTPNDomain));
    return v ?: [spec propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)spec {
    NSString *key = [spec propertyForKey:@"key"];
    if (!key || !value) return;
    HTPNSave(@{key: value});
}

- (NSString *)hexForKey:(NSString *)key {
    id v = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, kHTPNDomain));
    if ([v isKindOfClass:NSString.class]) return v;
    return HTPNDefaultColors()[key] ?: @"#FFFFFF";
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [super tableView:tv cellForRowAtIndexPath:ip];
    PSSpecifier *spec = [self specifierAtIndex:[self indexForIndexPath:ip]];
    NSString *ck = [spec propertyForKey:@"colorKey"];
    NSString *sf = [spec propertyForKey:@"sf"];
    if (ck) {
        UIView *sw = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 28, 28)];
        sw.backgroundColor = HTPNColorFromHex([self hexForKey:ck]);
        sw.layer.cornerRadius = 7;
        sw.layer.borderWidth = 0.5;
        sw.layer.borderColor = UIColor.separatorColor.CGColor;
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
    self.editingKey = [spec propertyForKey:@"colorKey"];
    if (!self.editingKey) return;
    UIColorPickerViewController *p = [UIColorPickerViewController new];
    p.title = spec.name;
    p.supportsAlpha = NO;
    p.selectedColor = HTPNColorFromHex([self hexForKey:self.editingKey]);
    p.delegate = self;
    [self presentViewController:p animated:YES completion:nil];
}

- (void)saveColor:(UIColor *)c {
    if (!self.editingKey || !c) return;
    HTPNSave(@{self.editingKey: HTPNHex(c)});
    [self reloadSpecifiers];
}

- (void)colorPickerViewController:(UIColorPickerViewController *)vc didSelectColor:(UIColor *)color continuously:(BOOL)continuously {
    if (!continuously) [self saveColor:color];
}

- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)vc {
    [self saveColor:vc.selectedColor];
}

- (void)applyTheme:(PSSpecifier *)spec {
    NSDictionary *t = HTPNThemes()[[spec propertyForKey:@"theme"]];
    if (!t) return;
    HTPNSave(t);
    [self reloadSpecifiers];
}

- (void)resetAll {
    CFArrayRef keys = CFPreferencesCopyKeyList(kHTPNDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    if (keys) {
        CFPreferencesSetMultiple(NULL, keys, kHTPNDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        CFRelease(keys);
    }
    HTPNSave(@{});
    [self reloadSpecifiers];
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
        _specifiers = pl ? [self loadSpecifiersFromPlistName:pl target:self] : [NSMutableArray array];
    }
    return _specifiers;
}
@end

#pragma mark - Trang chinh

@interface HTPNRootListController : HTPNBaseController
@end

@implementation HTPNRootListController

- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    return _specifiers;
}

- (UIView *)headerView {
    UIView *wrap = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 375, 158)];
    wrap.autoresizingMask = UIViewAutoresizingFlexibleWidth;

    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(16, 12, 343, 134)];
    card.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    card.backgroundColor = [UIColor colorWithRed:0.24 green:0.20 blue:0.86 alpha:1];
    card.layer.cornerRadius = 18;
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
