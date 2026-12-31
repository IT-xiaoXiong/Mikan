#define UNICODE
#define _UNICODE
#include <winsock2.h>
#include <windows.h>
#include <stdio.h>
#include <shlwapi.h>
#include <wchar.h>
#include "agent.h"
#include "agenda.h"
#include "studio.h"
#include "panel.h"
#include "companion.h"
#include "product.h"
#include "mcp_prompt.h"

enum { MAX_REQUEST=16384+4+65536, MAX_RESPONSE=4096 };
typedef struct {
    SOCKET fd;
    ULONGLONG deadline;
    int received, written, sending;
    char response[MAX_RESPONSE];
    char request[MAX_REQUEST+1];
} Client;
static Client *clients[16];
static SOCKET listener=INVALID_SOCKET;
static HWND owner;
static WORD port;
static BOOL started,links,page;
static char token[65];
static const wchar_t *feedback;
static const wchar_t *enabledKey=L"EnableAgent", *linksKey=L"EnableLinks";
BOOL agent_enabled(void) {return port!=0;}
BOOL agent_page(void) {return page;}
static int jobsPage=-1;
BOOL agent_tracking(void) {return page && jobsPage>=0;}

// Keep Agent preferences separate from the versioned cat profile.
static const wchar_t *workmateKey=L"WorkmateMode";
static int workmates=-1;
int agent_workmates(void) {
    if(workmates<0) {
        int mode=0;
        workmates=load_data(workmateKey,&mode,sizeof(mode)) && mode>=0 && mode<=2 ? mode : 0;
    }
    return workmates;
}

static void drop(Client **slot) {
    if(!*slot) return;
    closesocket((*slot)->fd);
    SecureZeroMemory(*slot,sizeof(Client));
    free(*slot);
    *slot=NULL;
}

static int dispatch(int op,const char *data,DWORD bytes,BOOL onBar,char *result,int capacity) {
    if(op==HEALTH_ROUTE) {
        const char *modes[]={"desktopOnly","both","topOnly"};
        snprintf(result,capacity,"{\"ok\":true,\"online\":true,\"mode\":\"%s\",\"onTop\":%s,\"version\":\"%s\"}",
                 modes[prefs.scope],onBar?"true":"false",MIKAN_VERSION);
        return 200;
    }
    if(op==CAT_DRAFT) {
        WireCat draft;
        if(!cat_import(data,bytes,&draft) || !cat_valid(&draft)) return 400;
        // A background request cannot commit a recipe or replace an open draft.
        if(studio_open() || editor_page()>=0 || (panel && !IsWindowEnabled(panel))) return 409;
        panel_studio(&draft);
        if(!studio_open()) return 503;
    } else if(op==NOTE_SCRIPT) {
        WireScript script;
        if(!codec_script(data,bytes,&script) || !exchange(op,0,&script,sizeof(script))) return 400;
    } else {
        WireNote note;
        if(!parse_note(data,bytes,op,&note,wall_time())) return 400;
        if(note.id[0] && op!=NOTE_DISMISS) return codec_response(&note,result,capacity)?200:400;
    }
    strcpy(result,"{\"ok\":true}");
    return 200;
}
BOOL agent_link(const wchar_t *link,int count) {
    if(!port || !links || count<=0 || count>32767) return FALSE;
    char *src=malloc(WIRE_BYTES),*json=malloc(WIRE_BYTES);
    int n=src && json?WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,link,count,src,WIRE_BYTES,NULL,NULL):0;
    uint32_t bytes=WIRE_BYTES;
    int op=n?local_link(src,n,json,&bytes):0;
    char response[MAX_RESPONSE];
    BOOL ok=op && dispatch(op,json,bytes,FALSE,response,sizeof(response))==200;
    free(src);free(json);
    if(!ok) {feedback=L"无法识别链接或工坊已有草稿。";settings_refresh();}
    return ok;
}

static void flush(Client **slot) {
    Client *c=*slot;
    while(c->written<c->sending) {
        int n=send(c->fd,c->response+c->written,c->sending-c->written,0);
        if(n<=0) {
            if(n==SOCKET_ERROR && WSAGetLastError()==WSAEWOULDBLOCK) return;
            break;
        }
        c->written+=n;
    }
    drop(slot);
}

