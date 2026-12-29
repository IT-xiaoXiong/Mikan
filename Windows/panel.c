#define UNICODE
#define _UNICODE
#include "panel.h"

static const wchar_t *key=L"Software\\Mikan\\Desktop";
// Isolate native-window QA from both the user's clipboard and registry.
static wchar_t qaText[65537];
BOOL copy_user_text(HWND owner,const wchar_t *text) {
    if(panel_qa) { lstrcpynW(qaText,text,ARRAYSIZE(qaText)); return TRUE; }
    SIZE_T bytes=(wcslen(text)+1)*sizeof(*text);
    HGLOBAL data=GlobalAlloc(GMEM_MOVEABLE,bytes);
    if(!data) return FALSE;
    void *ptr=GlobalLock(data);
    if(!ptr) { GlobalFree(data); return FALSE; }
    memcpy(ptr,text,bytes); GlobalUnlock(data);
    BOOL ok=FALSE;
    if(OpenClipboard(owner)) {
        ok=EmptyClipboard() && SetClipboardData(CF_UNICODETEXT,data);
        CloseClipboard();
    }
    if(!ok) GlobalFree(data);
    return ok;
}
BOOL read_user_text(HWND owner,wchar_t *dst,int capacity) {
    if(panel_qa) { lstrcpynW(dst,qaText,capacity); return qaText[0]!=0; }
    if(!OpenClipboard(owner)) return FALSE;
    BOOL ok=FALSE;
    HANDLE data=GetClipboardData(CF_UNICODETEXT);
    if(data) {
        const wchar_t *p=GlobalLock(data);
        if(p) {
            size_t count=GlobalSize(data)/sizeof(*p);
            size_t n=wcsnlen(p,count);
            if(n && n<count && n<(size_t)capacity) {memcpy(dst,p,(n+1)*sizeof(*p));ok=TRUE;}
            GlobalUnlock(data);
        }
    }
    CloseClipboard();
    return ok;
}
BOOL save_data(const wchar_t *name,const void *data,DWORD bytes) {
    if(panel_qa) return TRUE;
    return RegSetKeyValueW(HKEY_CURRENT_USER,key,name,REG_BINARY,data,bytes)==ERROR_SUCCESS;
}
DWORD stored_bytes(const wchar_t *name) {
    if(panel_qa) return 0;
    DWORD n=0;
    return RegGetValueW(HKEY_CURRENT_USER,key,name,RRF_RT_REG_BINARY,NULL,NULL,&n)==ERROR_SUCCESS?n:0;
}
BOOL load_data(const wchar_t *name,void *data,DWORD bytes) {
    if(panel_qa) return FALSE;
    DWORD n=bytes;
    return RegGetValueW(HKEY_CURRENT_USER,key,name,RRF_RT_REG_BINARY,NULL,data,&n)==ERROR_SUCCESS && n==bytes;
}
