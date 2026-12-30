// Dung chung cho tweak va trang Cai dat
#pragma once
#import <Foundation/Foundation.h>
#include <notify.h>
#include <math.h>

#define kHTPNDomain       CFSTR("com.htpn.htpnbar")
#define kHTPNNotifyUpdate "com.htpn.htpnbar.update"   // cai dat / so lieu doi
#define kHTPNNotifySpeed  "com.htpn.htpnbar.speed"    // toc do mang doi
#define kHTPNNotifyPrefs  "com.htpn.htpnbar.prefs"    // trang Cai dat vua luu
#define kHTPNNotifyAction "com.htpn.htpnbar.action"   // app nho SpringBoard lam hanh dong cu chi
#define kHTPNNotifyRing   "com.htpn.htpnbar.ring"     // nut Xem thu vong sang
#define kHTPNFlag         (1ULL << 63)
#define kHTPNBias         1000                         // vi tri luu theo 0.1 diem, cong 1000 de khong am

// Thu tu 7 phan trong moi man hinh
enum { OFF_WEEKDAY = 0, OFF_TIME, OFF_SEP, OFF_SPEED, OFF_SIGNAL, OFF_WIFI, OFF_NET, OFF_BATT, OFF_PCT, OFF_ICONS,
       OFF_PILL0, OFF_PILL1, OFF_PILL2, OFF_PILL3, OFF_PILL4, OFF_PILL5, OFF_COUNT };

