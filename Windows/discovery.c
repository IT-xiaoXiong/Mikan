#define UNICODE
#define _UNICODE
#include <windows.h>
#include <bcrypt.h>
#include <wincrypt.h>
#include <sddl.h>
#include <shlobj.h>
#include <stdio.h>
#include <strsafe.h>
#include "agent.h"
#include "panel.h"

// The running host owns exactly one discovery file. Never fall back to a
// permissive ACL or put the bearer in a command, shortcut, setting or log.
static wchar_t discovery[MAX_PATH], directory[MAX_PATH];
static char published[160];
static const wchar_t *tokenKey=L"BridgeSecret1";
static BOOL location(void) {
    wchar_t parent[MAX_PATH];
    if(panel_qa) {
        DWORD length=GetTempPathW(ARRAYSIZE(parent),parent);
        if(!length || length>=ARRAYSIZE(parent) ||
           FAILED(StringCchPrintfW(directory,ARRAYSIZE(directory),L"%lsMikan.QA.%lu",parent,GetCurrentProcessId()))) return FALSE;
    } else {
        if(FAILED(SHGetFolderPathW(NULL,CSIDL_PROFILE,NULL,0,parent)) ||
           FAILED(StringCchPrintfW(directory,ARRAYSIZE(directory),L"%ls\\.mikan",parent))) return FALSE;
    }
    if(!CreateDirectoryW(directory,NULL) && GetLastError()!=ERROR_ALREADY_EXISTS) return FALSE;
    DWORD attrs=GetFileAttributesW(directory);
    if(attrs==INVALID_FILE_ATTRIBUTES || !(attrs&FILE_ATTRIBUTE_DIRECTORY) || (attrs&FILE_ATTRIBUTE_REPARSE_POINT)) return FALSE;
    return SUCCEEDED(StringCchPrintfW(discovery,ARRAYSIZE(discovery),L"%ls\\bridge.json",directory));
}
static PSECURITY_DESCRIPTOR private_acl(void) {
    HANDLE token;
    if(!OpenProcessToken(GetCurrentProcess(),TOKEN_QUERY,&token)) return NULL;
    union {TOKEN_USER user; BYTE bytes[sizeof(TOKEN_USER)+SECURITY_MAX_SID_SIZE];} storage;
    DWORD n;
    BOOL ok=GetTokenInformation(token,TokenUser,&storage,sizeof(storage),&n);
    CloseHandle(token);
    wchar_t *sid=NULL,sddl[300];
    if(!ok || !ConvertSidToStringSidW(storage.user.User.Sid,&sid)) return NULL;
    PSECURITY_DESCRIPTOR descriptor=NULL;
    if(SUCCEEDED(StringCchPrintfW(sddl,ARRAYSIZE(sddl),L"D:P(A;;FA;;;%ls)",sid)))
        ConvertStringSecurityDescriptorToSecurityDescriptorW(sddl,SDDL_REVISION_1,&descriptor,NULL);
    LocalFree(sid);
    return descriptor;
}
static BOOL stored_secret(BYTE key[32]) {
    BYTE encrypted[2048];
    DWORD n=stored_bytes(tokenKey);
    if(!n || n>sizeof(encrypted) || !load_data(tokenKey,encrypted,n)) return FALSE;
    DATA_BLOB input={n,encrypted},plain={0};
    if(!CryptUnprotectData(&input,NULL,NULL,NULL,NULL,CRYPTPROTECT_UI_FORBIDDEN,&plain)) return FALSE;
    BOOL ok=plain.cbData==32;
    if(ok) memcpy(key,plain.pbData,32);
    SecureZeroMemory(plain.pbData,plain.cbData);LocalFree(plain.pbData);
    return ok;
}
static BOOL publish(WORD port,BOOL rotate,char token[65],BYTE key[32]) {
    if(!location()) return FALSE;
    BOOL fresh=rotate || !stored_secret(key);
    if(fresh && BCryptGenRandom(NULL,key,32,BCRYPT_USE_SYSTEM_PREFERRED_RNG)<0) return FALSE;
    char hex[65],json[160];
    for(int i=0;i<32;i++) snprintf(hex+i*2,3,"%02x",key[i]);
    int n=snprintf(json,sizeof(json),"{\"port\":%u,\"token\":\"%s\"}\n",(unsigned)port,hex);
    wchar_t tmp[MAX_PATH];
    if(FAILED(StringCchPrintfW(tmp,ARRAYSIZE(tmp),L"%ls\\%lu-%llu.tmp",directory,GetCurrentProcessId(),
                               (unsigned long long)GetTickCount64()))) return FALSE;
    PSECURITY_DESCRIPTOR acl=private_acl();
    if(!acl) return FALSE;
    SECURITY_ATTRIBUTES attrs={sizeof(attrs),acl,FALSE};
    HANDLE file=CreateFileW(tmp,GENERIC_WRITE,0,&attrs,CREATE_NEW,FILE_ATTRIBUTE_NORMAL,NULL);
    LocalFree(acl);
    if(file==INVALID_HANDLE_VALUE) return FALSE;
    DWORD wrote;
    BOOL ok=WriteFile(file,json,n,&wrote,NULL) && wrote==(DWORD)n && FlushFileBuffers(file);
    CloseHandle(file);
    if(ok && fresh && !panel_qa) {
        DATA_BLOB input={32,key},encrypted={0};
        ok=CryptProtectData(&input,L"Mikan",NULL,NULL,NULL,CRYPTPROTECT_UI_FORBIDDEN,&encrypted);
        if(ok) {
            ok=save_data(tokenKey,encrypted.pbData,encrypted.cbData);
            LocalFree(encrypted.pbData);
        }
    }
    if(ok) ok=MoveFileExW(tmp,discovery,MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH);
    if(ok) {
        memcpy(token,hex,sizeof(hex));
        memcpy(published,json,n+1);
    } else DeleteFileW(tmp);
    SecureZeroMemory(json,sizeof(json));
    SecureZeroMemory(hex,sizeof(hex));
    return ok;
}
BOOL agent_discover(WORD port,BOOL rotate,char token[65]) {
    BYTE raw[32];
    BOOL ok=publish(port,rotate,token,raw);
    SecureZeroMemory(raw,sizeof(raw));
    return ok;
}
void agent_forget(void) {
    if(!published[0]) return;
    HANDLE f=CreateFileW(discovery,GENERIC_READ|DELETE,0,NULL,OPEN_EXISTING,FILE_FLAG_OPEN_REPARSE_POINT,NULL);
    if(f!=INVALID_HANDLE_VALUE) {
        char json[sizeof(published)];
        DWORD n;
        if(ReadFile(f,json,sizeof(json),&n,NULL) && n==strlen(published) && !memcmp(json,published,n)) {
            FILE_DISPOSITION_INFO info={TRUE};
            SetFileInformationByHandle(f,FileDispositionInfo,&info,sizeof(info));
        }
        SecureZeroMemory(json,sizeof(json));
        CloseHandle(f);
    }
    if(panel_qa) RemoveDirectoryW(directory);
    SecureZeroMemory(published,sizeof(published));
}

