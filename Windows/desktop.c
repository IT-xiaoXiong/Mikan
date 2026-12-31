#define UNICODE
#define _UNICODE
#include "renderer.h"
#include "settings.h"
#include "typing_focus.h"
#include "studio.h"
#include "companion.h"
#include "bubble.h"
#include "agenda.h"
#include "agent.h"
#include "office.h"
#include "wasm-rt-impl.h"
#include "wasm-rt-exceptions.h"
#include <shellapi.h>
#include <shellscalingapi.h>
#include <dwmapi.h>
#include <math.h>
#include <stdio.h>

enum {
    TRAY = WM_APP+1, PAUSE = 101, COME, QUIT, ASK, INK, ROLLS, SHAKE, PLAY, TYPE,
    MODE = 120, COAT = 200, SIZE_MENU = 300, DEMO = 400, TOY = 500, SCOPE_MENU = 600, BAR_GAME = 610, HELP_CATS = 750, LURE_SELECT = 760, TOGETHER = 770, CUSTOM_MENU = 800,
    GUEST_CODE = 848, SEND_HOME = 849, GUEST_COAT = 850, GUEST_CUSTOM = 880
};
static const wchar_t title[] = L"蜜柑 · Mikan for Windows";
static const wchar_t *windowClass = L"Mikan.Windows.Prototype";
static const wchar_t *activities[] = {L"敲键盘", L"洗脸", L"揣手", L"蹭蹭", L"扑星星", L"炸毛 · 老吴"};
static const wchar_t *company[] = {L"黏人", L"自由", L"安静"};
#include "actions.h"
static const wchar_t *ranges[]={L"只在桌面",L"两边都去",L"只在任务栏"};
_Static_assert(BAR_GAME+ARRAYSIZE(shelfGames)<=HELP_CATS, "Taskbar command IDs overlap");
static const int sizes[] = {64, 86, 112, 144};
static const int vkeys[] = {VK_LBUTTON, VK_RBUTTON, VK_MBUTTON};
static const UINT buttons[] = {RI_MOUSE_LEFT_BUTTON_DOWN, RI_MOUSE_RIGHT_BUTTON_DOWN,
                               RI_MOUSE_MIDDLE_BUTTON_DOWN};

static HWND window;
static HWND guestWindow;
static HWND guestPrompt;
static UINT guestChoice;
static uint32_t guestLocalID;
_Static_assert(CUSTOM_MENU+CAT_LIMIT<=GUEST_CODE && GUEST_COAT+CAT_COUNT<=GUEST_CUSTOM,"Guest commands overlap");
static HWND beforeMenu;
static NOTIFYICONDATAW tray;
static UINT taskbarCreated;
static HINSTANCE module;
static BOOL qa, paused, inMenu, independent, invited, added, onBar, pressed[3];
static BOOL manualPause, automaticPause, quitting;
static int qaFrames, qaSide;
static int demo, currentRole, rate = 60, displayHz=60;
static double shelfDue, cursorDue, windowDue, frequency, previous, due, demoStart, lastMouse;
static DWORD lastInput;
static HMONITOR monitor, destinationMonitor;
static BOOL delivered;
static float entryU,entryV;
static RECT area;
static POINT pointer;
static float scale = 1;
float topSpeed;

static double now(void) {
    LARGE_INTEGER counter;
    QueryPerformanceCounter(&counter);
    return counter.QuadPart / frequency;
}

static void at(int event, int value, POINT pt) {
    pet_event(event, value, (pt.x-area.left)/scale, (area.bottom-pt.y)/scale);
}

static void release_buttons(void) {
    for (int i = 0; i < 3; ++i) {
        if (pressed[i]) at(BUTTON_UP, i, pointer);
        pressed[i] = FALSE;
    }
}

static void button(int i, BOOL down) {
    if (pressed[i] == down || (down && bubble_hit(pointer))) return;
    pressed[i] = down;
    at(down ? BUTTON_DOWN : BUTTON_UP, i, pointer);
    lastMouse = now();
    if (rate < 60) due = 0;
}

static void raw_mouse(HRAWINPUT input) {
    RAWINPUT data;
    UINT n = sizeof(data);
    if (GetRawInputData(input, RID_INPUT, &data, &n, sizeof(RAWINPUTHEADER)) != sizeof(data)
        || data.header.dwType != RIM_TYPEMOUSE) return;
    USHORT flags = data.data.mouse.usButtonFlags;
    lastMouse = now();
    if (rate < 60 && lastMouse-previous >= 1./60.) due = 0;
    if (!flags || !monitor || demo) return;
    GetCursorPos(&pointer);
    for (int i = 0; i < 3; ++i) {
        if (flags & buttons[i]) button(i, TRUE);
        if (flags & (buttons[i] << 1)) button(i, FALSE);
    }
    if (flags & (RI_MOUSE_WHEEL | RI_MOUSE_HWHEEL))
        at((flags & RI_MOUSE_HWHEEL) ? HORIZONTAL_WHEEL : WHEEL,
           (SHORT)data.data.mouse.usButtonData, pointer);
}

static BOOL focused_editor(HWND front, RECT *r) {
    GUITHREADINFO g = {.cbSize=sizeof(g)};
    if (!GetGUIThreadInfo(0,&g)) return FALSE;
    LONG_PTR style = edit_style(front,g.hwndFocus);
    return style && !(style & (ES_PASSWORD|ES_READONLY)) && GetWindowRect(g.hwndFocus,r);
}

// Default bubbles only need a timestamp. A pending focus check carries
// no key. Only a visible toy keyboard can ask for one current paw target.
static HWND letterEditor;
static const wchar_t *letterHint;
static struct {
    unsigned ticket;
    double expires;
    BOOL beat;
} probe;
const wchar_t *typing_hint(void) {
    return letterHint ? letterHint : L"小键盘展开后试按字母。";
}
static void reset_letters(void) {
    probe.ticket=0;
    if (letterEditor) pet_event(HIDE_LETTERS,0,0,0);
    letterEditor=NULL;
}

// Desktop icon view only, never a rename box or a shell dialog.
static BOOL shell_surface(HWND front, HWND focus) {
    HWND shell=GetShellWindow();
    DWORD shellPid=0, pid=0;
    wchar_t name[32];
    if (!shell || !GetWindowThreadProcessId(shell,&shellPid) ||
        !GetWindowThreadProcessId(front,&pid) || pid!=shellPid ||
        !GetClassNameW(front,name,ARRAYSIZE(name)) ||
        (front!=shell && lstrcmpiW(name,L"WorkerW"))) return FALSE;
    HWND view=FindWindowExW(front,NULL,L"SHELLDLL_DefView",NULL);
    return view && (focus==view || focus==FindWindowExW(view,NULL,L"SysListView32",NULL));
}

