// Some editors (notably web views) have no native Edit child window. Ask
// UI Automation for focus metadata off the rendering thread. No text,
// selection, value, key state or input history is requested by this worker.
#define COBJMACROS
#include <windows.h>
#include <initguid.h>
#include <uiautomation.h>
#include "typing_focus.h"

static SRWLOCK lock = SRWLOCK_INIT;
static HANDLE wake, worker;
static DWORD pid;
static unsigned requested, completed;
static FieldKind answer;

static FieldKind classify(IUIAutomationElement *field, DWORD owner) {
    int process = 0;
    if (FAILED(IUIAutomationElement_get_CachedProcessId(field,&process)) || (DWORD)process!=owner)
        return FIELD_UNKNOWN;
    // Ignore a synthetic default of false for providers that do not expose
    // IsPassword. A missing property is not proof of an ordinary field.
    VARIANT value;
    VariantInit(&value);
    HRESULT hr=IUIAutomationElement_GetCachedPropertyValueEx(field,UIA_IsPasswordPropertyId,TRUE,&value);
    FieldKind kind=FIELD_UNKNOWN;
    if (SUCCEEDED(hr) && V_VT(&value)==VT_BOOL) {
        CONTROLTYPEID type=0;
        BOOL focused=FALSE;
        if (V_BOOL(&value)) kind=FIELD_PASSWORD;
        else if (SUCCEEDED(IUIAutomationElement_get_CachedHasKeyboardFocus(field,&focused)) && focused &&
                 SUCCEEDED(IUIAutomationElement_get_CachedControlType(field,&type))) {
            switch (type) {
            case UIA_EditControlTypeId:
            case UIA_ButtonControlTypeId: case UIA_CheckBoxControlTypeId:
            case UIA_RadioButtonControlTypeId: case UIA_TextControlTypeId: case UIA_ImageControlTypeId:
                kind=FIELD_ORDINARY;
                break;
            default: kind=FIELD_OTHER;
            }
        }
    }
    VariantClear(&value);
    return kind;
}

static DWORD WINAPI check_focus(LPVOID unused) {
    IUIAutomation *client=NULL;
    IUIAutomationCacheRequest *cache=NULL;
    HRESULT hr=CoInitializeEx(NULL,COINIT_MULTITHREADED);
    if (SUCCEEDED(hr) && SUCCEEDED(CoCreateInstance(&CLSID_CUIAutomation,NULL,CLSCTX_INPROC_SERVER,
                                                     &IID_IUIAutomation,(void**)&client)) &&
        SUCCEEDED(IUIAutomation_CreateCacheRequest(client,&cache))) {
        PROPERTYID properties[]={UIA_ProcessIdPropertyId,UIA_ControlTypePropertyId,
                                UIA_HasKeyboardFocusPropertyId,UIA_IsPasswordPropertyId};
        for (unsigned i=0;i<ARRAYSIZE(properties);i++) {
            if (FAILED(IUIAutomationCacheRequest_AddProperty(cache,properties[i]))) {
                IUIAutomationCacheRequest_Release(cache);
                cache=NULL;
                break;
            }
        }
    }
    while (WaitForSingleObject(wake,INFINITE)==WAIT_OBJECT_0) {
        AcquireSRWLockShared(&lock);
        unsigned ticket=requested;
        DWORD owner=pid;
        ReleaseSRWLockShared(&lock);
        if (!owner) break;
        IUIAutomationElement *field=NULL;
        FieldKind kind=FIELD_UNKNOWN;
        if (cache && SUCCEEDED(IUIAutomation_GetFocusedElementBuildCache(client,cache,&field)) && field) {
            kind=classify(field,owner);
            IUIAutomationElement_Release(field);
        }
        AcquireSRWLockExclusive(&lock);
        completed=ticket;
        answer=kind;
        ReleaseSRWLockExclusive(&lock);
    }
    if (cache) IUIAutomationCacheRequest_Release(cache);
    if (client) IUIAutomation_Release(client);
    if (SUCCEEDED(hr)) CoUninitialize();
    return 0;
}

// Coalesce queued checks. The desktop rejects stale tickets and checks
// that the same foreground window still owns the focus on delivery.
unsigned focus_request(DWORD owner) {
    if (!worker) {
        wake=CreateEventW(NULL,FALSE,FALSE,NULL);
        if (!wake) return 0;
        worker=CreateThread(NULL,0,check_focus,NULL,0,NULL);
        if (!worker) { CloseHandle(wake); return 0; }
    }
    AcquireSRWLockExclusive(&lock);
    pid=owner;
    unsigned ticket=++requested;
    ReleaseSRWLockExclusive(&lock);
    SetEvent(wake);
    return ticket;
}

BOOL focus_reply(unsigned ticket, FieldKind *kind) {
    AcquireSRWLockShared(&lock);
    BOOL ready=completed==ticket;
    if (ready) *kind=answer;
    ReleaseSRWLockShared(&lock);
    return ready;
}

void focus_stop(void) {
    if (!worker) return;
    AcquireSRWLockExclusive(&lock);
    pid=0;
    ReleaseSRWLockExclusive(&lock);
    SetEvent(wake);
    // Never hang shutdown on a stalled third-party UIA provider.
    if (WaitForSingleObject(worker,250)==WAIT_OBJECT_0) CloseHandle(wake);
    CloseHandle(worker);
}
