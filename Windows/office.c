#define UNICODE
#define _UNICODE
#include <windows.h>
#include <commdlg.h>
#include <dwmapi.h>
#include <shlwapi.h>
#include <stdio.h>
#include "settings.h"
#include "office.h"

static HWND owner;
static BOOL qa, registered, hasApps;
static const wchar_t *startupKey=L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
static const wchar_t *appsKey=L"Software\\Mikan\\Desktop\\QuietApps";

static BOOL startup_command(wchar_t *command, DWORD capacity) {
    wchar_t path[MAX_PATH];
    DWORD n = GetModuleFileNameW(NULL,path,ARRAYSIZE(path));
    if (!n || n>=ARRAYSIZE(path) || n+3>capacity) return FALSE;
    swprintf(command,capacity,L"\"%ls\"",path);
    return TRUE;
}
BOOL office_startup(void) {
    if (qa) return FALSE;
    wchar_t expected[MAX_PATH], saved[MAX_PATH];
    DWORD size=sizeof(saved);
    return startup_command(expected,ARRAYSIZE(expected)) &&
        RegGetValueW(HKEY_CURRENT_USER,startupKey,L"Mikan",RRF_RT_REG_SZ,NULL,saved,&size)==ERROR_SUCCESS &&
        !lstrcmpiW(expected,saved);
}
BOOL office_switch_startup(void) {
    if (qa) return FALSE;
    if (office_startup()) return RegDeleteKeyValueW(HKEY_CURRENT_USER,startupKey,L"Mikan")==ERROR_SUCCESS;
    wchar_t command[MAX_PATH];
    if (!startup_command(command,ARRAYSIZE(command))) return FALSE;
    return RegSetKeyValueW(HKEY_CURRENT_USER,startupKey,L"Mikan",REG_SZ,command,
                           (DWORD)((wcslen(command)+1)*sizeof(wchar_t)))==ERROR_SUCCESS;
}

static BOOL has_exclusions(void) {
    HKEY k;
    if (RegOpenKeyExW(HKEY_CURRENT_USER,appsKey,0,KEY_QUERY_VALUE,&k)!=ERROR_SUCCESS) return FALSE;
    DWORD count=0;
    RegQueryInfoKeyW(k,NULL,NULL,NULL,NULL,NULL,NULL,&count,NULL,NULL,NULL,NULL);
    RegCloseKey(k);
    return count>0;
}

// Store only paths explicitly chosen by the user. An app match is an exact
// path, not a window title or a substring of another executable name.
void office_apps(HWND panel) {
    if (qa) return;
    HMENU menu=CreatePopupMenu();
    AppendMenuW(menu,MF_STRING,1,tr(L"添加应用…"));
    HKEY k=NULL;
    wchar_t path[32768]={0};
    if (RegOpenKeyExW(HKEY_CURRENT_USER,appsKey,0,KEY_QUERY_VALUE,&k)==ERROR_SUCCESS) {
        for (DWORD i=0;;++i) {
            DWORD n=ARRAYSIZE(path);
            if (RegEnumValueW(k,i,path,&n,NULL,NULL,NULL,NULL)!=ERROR_SUCCESS) break;
            if (i==0) {
                AppendMenuW(menu,MF_SEPARATOR,0,NULL);
                AppendMenuW(menu,MF_STRING|MF_GRAYED,0,tr(L"选择应用以移除"));
            }
            AppendMenuW(menu,MF_STRING,i+2,PathFindFileNameW(path));
        }
    }
    POINT p;
    GetCursorPos(&p);
    UINT id=TrackPopupMenuEx(menu,TPM_RETURNCMD|TPM_NONOTIFY,p.x,p.y,panel,NULL);
    DestroyMenu(menu);
    LSTATUS status=ERROR_SUCCESS;
    if (id>=2 && k) {
        DWORD n=ARRAYSIZE(path);
        if (RegEnumValueW(k,id-2,path,&n,NULL,NULL,NULL,NULL)==ERROR_SUCCESS)
            status=RegDeleteKeyValueW(HKEY_CURRENT_USER,appsKey,path);
    } else if (id==1) {
        path[0]=0;
        OPENFILENAMEW f={.lStructSize=sizeof(f),.hwndOwner=panel,.lpstrFile=path,.nMaxFile=ARRAYSIZE(path),
            .lpstrFilter=L"Windows (*.exe)\0*.exe\0\0",
            .Flags=OFN_FILEMUSTEXIST|OFN_PATHMUSTEXIST|OFN_NOCHANGEDIR|OFN_DONTADDTORECENT};
        if (GetOpenFileNameW(&f)) {
            DWORD value=1;
            status=RegSetKeyValueW(HKEY_CURRENT_USER,appsKey,path,REG_DWORD,&value,sizeof(value));
        }
    }
    if (k) RegCloseKey(k);
    if (status!=ERROR_SUCCESS) MessageBoxW(panel,tr(L"无法保存应用列表。"),L"Mikan",MB_ICONWARNING);
    hasApps=has_exclusions();
    office_sync();
}

