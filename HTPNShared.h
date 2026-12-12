// Dung chung cho tweak va trang Cai dat
#pragma once
#import <Foundation/Foundation.h>
#include <notify.h>
#include <math.h>

#define kHTPNDomain       CFSTR("com.htpn.htpnbar")
#define kHTPNNotifyUpdate "com.htpn.htpnbar.update"   // cai dat / so lieu doi
#define kHTPNNotifySpeed  "com.htpn.htpnbar.speed"    // toc do mang doi
#define kHTPNNotifyPrefs  "com.htpn.htpnbar.prefs"    // trang Cai dat vua luu
#define kHTPNFlag         (1ULL << 63)
#define kHTPNBias         100                          // cho gia tri am (cac muc len/xuong)

enum {
    S_ENABLED = 0, S_WEEKDAY, S_RADIUS, S_TEXT,
    S_PILL0, S_PILL1, S_PILL2, S_PILL3, S_PILL4, S_PILL5,
    S_SIGNAL, S_NET, S_BATTERY, S_BATMODE, S_BATAUTO,   // batteryMode: 0 chi %, 1 icon iOS, 2 ngang vien, 3 ngang % trong, 4 doc vien, 5 doc manh, 6 vong tron
    S_SPDPOS, S_SPDFMT, S_SPDCOLOR,
    S_FONTSIZE, S_HEIGHT, S_PADX, S_GAP, S_BORDERW, S_BORDERC, S_MARGIN,
    S_OFF_LEFT, S_OFF_RIGHT, S_OFF_ICONS, S_OFF_SPEED, S_OFF_BATT, S_OFF_TIME, S_OFF_SIGNAL,
    S_STORAGEGB, S_PILLFONT, S_TIMEFONT,
    S_ICONS_ON, S_IC_ROT, S_IC_BT, S_IC_LOC, S_IC_ALARM, S_IC_FOCUS, S_IC_AIR, S_IC_VPN, S_IC_LPM,
    S_ICONCOLOR, S_ICONSIZE,
    S_PREF_COUNT,
    S_INFO = S_PREF_COUNT,   // dung luong | so lan sac | nhiet do | % pin chai
    S_SPEED,                 // KB/s xuong | KB/s len << 32
    S_ICONSTATE,             // bit: 0 xoay, 1 bluetooth, 2 dinh vi, 3 bao thuc, 4 tap trung, 5 may bay, 6 VPN, 7 tiet kiem pin
    S_COUNT
};

static NSString *const kHTPNKeys[S_PREF_COUNT] = {
    @"enabled", @"weekday", @"radius", @"textColor",
    @"pill0", @"pill1", @"pill2", @"pill3", @"pill4", @"pill5",
    @"signalColor", @"netColor", @"batteryColor", @"batteryMode", @"batteryAuto",
    @"speedPos", @"speedFmt", @"speedColor",
    @"fontSize", @"pillHeight", @"padX", @"gap", @"borderWidth", @"borderColor", @"margin",
    @"offLeft", @"offRight", @"offIcons", @"offSpeed", @"offBattery", @"offTime", @"offSignal",
    @"storageGB", @"pillFont", @"timeFont",
    @"iconsOn", @"icRotation", @"icBluetooth", @"icLocation", @"icAlarm", @"icFocus", @"icAirplane", @"icVPN", @"icLowPower",
    @"iconColor", @"iconSize"
};

static const uint64_t kHTPNDefaults[S_PREF_COUNT] = {
    1, 1, 4, 0xFFFFFF,
    0x1D9E75, 0xE24B4A, 0x1D9E75, 0x1D9E75, 0xE24B4A, 0x1D9E75,
    0xE24B4A, 0xE24B4A, 0x5DCAA5, 0, 0,
    1, 0, 0xF09595,
    11, 14, 4, 3, 0, 0xFFFFFF, 22,
    kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias,
    1, 0, 0,
    1, 1, 1, 1, 1, 1, 1, 1, 1,
    0xFFFFFF, 10
};

static inline uint64_t HTPNParseSlot(int i, id v) {
    if ([v isKindOfClass:NSString.class]) {
        NSString *s = [(NSString *)v stringByReplacingOccurrencesOfString:@"#" withString:@""];
        unsigned int x = 0;
        if (s.length == 6 && [[NSScanner scannerWithString:s] scanHexInt:&x]) return x;
        return kHTPNDefaults[i];
    }
    if ([v isKindOfClass:NSNumber.class]) {
        long long x = llround([v doubleValue]);
        if (i >= S_OFF_LEFT && i <= S_OFF_SIGNAL) x += kHTPNBias;
        return x < 0 ? 0 : (uint64_t)x;
    }
    return kHTPNDefaults[i];
}

static inline int HTPNToken(int i) {
    static int toks[S_COUNT];
    static BOOL ready = NO;
    if (!ready) {
        for (int k = 0; k < S_COUNT; k++) {
            char name[64];
            snprintf(name, sizeof name, "com.htpn.htpnbar.s.%d", k);
            if (notify_register_check(name, &toks[k]) != NOTIFY_STATUS_OK) toks[k] = -1;
        }
        ready = YES;
    }
    return (i >= 0 && i < S_COUNT) ? toks[i] : -1;
}

static inline void HTPNSetState(int i, uint64_t v) {
    int t = HTPNToken(i);
    if (t >= 0) notify_set_state(t, v | kHTPNFlag);
}

static inline uint64_t HTPNGetState(int i) {
    uint64_t v = 0;
    int t = HTPNToken(i);
    if (t >= 0) notify_get_state(t, &v);
    if (v & kHTPNFlag) return v & ~kHTPNFlag;
    return i < S_PREF_COUNT ? kHTPNDefaults[i] : 0;
}

// Doc cai dat tu CFPreferences va day sang moi app
static inline void HTPNPublishPrefs(void) {
    CFPreferencesAppSynchronize(kHTPNDomain);
    for (int i = 0; i < S_PREF_COUNT; i++) {
        id v = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)kHTPNKeys[i], kHTPNDomain));
        HTPNSetState(i, HTPNParseSlot(i, v));
    }
    notify_post(kHTPNNotifyUpdate);
}
