#define UNICODE
#include <windows.h>
#include <stdint.h>
#include <math.h>

// Windows weekday 0 = Sunday. The Swift calendar numbers Sunday as 1.
static BOOL civil_time(double seconds,SYSTEMTIME *time) {
    if (!isfinite(seconds) || seconds<0 || seconds>253402300799.) return FALSE;
    ULARGE_INTEGER raw;
    raw.QuadPart=((ULONGLONG)seconds+11644473600ULL)*10000000ULL;
    FILETIME file={raw.LowPart,raw.HighPart};
    return FileTimeToSystemTime(&file,time);
}
static double seconds_of(const SYSTEMTIME *time) {
    FILETIME file;
    if (!SystemTimeToFileTime(time,&file)) return -1;
    ULARGE_INTEGER raw;
    raw.LowPart=file.dwLowDateTime;
    raw.HighPart=file.dwHighDateTime;
    return (double)(raw.QuadPart/10000000ULL)-11644473600.;
}

struct w2c_mikan;
double w2c_mikan_calendar(struct w2c_mikan *host,double now,uint32_t hour,uint32_t minute,uint32_t weekday) {
    SYSTEMTIME utc,local;
    if (!civil_time(now,&utc) || !SystemTimeToTzSpecificLocalTimeEx(NULL,&utc,&local)) return -1;
    if (hour==UINT32_MAX) return local.wHour;
    if (hour>23 || minute>59 || weekday>7) return -1;
    local.wHour=(WORD)hour; local.wMinute=(WORD)minute;
    local.wSecond=local.wMilliseconds=0;
    double base=seconds_of(&local);
    for (int d=0;d<=7;d++) {
        if (weekday && ((local.wDayOfWeek+d)%7)+1!=(int)weekday) continue;
        // Round-trip to skip a nonexistent local time during spring-forward.
        for(int extra=0;extra<=180;extra++) {
            SYSTEMTIME candidate,back;
            if (!civil_time(base+d*86400+extra*60,&candidate)) break;
            if (!TzSpecificLocalTimeToSystemTimeEx(NULL,&candidate,&utc) ||
                !SystemTimeToTzSpecificLocalTimeEx(NULL,&utc,&back) ||
                seconds_of(&back)!=seconds_of(&candidate)) continue;
            double due=seconds_of(&utc);
            if (due>now) return due;
            break;
        }
    }
    return -1;
}