static void receive(Client **slot,BOOL onBar) {
    Client *c=*slot;
    if(c->sending) return;
    int n=recv(c->fd,c->request+c->received,MAX_REQUEST+1-c->received,0);
    if(n<=0) {
        if(!n || WSAGetLastError()!=WSAEWOULDBLOCK) drop(slot);
        return;
    }
    c->received+=n;
    uint32_t offset=0;
    int op=local_request(c->request,c->received,token,&offset);
    if(!op && c->received<=MAX_REQUEST) return;
    char json[MAX_RESPONSE-220];
    int code=op>0?dispatch(op,c->request+offset,c->received-offset,onBar,json,sizeof(json)):op?-op:413;
    if(code!=200) snprintf(json,sizeof(json),"{\"ok\":false,\"error\":\"HTTP %d\"}",code);
    c->sending=snprintf(c->response,sizeof(c->response),
        "HTTP/1.1 %d %s\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s",
        code,code==200?"OK":"Error",(int)strlen(json),json);
    if(c->sending<=0 || c->sending>=(int)sizeof(c->response)) {drop(slot);return;}
    flush(slot);
}

static void accept_one(void) {
    struct sockaddr_in peer={0};
    int length=sizeof(peer);
    SOCKET fd=accept(listener,(struct sockaddr*)&peer,&length);
    if(fd==INVALID_SOCKET) return;
    if(peer.sin_addr.s_addr==htonl(INADDR_LOOPBACK)) {
        for(unsigned i=0;i<ARRAYSIZE(clients);i++) if(!clients[i]) {
            if(WSAAsyncSelect(fd,owner,AGENT_EVENT,FD_READ|FD_CLOSE|FD_WRITE)==SOCKET_ERROR) break;
            Client *c=calloc(1,sizeof(*c));
            if(!c) break;
            c->fd=fd;c->deadline=GetTickCount64()+5000;
            clients[i]=c;
            return;
        }
    }
    closesocket(fd);
}

BOOL agent_handle(UINT msg,WPARAM wp,LPARAM lp,BOOL onBar) {
    if(!port) return FALSE;
    if(msg==WM_COPYDATA) {
        const COPYDATASTRUCT *d=(const COPYDATASTRUCT*)lp;
        if(!links || !d || d->dwData!=LINK_MESSAGE || !d->lpData || d->cbData%2 ||
           d->cbData<2 || d->cbData>65534) return FALSE;
        return agent_link(d->lpData,d->cbData/sizeof(wchar_t));
    }
    if(msg==WM_TIMER && wp==AGENT_CLEANUP) {
        ULONGLONG now=GetTickCount64();
        for(unsigned i=0;i<ARRAYSIZE(clients);++i)
            if(clients[i] && clients[i]->deadline<=now) drop(&clients[i]);
        return TRUE;
    }
    if(msg!=AGENT_EVENT) return FALSE;
    SOCKET fd=(SOCKET)wp;
    int event=WSAGETSELECTEVENT(lp);
    if(fd==listener) {
        if(event==FD_ACCEPT && !WSAGETSELECTERROR(lp)) accept_one();
        return TRUE;
    }
    for(unsigned i=0;i<ARRAYSIZE(clients);++i) if(clients[i] && clients[i]->fd==fd) {
        if(WSAGETSELECTERROR(lp) || event==FD_CLOSE) drop(&clients[i]);
        else if(event==FD_READ) receive(&clients[i],onBar);
        else if(event==FD_WRITE && clients[i]->sending) flush(&clients[i]);
        break;
    }
    return TRUE;
}
void agent_stop(void) {
    if(!started) return;
    for(unsigned i=0;i<ARRAYSIZE(clients);i++) drop(&clients[i]);
    if(listener!=INVALID_SOCKET) closesocket(listener);
    listener=INVALID_SOCKET;
    KillTimer(owner,AGENT_CLEANUP);
    WSACleanup();started=FALSE;
    port=0;
    SecureZeroMemory(token,sizeof(token));
    agent_forget();
}
static BOOL bind_port(WORD number) {
    struct sockaddr_in addr={0};
    addr.sin_family=AF_INET;addr.sin_port=htons(number);
    addr.sin_addr.s_addr=htonl(INADDR_LOOPBACK);
    return bind(listener,(struct sockaddr*)&addr,sizeof(addr))==0;
}
static BOOL listen_local(void) {
    WSADATA wsa;
    if(started) return agent_enabled();
    if(WSAStartup(MAKEWORD(2,2),&wsa)) return FALSE;
    started=TRUE;
    listener=socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);
    struct sockaddr_in assigned={0};
    int length=sizeof(assigned);
    BOOL exclusive=TRUE;
    if(listener==INVALID_SOCKET ||
       setsockopt(listener,SOL_SOCKET,SO_EXCLUSIVEADDRUSE,(char*)&exclusive,sizeof(exclusive)) ||
       ((panel_qa || !bind_port(48291)) && !bind_port(0)) ||
       listen(listener,8) || getsockname(listener,(struct sockaddr*)&assigned,&length) ||
       WSAAsyncSelect(listener,owner,AGENT_EVENT,FD_ACCEPT) ||
       !SetTimer(owner,AGENT_CLEANUP,1000,NULL) ||
       !agent_discover(ntohs(assigned.sin_port),FALSE,token)) {
        agent_stop();
        return FALSE;
    }
    port=ntohs(assigned.sin_port);
    return TRUE;
}
void agent_start(HWND window) {
    owner=window;
    BOOL enabled=FALSE;
    load_data(enabledKey,&enabled,sizeof(enabled));
    if(enabled==TRUE && listen_local()) {
        load_data(linksKey,&links,sizeof(links));
        links=links==TRUE && agent_urls(TRUE);
    }
}

