#define UNICODE
#define _UNICODE
#include <windows.h>
#include <shellapi.h>
#include <winhttp.h>
#include "settings.h"
#include "office.h"
#include "version.h"
#include "product.h"

static HWND target;
static BOOL testing, automatic, checking, manualCheck;
static int generation, last=-2;
static const wchar_t *pages[]={L"https://github.com/IT-xiaoXiong/Mikan/releases",
                               L"https://gitee.com/it-xiaoxiong/Mikan/releases"};
#if defined(_M_ARM64) || defined(__aarch64__)
#define WINDOWS_ARCH "arm64"
#else
#define WINDOWS_ARCH "x64"
#endif

static int query(HINTERNET session, const wchar_t *host, const wchar_t *path) {
    HINTERNET connection=WinHttpConnect(session,host,INTERNET_DEFAULT_HTTPS_PORT,0);
    if (!connection) return -1;
    int result=-1;
    HINTERNET request=WinHttpOpenRequest(connection,L"GET",path,NULL,NULL,NULL,WINHTTP_FLAG_SECURE);
    if (request) {
        DWORD flags=WINHTTP_DISABLE_REDIRECTS|WINHTTP_DISABLE_COOKIES|WINHTTP_DISABLE_AUTHENTICATION;
        DWORD status=0, n=sizeof(status);
        if (WinHttpSetOption(request,WINHTTP_OPTION_DISABLE_FEATURE,&flags,sizeof(flags)) &&
            WinHttpSendRequest(request,NULL,0,NULL,0,0,0) && WinHttpReceiveResponse(request,NULL) &&
            WinHttpQueryHeaders(request,WINHTTP_QUERY_STATUS_CODE|WINHTTP_QUERY_FLAG_NUMBER,NULL,&status,&n,NULL) &&
            status==200) {
            // Bound the memory used by this advisory request. Treat truncated
            // or malformed data as unavailable, never as an update.
            const DWORD limit=256*1024;
            char *json=malloc(limit+1);
            if (json) {
                DWORD total=0, received;
                while (total<limit && WinHttpReadData(request,json+total,limit-total,&received)) {
                    if (!received) {
                        json[total]=0;
                        if (!memchr(json,0,total)) result=release_windows(json,MIKAN_VERSION,
                            "Mikan-Windows-" WINDOWS_ARCH "-Setup.exe", "Mikan-Windows-" WINDOWS_ARCH ".zip");
                        break;
                    }
                    total+=received;
                }
                free(json);
            }
        }
        WinHttpCloseHandle(request);
    }
    WinHttpCloseHandle(connection);
    return result;
}

typedef struct { HWND window; int generation; } Request;
static DWORD WINAPI look_up(void *state) {
    Request *job=state;
    int result=-1;
    HINTERNET session=WinHttpOpen(L"Mikan/" MIKAN_VERSION_W,WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,NULL,NULL,0);
    if (session) {
        WinHttpSetTimeouts(session,4000,4000,5000,5000);
        result=query(session,L"api.github.com",L"/repos/IT-xiaoXiong/Mikan/releases/latest");
        if (result<0) result=query(session,L"gitee.com",L"/api/v5/repos/it-xiaoxiong/Mikan/releases/latest");
        WinHttpCloseHandle(session);
    }
    PostMessageW(job->window,CHECK_DONE,(WPARAM)(result+1),job->generation);
    free(job);
    return 0;
}
void update_check(BOOL manual) {
    if (testing || checking || !target || (!manual && !automatic)) return;
    Request *job=malloc(sizeof(*job));
    if (!job) { last=-1; return; }
    *job=(Request){target,++generation};
    HANDLE thread=CreateThread(NULL,0,look_up,job,0,NULL);
    if (!thread) { free(job); last=-1; return; }
    CloseHandle(thread);
    checking=TRUE;
    manualCheck=manual;
    settings_refresh();
}
void update_sync(HWND window,BOOL qa) {
    target=window;
    testing=qa;
    if (qa || automatic==!!prefs.checkUpdates) return;
    automatic=!!prefs.checkUpdates;
    if (automatic) {
        SetTimer(window,UPDATE_TIMER,24*60*60*1000,NULL);
        update_check(FALSE);
    } else {
        KillTimer(window,UPDATE_TIMER);
        if (!manualCheck) { generation++; checking=FALSE; last=-2; }
    }
}
BOOL update_result(int result, int ticket) {
    if (!checking || ticket!=generation) return FALSE;
    checking=FALSE;
    last=result;
    settings_refresh();
    return result>0 && (automatic || manualCheck);
}
const wchar_t *update_status(void) {
    if (checking) return L"正在检查…";
    if (last==2) {
#if defined(_M_ARM64) || defined(__aarch64__)
        return L"发现新版，下载 ARM64 安装包";
#else
        return L"发现新版，下载 x64 安装包";
#endif
    }
    if (last==1) return L"发现新版，点击下方下载";
    if (last==0) return L"未发现更新";
    if (last==-1) return L"暂时无法检查，请稍后重试";
    return L"仅提醒，手动下载";
}
void update_open(BOOL mirror) {
    if (!testing) ShellExecuteW(NULL,L"open",pages[!!mirror],NULL,NULL,SW_SHOWNORMAL);
}