static int held_cap(void) {
    if ((GetAsyncKeyState(VK_CONTROL)|GetAsyncKeyState(VK_MENU)|
         GetAsyncKeyState(VK_LWIN)|GetAsyncKeyState(VK_RWIN))&0x8000) return 0;
    static const int extra[]={VK_SPACE,VK_RETURN,VK_BACK,VK_DELETE,VK_TAB,VK_LEFT,VK_RIGHT,VK_UP,VK_DOWN,
        VK_OEM_MINUS,VK_OEM_PLUS,VK_OEM_1,VK_OEM_2,VK_OEM_3,VK_OEM_4,VK_OEM_5,VK_OEM_6,VK_OEM_7,
        VK_OEM_COMMA,VK_OEM_PERIOD};
    int cap=0;
    for (unsigned i=0;i<36+ARRAYSIZE(extra);i++) {
        int vk=i<26 ? 'A'+(int)i : i<36 ? '0'+(int)i-26 : extra[i-36];
        if (!(GetAsyncKeyState(vk)&0x8000)) continue;
        if (cap) return 0;
        cap=toy_key(vk);
    }
    return cap && (GetAsyncKeyState(VK_SHIFT)&0x8000) ? cap|256 : cap;
}

static void typing(double t) {
    static double nextFocus;
    static BOOL covered;
    static HWND active;
    LASTINPUTINFO info = {.cbSize=sizeof(info)};
    if (!GetLastInputInfo(&info)) { reset_letters(); return; }
    BOOL changed = lastInput != info.dwTime;
    lastInput = info.dwTime;
    BOOL enabled = allows_typing(&prefs);
    BOOL live = enabled && prefs.letters && !prefs.hideBubbles && pet_wants_keys();
    if (!changed && t<nextFocus && enabled && !letterEditor && !live && !probe.ticket) return;
    BOOL refresh=t>=nextFocus;
    if (refresh) nextFocus=t+.18;
    GUITHREADINFO g = {.cbSize=sizeof(g)};
    HWND front = GetForegroundWindow();
    BOOL focused = enabled && front && GetGUIThreadInfo(0,&g);
    LONG_PTR style=focused ? edit_style(front,g.hwndFocus) : 0;
    BOOL password=(style&ES_PASSWORD)!=0;
    BOOL tap=changed && enabled && t-lastMouse >= .15 && !pressed[0] && !pressed[1] && !pressed[2];
    DWORD pid=0;
    BOOL external=focused && g.hwndFocus && g.hwndActive==front && !(g.flags & ~GUI_CARETBLINKING) &&
        GetWindowThreadProcessId(g.hwndFocus,&pid) && pid!=GetCurrentProcessId() &&
        GetAncestor(g.hwndFocus,GA_ROOT)==front && IsWindowVisible(g.hwndFocus);
    BOOL desktop=live && external && !prefs.strictTyping && !style && shell_surface(front,g.hwndFocus);
    BOOL native=letter_field(style,prefs.strictTyping);
    // A web view can have one HWND for the entire page. Require a fresh
    // IsPassword decision for each beat, even if the HWND did not change.
    BOOL web=external && !style && !desktop && !onBar && (live || covered || probe.ticket ||
                                                        (tap && prefs.letters));
    HWND target=external && ((live && (native || desktop)) || web) ? g.hwndFocus : NULL;
    BOOL stable=target && target==letterEditor && active==front;
    if (target!=letterEditor || active!=front) {
        reset_letters();
        active=front;
        letterEditor=target;
    }
    BOOL approved=live && stable && (native || desktop);
    if (web) {
        password=covered && stable;
        BOOL deferBeat=tap && live && !prefs.strictTyping;
        if (tap || (!probe.ticket && (refresh || !stable))) {
            probe.ticket=focus_request(pid);
            probe.expires=t+.10;
            probe.beat=deferBeat;
            if (probe.ticket && deferBeat) tap=FALSE;
        }
        FieldKind kind=FIELD_UNKNOWN;
        if (probe.ticket && (t>=probe.expires || focus_reply(probe.ticket,&kind))) {
            probe.ticket=0;
            password=kind==FIELD_PASSWORD || (password && kind==FIELD_UNKNOWN);
            approved=live && !prefs.strictTyping && kind==FIELD_ORDINARY;
            if (!approved) pet_event(HIDE_LETTERS,0,0,0);
            if (probe.beat && live && !changed && t-lastMouse>=.15) tap=TRUE;
        }
    } else probe.ticket=0;
    if (covered != password) {
        covered = password;
        pet_event(PROTECT_INPUT,covered,0,0);
    }
    if (password) letterHint=L"检测到密码框，已捂眼。";
    if (!tap || password || pressed[0] || pressed[1] || pressed[2]) return;
    POINT point = pointer;
    if (focused && g.hwndCaret) {
        POINT caret = {g.rcCaret.left, g.rcCaret.bottom};
        if (ClientToScreen(g.hwndCaret, &caret) && PtInRect(&area, caret)) point = caret;
    }
    int cap=0;
    if (approved && (DWORD)(GetTickCount()-info.dwTime)<=100) {
        cap=held_cap();
        GUITHREADINFO after={.cbSize=sizeof(after)};
        if (GetForegroundWindow()!=front || !GetGUIThreadInfo(0,&after) ||
            after.hwndFocus!=target || after.hwndActive!=front || (after.flags & ~GUI_CARETBLINKING) ||
            edit_style(front,target)!=style || (desktop && !shell_surface(front,target))) {
            reset_letters();
            return;
        }
    }
    if (live) letterHint=cap ? L"上次检测 · 已识别按键" : approved ?
        L"上次检测 · 未确认单个按键，仅跟随节奏" : L"上次检测 · 未确认输入区域，仅跟随节奏";
    at(KEY_BEAT,cap,point);
}

// Compare public cursor handles only. Applications with custom shapes fall
// back to an ordinary arrow. Never query a window title or take a screenshot.
static int cursor_role(void) {
    CURSORINFO info = {.cbSize=sizeof(info)};
    if (!GetCursorInfo(&info) || !(info.flags & CURSOR_SHOWING)) return 0;
    const LPCWSTR shapes[] = {IDC_IBEAM,IDC_HAND,IDC_CROSS,IDC_SIZEWE,IDC_SIZENS,
                              IDC_SIZENESW,IDC_SIZENWSE,IDC_WAIT,IDC_APPSTARTING,IDC_NO,IDC_SIZEALL};
    const int roles[] = {1,2,3,3,3,3,3,4,4,5,6};
    if (info.hCursor == LoadCursorW(NULL,IDC_ARROW)) return 0;
    for (unsigned i=0; i<ARRAYSIZE(shapes); i++)
        if (info.hCursor == LoadCursorW(NULL,shapes[i])) return roles[i];
    return 0;
}