enum {
    S_ENABLED = 0, S_WEEKDAY, S_RADIUS, S_TEXT,
    S_PILL0, S_PILL1, S_PILL2, S_PILL3, S_PILL4, S_PILL5,
    S_SIGNAL, S_NET, S_BATTERY, S_BATMODE, S_BATAUTO,   // batteryMode: 0 chi %, 1 icon iOS, 2..16 icon tu ve (xem HTPNBatteryGlyph)
    S_SPDPOS, S_SPDFMT, S_SPDCOLOR,
    S_FONTSIZE, S_HEIGHT, S_PADX, S_GAP, S_BORDERW, S_BORDERC, S_MARGIN,
    S_OFF_FIRST, S_OFF_LAST = S_OFF_FIRST + 3 * OFF_COUNT - 1,   // 3 man hinh (chinh, khoa, trong app) x 15 phan
    S_STORAGEGB, S_PILLFONT, S_TIMEFONT,
    S_ICONS_ON, S_IC_ROT, S_IC_BT, S_IC_LOC, S_IC_ALARM, S_IC_FOCUS, S_IC_AIR, S_IC_VPN, S_IC_LPM,
    S_ICONCOLOR, S_ICONSIZE,
    S_GRADDIR,                                   // 0 ngang, 1 doc, 2 cheo
    S_COLB0, S_COLB1, S_COLB2, S_COLB3, S_COLB4, S_COLB5, S_COLB6, S_COLB7, S_COLB8, S_COLB9, S_COLB10, S_COLB11,   // mau thu hai
    S_GRAD0, S_GRAD1, S_GRAD2, S_GRAD3, S_GRAD4, S_GRAD5, S_GRAD6, S_GRAD7, S_GRAD8, S_GRAD9, S_GRAD10, S_GRAD11,   // 0 = 1 mau, 1 = 2 mau, 2 = 3 mau
    S_COLC0, S_COLC1, S_COLC2, S_COLC3, S_COLC4, S_COLC5, S_COLC6, S_COLC7, S_COLC8, S_COLC9, S_COLC10, S_COLC11,   // mau thu ba
    S_PILLWEIGHT, S_TIMEWEIGHT,                  // do dam: 0 rat manh .. 8 den
    S_SIGBARS, S_SIG1, S_SIG2, S_SIG3, S_SIG4,   // cot song: moi vach mot mau
    S_WIFIBARS, S_WIFI1, S_WIFI2, S_WIFI3,       // Wi-Fi: moi vach mot mau
    S_STORAGEMIN,                                // quet dung luong moi N phut (1-240)
    S_TIMECOLOR, S_TIMECOLORON, S_WDCOLOR, S_SEPON, S_SEPCOLOR,   // mau gio, thu, dau |
    S_BATBORDER, S_BATHIGH, S_BATMID, S_BATLOW,                    // vien pin, ruot pin theo muc
    S_STORAGETEXT, S_SPEEDPILL,                                    // chu dung luong, nen o 3 khi hien toc do
    S_PILLW0, S_PILLW1, S_PILLW2, S_PILLW3, S_PILLW4, S_PILLW5,    // rong tung o (0 = tu dong)
    S_PILLH0, S_PILLH1, S_PILLH2, S_PILLH3, S_PILLH4, S_PILLH5,    // cao tung o (0 = theo chieu cao chung)
    S_OFFMODE, S_OFFALPHA,                       // vach chua co song: 0 trang mo, 1 mo theo mau, 2 an; do mo %
    S_SEPSIZE,                                   // co dau | (0 = bang co gio)
    S_SPDPILLTEXT, S_SPDSPLIT, S_SPDDOWN, S_SPDUP, // mau toc do trong o 3; mau rieng xuong / len
    S_SPDSIZE, S_WDSIZE, S_TIMESIZE,             // co chu toc do / thu / gio (0 = tu dong)
    S_HIDECARRIER,                               // an ten nha mang o man hinh khoa
    S_PILLEQ, S_PILLEQW, S_PILLEQH, S_PILLEQAUTO,   // 6 o bang nhau: bat, ngang, cao, tu vua o dai nhat
    S_LOCKSAME, S_APPSAME,                       // man hinh khoa / trong app giong man hinh chinh
    S_PCTCOLOR, S_PCTAUTO,                       // mau chu % pin rieng; chu % doi mau theo muc pin
    S_HIDEBACK,                                  // an nut quay lai ung dung (< TenApp) o goc trai
    S_GESTON, S_HAPTIC,                          // cu chi: bat; rung (0 tat, 1 nhe, 2 vua)
    S_GL_TAP, S_GL_DBL, S_GL_LONG, S_GL_SWL, S_GL_SWR,   // ben trai: cham, cham 2 lan, giu, vuot trai, vuot phai
    S_GR_TAP, S_GR_DBL, S_GR_LONG, S_GR_SWL, S_GR_SWR,   // ben phai
    S_GPILL0, S_GPILL1, S_GPILL2, S_GPILL3, S_GPILL4, S_GPILL5,   // cham vao tung o
    S_NETSIZE, S_NETHIDE, S_NETSTYLE,            // co chu 5G/LTE (0 = tu dong), an chu 5G/LTE, kieu chu 5G (0 = goc iOS)
    S_ICSPLIT, S_ICC0, S_ICC1, S_ICC2, S_ICC3, S_ICC4, S_ICC5, S_ICC6, S_ICC7,   // mau rieng tung bieu tuong
    S_OFFX_FIRST, S_OFFX_LAST = S_OFFX_FIRST + 3 * OFF_COUNT - 1,  // trai/phai, cung thu tu nhu len/xuong
    S_RINGON, S_RINGPAL, S_RINGALPHA, S_RINGW,   // vong sang Dynamic Island: bat, bo mau 0..3, do sang %, do day (x10)
    S_RINGGLOW, S_RINGNOTIF, S_RINGCHARGE, S_RINGDIM,   // quang sang, quay khi co thong bao, quay khi sac, tu mo bot
    S_RINGX, S_RINGY, S_RINGDW, S_RINGDH,        // chinh khop: trai/phai, len/xuong, rong, cao (0.1 diem, cong kHTPNBias)
    S_PREF_COUNT,
    S_INFO = S_PREF_COUNT,   // dung luong | so lan sac | nhiet do | % pin chai
    S_SPEED,                 // KB/s xuong | KB/s len << 32
    S_ICONSTATE,             // bit: 0 xoay, 1 bluetooth, 2 dinh vi, 3 bao thuc, 4 tap trung, 5 may bay, 6 VPN, 7 tiet kiem pin
    S_INFO2,                 // design mAh | current mAh <<16 | voltage mV <<32 | (amperage+32768) <<48
    S_COUNT
};