static BOOL app_match(DWORD pid) {
    HANDLE process=OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION,FALSE,pid);
    if (!process) return FALSE;
    wchar_t path[32768];
    DWORD n=ARRAYSIZE(path);
    BOOL valid=QueryFullProcessImageNameW(process,0,path,&n);
    CloseHandle(process);
    DWORD value=0, size=sizeof(value);
    return valid && RegGetValueW(HKEY_CURRENT_USER,appsKey,path,RRF_RT_REG_DWORD,NULL,&value,&size)==ERROR_SUCCESS && value;
}
BOOL office_excluded(void) {
    if (qa || (!prefs.fullScreen && !hasApps)) return FALSE;
    HWND front=GetForegroundWindow();
    DWORD pid=0;
    if (!front || front==GetShellWindow() || front==GetDesktopWindow() || IsIconic(front) ||
        !IsWindowVisible(front) || !GetWindowThreadProcessId(front,&pid) || pid==GetCurrentProcessId()) return FALSE;
    if (hasApps && app_match(pid)) return TRUE;
    if (!prefs.fullScreen) return FALSE;
    wchar_t name[64]={0};
    GetClassNameW(front,name,ARRAYSIZE(name));
    if (!wcscmp(name,L"WorkerW") || !wcscmp(name,L"Progman") || !wcscmp(name,L"Shell_TrayWnd")) return FALSE;
    RECT r;
    MONITORINFO m={.cbSize=sizeof(m)};
    return GetMonitorInfoW(MonitorFromWindow(front,MONITOR_DEFAULTTONEAREST),&m) &&
           (SUCCEEDED(DwmGetWindowAttribute(front,DWMWA_EXTENDED_FRAME_BOUNDS,&r,sizeof(r))) ||
            GetWindowRect(front,&r)) && screen_covered(r,m.rcMonitor);
}

BOOL office_shortcut_ready(void) { return registered; }
void office_sync(void) {
    if (qa || !owner) return;
    if (!prefs.hotKey && registered) {
        UnregisterHotKey(owner,HIDE_KEY);
        registered=FALSE;
    }
    if (prefs.hotKey && !registered)
        registered=RegisterHotKey(owner,HIDE_KEY,MOD_CONTROL|MOD_ALT|MOD_NOREPEAT,'M');
    if (prefs.fullScreen || hasApps) SetTimer(owner,OFFICE_TIMER,650,NULL);
    else KillTimer(owner,OFFICE_TIMER);
    PostMessageW(owner,WM_TIMER,OFFICE_TIMER,0);
}
void office_init(HWND window, BOOL testing) {
    owner=window;
    qa=testing;
    if (!qa) hasApps=has_exclusions();
    office_sync();
}
void office_stop(void) {
    if (registered) UnregisterHotKey(owner,HIDE_KEY);
    KillTimer(owner,OFFICE_TIMER);
    KillTimer(owner,UPDATE_TIMER);
    owner=NULL;
}