static void surface(int field, const RECT *r) {
    if (r) {
        at(LEDGE_START,field,(POINT){r->left,r->bottom});
        at(LEDGE_END,field,(POINT){r->right,r->top});
    } else pet_event(LEDGE_START,field,0,0);
}

static void hints(double t) {
    if (t>=cursorDue) {
        cursorDue=t+.1;
        currentRole=cursor_role();
        pet_event(CURSOR_ROLE,currentRole,0,0);
    }
    if (t<windowDue) return;
    if (!pet_needs_surface()) { windowDue=t+.24; return; }
    windowDue=t+.52;
    HWND front=GetForegroundWindow();
    // The notification menu temporarily makes our overlay the foreground
    // window. Use the previous application's frame while it is still visible.
    if (front==window && IsWindow(beforeMenu)) front=beforeMenu;
    DWORD pid=0;
    RECT r, field;
    BOOL valid=front && front!=window && GetWindowThreadProcessId(front,&pid) &&
               IsWindowVisible(front) && !IsIconic(front) && front!=GetShellWindow();
    BOOL top=valid && !IsZoomed(front) &&
        (SUCCEEDED(DwmGetWindowAttribute(front,DWMWA_EXTENDED_FRAME_BOUNDS,&r,sizeof(r))) ||
         GetWindowRect(front,&r)) && r.right-r.left>=220*scale && r.bottom-r.top>=110*scale;
    surface(0,top ? &r : NULL);
    BOOL canEdit=valid && pid!=GetCurrentProcessId() && allows_typing(&prefs) && focused_editor(front,&field);
    surface(1,canEdit ? &field : NULL);
}

static BOOL display(void) {
    HMONITOR next = MonitorFromPoint(pointer, MONITOR_DEFAULTTONEAREST);
    if (monitor && (independent || next==monitor)) {
        if (destinationMonitor) {
            destinationMonitor=NULL;
            delivered=FALSE;
            pet_event(SCREEN_MIN,0,0,0);
        }
        return TRUE;
    }
    if (monitor && destinationMonitor==next && !delivered) return TRUE;
    MONITORINFOEXW mi = {0};
    mi.cbSize=sizeof(mi);
    if (!next || !GetMonitorInfoW(next,(MONITORINFO*)&mi)) return FALSE;
    BOOL rebase=monitor && delivered && next==destinationMonitor;
    if (monitor && !rebase) {
        destinationMonitor=next;
        delivered=FALSE;
        at(SCREEN_MIN,0,(POINT){mi.rcMonitor.left,mi.rcMonitor.bottom});
        at(SCREEN_MAX,0,(POINT){mi.rcMonitor.right,mi.rcMonitor.top});
        return TRUE;
    }
    DEVMODEW mode={.dmSize=sizeof(mode)};
    displayHz=EnumDisplaySettingsW(mi.szDevice,ENUM_CURRENT_SETTINGS,&mode) ? (int)mode.dmDisplayFrequency : 60;
    UINT dx, dy;
    if (FAILED(GetDpiForMonitor(next, MDT_EFFECTIVE_DPI, &dx, &dy))) dx = 96;
    scale = dx/96.f;
    area = mi.rcMonitor;
    monitor = next;
    destinationMonitor=NULL;
    delivered=FALSE;
    windowDue = cursorDue = shelfDue = 0;
    lastMouse = now();
    if (rebase) pet_event(ENTER_SCREEN,0,entryU,entryV);
    else {
        release_buttons();
        at(PLACE,0,pointer);
    }
    return TRUE;
}

// Read only reserved monitor geometry. No window titles, screenshots or
// assumption that a second monitor has the primary monitor's taskbar.
static void shelf(double t) {
    if(t<shelfDue) return;
    shelfDue=t+0.55;
    MONITORINFO info={.cbSize=sizeof(info)};
    int edge=0, pixels=0;
    if (GetMonitorInfoW(monitor,&info)) {
        int bottom=area.bottom-info.rcWork.bottom, top=info.rcWork.top-area.top;
        if(bottom>=12*scale) {edge=1;pixels=bottom;}
        else if(top>=12*scale) {edge=2;pixels=top;}
    }
    HWND front=GetForegroundWindow();
    DWORD pid=0;
    RECT r;
    if(edge && front && front!=GetShellWindow() && !IsIconic(front) && !IsZoomed(front) &&
       GetWindowThreadProcessId(front,&pid) && pid!=GetCurrentProcessId() &&
       GetWindowRect(front,&r) && r.left<=area.left && r.top<=area.top &&
       r.right>=area.right && r.bottom>=area.bottom) edge=-edge;
    pet_event(TASKBAR,edge,0,pixels/scale);
}

static const wchar_t *guest_class(void) { return qa ? L"Mikan.Guest.QA" : L"Mikan.Guest"; }
static LRESULT CALLBACK guest_proc(HWND w,UINT message,WPARAM wp,LPARAM lp) {
    if(message==WM_NCHITTEST) return HTTRANSPARENT;
    if(message==WM_MOUSEACTIVATE) return MA_NOACTIVATE;
    return DefWindowProcW(w,message,wp,lp);
}
static void close_guest(void) {
    guestChoice=guestLocalID=0;
    if(guestWindow) { DestroyWindow(guestWindow); guestWindow=NULL; }
}
static void draw_guest(int side,BOOL hidden) {
    if(!guestChoice) return;
    const PetFrame *f=hidden ? NULL : pet_guest(side);
    if(!f) {
        if(!exchange(VISIT_ACTIVE,0,NULL,0)) close_guest();
        else if(guestWindow) ShowWindow(guestWindow,SW_HIDE);
        return;
    }
    int x=area.left+(int)lroundf(f->x*scale)-side/2;
    int y=area.bottom-(int)lroundf(f->y*scale)-side/2;
    // UpdateLayeredWindow copies the first cat's pixels before surface reuse.
    if(FAILED(render(f,side))) { if(guestWindow) ShowWindow(guestWindow,SW_HIDE); return; }
    if(!guestWindow) {
        if(!GetClassInfoW(module,guest_class(),&(WNDCLASSW){0})) {
            WNDCLASSW wc={.hInstance=module,.lpfnWndProc=guest_proc,.lpszClassName=guest_class()};
            if(!RegisterClassW(&wc)) return;
        }
        guestWindow=CreateWindowExW(WS_EX_TOOLWINDOW|WS_EX_LAYERED|WS_EX_NOACTIVATE|WS_EX_TRANSPARENT|WS_EX_TOPMOST,
            guest_class(),L"",WS_POPUP,0,0,1,1,NULL,NULL,module,NULL);
    }
    if(!guestWindow || !present(guestWindow,x,y)) return;
    if(!IsWindowVisible(guestWindow)) SetWindowPos(guestWindow,window,0,0,0,0,
        SWP_NOACTIVATE|SWP_NOMOVE|SWP_NOSIZE|SWP_SHOWWINDOW);
}