static void paint_jobs(void) {
    const wchar_t *states[]={L"空闲",L"思考中",L"工作中",L"等待审批",L"出错",L"已完成"};
    WireTeam team={0};
    pet_exchange(NOTE_TEAM,jobsPage,wall_time(),NULL,0,&team,sizeof(team));
    jobsPage=team.page;
    label(L"当前任务",L,94,RW,32,16,1,0,ink);
    if(!team.total) label(L"暂无进行中的任务",L,150,RW,32,13,0,0,muted);
    for(int i=0;i<JOBS_PER_PAGE && team.page*JOBS_PER_PAGE+i<team.total;i++) {
        WireJob *job=&team.jobs[i];
        int y=134+i*43;
        raw_label((wchar_t*)job->label,L,y,RW-104,34,13,1,0,ink);
        if((unsigned)job->state<ARRAYSIZE(states))
            label(states[job->state],L+RW-102,y,102,34,12,0,1,job->state==3?accent:muted);
    }
    action(LINK_PAGE,L"返回",L,414,106,FALSE);
    if(team.page>0) action(LINK_PREV,L"上一页",L+120,414,110,FALSE);
    if((team.page+1)*JOBS_PER_PAGE<team.total) action(LINK_NEXT,L"下一页",L+240,414,110,FALSE);
}

void agent_paint(void) {
    if(agent_tracking()) {paint_jobs();return;}
    desk_toggle(LINK_SWITCH,L"启用本机 Agent 协同",94,agent_enabled());
    label(agent_enabled()?L"已就绪":L"未开启",L+207,94,88,32,13,1,1,port?accent:muted);
    const wchar_t *modes[]={L"纯净",L"搭档",L"热闹"};
    const wchar_t *hints[]={L"只有小猫、科技眼镜和光屏。",L"搭档偶尔探头，多位搭档工作时一起出现。",
                            L"工作时四位搭档一起传递光点。"};
    int mode=agent_workmates();
    label(L"AI 搭档",L,140,86,32,13,1,0,ink);
    segmented(modes,LINK_CLEAN,3,mode,L+88,140,RW-88,32,13);
    label(hints[mode],L,175,RW,24,12,0,0,muted);
    action(LINK_PROMPT,L"复制 MCP 接入提示词",L,212,RW,TRUE);
    action(LINK_JSON,L"复制 MCP JSON",L,260,170,FALSE);
    action(LINK_TEST,L"发送测试消息",L+180,260,170,FALSE);
    label(L"打开开关后，复制接入提示词发给你的 Agent。",L,310,RW,24,13,0,0,muted);
    label(L"Claude、Codex、Cursor、Antigravity 等都可以。",L,335,RW,24,13,0,0,muted);
    if(feedback) label(feedback,L,366,RW,33,12,0,0,accent);
    action(LINK_BACK,L"日程提醒",L,414,170,FALSE);
    action(LINK_JOBS,L"当前任务",L+180,414,170,FALSE);
}

