#define UNICODE
#define _UNICODE
#include <windows.h>
#include <windowsx.h>
#include <shlwapi.h>
#include <stdio.h>
#include <math.h>
#include "panel.h"
#include "agenda.h"
#include "companion.h"
#include "performances.h"

// Native borderless text controls keep IME, selection and clipboard support.
// The parent owns all rounded frames, focus rings, chips and the live preview.
enum { TITLE=10, BODY, INTERVAL=20, FROM_VALUE=23, TO_VALUE=25, TIMES=27, RETRY=16, SCRIPT=40 };
enum { DETAILS, CHOOSE_ACTION, EDIT_SCRIPT };
static HWND fields[41];
static HFONT font;
static int page,selected=-1;
static WireRule draft;
static const wchar_t *error;
static BOOL composing;
static WNDPROC default_edit;
static int px(int n) {return (int)lroundf(n*ratio);}
static HWND item(int id) {return fields[id];}
int editor_page(void) {return selected<0?-1:page;}
int editor_demo(void) {return 100+draft.action;}

static LRESULT CALLBACK text_proc(HWND w,UINT msg,WPARAM wp,LPARAM lp) {
    if(msg==WM_IME_STARTCOMPOSITION) composing=TRUE;
    if(msg==WM_IME_ENDCOMPOSITION || msg==WM_KILLFOCUS) composing=FALSE;
    return CallWindowProcW(default_edit,w,msg,wp,lp);
}
static void field(int id,const wchar_t *title,int limit) {
    DWORD style=id==SCRIPT?ES_MULTILINE|ES_AUTOVSCROLL|ES_WANTRETURN|WS_VSCROLL:ES_AUTOHSCROLL;
    fields[id]=CreateWindowExW(0,L"EDIT",title,WS_CHILD|WS_TABSTOP|style,0,0,1,1,
                                panel,(HMENU)(INT_PTR)id,GetModuleHandleW(NULL),NULL);
    Edit_LimitText(item(id),limit);
    default_edit=(WNDPROC)SetWindowLongPtrW(item(id),GWLP_WNDPROC,(LONG_PTR)text_proc);
}
static void number(int id,int value) {
    wchar_t digits[12];
    swprintf(digits,12,L"%d",value);
    field(id,digits,4);
}
typedef struct {int id,x,y,w,h;} Input;
static const Input layout[]={
    {TITLE,L+77,65,RW-77,36},{BODY,L+77,110,RW-77,36},
    {INTERVAL,L+77,211,88,35},{FROM_VALUE,L+77,252,58,35},{TO_VALUE,L+164,252,58,35},
    {TIMES,L+77,211,RW-77,35},{RETRY,L+177,349,61,34},{SCRIPT,L,107,RW,288}
};
static BOOL shown(int id) {
    if(page!=DETAILS) return page==EDIT_SCRIPT && id==SCRIPT;
    if(id==INTERVAL || id==FROM_VALUE || id==TO_VALUE) return draft.cycle==0;
    if(id==TIMES) return draft.cycle!=0;
    if(id==RETRY) return draft.sticky;
    return id!=SCRIPT;
}
static void sync(void) {
    for(unsigned i=0;i<ARRAYSIZE(layout);i++) {
        Input v=layout[i];
        HWND w=item(v.id);
        if(!shown(v.id)) {ShowWindow(w,SW_HIDE);continue;}
        int h=v.id==SCRIPT?v.h-20:21;
        SetWindowPos(w,NULL,px(v.x+10),px(v.y+(v.h-h)/2),px(v.w-20),px(h),
                     SWP_NOZORDER|SWP_SHOWWINDOW|SWP_NOACTIVATE);
    }
    settings_refresh();
}
void editor_layout(void) {
    if(selected<0) return;
    HFONT old=font;
    font=CreateFontW(-px(14),0,0,0,FW_NORMAL,FALSE,FALSE,FALSE,DEFAULT_CHARSET,0,0,
                      CLEARTYPE_QUALITY,0,L"Microsoft YaHei UI");
    for(unsigned i=0;i<ARRAYSIZE(layout);i++)
        SendMessageW(item(layout[i].id),WM_SETFONT,(WPARAM)font,TRUE);
    if(old) DeleteObject(old);
    sync();
}
void editor_notify(int id,int event) {
    if(selected<0 || id<0 || id>=(int)ARRAYSIZE(fields) || !fields[id]) return;
    if(event==EN_CHANGE) error=NULL;
    if(event==EN_CHANGE || event==EN_SETFOCUS || event==EN_KILLFOCUS) settings_refresh();
}
// PrintWindow asks the parent to paint without child windows. Composite the
// same native EDIT controls at their real positions in isolated UI tests.
void editor_snapshot(HDC dc) {
    if(selected<0 || !panel_qa) return;
    for(unsigned i=0;i<ARRAYSIZE(layout);i++) {
        HWND w=item(layout[i].id);
        if(!IsWindowVisible(w)) continue;
        POINT origin={0};
        MapWindowPoints(w,panel,&origin,1);
        int saved=SaveDC(dc);
        SetViewportOrgEx(dc,origin.x,origin.y,NULL);
        SendMessageW(w,WM_PRINTCLIENT,(WPARAM)dc,PRF_CLIENT|PRF_ERASEBKGND);
        RestoreDC(dc,saved);
    }
}