static BOOL draw(double t) {
    POINT p;
    if (!GetCursorPos(&p)) { rate = 12; return TRUE; }
    if (p.x != pointer.x || p.y != pointer.y) lastMouse = t;
    pointer = p;
    if (!display()) { rate = 12; return TRUE; }
    shelf(t);
    if (!demo && !qa) {
        hints(t);
        // Also handles tablets/VM pointers that only expose the current state.
        for (int i = 0; i < 3; ++i)
            button(i, (GetAsyncKeyState(vkeys[i]) & 0x8000) != 0);
        if (pressed[0] || pressed[1] || pressed[2]) at(DRAG, 0, pointer);
        typing(t);
    }
    float dt = previous > 0 ? (float)(t-previous) : 1.f/60;
    previous = t;
    float age = demo ? (float)(t-demoStart) : 0;
    if (demo && age >= (demo == 4 ? 6.43f : 5.20f)) {
        demo = 0;
        age = 0;
        lastMouse = t;
    }
    int side = (int)lroundf(roundf(prefs.size*6.4f/3.55f)*scale);
    life_clock(t);
    exchange(NOTE_SYNC,agenda_pinned(),NULL,0);
    const PetFrame *f = pet_frame(dt, (p.x-area.left)/scale, (area.bottom-p.y)/scale,
             (area.right-area.left)/scale, (area.bottom-area.top)/scale, side, demo, age);
    life_save(f->lifeNote);
    side=(int)f->side;
    if (qa) { qaFrames++; qaSide=side; }
    onBar = f->scene >= 0;
    independent = f->independent != 0;
    if (destinationMonitor && f->crossing==2) {
        delivered=TRUE;
        entryU=f->entryU;
        entryV=f->entryV;
    }
    invited = f->invited != 0;
    rate=monitor_rate(demo ? 60 : (int)f->fps,displayHz,using_warp());
    if (FAILED(render(f, side))) {
        // A device may disappear on sleep or a virtual display change.
        renderer_stop();
        if (FAILED(renderer_start()) || FAILED(render(f, side))) return FALSE;
    }
    int x = area.left + (int)lroundf(f->x*scale) - side/2;
    int y = area.bottom - (int)lroundf(f->y*scale) - side/2;
    if (!present(window, x, y)) return FALSE;
    marker_update(p, scale, !independent && !demo && !currentRole);
    BOOL editing = settings_has_pointer(p);
    item_update(editing ? NULL : f,(POINT){area.left,area.bottom},scale);
    if (editing) {
        if (IsWindowVisible(window)) ShowWindow(window, SW_HIDE);
    } else if (!IsWindowVisible(window)) ShowWindow(window, SW_SHOWNOACTIVATE);
    // All f accesses must finish before calling back into Swift.
    draw_guest(side,editing || demo!=0);
    int cue=pet_cue();
    if ((prefs.flags & SOUND) && !demo && cue && !editing) play_cue(cue);
    bubble_layout(monitor,(POINT){x+side/2,y+side/2},side,scale,onBar,pointer);
    return TRUE;
}

static void configure(void) {
    static int strict;
    if (!prefs.letters || !allows_typing(&prefs) || strict!=prefs.strictTyping) {
        reset_letters();
        letterHint=NULL;
        strict=prefs.strictTyping;
    }
    int flags=motion_flags(&prefs) | (agent_workmates()<<WORKMATE_SHIFT);
    topSpeed=pet_config(prefs.size,prefs.coat,flags,prefs.wait,prefs.energy/100.f);
    pet_event(BAR_OPTIONS,prefs.barOff,prefs.barSize,prefs.barAvoid);
    pet_event(BAR_SIZE_PT,prefs.customBarSize,0,0);
    swprintf(tray.szTip, ARRAYSIZE(tray.szTip), tr(L"%ls%ls · 右键打开菜单"),
             paused ? tr(L"已暂停 · ") : L"", studio_active()>=0?studio_cat(studio_active())->name:pet_name(prefs.coat));
    if (added) Shell_NotifyIconW(NIM_MODIFY, &tray);
}

static void refresh_pause(void) {
    BOOL hide=manualPause||automaticPause;
    if (paused==hide) return;
    paused=hide;
    reset_letters();
    demo=0;
    release_buttons();
    at(END_INPUT,0,pointer);
    at(LURE,0,pointer);
    if (paused) {
        exchange(VISIT_END,0,NULL,0);
        close_guest();
        if(guestPrompt) DestroyWindow(guestPrompt);
        bubble_hide();
        ShowWindow(window,SW_HIDE);
        item_update(NULL,(POINT){0},1);
        marker_update(pointer,scale,FALSE);
        PlaySoundW(NULL,NULL,0);
    } else {
        exchange(NOTE_RESUME,0,NULL,0);
        previous=due=0;
        monitor=NULL;
    }
    configure();
}

static BOOL start_guest(UINT id,int index,const WireVisit *request) {
    if(automaticPause || prefs.scope==BAR_ONLY) return FALSE;
    manualPause=FALSE;
    refresh_pause();
    if(!exchange(VISIT_START,index,request,sizeof(*request))) return FALSE;
    guestChoice=id;
    guestLocalID=request->cat.localID;
    demo=0;
    previous=due=0;
    return TRUE;
}

enum { SHARE_HINT=10, SHARE_CODE, SHARE_PASTE };
static BOOL invite_code(HWND edit) {
    // Same input and size contract as codec_cat, without importing a draft.
    int n=GetWindowTextLengthW(edit);
    if(n<=0 || n>65536) return FALSE;
    wchar_t *text=calloc(n+1,sizeof(wchar_t));
    if(!text) return FALSE;
    int length=GetWindowTextW(edit,text,n+1);
    int bytes=WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,text,length,NULL,0,NULL,NULL);
    char *code=bytes>0 && bytes<=65536 ? malloc(bytes) : NULL;
    WireVisit request={0};
    WireFields fields;
    BOOL success=code && WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,text,length,code,bytes,NULL,NULL)==bytes &&
        codec_cat(code,bytes,&request.cat,&fields)==1 && cat_valid(&request.cat) &&
        start_guest(GUEST_CODE,-1,&request);
    free(code);
    free(text);
    return success;
}

