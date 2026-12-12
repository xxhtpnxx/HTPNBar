#import <UIKit/UIKit.h>
#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#include <notify.h>
#include <spawn.h>

#define kDomain CFSTR("com.htpn.htpnbar")
#define kNotifyPrefs "com.htpn.htpnbar.prefs"

@interface HTPNRootListController : PSListController <UIColorPickerViewControllerDelegate>
@property (nonatomic, copy) NSString *editingKey;
@end

static NSDictionary *HTPNDefaultColors(void) {
    return @{@"textColor": @"#FFFFFF",
             @"pill0": @"#1D9E75", @"pill1": @"#E24B4A", @"pill2": @"#1D9E75",
             @"pill3": @"#1D9E75", @"pill4": @"#E24B4A", @"pill5": @"#1D9E75",
             @"signalColor": @"#E24B4A", @"netColor": @"#E24B4A",
             @"batteryColor": @"#5DCAA5", @"speedColor": @"#F09595"};
}

static NSDictionary *HTPNThemes(void) {
    return @{
        @"sample": HTPNDefaultColors(),
        @"pastel": @{@"textColor": @"#26215C",
                     @"pill0": @"#AFA9EC", @"pill1": @"#F4C0D1", @"pill2": @"#9FE1CB",
                     @"pill3": @"#B5D4F4", @"pill4": @"#FAC775", @"pill5": @"#C0DD97",
                     @"signalColor": @"#AFA9EC", @"netColor": @"#ED93B1",
                     @"batteryColor": @"#9FE1CB", @"speedColor": @"#ED93B1"},
        @"mono":   @{@"textColor": @"#FFFFFF",
                     @"pill0": @"#444444", @"pill1": @"#5E5E5E", @"pill2": @"#444444",
                     @"pill3": @"#444444", @"pill4": @"#5E5E5E", @"pill5": @"#444444",
                     @"signalColor": @"#FFFFFF", @"netColor": @"#FFFFFF",
                     @"batteryColor": @"#FFFFFF", @"speedColor": @"#D1D1D1"},
        @"neon":   @{@"textColor": @"#000000",
                     @"pill0": @"#00E5FF", @"pill1": @"#FF2D95", @"pill2": @"#39FF14",
                     @"pill3": @"#00E5FF", @"pill4": @"#FF2D95", @"pill5": @"#39FF14",
                     @"signalColor": @"#39FF14", @"netColor": @"#FF2D95",
                     @"batteryColor": @"#00E5FF", @"speedColor": @"#FF2D95"},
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

static void HTPNSave(NSDictionary *values) {
    for (NSString *k in values)
        CFPreferencesSetAppValue((__bridge CFStringRef)k, (__bridge CFPropertyListRef)values[k], kDomain);
    CFPreferencesAppSynchronize(kDomain);
    notify_post(kNotifyPrefs);
}

@implementation HTPNRootListController

- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    return _specifiers;
}

- (id)readPreferenceValue:(PSSpecifier *)spec {
    NSString *key = [spec propertyForKey:@"key"];
    if (!key) return nil;
    id v = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, kDomain));
    return v ?: [spec propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)spec {
    NSString *key = [spec propertyForKey:@"key"];
    if (!key || !value) return;
    HTPNSave(@{key: value});
}

- (NSString *)hexForKey:(NSString *)key {
    id v = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, kDomain));
    if ([v isKindOfClass:NSString.class]) return v;
    return HTPNDefaultColors()[key] ?: @"#FFFFFF";
}

// O vuong mau ben phai moi dong chon mau
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [super tableView:tv cellForRowAtIndexPath:ip];
    PSSpecifier *spec = [self specifierAtIndex:[self indexForIndexPath:ip]];
    NSString *ck = [spec propertyForKey:@"colorKey"];
    if (ck) {
        UIView *sw = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 28, 28)];
        sw.backgroundColor = HTPNColorFromHex([self hexForKey:ck]);
        sw.layer.cornerRadius = 6;
        sw.layer.borderWidth = 0.5;
        sw.layer.borderColor = UIColor.separatorColor.CGColor;
        cell.accessoryView = sw;
        cell.textLabel.textColor = UIColor.labelColor;
    } else if ([spec propertyForKey:@"action"]) {
        cell.accessoryView = nil;
    }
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

- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)vc {
    [self saveColor:vc.selectedColor];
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
    CFArrayRef keys = CFPreferencesCopyKeyList(kDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    if (keys) {
        CFPreferencesSetMultiple(NULL, keys, kDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        CFRelease(keys);
    }
    CFPreferencesAppSynchronize(kDomain);
    notify_post(kNotifyPrefs);
    [self reloadSpecifiers];
}

- (void)respring {
    pid_t pid;
    const char *args[] = {"killall", "SpringBoard", NULL};
    posix_spawn(&pid, "/var/jb/usr/bin/killall", NULL, NULL, (char *const *)args, NULL);
}

@end