static BOOL parse_times(WireRule *r) {
    wchar_t buf[11000];
    GetWindowTextW(item(TIMES),buf,ARRAYSIZE(buf));
    const wchar_t *p=buf;
    BOOL seen[1440]={FALSE};
    r->timeCount=0;
    while(1) {
        while(*p==L' ' || *p==L'\t') p++;
        int hour=0,minute=0;
        if(*p<L'0'||*p>L'9') return FALSE;
        do {hour=hour*10+(*p++-L'0');if(hour>23) return FALSE;} while(*p>=L'0' && *p<=L'9');
        if(*p!=L':' && *p!=L'：') return FALSE;
        p++;
        if(*p<L'0'||*p>L'9') return FALSE;
        do {minute=minute*10+(*p++-L'0');if(minute>59) return FALSE;} while(*p>=L'0' && *p<=L'9');
        int t=hour*60+minute;
        if(!seen[t]) {seen[t]=TRUE;r->times[r->timeCount++]=(uint16_t)t;}
        while(*p==L' ' || *p==L'\t') p++;
        if(!*p) return TRUE;
        if(r->cycle!=1 || !wcschr(L",，、",*p)) return FALSE;
        p++;
    }
}
static int value(int id) {
    wchar_t s[12];
    GetWindowTextW(item(id),s,ARRAYSIZE(s));
    if(!s[0] || wcsspn(s,L"0123456789")!=wcslen(s)) return -1;
    return (int)wcstol(s,NULL,10);
}
static BOOL get_script(WireScript *out) {
    wchar_t *s=calloc(WIRE_BYTES+1,sizeof(*s));
    char *buf=malloc(WIRE_BYTES+1);
    int n=s && buf?GetWindowTextW(item(SCRIPT),s,WIRE_BYTES+1):0;
    int count=n?WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,s,n,buf,WIRE_BYTES,NULL,NULL):0;
    BOOL ok=count && script_read(buf,count,out);
    free(buf); free(s);
    return ok;
}
static const wchar_t *save(BOOL test) {
    WireRule r=draft;
    GetWindowTextW(item(TITLE),r.title,ARRAYSIZE(r.title));
    StrTrimW(r.title,L" \t\r\n");
    if(!r.title[0]) return L"请填写标题。";
    GetWindowTextW(item(BODY),r.body,ARRAYSIZE(r.body));
    // Preserve the preset identity on an unchanged localized field.
    if(!wcscmp(r.title,rule_string(r.id,FALSE,draft.title))) wcscpy(r.title,draft.title);
    if(!wcscmp(r.body,rule_string(r.id,TRUE,draft.body))) wcscpy(r.body,draft.body);
    if(!r.cycle) {
        r.interval=value(INTERVAL);
        r.fromHour=value(FROM_VALUE);r.toHour=value(TO_VALUE);
        if(r.interval<1 || r.interval>1440) return L"间隔分钟需为 1–1440 之间的整数。";
        if(r.fromHour<0 || r.toHour>24 || r.fromHour>=r.toHour) return L"请按 0–24 点输入时段，开始时间要早于结束时间。";
    } else {
        if(!parse_times(&r)) return r.cycle==1?L"请按 24 小时制输入时刻，如 08:30。":L"每周提醒只填一个时刻，如 18:00。";
        if(r.cycle==2) {
            if(!r.days) return L"请至少选一天。";
        }
    }
    if(r.sticky) {
        r.retry=value(RETRY);
        if(r.retry<1 || r.retry>1440) return L"重试间隔需为 1–1440 之间的整数。";
    }
    if(r.action!=8) ZeroMemory(&r.script,sizeof(r.script));
    else if(!r.script.count) return L"请检查剧本格式、动作、步数或时长。";
    if(test) {
        r.id=INT_MAX-1;
        return exchange(RULE_DEMO,0,&r,sizeof(r))?NULL:L"请检查剧本格式、动作、步数或时长。";
    }
    if(!agenda_save(selected,&r)) return L"无法保存，请检查提醒内容和用户权限。";
    return NULL;
}