static INT_PTR CALLBACK invitation_proc(HWND dialog,UINT msg,WPARAM wp,LPARAM lp) {
    if(msg==WM_INITDIALOG) {
        SetWindowTextW(dialog,tr(L"串门 5 分钟"));
        HWND edit=dialog_item(dialog,SHARE_CODE,L"EDIT",L"",
            WS_TABSTOP|ES_MULTILINE|ES_AUTOVSCROLL|WS_VSCROLL,10,28,300,62);
        if(!edit || !dialog_item(dialog,-1,L"STATIC",tr(L"猫咪分享码"),0,10,9,212,16) ||
           !dialog_item(dialog,SHARE_PASTE,L"BUTTON",tr(L"粘贴"),WS_TABSTOP,242,6,68,18) ||
           !dialog_item(dialog,SHARE_HINT,L"STATIC",tr(L"只来串门 5 分钟，不保存，也不更换你的猫。"),0,10,96,300,24) ||
           !dialog_item(dialog,IDCANCEL,L"BUTTON",tr(L"取消"),WS_TABSTOP,168,124,68,18) ||
           !dialog_item(dialog,IDOK,L"BUTTON",tr(L"邀请串门"),WS_TABSTOP|BS_DEFPUSHBUTTON,242,124,68,18)) {
            DestroyWindow(dialog);
            return TRUE;
        }
        SendMessageW(edit,EM_SETLIMITTEXT,65537,0);
        SendMessageW(dialog,DM_SETDEFID,IDOK,0);
        SetFocus(edit);
        return FALSE;
    }
    if(msg==WM_COMMAND && LOWORD(wp)==SHARE_PASTE) {
        HWND edit=GetDlgItem(dialog,SHARE_CODE);
        SetFocus(edit);
        SendMessageW(edit,EM_SETSEL,0,-1);
        SendMessageW(edit,WM_PASTE,0,0);
        return TRUE;
    }
    if(msg==WM_COMMAND && LOWORD(wp)==IDOK) {
        if(invite_code(GetDlgItem(dialog,SHARE_CODE))) DestroyWindow(dialog);
        else SetDlgItemTextW(dialog,SHARE_HINT,tr(L"请检查猫咪分享码，并确认桌面陪伴已开启。"));
        return TRUE;
    }
    if(msg==WM_CLOSE || (msg==WM_COMMAND && LOWORD(wp)==IDCANCEL)) {
        DestroyWindow(dialog);
        return TRUE;
    }
    if(msg==WM_DESTROY) guestPrompt=NULL;
    return FALSE;
}

static void show_invitation(void) {
    _Alignas(DWORD) static const TextDialog layout={
        .dialog={.style=WS_POPUP|WS_CAPTION|WS_SYSMENU|DS_MODALFRAME|DS_CENTER|DS_SETFONT,.cx=320,.cy=152},
        .points=9,.font=L"Segoe UI"
    };
    if(!guestPrompt) guestPrompt=CreateDialogIndirectParamW(module,&layout.dialog,NULL,invitation_proc,0);
    if(guestPrompt) {
        ShowWindow(guestPrompt,SW_SHOW);
        SetForegroundWindow(guestPrompt);
    }
}

static void command(UINT id) {
    if (id == SETTINGS) { settings_open(module); return; }
    if (id == HELP_CATS) { settings_guide(module); return; }
    if (id == QUIT) { DestroyWindow(window); return; }
    if (id == PAUSE) {
        manualPause=!manualPause;
        refresh_pause();
        return;
    }
    if (id>=CUSTOM_MENU && id<CUSTOM_MENU+(UINT)studio_count()) {
        if(studio_select(id-CUSTOM_MENU)) {configure();settings_refresh();}
        return;
    }
    if (automaticPause && (id==COME || id==ASK || (id>=DEMO && id<SCOPE_MENU) || id>=BAR_GAME)) return;
    if(id==GUEST_CODE) { if(prefs.scope!=BAR_ONLY) show_invitation(); return; }
    if(id==SEND_HOME) {
        exchange(VISIT_END,0,NULL,0);
        close_guest();
        return;
    }
    if((id>=GUEST_COAT && id<GUEST_COAT+CAT_COUNT) || (id>=GUEST_CUSTOM && id<GUEST_CUSTOM+(UINT)studio_count())) {
        if(prefs.scope==BAR_ONLY) return;
        WireVisit request={0};
        int index=-1;
        if(id>=GUEST_CUSTOM) {
            request.cat=*studio_cat(id-GUEST_CUSTOM);
        } else {
            index=(int)id-GUEST_COAT;
            request.nature=prefs.nature[index];
            request.tail=prefs.tails[index];
        }
        start_guest(id,index,&request);
        return;
    }
    int oldScope=prefs.scope;
    if (id>=SCOPE_MENU && id<SCOPE_MENU+ARRAYSIZE(ranges)) prefs.scope=id-SCOPE_MENU;
    if (id>=BAR_GAME && id<BAR_GAME+ARRAYSIZE(shelfGames)) {
        if (prefs.scope==DESKTOP_ONLY || !pet_allowed(shelfGames[id-BAR_GAME].kind,0)) return;
        manualPause=FALSE;
        refresh_pause();
        demo=0;
        shelfDue=0;
        at(GO_TO_BAR,shelfGames[id-BAR_GAME].kind,pointer);
    }
    if (id>TOGETHER && id<=TOGETHER+3) {
        if (prefs.scope==BAR_ONLY) prefs.scope=BOTH;
        manualPause=FALSE;
        refresh_pause();
        demo=0;
        at(PLAY_TOGETHER,(int)id-TOGETHER,pointer);
    }
    if (id>=LURE_SELECT && id<=LURE_SELECT+3) {
        if (prefs.scope==BAR_ONLY && id!=LURE_SELECT) prefs.scope=BOTH;
        manualPause=FALSE;
        refresh_pause();
        demo=0;
        at(LURE,(int)id-LURE_SELECT,pointer);
    }
    BOOL trick = id >= TOY && id < TOY+ARRAYSIZE(toys);
    if (trick && (onBar || prefs.scope==BAR_ONLY) && !pet_allowed(toys[id-TOY].kind,1)) return;
    if (id == COME || id == ASK || trick || (id >= DEMO && id < DEMO+ARRAYSIZE(activities))) {
        if (!trick && prefs.scope==BAR_ONLY) prefs.scope=BOTH;
        manualPause=FALSE;
        refresh_pause();
        demo = 0;
        if (trick) {
            windowDue = 0;
            at(TRICK,toys[id-TOY].kind,pointer);
        } else at(RECALL, 0, pointer);
        if (id == ASK) {
            prefs.flags |= HABITS|TYPING;
            at(INVITE, !invited, pointer);
        } else {
            at(INVITE, 0, pointer);
        }
        if (id >= DEMO && !trick) {
            reset_letters();
            demo = (int)(id-DEMO) + 4;
            demoStart = now();
        }
    }
    if (id >= MODE && id < MODE+ARRAYSIZE(company)) prefs.company = id-MODE;
    if (id >= COAT && id < COAT+ARRAYSIZE(prefs.names) && studio_select(-1)) prefs.coat = id-COAT;
    if (id >= SIZE_MENU && id < SIZE_MENU+ARRAYSIZE(sizes)) prefs.size = sizes[id-SIZE_MENU];
    if (id == INK) prefs.flags ^= OUTLINE;
    if (id == ROLLS) prefs.flags ^= ROLL;
    if (id == SHAKE) prefs.flags ^= STUMBLE;
    if (id == PLAY) prefs.flags ^= HABITS;
    if (id == TYPE) prefs.flags ^= TYPING;
    if (!allows_typing(&prefs)) {
        at(END_INPUT, 0, pointer);
        at(INVITE, 0, pointer);
    }
    configure();
    if (prefs.scope!=oldScope || id == ASK || (id >= INK && id < DEMO)) settings_save();
    settings_refresh();
    previous = due = 0;
    lastMouse = now();
}