static NSString *const kHTPNKeys[S_PREF_COUNT] = {
    @"enabled", @"weekday", @"radius", @"textColor",
    @"pill0", @"pill1", @"pill2", @"pill3", @"pill4", @"pill5",
    @"signalColor", @"netColor", @"batteryColor", @"batteryMode", @"batteryAuto",
    @"speedPos", @"speedFmt", @"speedColor",
    @"fontSize", @"pillHeight", @"padX", @"gap", @"borderWidth", @"borderColor", @"margin",
    @"homeWeekday", @"homeTime", @"homeSep", @"homeSpeed", @"homeSignal", @"homeWifi", @"homeNet", @"homeBattery", @"homePct", @"homeIcons", @"homePill1", @"homePill2", @"homePill3", @"homePill4", @"homePill5", @"homePill6",
    @"lockWeekday", @"lockTime", @"lockSep", @"lockSpeed", @"lockSignal", @"lockWifi", @"lockNet", @"lockBattery", @"lockPct", @"lockIcons", @"lockPill1", @"lockPill2", @"lockPill3", @"lockPill4", @"lockPill5", @"lockPill6",
    @"appWeekday", @"appTime", @"appSep", @"appSpeed", @"appSignal", @"appWifi", @"appNet", @"appBattery", @"appPct", @"appIcons", @"appPill1", @"appPill2", @"appPill3", @"appPill4", @"appPill5", @"appPill6",
    @"storageGB", @"pillFont", @"timeFont",
    @"iconsOn", @"icRotation", @"icBluetooth", @"icLocation", @"icAlarm", @"icFocus", @"icAirplane", @"icVPN", @"icLowPower",
    @"iconColor", @"iconSize",
    @"gradDir",
    @"pill0B", @"pill1B", @"pill2B", @"pill3B", @"pill4B", @"pill5B", @"textColorB", @"signalColorB", @"netColorB", @"batteryColorB", @"speedColorB", @"iconColorB",
    @"pill0G", @"pill1G", @"pill2G", @"pill3G", @"pill4G", @"pill5G", @"textColorG", @"signalColorG", @"netColorG", @"batteryColorG", @"speedColorG", @"iconColorG",
    @"pill0C", @"pill1C", @"pill2C", @"pill3C", @"pill4C", @"pill5C", @"textColorC", @"signalColorC", @"netColorC", @"batteryColorC", @"speedColorC", @"iconColorC",
    @"pillWeight", @"timeWeight",
    @"sigBars", @"sig1", @"sig2", @"sig3", @"sig4",
    @"wifiBars", @"wifi1", @"wifi2", @"wifi3",
    @"storageMinutes",
    @"timeColor", @"timeColorOn", @"weekdayColor", @"sepOn", @"sepColor",
    @"batBorder", @"batHigh", @"batMid", @"batLow",
    @"storageText", @"speedPill",
    @"pill1W", @"pill2W", @"pill3W", @"pill4W", @"pill5W", @"pill6W",
    @"pill1H", @"pill2H", @"pill3H", @"pill4H", @"pill5H", @"pill6H",
    @"offBarMode", @"offBarAlpha", @"sepSize",
    @"speedPillText", @"speedSplit", @"speedDown", @"speedUp",
    @"speedSize", @"weekdaySize", @"timeSize",
    @"hideCarrier",
    @"pillEqual", @"pillEqualW", @"pillEqualH", @"pillEqualAuto",
    @"lockSame", @"appSame",
    @"pctColor", @"pctAuto",
    @"hideBackButton",
    @"gesturesOn", @"gestureHaptic",
    @"gLTap", @"gLDouble", @"gLLong", @"gLSwipeL", @"gLSwipeR",
    @"gRTap", @"gRDouble", @"gRLong", @"gRSwipeL", @"gRSwipeR",
    @"gPill1", @"gPill2", @"gPill3", @"gPill4", @"gPill5", @"gPill6",
    @"netSize", @"netHide", @"netStyle",
    @"iconSplit", @"icRotationColor", @"icBluetoothColor", @"icLocationColor", @"icAlarmColor",
    @"icFocusColor", @"icAirplaneColor", @"icVPNColor", @"icLowPowerColor",
    @"homeWeekdayX", @"homeTimeX", @"homeSepX", @"homeSpeedX", @"homeSignalX", @"homeWifiX", @"homeNetX", @"homeBatteryX", @"homePctX", @"homeIconsX", @"homePill1X", @"homePill2X", @"homePill3X", @"homePill4X", @"homePill5X", @"homePill6X",
    @"lockWeekdayX", @"lockTimeX", @"lockSepX", @"lockSpeedX", @"lockSignalX", @"lockWifiX", @"lockNetX", @"lockBatteryX", @"lockPctX", @"lockIconsX", @"lockPill1X", @"lockPill2X", @"lockPill3X", @"lockPill4X", @"lockPill5X", @"lockPill6X",
    @"appWeekdayX", @"appTimeX", @"appSepX", @"appSpeedX", @"appSignalX", @"appWifiX", @"appNetX", @"appBatteryX", @"appPctX", @"appIconsX", @"appPill1X", @"appPill2X", @"appPill3X", @"appPill4X", @"appPill5X", @"appPill6X",
    @"ringOn", @"ringPalette", @"ringAlpha", @"ringWidth", @"ringGlow", @"ringNotif", @"ringCharge", @"ringDim",
    @"ringX", @"ringY", @"ringDW", @"ringDH"
};

