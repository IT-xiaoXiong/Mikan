#pragma once
#include <windows.h>

enum { HIDE_KEY=1001, OFFICE_TIMER=1002, UPDATE_TIMER=1003, CHECK_DONE=WM_APP+6 };
void office_init(HWND owner, BOOL testing);
void office_sync(void);
void office_stop(void);
BOOL office_excluded(void);
BOOL office_shortcut_ready(void);
BOOL office_startup(void);
BOOL office_switch_startup(void);
void office_apps(HWND panel);
void update_check(BOOL manual);
void update_sync(HWND window,BOOL qa);
BOOL update_result(int result, int generation);
void update_open(BOOL mirror);
const wchar_t *update_status(void);

static inline BOOL screen_covered(RECT r, RECT m) {
    return m.right>m.left && m.bottom>m.top && r.left<=m.left+1 && r.top<=m.top+1 &&
           r.right>=m.right-1 && r.bottom>=m.bottom-1;
}
static inline int monitor_rate(int target, int refresh, BOOL warp) {
    int limit = refresh<=1 ? 60 : refresh>120 ? 120 : refresh;
    if (warp && limit>30) limit=30;
    return target < limit ? target : limit;
}