void close_editor(void) {
    if(selected<0) return;
    selected=-1;
    for(unsigned i=0;i<ARRAYSIZE(fields);i++) if(fields[i]) {
        DestroyWindow(fields[i]);
        fields[i]=NULL;
    }
    DeleteObject(font);font=NULL;
    exchange(SCRIPT_PREVIEW,0,NULL,0);
    composing=FALSE;
    if(panel) {SetFocus(panel);settings_refresh();}
}
BOOL agenda_dispatch(MSG *msg) {
    if(selected<0 || composing || msg->message!=WM_KEYDOWN || !msg->hwnd || GetParent(msg->hwnd)!=panel) return FALSE;
    int id=GetDlgCtrlID(msg->hwnd);
    if(id<0 || id>=(int)ARRAYSIZE(fields) || fields[id]!=msg->hwnd) return FALSE;
    if(msg->wParam==VK_ESCAPE) {editor_command(FORM_BACK);return TRUE;}
    if(msg->wParam==VK_RETURN && (id!=SCRIPT || (GetKeyState(VK_CONTROL)&0x8000))) {
        editor_command(page==DETAILS?FORM_SAVE:FORM_APPLY);return TRUE;
    }
    if(msg->wParam==VK_TAB) {
        SetFocus(panel);
        SendMessageW(panel,WM_APP+4,FORM_INPUT+id,0);
        return TRUE;
    }
    return FALSE;
}
void edit_rule(int index,const WireRule *rule) {
    if(selected>=0) return;
    selected=index; draft=*rule;page=DETAILS;error=NULL;
    field(TITLE,rule_string(draft.id,FALSE,draft.title),ARRAYSIZE(draft.title)-1);
    field(BODY,rule_string(draft.id,TRUE,draft.body),ARRAYSIZE(draft.body)-1);
    number(INTERVAL,draft.interval);
    number(FROM_VALUE,draft.fromHour);number(TO_VALUE,draft.toHour);
    number(RETRY,draft.retry);
    wchar_t times[11000]={0};
    for(int i=0;i<draft.timeCount && i<1440;i++) {
        int t=draft.times[i];
        swprintf(times+i*7,8,i+1==draft.timeCount?L"%02d:%02d":L"%02d:%02d, ",t/60,t%60);
    }
    field(TIMES,times,ARRAYSIZE(times)-1);
    field(SCRIPT,L"",WIRE_BYTES);
    if(draft.script.count) exchange(SCRIPT_PREVIEW,1,&draft.script,sizeof(draft.script));
    editor_layout();
    if(index==agenda_count()) {SetFocus(item(TITLE));Edit_SetSel(item(TITLE),0,-1);}
}
// Only Apply commits the text buffer to the reminder. Re-open from that
// snapshot, so Back and Escape never leak a rejected edit into Save.
static void open_script(void) {
    if(draft.script.count) {
        char *bytes=malloc(WIRE_BYTES);
        wchar_t *s=calloc(WIRE_BYTES+1,sizeof(*s));
        int n=bytes && s?codec_script_json(&draft.script,bytes,WIRE_BYTES):0;
        if(n && MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,bytes,n,s,WIRE_BYTES))
            SetWindowTextW(item(SCRIPT),s);
        else SetWindowTextW(item(SCRIPT),L"");
        free(bytes);free(s);
    } else SetWindowTextW(item(SCRIPT),L"{\"steps\":[{\"op\":\"say\",\"text\":\"Meow!\",\"duration\":2}]}");
    page=EDIT_SCRIPT;
}
static void input_box(int id) {
    for(unsigned i=0;i<ARRAYSIZE(layout);i++) if(layout[i].id==id) {
        Input v=layout[i];
        box(v.x,v.y,v.w,v.h,12,GetFocus()==item(id)?accent:0xffe1e1da);
        box(v.x+1,v.y+1,v.w-2,v.h-2,11,white);
        hit(FORM_INPUT+id,v.x,v.y,v.w,v.h);
        break;
    }
}
static void preview(void) {
    wchar_t title[128],body[512];
    GetWindowTextW(item(TITLE),title,ARRAYSIZE(title));
    GetWindowTextW(item(BODY),body,ARRAYSIZE(body));
    box(31,406,288,80,22,0x08604f33);
    box(31,403,288,80,22,0xeaffffff);
    box(155,391,12,12,6,0xeaffffff);
    box(168,380,7,7,4,0xeaffffff);
    raw_label(title[0]?title:tr(L"新提醒"),48,413,254,29,16,1,1,ink);
    raw_label(body[0]?body:tr(L"在右边填写猫咪想说的话"),47,442,256,27,13,0,1,body[0]?ink:muted);
}
static void toggle(int id,const wchar_t *title,int x,int y,int w,BOOL on) {
    label(title,x,y,w-50,32,14,1,0,ink);
    box(x+w-42,y+5,42,23,13,on?accent:0xffc2c4bf);
    box(x+w-(on?22:39),y+8,17,17,9,white);
    hit(id,x,y,w,32);
}
static void details(void) {
    label(selected==agenda_count()?L"新建提醒":L"编辑提醒",L,13,207,36,20,1,0,ink);
    toggle(FORM_ENABLED,L"启用",L+239,15,111,draft.enabled);
    box(L,54,RW,1,0,track);
    label(L"标题",L,65,73,36,14,1,0,ink);input_box(TITLE);
    label(L"气泡内容",L,110,73,36,14,1,0,ink);input_box(BODY);
    const wchar_t *cycles[]={L"间隔",L"每天",L"每周"};
    segmented(cycles,FORM_CYCLE,3,draft.cycle,L,161,RW,36,14);
    if(!draft.cycle) {
        label(L"每隔",L,211,73,35,14,1,0,ink);input_box(INTERVAL);
        label(L"分钟",L+174,211,150,35,14,0,0,muted);
        label(L"时段",L,252,73,35,14,1,0,ink);
        input_box(FROM_VALUE);input_box(TO_VALUE);
        raw_label(L"–",L+135,252,29,35,16,0,1,muted);
        label(L"点（0–24）",L+230,252,120,35,13,0,0,muted);
    } else {
        label(L"时刻",L,211,73,35,14,1,0,ink);input_box(TIMES);
        if(draft.cycle==1) label(L"可输入多个时刻，如 08:30, 12:00, 18:30",L,252,RW,35,12,0,0,muted);
        else {
            const wchar_t *week[]={L"日",L"一",L"二",L"三",L"四",L"五",L"六"};
            const wchar_t *en[]={L"Sun",L"Mon",L"Tue",L"Wed",L"Thu",L"Fri",L"Sat"};
            for(int i=0;i<7;++i) {
                BOOL on=draft.days&(1<<i);
                int x=L+51*i;
                box(x,254,44,31,15,on?accent:track);
                raw_label(in_english()?en[i]:week[i],x,254,44,31,13,1,1,on?white:ink);
                hit(FORM_DAY+i,x,254,44,31);
            }
        }
    }
    label(L"演出动作",L,302,90,35,14,1,0,ink);
    int w=draft.action==8?123:248;
    action(FORM_ACT,performances[draft.action],L+102,302,w,FALSE);
    raw_label(L"›",L+102+w-28,301,22,36,19,1,1,accent);
    if(draft.action==8) action(FORM_SCRIPT,L"编辑剧本",L+235,302,115,FALSE);
    toggle(FORM_STICKY,L"强提醒",L,349,150,draft.sticky);
    if(draft.sticky) {
        input_box(RETRY);
        label(L"分钟后重试",L+243,349,107,34,12,0,0,muted);
    }
    if(!error) label(draft.sticky?L"点「已完成」前会按设定间隔再来提醒。":L"没有回应时，气泡会在 15 秒后收起。",
                     L,391,RW,27,12,0,0,muted);
    box(L,442,RW,1,0,track);
    action(FORM_BACK,L"取消",L,454,93,FALSE);
    action(FORM_TEST,L"试播",L+104,454,93,FALSE);
    action(FORM_SAVE,L"保存",L+208,454,RW-208,TRUE);
}
void editor_paint(void) {
    preview();
    if(page==DETAILS) details();
    else {
        label(page==CHOOSE_ACTION?L"演出动作":L"编辑剧本",L,13,RW,36,20,1,0,ink);
        if(page==CHOOSE_ACTION) {
            label(L"选择小猫送来提醒时的动作。",L,55,RW,30,13,0,0,muted);
            for(int i=0;i<9;++i)
                action(FORM_ACTION+i,performances[i],L+180*(i%2),110+(i/2)*58,170,draft.action==i);
        } else {
            label(L"JSON 剧本最多 16 步、30 秒。",L,53,RW,33,13,0,0,muted);
            input_box(SCRIPT);
            action(FORM_APPLY,L"应用到预览",L+137,454,RW-137,TRUE);
        }
        action(FORM_BACK,L"返回",L,454,125,FALSE);
    }
    if(error) label(error,L,404,RW,30,12,0,0,0xffad3938);
}
void editor_command(int id) {
    if(selected<0) return;
    error=NULL;
    if(id==FORM_SAVE || id==FORM_TEST) {
        error=save(id==FORM_TEST);
        if(!error && id==FORM_SAVE) close_editor();
        return;
    }
    if(id==FORM_BACK && page==DETAILS) {close_editor();return;}
    if(id==FORM_BACK) page=DETAILS;
    if(id==FORM_ACT) page=CHOOSE_ACTION;
    if(id>=FORM_ACTION && id<FORM_ACTION+9) {
        if(id==FORM_ACTION+8) open_script();
        else {draft.action=id-FORM_ACTION;page=DETAILS;}
    }
    if(id==FORM_SCRIPT) open_script();
    if(id==FORM_APPLY) {
        WireScript next={0};
        if(!get_script(&next)) {error=L"请检查剧本格式、动作、步数或时长。";return;}
        draft.script=next;
        exchange(SCRIPT_PREVIEW,1,&draft.script,sizeof(draft.script));
        draft.action=8;page=DETAILS;
    }
    if(id==FORM_ENABLED) draft.enabled=!draft.enabled;
    if(id==FORM_STICKY) draft.sticky=!draft.sticky;
    if(id>=FORM_CYCLE && id<FORM_CYCLE+3) draft.cycle=id-FORM_CYCLE;
    if(id>=FORM_DAY && id<FORM_DAY+7) draft.days^=1<<(id-FORM_DAY);
    if(id>=FORM_INPUT && id<FORM_END) {
        int field=id-FORM_INPUT;
        if(field<(int)ARRAYSIZE(fields) && fields[field]) SetFocus(fields[field]);
        return;
    }
    sync();
    if(page==EDIT_SCRIPT) SetFocus(item(SCRIPT));
}