static const uint64_t kHTPNDefaults[S_PREF_COUNT] = {
    1, 1, 4, 0xFFFFFF,
    0x1D9E75, 0xE24B4A, 0x1D9E75, 0x1D9E75, 0xE24B4A, 0x1D9E75,
    0xE24B4A, 0xE24B4A, 0x5DCAA5, 0, 0,
    1, 0, 0xF09595,
    11, 14, 4, 3, 0, 0xFFFFFF, 22,
    kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias,
    kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias,
    kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias,
    1, 0, 0,
    1, 1, 1, 1, 1, 1, 1, 1, 1,
    0xFFFFFF, 10,
    0,
    0x378ADD, 0xEF9F27, 0x378ADD, 0x378ADD, 0xEF9F27, 0x378ADD, 0xFAC775, 0xEF9F27, 0xEF9F27, 0x378ADD, 0xFAC775, 0x85B7EB,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0x7F77DD, 0x7F77DD, 0x7F77DD, 0x7F77DD, 0x7F77DD, 0x7F77DD, 0xF4C0D1, 0x7F77DD, 0x7F77DD, 0x7F77DD, 0xF4C0D1, 0xCECBF6,
    6, 5,
    0, 0xE24B4A, 0xEF9F27, 0x5DCAA5, 0x378ADD,
    0, 0x5DCAA5, 0x378ADD, 0x7F77DD,
    10,
    0xFFFFFF, 0, 0xF09595, 1, 0x878787,
    0xFFFFFF, 0x5DCAA5, 0xEF9F27, 0xE24B4A,
    0xFFFFFF, 0x378ADD,
    0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0,
    0, 30, 0,
    0xFFFFFF, 0, 0x5DCAA5, 0xF09595,
    0, 0, 0,
    1,
    0, 44, 14, 0,
    1, 1,
    0x5DCAA5, 0,
    0,
    1, 1,
    0, 2, 1, 0, 0,
    0, 6, 3, 0, 0,
    0, 0, 0, 0, 0, 0,
    0, 0, 0,
    0, 0xFAC775, 0x378ADD, 0x5DCAA5, 0xEF9F27, 0x7F77DD, 0xF09595, 0x85B7EB, 0xFFCC00,
    kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias,
    kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias,
    kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias,
    1, 0, 60, 25, 1, 1, 1, 1,
    kHTPNBias, kHTPNBias, kHTPNBias, kHTPNBias
};

// Cac cho co mau (thu tu khop voi S_COLB0.. va S_GRAD0..)
static const int kHTPNColorSlots[12] = {
    S_PILL0, S_PILL1, S_PILL2, S_PILL3, S_PILL4, S_PILL5, S_TEXT, S_SIGNAL, S_NET, S_BATTERY, S_SPDCOLOR, S_ICONCOLOR
};

static inline int HTPNColorIndex(int slot) {
    for (int i = 0; i < 12; i++) if (kHTPNColorSlots[i] == slot) return i;
    return -1;
}

static inline uint64_t HTPNParseSlot(int i, id v) {
    if ([v isKindOfClass:NSString.class]) {
        NSString *s = [(NSString *)v stringByReplacingOccurrencesOfString:@"#" withString:@""];
        unsigned int x = 0;
        if (s.length == 6 && [[NSScanner scannerWithString:s] scanHexInt:&x]) return x;
        return kHTPNDefaults[i];
    }
    if ([v isKindOfClass:NSNumber.class]) {
        long long x = llround([v doubleValue]);
        if ((i >= S_OFF_FIRST && i <= S_OFF_LAST) || (i >= S_OFFX_FIRST && i <= S_OFFX_LAST) || (i >= S_RINGX && i <= S_RINGDH))
            x = llround([v doubleValue] * 10) + kHTPNBias;
        if (i == S_RINGW) x = llround([v doubleValue] * 10);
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