static UINT preview_command(int index, BOOL taskbar) {
    if (index<0 || automaticPause || manualPause) return 0;
    if (taskbar) return (unsigned)index<ARRAYSIZE(shelfGames) && prefs.scope!=DESKTOP_ONLY &&
        pet_allowed(shelfGames[index].kind,0) ? BAR_GAME+index : 0;
    if ((unsigned)index>=ARRAYSIZE(demoKinds)) return 0;
    for (unsigned i=0;i<ARRAYSIZE(toys);i++)
        if (toys[i].kind==demoKinds[index] && (!(onBar || prefs.scope==BAR_ONLY) || pet_allowed(toys[i].kind,1))) return TOY+i;
    return 0;
}
BOOL settings_can_play(int index, BOOL taskbar) { return preview_command(index,taskbar)!=0; }
void settings_play(int index, BOOL taskbar) {
    UINT id=preview_command(index,taskbar);
    if (id) command(id);
}
void settings_action(int action) { command(action ? ASK : COME); }
void settings_changed(void) {
    office_sync();
    update_sync(window,qa);
    if (!allows_typing(&prefs)) {
        at(END_INPUT, 0, pointer);
        at(INVITE, 0, pointer);
    }
    configure();
    due = 0;
}
static void option(HMENU menu, UINT id, const wchar_t *text, BOOL on) {
    AppendMenuW(menu, MF_STRING | (on ? MF_CHECKED : 0), id, id>=COAT && id<COAT+CAT_COUNT ? text : tr(text));
}
static void menu(void) {
    inMenu = TRUE;
    release_buttons();
    HMENU root = CreatePopupMenu(), palette = CreatePopupMenu(), size = CreatePopupMenu();
    HMENU actions = CreatePopupMenu(), options = CreatePopupMenu();
    HMENU modes = CreatePopupMenu(), tricks = CreatePopupMenu(), bar = CreatePopupMenu();
    for(UINT i=0;i<ARRAYSIZE(ranges);++i)
        option(bar,SCOPE_MENU+i,ranges[i],prefs.scope==(int)i);
    AppendMenuW(bar,MF_SEPARATOR,0,0);
    HMENU life=CreatePopupMenu(), play=CreatePopupMenu();
    AppendMenuW(bar,MF_POPUP,(UINT_PTR)life,tr(L"陪伴与起居"));
    AppendMenuW(bar,MF_POPUP,(UINT_PTR)play,tr(L"玩具与惊喜"));
    for(UINT i=0;i<ARRAYSIZE(shelfGames);++i) {
        HMENU group=i<DAILY_SCENES ? life : play;
        option(group,BAR_GAME+i,shelfGames[i].name,FALSE);
        if (prefs.scope==DESKTOP_ONLY || !pet_allowed(shelfGames[i].kind,0)) EnableMenuItem(group,BAR_GAME+i,MF_BYCOMMAND|MF_GRAYED);
    }
    for (UINT i=0; i<ARRAYSIZE(company); ++i)
        option(modes, MODE+i, company[i], (int)i == prefs.company);
    option(tricks,HELP_CATS,L"怎么逗猫…",FALSE);
    HMENU lures=CreatePopupMenu();
    option(lures,LURE_SELECT+1,L"激光点",FALSE);
    option(lures,LURE_SELECT+2,L"羽毛棒",FALSE);
    option(lures,LURE_SELECT+3,L"举起小鱼干",FALSE);
    AppendMenuW(lures,MF_SEPARATOR,0,0);
    option(lures,TOGETHER+1,L"一二三木头猫",FALSE);
    option(lures,TOGETHER+2,L"来回传球",FALSE);
    option(lures,TOGETHER+3,L"拨纸团",FALSE);
    AppendMenuW(lures,MF_SEPARATOR,0,0);
    option(lures,LURE_SELECT,L"收起玩具",FALSE);
    AppendMenuW(tricks,MF_POPUP,(UINT_PTR)lures,tr(L"陪它玩"));
    HMENU guests=CreatePopupMenu();
    if(guestChoice) {
        option(guests,SEND_HOME,L"送客",FALSE);
        AppendMenuW(guests,MF_SEPARATOR,0,NULL);
    }
    option(guests,GUEST_CODE,L"用分享码邀请…",guestChoice==GUEST_CODE);
    AppendMenuW(guests,MF_SEPARATOR,0,NULL);
    for(int i=0;i<CAT_COUNT;i++) {
        if(studio_active()<0 && prefs.coat==i) continue;
        UINT id=GUEST_COAT+i;
        AppendMenuW(guests,MF_STRING|(guestChoice==id?MF_CHECKED:0),id,pet_name(i));
    }
    BOOL first=TRUE;
    for(int i=0;i<studio_count();i++) {
        if(studio_active()==i) continue;
        if(first) {AppendMenuW(guests,MF_SEPARATOR,0,NULL);first=FALSE;}
        wchar_t name[128];
        studio_menu_name(i,name);
        UINT id=GUEST_CUSTOM+i;
        AppendMenuW(guests,MF_STRING|(guestLocalID==studio_cat(i)->localID?MF_CHECKED:0),id,name);
    }
    AppendMenuW(tricks,MF_POPUP|(prefs.scope==BAR_ONLY?MF_GRAYED:0),(UINT_PTR)guests,tr(L"串门 5 分钟"));
    AppendMenuW(tricks,MF_SEPARATOR,0,0);
    HMENU list=tricks;
    for (UINT i=0; i<ARRAYSIZE(toys); ++i) {
        if (toys[i].group) {
            if (list==tricks) AppendMenuW(tricks,MF_SEPARATOR,0,0);
            list=CreatePopupMenu();
            AppendMenuW(tricks,MF_POPUP,(UINT_PTR)list,tr(toys[i].group));
        }
        option(list,TOY+i,toys[i].name,FALSE);
        if ((onBar || prefs.scope==BAR_ONLY) && (!toys[i].shared || !pet_allowed(toys[i].kind,1)))
            EnableMenuItem(list,TOY+i,MF_BYCOMMAND|MF_GRAYED);
    }
    for (UINT i = 0; i < ARRAYSIZE(prefs.names); ++i)
        option(palette, COAT+i, pet_name(i), studio_active()<0 && i == (UINT)prefs.coat);
    if(studio_count()) AppendMenuW(palette,MF_SEPARATOR,0,NULL);
    for(int i=0;i<studio_count();i++) {
        wchar_t name[128];
        studio_menu_name(i,name);
        AppendMenuW(palette,MF_STRING|(studio_active()==i?MF_CHECKED:0),CUSTOM_MENU+i,name);
    }
    const wchar_t *names[] = {L"迷你", L"标准", L"大", L"超大"};
    for (UINT i = 0; i < ARRAYSIZE(sizes); ++i)
        option(size, SIZE_MENU+i, names[i], sizes[i] == prefs.size);
    for (UINT i = 0; i < ARRAYSIZE(activities); ++i)
        option(actions, DEMO+i, activities[i], demo == (int)i+4);
    option(options, INK, L"贴纸描边", prefs.flags & OUTLINE);
    option(options, ROLLS, L"滚轮互动", prefs.flags & ROLL);
    option(options, SHAKE, L"晃晕", prefs.flags & STUMBLE);
    if (prefs.company==FOLLOW) option(options, PLAY, L"空闲时自己玩", prefs.flags & HABITS);
    option(options, TYPE, prefs.letters?L"打字避让与跟打":L"打字避让与跟打（仅节奏）", prefs.flags & TYPING);
    AppendMenuW(root, MF_STRING, SETTINGS, tr(L"蜜柑设置…"));
    SetMenuDefaultItem(root, SETTINGS, FALSE);
    AppendMenuW(root, MF_SEPARATOR, 0, NULL);
    AppendMenuW(root, MF_STRING, PAUSE, manualPause ? tr(L"继续陪伴") : automaticPause ? tr(L"免打扰中 · 保持暂停") : tr(L"暂停并隐藏"));
    AppendMenuW(root, MF_POPUP, (UINT_PTR)modes, tr(L"陪伴模式"));
    AppendMenuW(root, MF_STRING, COME, prefs.company==FOLLOW ? tr(L"叫回来") : tr(L"叫来陪我一会儿"));
    AppendMenuW(root, MF_POPUP, (UINT_PTR)tricks, tr(L"逗一逗"));
    AppendMenuW(root, MF_POPUP, (UINT_PTR)bar, tr(L"任务栏乐园"));
    AppendMenuW(root, MF_STRING, ASK, invited ? tr(L"取消跟打邀请") : tr(L"下次打字时一起敲键盘"));
    AppendMenuW(root, MF_SEPARATOR, 0, NULL);
    AppendMenuW(root, MF_POPUP, (UINT_PTR)palette, tr(L"换只猫咪"));
    AppendMenuW(root, MF_POPUP, (UINT_PTR)size, tr(L"大小"));
    AppendMenuW(root, MF_POPUP, (UINT_PTR)actions, tr(L"动作预览"));
    AppendMenuW(root, MF_POPUP, (UINT_PTR)options, tr(L"互动"));
    AppendMenuW(root, MF_SEPARATOR, 0, NULL);
    AppendMenuW(root, MF_STRING, QUIT, tr(L"退出蜜柑"));
    POINT p;
    GetCursorPos(&p);
    HWND previousApp=GetForegroundWindow();
    if (previousApp!=window) beforeMenu=previousApp;
    SetForegroundWindow(window);
    UINT id = TrackPopupMenuEx(root, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
                               p.x, p.y, window, NULL);
    DestroyMenu(root);
    PostMessageW(window, WM_NULL, 0, 0);
    command(id);
    inMenu = FALSE;
}