// The preview keeps the original text alive until the modal dialog closes.
// Dialog units scale the controls with the system font and display DPI.
enum { COPY_HINT=10, COPY_TEXT, AUTO_COPY_LIMIT=2048 };
typedef struct {const wchar_t *title,*text;} CopyPreview;
static INT_PTR CALLBACK preview_proc(HWND dialog,UINT msg,WPARAM wp,LPARAM lp) {
    if(msg==WM_INITDIALOG) {
        const CopyPreview *info=(const CopyPreview*)lp;
        SetWindowLongPtrW(dialog,DWLP_USER,lp);
        SetWindowTextW(dialog,info->title);
        HWND text=dialog_item(dialog,COPY_TEXT,L"EDIT",info->text,
            WS_TABSTOP|ES_MULTILINE|ES_READONLY|ES_AUTOVSCROLL|WS_VSCROLL,10,25,300,148);
        if(!text || !dialog_item(dialog,COPY_HINT,L"STATIC",tr(L"可选择文字手动复制，或点击「复制全部」。"),0,10,9,300,14) ||
           !dialog_item(dialog,IDOK,L"BUTTON",tr(L"复制全部"),WS_TABSTOP|BS_DEFPUSHBUTTON,168,181,68,18) ||
           !dialog_item(dialog,IDCANCEL,L"BUTTON",tr(L"关闭预览"),WS_TABSTOP,242,181,68,18)) {
            EndDialog(dialog,-1);
            return TRUE;
        }
        SendMessageW(dialog,DM_SETDEFID,IDOK,0);
        SetFocus(text);
        SendMessageW(text,EM_SETSEL,0,-1);
        return FALSE;
    }
    if(msg==WM_COMMAND && LOWORD(wp)==IDOK) {
        const CopyPreview *info=(const CopyPreview*)GetWindowLongPtrW(dialog,DWLP_USER);
        if(copy_user_text(dialog,info->text)) EndDialog(dialog,IDOK);
        else SetDlgItemTextW(dialog,COPY_HINT,tr(L"暂时无法访问剪贴板。"));
        return TRUE;
    }
    if(msg==WM_CLOSE || (msg==WM_COMMAND && LOWORD(wp)==IDCANCEL)) {
        EndDialog(dialog,IDCANCEL);
        return TRUE;
    }
    return FALSE;
}

static INT_PTR copy_or_preview(const wchar_t *title,const wchar_t *text) {
    if(wcslen(text)<AUTO_COPY_LIMIT && copy_user_text(panel,text)) return IDOK;
    _Alignas(DWORD) static const TextDialog layout={
        .dialog={.style=WS_POPUP|WS_CAPTION|WS_SYSMENU|DS_MODALFRAME|DS_CENTER|DS_SETFONT,.cx=320,.cy=209},
        .points=9,.font=L"Segoe UI"
    };
    CopyPreview info={tr(title),text};
    return DialogBoxIndirectParamW(GetModuleHandleW(NULL),&layout.dialog,panel,preview_proc,(LPARAM)&info);
}

static INT_PTR copy_info(int id) {
    wchar_t path[MAX_PATH],json[1024];
    DWORD n=GetModuleFileNameW(NULL,path,ARRAYSIZE(path));
    if(!n || n>=ARRAYSIZE(path) || !PathRemoveFileSpecW(path) || !PathAppendW(path,L"mikan_mcp.py") ||
       !PathFileExistsW(path) || !local_config(path,json,ARRAYSIZE(json))) return -1;
    if(id==LINK_JSON) return copy_or_preview(L"复制 MCP JSON",json);

    // Insert JSON literally and normalize line endings for the Win32 edit control.
    const wchar_t *format=mcpPrompts[in_english()?1:0],*slot=wcsstr(format,L"%ls");
    if(!slot) return -1;
    size_t count=wcslen(json);
    wchar_t *text=malloc((2*wcslen(format)+count+1)*sizeof(*text));
    if(!text) return -1;
    wchar_t *out=text;
    for(const wchar_t *p=format;*p;p++) {
        if(p==slot) {wmemcpy(out,json,count);out+=count;p+=2;continue;}
        if(*p==L'\n' && (p==format || p[-1]!=L'\r')) *out++=L'\r';
        *out++=*p;
    }
    *out=0;
    INT_PTR result=copy_or_preview(L"复制 MCP 接入提示词",text);
    free(text);
    return result;
}

void agent_command(int id) {
    feedback=NULL;
    if(id==LINK_PAGE || id==LINK_BACK) {jobsPage=-1;page=id==LINK_PAGE;return;}
    if(id==LINK_JOBS) {jobsPage=0;return;}
    if(id==LINK_PREV && jobsPage>0) {jobsPage--;return;}
    if(id==LINK_NEXT && jobsPage>=0) {jobsPage++;return;}
    if(id>=LINK_CLEAN && id<=LINK_PARTY) {
        workmates=id-LINK_CLEAN;
        if(!save_data(workmateKey,&workmates,sizeof(workmates))) feedback=L"无法保存搭档偏好。";
        settings_changed();
        return;
    }
    if(id==LINK_SWITCH) {
        if(port) {
            if(links) agent_urls(FALSE);
            links=FALSE;
            save_data(linksKey,&links,sizeof(links));
            agent_stop();
        } else if(!listen_local()) feedback=L"无法开启本机协同，请检查网络与配置目录权限。";
        BOOL active=agent_enabled();
        if(!save_data(enabledKey,&active,sizeof(active))) feedback=L"无法保存协同开关。";
    } else if(id==LINK_JSON || id==LINK_PROMPT) {
        INT_PTR result=copy_info(id);
        if(result==IDOK) feedback=L"已复制到剪贴板。";
        else if(result!=IDCANCEL) feedback=L"复制失败，请检查安装目录和剪贴板。";
    }
}