// URL delivery is a separate, explicit choice. Never claim a pre-existing
// handler, and only remove a registration still pointing at this executable.
BOOL agent_urls(BOOL enable) {
    if(panel_qa) return TRUE;
    const wchar_t *root=L"Software\\Classes\\mikan";
    const wchar_t *open=L"shell\\open\\command";
    wchar_t path[MAX_PATH],command[MAX_PATH+28],actual[ARRAYSIZE(command)];
    DWORD n=GetModuleFileNameW(NULL,path,ARRAYSIZE(path));
    if(!n || n>=ARRAYSIZE(path) ||
       FAILED(StringCchPrintfW(command,ARRAYSIZE(command),L"\"%ls\" --url \"%%1\"",path))) return FALSE;
    HKEY key;
    DWORD reason;
    if(enable) {
        if(RegCreateKeyExW(HKEY_CURRENT_USER,root,0,NULL,REG_OPTION_NON_VOLATILE,KEY_READ|KEY_WRITE,
                            NULL,&key,&reason)!=ERROR_SUCCESS) return FALSE;
    } else {
        LSTATUS result=RegOpenKeyExW(HKEY_CURRENT_USER,root,0,KEY_READ|KEY_WRITE,&key);
        if(result==ERROR_FILE_NOT_FOUND) return TRUE;
        if(result!=ERROR_SUCCESS) return FALSE;
        reason=REG_OPENED_EXISTING_KEY;
    }
    BOOL ok=FALSE;
    if(reason==REG_CREATED_NEW_KEY) {
        const wchar_t name[]=L"URL:Mikan";
        ok=RegSetValueExW(key,NULL,0,REG_SZ,(const BYTE*)name,sizeof(name))==ERROR_SUCCESS &&
           RegSetValueExW(key,L"URL Protocol",0,REG_SZ,(const BYTE*)L"",sizeof(wchar_t))==ERROR_SUCCESS &&
           RegSetKeyValueW(key,open,NULL,REG_SZ,command,(lstrlenW(command)+1)*sizeof(wchar_t))==ERROR_SUCCESS;
    } else {
        DWORD size=sizeof(actual);
        ok=RegGetValueW(key,open,NULL,RRF_RT_REG_SZ,NULL,actual,&size)==ERROR_SUCCESS && !lstrcmpiW(command,actual);
    }
    RegCloseKey(key);
    if((!enable && ok) || (reason==REG_CREATED_NEW_KEY && !ok)) {
        if(RegDeleteTreeW(HKEY_CURRENT_USER,root)!=ERROR_SUCCESS) return FALSE;
    }
    if(ok) SHChangeNotify(SHCNE_ASSOCCHANGED,SHCNF_IDLIST,NULL,NULL);
    return ok;
}
