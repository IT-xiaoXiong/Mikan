#define UNICODE
#define _UNICODE
#include <winsock2.h>
#include <windows.h>
#include <stdio.h>
#include <shlwapi.h>
#include <strsafe.h>
#include "agent.h"
#include "agenda.h"
#include "studio.h"
#include "panel.h"
#include "companion.h"
#include "product.h"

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

static BOOL help;
void agent_paint(void) {
    if(help) {
        heading(L"接入指引",L"Python 3.10+",91);
        label(L"按需复制命令，在 PowerShell 中运行。",L,125,RW,24,13,0,0,muted);
        label(L"先用 --dry-run 预览，再决定是否配置。",L,149,RW,24,13,0,0,muted);
        action(LINK_SETUP,L"复制配置命令",L,185,RW,FALSE);
        action(LINK_JSON,L"复制 MCP 配置 JSON",L,236,170,FALSE);
        action(LINK_TOML,L"复制 Codex TOML",L+180,236,170,FALSE);
        action(LINK_SAMPLE,L"复制 mikan:// 示例",L,287,170,FALSE);
        action(LINK_PROMPT,L"复制协作提示词",L+180,287,170,FALSE);
        label(L"审批需回原会话。收起气泡不会同意请求。",L,334,RW,28,12,0,0,muted);
        action(LINK_HELP,L"返回",L,414,RW,FALSE);
    } else {
        desk_toggle(LINK_SWITCH,L"启用本机 Agent 协同",94,port!=0);
        wchar_t endpoint[64];
        if(port) swprintf(endpoint,64,L"127.0.0.1:%u",(unsigned)port);
        else wcscpy(endpoint,L"127.0.0.1");
        raw_label(endpoint,L,129,RW,24,14,1,0,port?accent:muted);
        label(L"允许本机助手发送提醒、动作和捏猫草稿。",L,158,RW,24,13,0,0,muted);
        label(L"HTTP 请求需要 Token，请勿分享给他人。",L,182,RW,24,13,0,0,muted);
        if(port) {
            action(LINK_COPY,L"复制 Token",L,218,169,FALSE);
            action(LINK_ROTATE,L"重置 Token",L+178,218,172,FALSE);
            desk_toggle(LINK_URL,L"允许 mikan:// 链接",270,links);
            label(L"链接无需 Token。仅支持通知、状态和配方草稿。",L,305,RW,23,12,0,0,muted);
        }
        action(LINK_BACK,L"日程提醒",L,414,166,FALSE);
        action(LINK_HELP,L"接入指引",L+176,414,174,TRUE);
    }
    if(feedback) label(feedback,L,366,RW,33,12,0,0,accent);
}
static BOOL copy_info(int id) {
    if(id==LINK_COPY) {
        if(!port) return FALSE;
        wchar_t text[65];
        for(int i=0;i<=64;i++) text[i]=(wchar_t)token[i];
        BOOL ok=copy_user_text(panel,text);
        SecureZeroMemory(text,sizeof(text));
        return ok;
    }
    if(id==LINK_SAMPLE)
        return copy_user_text(panel,L"mikan://notify?title=Mikan&text=Hello&action=water");
    if(id==LINK_PROMPT)
        return copy_user_text(panel,tr(L"长任务开始、等待我审批和完成时，请用蜜柑告诉我。请勿发送密码或私密内容，审批由我在原会话完成。"));
    wchar_t path[MAX_PATH],text[2048];
    DWORD n=GetModuleFileNameW(NULL,path,ARRAYSIZE(path));
    if(!n || n>=ARRAYSIZE(path) || !PathRemoveFileSpecW(path) || !PathAppendW(path,L"mikan_mcp.py")) return FALSE;
    if(id==LINK_SETUP) {
        if(wcschr(path,L'\'')) return FALSE;
        if(FAILED(StringCchPrintfW(text,ARRAYSIZE(text),L"python '%ls' --setup",path))) return FALSE;
    } else if(!local_config(path,id==LINK_TOML,text,ARRAYSIZE(text))) return FALSE;
    return copy_user_text(panel,text);
}
void agent_command(int id) {
    feedback=NULL;
    if(id==LINK_PAGE || id==LINK_BACK) {page=id==LINK_PAGE;help=FALSE;return;}
    if(id==LINK_HELP) {help=!help;return;}
    if(id==LINK_SWITCH) {
        if(port) {
            if(links) agent_urls(FALSE);
            links=FALSE;
            save_data(linksKey,&links,sizeof(links));
            agent_stop();
        } else if(!listen_local()) feedback=L"无法开启本机协同，请检查网络与配置目录权限。";
        BOOL active=agent_enabled();
        if(!save_data(enabledKey,&active,sizeof(active))) feedback=L"无法保存协同开关。";
    } else if(id==LINK_URL && port) {
        if(agent_urls(!links)) {
            links=!links;
            if(!save_data(linksKey,&links,sizeof(links))) feedback=L"无法保存协同开关。";
        } else feedback=L"无法更改链接设置，请检查现有的默认程序。";
    } else if(id==LINK_ROTATE && port) {
        if(!panel_qa && MessageBoxW(panel,tr(L"重置后旧 Token 将失效，继续吗？"),L"Mikan",
                                    MB_YESNO|MB_DEFBUTTON2|MB_ICONQUESTION)!=IDYES) return;
        feedback=agent_discover(port,TRUE,token)?L"已重置 Token，旧凭据已失效。":L"重置失败，请检查本机配置目录权限。";
    } else feedback=copy_info(id)?L"已复制到剪贴板。":L"复制失败，请检查安装目录和剪贴板。";
}