static LRESULT CALLBACK handler(HWND w, UINT msg, WPARAM wp, LPARAM lp) {
    if (taskbarCreated && msg == taskbarCreated) {
        added = Shell_NotifyIconW(NIM_ADD, &tray);
        return 0;
    }
    switch (msg) {
    case WM_APP+7:
        if (qa && wp==5) return (LRESULT)guestPrompt;
        if (qa && wp==6) return studio_count();
        if (qa && wp==7) return studio_active();
        if (qa) return wp==0 ? prefs.size : wp==1 ? qaSide : wp==2 ? qaFrames : wp==3 ? paused : rate;
        break;
    case WM_COPYDATA:
    case AGENT_EVENT: return agent_handle(msg,wp,lp,onBar);
    case WM_NCHITTEST: return HTTRANSPARENT;
    case WM_MOUSEACTIVATE: return MA_NOACTIVATE;
    case WM_SETTINGCHANGE: shelfDue = 0; return 0;
    case WM_HOTKEY:
        if (wp==HIDE_KEY && office_shortcut_ready()) command(PAUSE);
        return 0;
    case WM_TIMER:
        if (wp==AGENT_CLEANUP) return agent_handle(msg,wp,lp,onBar);
        if (wp==OFFICE_TIMER && !inMenu) {
            automaticPause=office_excluded();
            refresh_pause();
        } else if (wp==UPDATE_TIMER) update_check(FALSE);
        return 0;
    case CHECK_DONE:
        if (update_result((int)wp-1,(int)lp)) {
            NOTIFYICONDATAW notice=tray;
            notice.uFlags=NIF_INFO;
            notice.dwInfoFlags=NIIF_INFO;
            lstrcpynW(notice.szInfoTitle,L"Mikan",ARRAYSIZE(notice.szInfoTitle));
            lstrcpynW(notice.szInfo,tr(L"发现新版本，可在办公设置中下载。"),ARRAYSIZE(notice.szInfo));
            Shell_NotifyIconW(NIM_MODIFY,&notice);
        }
        return 0;
    case WM_DPICHANGED:
        // The layered window can straddle the next display before its
        // center crosses. Defer the DPI change to the coordinate handoff.
        if (destinationMonitor) return 0;
        monitor=NULL; due=0; return 0;
    case WM_DISPLAYCHANGE:
        monitor=destinationMonitor=NULL; delivered=FALSE; due=0; return 0;
    case WM_INPUT:
        if (!paused && !inMenu) raw_mouse((HRAWINPUT)lp);
        break;
    case TRAY:
        if (!inMenu && lp == WM_RBUTTONUP) menu();
        if (!inMenu && lp == WM_LBUTTONUP) command(PAUSE);
        return 0;
    case WM_COMMAND: command(LOWORD(wp)); return 0;
    case WM_DESTROY:
        if(guestPrompt) DestroyWindow(guestPrompt);
        close_guest();
        quitting=TRUE;
        office_stop();
        if (added) Shell_NotifyIconW(NIM_DELETE, &tray);
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcW(w, msg, wp, lp);
}

static int run(HINSTANCE instance, BOOL showSettings, const wchar_t *url) {
    LARGE_INTEGER f;
    QueryPerformanceFrequency(&f);
    frequency = (double)f.QuadPart;
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    HICON icon = LoadIconW(instance, MAKEINTRESOURCEW(1));
    WNDCLASSW wc = {.hInstance = instance, .lpfnWndProc = handler,
                   .lpszClassName = windowClass, .hIcon = icon};
    if (!icon || !RegisterClassW(&wc)) return 1;
    window = CreateWindowExW(WS_EX_TOOLWINDOW|WS_EX_LAYERED|WS_EX_NOACTIVATE|
               WS_EX_TRANSPARENT|WS_EX_TOPMOST, windowClass, title, WS_POPUP, 0, 0, 1, 1,
               NULL, NULL, instance, NULL);
    if (!window) return 2;
    if (FAILED(renderer_start())) return 3;
    tray.cbSize = sizeof(tray);
    tray.hWnd = window;
    tray.uID = 1;
    tray.uFlags = NIF_ICON|NIF_MESSAGE|NIF_TIP;
    tray.hIcon = icon;
    tray.uCallbackMessage = TRAY;
    taskbarCreated = RegisterWindowMessageW(L"TaskbarCreated");
    module = instance;
    settings_load();
    studio_load();
    agenda_load(window);
    office_init(window,qa);
    update_sync(window,qa);
    configure();
    added = Shell_NotifyIconW(NIM_ADD, &tray);
    if (!added) return 4;
    RAWINPUTDEVICE mouse = {1, 2, RIDEV_INPUTSINK, window};
    if (!qa && !RegisterRawInputDevices(&mouse, 1, sizeof(mouse))) return 5;
    HANDLE timer = CreateWaitableTimerExW(NULL, NULL, CREATE_WAITABLE_TIMER_HIGH_RESOLUTION, TIMER_ALL_ACCESS);
    if (!timer) timer = CreateWaitableTimerW(NULL, FALSE, NULL);
    if (!timer) return 6;
    agent_start(window);
    if (showSettings) settings_open(instance);
    if (url) agent_link(url,lstrlenW(url));
    int error = 0;
    for (;;) {
        MSG msg;
        while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
            if (msg.message == WM_QUIT) goto finished;
            if(guestPrompt && IsDialogMessageW(guestPrompt,&msg)) continue;
            if(agenda_dispatch(&msg)) continue;
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
            if (quitting) goto finished;
            // A slow settings repaint can queue another WM_TIMER before
            // PeekMessage returns empty. Always give the pet its due frame.
            if (!paused && now()>=due) break;
        }
        if (paused) { WaitMessage(); continue; }
        double t = now();
        if (t >= due) {
            if (!draw(t)) { error = 7; break; }
            double period = 1.0 / rate;
            due += period;
            if (due <= t || due > t+period) due = t+period;
        }
        double remaining = due - now();
        if (remaining <= 0) continue;
        LARGE_INTEGER timeout;
        timeout.QuadPart = -(LONGLONG)ceil(remaining*1.e7);
        if (!SetWaitableTimer(timer, &timeout, 0, NULL, NULL, FALSE)) { error = 8; break; }
        MsgWaitForMultipleObjectsEx(1, &timer, INFINITE, QS_ALLINPUT, MWMO_INPUTAVAILABLE);
    }
finished:
    focus_stop();
    CloseHandle(timer);
    return error;
}

