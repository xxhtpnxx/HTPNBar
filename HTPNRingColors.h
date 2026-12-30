// Bo mau vong sang quanh Dynamic Island: dung chung cho tweak va trang Cai dat (ham inline, khong trung ten)
#pragma once
#import <UIKit/UIKit.h>

static inline NSArray<NSString *> *HTPNRingNames(void) {
    return @[@"Cầu vồng dịu", @"Cầu vồng rực", @"Hoàng hôn", @"Đại dương"];
}

// Mau dau = mau cuoi de vong lien mach, khong thay vet noi
static inline NSArray<UIColor *> *HTPNRingColors(NSInteger idx) {
    static const unsigned int soft[]  = {0xF09595, 0xEF9F27, 0xFAC775, 0x97C459, 0x5DCAA5, 0x85B7EB, 0xAFA9EC, 0xED93B1, 0xF09595};
    static const unsigned int vivid[] = {0xFF2D55, 0xFF9500, 0xFFCC00, 0x39FF14, 0x00E5FF, 0x4776E6, 0x8E54E9, 0xFF2D95, 0xFF2D55};
    static const unsigned int sun[]   = {0xFF5F6D, 0xFFC371, 0xF857A6, 0xFF8008, 0xFF5F6D};
    static const unsigned int ocean[] = {0x2193B0, 0x6DD5ED, 0x43E97B, 0x8E54E9, 0x2193B0};
    const unsigned int *p = soft;
    int n = 9;
    if (idx == 1) p = vivid;
    else if (idx == 2) { p = sun; n = 5; }
    else if (idx == 3) { p = ocean; n = 5; }
    NSMutableArray *m = [NSMutableArray array];
    for (int i = 0; i < n; i++)
        [m addObject:[UIColor colorWithRed:((p[i] >> 16) & 0xFF) / 255.0 green:((p[i] >> 8) & 0xFF) / 255.0 blue:(p[i] & 0xFF) / 255.0 alpha:1]];
    return m;
}
