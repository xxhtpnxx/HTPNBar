// Am lich Viet Nam - thuat toan Ho Ngoc Duc
#include <math.h>

static long INT(double d) { return (long)floor(d); }

static long jdFromDate(int dd, int mm, int yy) {
    long a = INT((14 - mm) / 12.0);
    long y = yy + 4800 - a;
    long m = mm + 12 * a - 3;
    long jd = dd + INT((153 * m + 2) / 5.0) + 365 * y + INT(y / 4.0) - INT(y / 100.0) + INT(y / 400.0) - 32045;
    if (jd < 2299161) jd = dd + INT((153 * m + 2) / 5.0) + 365 * y + INT(y / 4.0) - 32083;
    return jd;
}

static double newMoon(long k) {
    double T = k / 1236.85, T2 = T * T, T3 = T2 * T, dr = M_PI / 180;
    double Jd1 = 2415020.75933 + 29.53058868 * k + 0.0001178 * T2 - 0.000000155 * T3;
    Jd1 += 0.00033 * sin((166.56 + 132.87 * T - 0.009173 * T2) * dr);
    double M  = 359.2242 + 29.10535608 * k - 0.0000333 * T2 - 0.00000347 * T3;
    double Mp = 306.0253 + 385.81691806 * k + 0.0107306 * T2 + 0.00001236 * T3;
    double F  = 21.2964 + 390.67050646 * k - 0.0016528 * T2 - 0.00000239 * T3;
    double C1 = (0.1734 - 0.000393 * T) * sin(M * dr) + 0.0021 * sin(2 * dr * M);
    C1 = C1 - 0.4068 * sin(Mp * dr) + 0.0161 * sin(dr * 2 * Mp);
    C1 = C1 - 0.0004 * sin(dr * 3 * Mp);
    C1 = C1 + 0.0104 * sin(dr * 2 * F) - 0.0051 * sin(dr * (M + Mp));
    C1 = C1 - 0.0074 * sin(dr * (M - Mp)) + 0.0004 * sin(dr * (2 * F + M));
    C1 = C1 - 0.0004 * sin(dr * (2 * F - M)) - 0.0006 * sin(dr * (2 * F + Mp));
    C1 = C1 + 0.0010 * sin(dr * (2 * F - Mp)) + 0.0005 * sin(dr * (2 * Mp + M));
    double deltat;
    if (T < -11) deltat = 0.001 + 0.000839 * T + 0.0002261 * T2 - 0.00000845 * T3 - 0.000000081 * T * T3;
    else deltat = -0.000278 + 0.000265 * T + 0.000262 * T2;
    return Jd1 + C1 - deltat;
}

static long getNewMoonDay(long k, double tz) { return INT(newMoon(k) + 0.5 + tz / 24); }

static long getSunLongitude(long jdn, double tz) {
    double T = (jdn - 2451545.5 - tz / 24) / 36525, T2 = T * T, dr = M_PI / 180;
    double M = 357.52910 + 35999.05030 * T - 0.0001559 * T2 - 0.00000048 * T * T2;
    double L0 = 280.46645 + 36000.76983 * T + 0.0003032 * T2;
    double DL = (1.914600 - 0.004817 * T - 0.000014 * T2) * sin(dr * M);
    DL += (0.019993 - 0.000101 * T) * sin(dr * 2 * M) + 0.000290 * sin(dr * 3 * M);
    double L = (L0 + DL) * dr;
    L = L - M_PI * 2 * INT(L / (M_PI * 2));
    return INT(L / M_PI * 6);
}

static long getLunarMonth11(int yy, double tz) {
    long off = jdFromDate(31, 12, yy) - 2415021;
    long k = INT(off / 29.530588853);
    long nm = getNewMoonDay(k, tz);
    if (getSunLongitude(nm, tz) >= 9) nm = getNewMoonDay(k - 1, tz);
    return nm;
}

static int getLeapMonthOffset(long a11, double tz) {
    long k = INT((a11 - 2415021.076998695) / 29.530588853 + 0.5);
    long last;
    int i = 1;
    long arc = getSunLongitude(getNewMoonDay(k + i, tz), tz);
    do {
        last = arc;
        i++;
        arc = getSunLongitude(getNewMoonDay(k + i, tz), tz);
    } while (arc != last && i < 14);
    return i - 1;
}

void htpn_lunar(int dd, int mm, int yy, double tz, int *outDay, int *outMonth) {
    long dn = jdFromDate(dd, mm, yy);
    long k = INT((dn - 2415021.076998695) / 29.530588853);
    long ms = getNewMoonDay(k + 1, tz);
    if (ms > dn) ms = getNewMoonDay(k, tz);
    long a11 = getLunarMonth11(yy, tz), b11 = a11;
    if (a11 >= ms) a11 = getLunarMonth11(yy - 1, tz);
    else b11 = getLunarMonth11(yy + 1, tz);
    long day = dn - ms + 1;
    long diff = INT((ms - a11) / 29.0);
    long mon = diff + 11;
    if (b11 - a11 > 365) {
        int leap = getLeapMonthOffset(a11, tz);
        if (diff >= leap) mon = diff + 10;
    }
    if (mon > 12) mon -= 12;
    if (outDay) *outDay = (int)day;
    if (outMonth) *outMonth = (int)mon;
}