int WINAPI WinMain(HINSTANCE instance, HINSTANCE prev, LPSTR args, int show) {
    qa = GetEnvironmentVariableW(L"MIKAN_WINDOW_TEST",NULL,0)>0;
    if (qa) windowClass = L"Mikan.Windows.QA";
    int argc=0;
    wchar_t **argv=CommandLineToArgvW(GetCommandLineW(),&argc);
    const wchar_t *url=!qa && argv && argc==3 && !wcscmp(argv[1],L"--url")?argv[2]:NULL;
    HANDLE lock = CreateMutexW(NULL,FALSE,qa ? L"Local\\Mikan.Windows.QA.Single" : L"Local\\Mikan.Windows.Prototype.Single");
    if (!lock) return 1;
    if (GetLastError() == ERROR_ALREADY_EXISTS) {
        HWND other = FindWindowW(windowClass, NULL);
        if(other && url) {
            COPYDATASTRUCT copy={LINK_MESSAGE,(DWORD)(wcslen(url)*sizeof(*url)),(void*)url};
            SendMessageTimeoutW(other,WM_COPYDATA,0,(LPARAM)&copy,SMTO_ABORTIFHUNG,2000,NULL);
        } else if (other && !qa) PostMessageW(other, WM_COMMAND, SETTINGS, 0);
        if(argv) LocalFree(argv);
        CloseHandle(lock);
        return 0;
    }
    wasm_rt_init();
    wasm_rt_trap_t trap = wasm_rt_impl_try();
    int status = trap ? 10+(int)trap : 9;
    if (!trap && pet_start(GetTickCount())) status = run(instance, lstrcmpiA(args,"--settings")==0,url);
    if(argv) LocalFree(argv);
    agent_stop();
    if (window && IsWindow(window)) DestroyWindow(window);
    bubble_close();
    agenda_close();
    settings_close();
    renderer_stop();
    if (!trap) pet_stop();
    wasm_rt_free();
    if (status && qa) fprintf(stderr,"QA exit status %d\n",status);
    if (status && !qa) {
        wchar_t text[160];
        swprintf(text, ARRAYSIZE(text), tr(L"蜜柑未能继续运行（%d）。请检查图形设备和 Windows 通知区域。"), status);
        MessageBoxW(NULL, text, title, MB_ICONERROR);
    }
    CloseHandle(lock);
    return status;
}
