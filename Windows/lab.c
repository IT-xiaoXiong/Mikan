// Standalone motion inspector. Never links into the companion or installer.
#define UNICODE
#define _UNICODE
#define COBJMACROS
#include "renderer.h"
#include <shlwapi.h>
#include <gdiplus.h>
#include "extras.h"
#include "items.h"
#include "wasm-rt-impl.h"
#include "wasm-rt-exceptions.h"
#include <commctrl.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { ACTION=1, COAT, MOOD, SEED, SLOT, LOCK_VIEW, BONES, PADS, CENTER, TRAIL, SAVE,
       GHOST, PREV, RUN, NEXT, RATE, LOOP, BAR, CLOCK, REFERENCE, CHANGE, TOTAL };
enum { SIDE=352 };
static HWND controls[TOTAL];
static int frame, last, seed=64, playing=1;
static float camera; // The same span passed to the shader by LabFrame.
static double fraction;
static ULONGLONG previous;
static LabPoint reference[3][LAB_POINTS];
static wchar_t note[100];
static const wchar_t *styles[]={L"长尾",L"标准",L"短尾"};
static int selected(int id) { return (int)SendMessage(controls[id],CB_GETCURSEL,0,0); }
static int checked(int id) { return SendMessage(controls[id],BM_GETCHECK,0,0)==BST_CHECKED; }

static HWND widget(HWND w,int id,LPCWSTR type,LPCWSTR title,DWORD style,int x,int y,int width,int height) {
    HWND h=CreateWindowEx(0,type,title,WS_CHILD|WS_VISIBLE|WS_TABSTOP|style,
                          x,y,width,height,w,(HMENU)(INT_PTR)id,GetModuleHandle(NULL),NULL);
    if(!h) { fprintf(stderr,"Control %d failed\n",id); exit(1); }
    SendMessage(h,WM_SETFONT,(WPARAM)GetStockObject(DEFAULT_GUI_FONT),TRUE);
    return controls[id]=h;
}
static void choices(HWND w,int id,int x,int y,int width,const wchar_t **names,int count,int initial) {
    HWND h=widget(w,id,WC_COMBOBOX,L"",CBS_DROPDOWNLIST|WS_VSCROLL,x,y,width,430);
    for(int i=0;names ? i<count : i<100;++i) {
        wchar_t title[128];
        if(!names) {
            const char *t=lab_label(id-1,i);
            if(!t || !MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,t,-1,title,128)) break;
        }
        SendMessage(h,CB_ADDSTRING,0,(LPARAM)(names ? names[i] : title));
    }
    SendMessage(h,CB_SETCURSEL,initial,0);
}
static void tickbox(HWND w,int id,LPCWSTR name,int x,int y,int width) {
    widget(w,id,WC_BUTTON,name,BS_AUTOCHECKBOX,x,y,width,26);
    SendMessage(controls[id],BM_SETCHECK,id==GHOST ? BST_UNCHECKED : BST_CHECKED,0);
}
static void pause_lab(void) {
    playing=0;
    fraction=0;
    SetWindowText(controls[RUN],L"播放");
}
static void refresh(HWND w) {
    wchar_t clock[60];
    frame=max(0,min(last,frame));
    SendMessage(controls[BAR],TBM_SETPOS,TRUE,frame);
    swprintf(clock,60,L"#%04d      %.2f s",frame,frame/60.);
    SetWindowText(controls[CLOCK],clock);
    InvalidateRect(w,NULL,FALSE);
}
static void commit_seed(HWND w) {
    wchar_t input[8],*end;
    GetWindowText(controls[SEED],input,8);
    long n=wcstol(input,&end,10);
    if(end!=input && !*end && n>=0 && n<=9999 && n!=seed) {
        seed=(int)n;
        refresh(w);
    }
    SetDlgItemInt(w,SEED,(UINT)seed,FALSE);
}
static int get_sample(int i,PetFrame *f,LabPoint *data) {
    if(!lab_sample(selected(ACTION),selected(COAT),selected(MOOD),seed,checked(LOCK_VIEW),
                   i,frame,SIDE,f,data)) return 0;
    camera=f->uniforms[1];
    return camera>0 && isfinite(camera);
}
static int pin(int save) {
    wchar_t path[MAX_PATH];
    DWORD n=GetModuleFileName(NULL,path,MAX_PATH);
    if(n==0 || n>=MAX_PATH || !wcsrchr(path,L'\\')) return 0;
    wcsrchr(path,L'\\')[1]=0;
    if(wcslen(path)+24>=MAX_PATH) return 0;
    wcscat(path,L"motion-reference.dat");
    if(save) {
        PetFrame f;
        for(int i=0;i<3;++i) if(!get_sample(i,&f,reference[i])) return 0;
        wchar_t action[32],coat[32],nature[32];
        GetWindowText(controls[ACTION],action,32);
        GetWindowText(controls[COAT],coat,32);
        GetWindowText(controls[MOOD],nature,32);
        swprintf(note,100,L"%.18ls · %.14ls · %.10ls · #%d · 种子 %d",action,coat,nature,frame,seed);
    }
    FILE *file=_wfopen(path,save ? L"wb" : L"rb");
    if(!file) return 0;
    int ok=save ? (fwrite(reference,sizeof reference,1,file)==1 && fwrite(note,sizeof note,1,file)==1) :
                  (fread(reference,sizeof reference,1,file)==1 && fread(note,sizeof note,1,file)==1);
    if(fclose(file)!=0) ok=0;
    note[99]=0;
    if(ok) for(int j=0;j<3;++j) for(int i=0;i<LAB_POINTS;++i) {
        if(!(fabsf(reference[j][i].x)<50 && fabsf(reference[j][i].y)<50)) return 0;
    }
    return ok;
}

static POINT pt(LabPoint p,int x,int y,int d) {
    return (POINT){x+lroundf(d*(.5f+p.x/camera)),y+lroundf(d*(.5f-p.y/camera))};
}
static void line(HDC dc,LabPoint *data,int from,int end,COLORREF color,int x,int y,int d) {
    HPEN pen=CreatePen(PS_SOLID,2,color);
    HGDIOBJ old=SelectObject(dc,pen);
    for(int j=from;j<=end;++j) {
        POINT p=pt(data[j],x,y,d);
        if(j==from) MoveToEx(dc,p.x,p.y,NULL);
        else LineTo(dc,p.x,p.y);
    }
    SelectObject(dc,old);
    DeleteObject(pen);
}
static void dot(HDC dc,POINT p,COLORREF color,int r) {
    HBRUSH brush=CreateSolidBrush(color);
    HGDIOBJ old=SelectObject(dc,brush);
    Ellipse(dc,p.x-r,p.y-r,p.x+r+1,p.y+r+1);
    SelectObject(dc,old);
    DeleteObject(brush);
}
static void bones(HDC dc,LabPoint *data,int x,int y,int d,COLORREF color) {
    for(int j=0;j<=16;j+=4) line(dc,data,j,j+3,color,x,y,d);
    line(dc,data,20,32,color,x,y,d);
}

// The desk's independent objects use the same atlas as the settings
// preview. Project the anchor in the lab camera before drawing the rig.
static GpImage *atlas;
static IStream *stream;
static int draw_prop(HDC dc,const PetFrame *f,int x,int y,int d) {
    int index=(int)f->item;
    if(index<0 || index>=ITEM_COUNT || f->itemAlpha<=0) return 0;
    if(!atlas) {
        if(!stream) stream=SHCreateMemStream(itemFrames,sizeof itemFrames);
        if(!stream || GdipLoadImageFromStream(stream,&atlas)!=Ok) return 0;
    }
    GpGraphics *g=NULL;
    GpImageAttributes *attr=NULL;
    if(GdipCreateFromHDC(dc,&g)!=Ok) return 0;
    int ok=0;
    if(GdipCreateImageAttributes(&attr)==Ok) {
        ColorMatrix alpha={0};
        for(int i=0;i<5;++i) alpha.m[i][i]=1;
        alpha.m[3][3]=f->itemAlpha;
        int side=(int)lroundf(d*f->itemSize/camera);
        POINT p=pt((LabPoint){f->itemX,f->itemY,0,1},x,y,d);
        ok=GdipSetImageAttributesColorMatrix(attr,ColorAdjustTypeBitmap,TRUE,&alpha,NULL,ColorMatrixFlagsDefault)==Ok &&
           GdipDrawImageRectRectI(g,atlas,p.x-side/2,p.y-side/2,side,side,
                index%ITEM_COLUMNS*ITEM_PX,index/ITEM_COLUMNS*ITEM_PX,ITEM_PX,ITEM_PX,
                UnitPixel,attr,NULL,NULL)==Ok;
        GdipDisposeImageAttributes(attr);
    }
    GdipDeleteGraphics(g);
    return ok;
}
static void tile(HDC dc,int id,int x,int y,int d) {
    PetFrame f;
    LabPoint a[LAB_POINTS];
    if(!get_sample(id,&f,a)) return;
    const unsigned char *src=render_preview(&f,SIDE);
    if(!src) { TextOut(dc,x,y,L"D3D11 error",11); return; }
    static unsigned char bgra[SIDE*SIDE*4];
    for(int k=0;k<SIDE*SIDE*4;k+=4) {
        int inv=255-src[k+3];
        bgra[k]=min(255,src[k]+inv*41/255);
        bgra[k+1]=min(255,src[k+1]+inv*32/255);
        bgra[k+2]=min(255,src[k+2]+inv*22/255);
        bgra[k+3]=255;
    }
    BITMAPINFO b={.bmiHeader={.biSize=sizeof(BITMAPINFOHEADER),.biWidth=SIDE,.biHeight=-SIDE,.biPlanes=1,.biBitCount=32}};
    StretchDIBits(dc,x,y,d,d,0,0,SIDE,SIDE,bgra,&b,DIB_RGB_COLORS,SRCCOPY);
    int state=SaveDC(dc);
    IntersectClipRect(dc,x,y,x+d,y+d);
    if(f.item>=0 && f.itemAlpha>0 && !draw_prop(dc,&f,x,y,d)) TextOut(dc,x,y,L"Prop error",10);
    if(checked(LOCK_VIEW) && checked(BONES)) {
        int pad=lroundf(0.5f*d*(1-6.4f/camera));
        HPEN border=CreatePen(PS_DASH,1,RGB(74,85,94));
        HGDIOBJ pen=SelectObject(dc,border);
        HGDIOBJ brush=SelectObject(dc,GetStockObject(NULL_BRUSH));
        Rectangle(dc,x+pad,y+pad,x+d-pad,y+d-pad);
        SelectObject(dc,brush);
        SelectObject(dc,pen);
        DeleteObject(border);
    }
    if(checked(GHOST)) bones(dc,reference[id],x,y,d,RGB(255,93,152));
    if(checked(BONES)) {
        bones(dc,a,x,y,d,RGB(75,210,255));
        for(int j=0;j<20;++j) dot(dc,pt(a[j],x,y,d),RGB(255,255,255),2);
    }
    int support=0;
    for(int j=7;j<20;j+=4) {
        if(a[j].w>0) ++support;
        if(checked(PADS)) dot(dc,pt(a[j],x,y,d),a[j].w>0 ? RGB(49,229,125) : RGB(255,157,51),5);
    }
    if(checked(CENTER)) {
        line(dc,a,33,34,RGB(255,217,53),x,y,d);
        dot(dc,pt(a[33],x,y,d),RGB(255,217,53),5);
    }
    if(checked(TRAIL)) {
        int first=35;
        while(first<LAB_POINTS && a[first].w==0) ++first;
        line(dc,a,first,LAB_POINTS-1,RGB(106,235,187),x,y,d);
        dot(dc,pt(a[32],x,y,d),RGB(106,235,187),4);
    }
    RestoreDC(dc,state);
    wchar_t label[90];
    swprintf(label,90,L"%ls     支撑 %d/4     尾尖  %+.2f   %+.2f",styles[id],support,a[32].x,a[32].y);
    RECT rect={x,y+d+7,x+d,y+d+35};
    DrawText(dc,label,-1,&rect,DT_CENTER|DT_SINGLELINE);
}

static void new_range(HWND w) {
    const char *n=lab_label(3,selected(ACTION));
    last=n ? atoi(n) : 660;
    SendMessage(controls[BAR],TBM_SETRANGE,TRUE,MAKELONG(0,last));
    refresh(w);
}

static LRESULT CALLBACK lab_proc(HWND w,UINT msg,WPARAM wp,LPARAM lp) {
    switch(msg) {
    case WM_GETMINMAXINFO:
        ((MINMAXINFO *)lp)->ptMinTrackSize=(POINT){940,570};
        return 0;
    case WM_CREATE: {
        const wchar_t *slot[]={L"三尾同看",styles[0],styles[1],styles[2]};
        const wchar_t *rate[]={L"0.25×",L"0.5×",L"1×",L"2×"};
        choices(w,ACTION,18,14,138,NULL,0,0);
        choices(w,COAT,166,14,118,NULL,0,0);
        choices(w,MOOD,294,14,112,NULL,0,4);
        choices(w,SLOT,418,14,117,slot,4,0);
        widget(w,0,WC_STATIC,L"种子",SS_CENTERIMAGE,542,14,32,24);
        widget(w,SEED,WC_EDIT,L"64",WS_BORDER|ES_CENTER|ES_NUMBER,574,14,47,23);
        SendMessage(controls[SEED],EM_SETLIMITTEXT,4,0);
        widget(w,CHANGE,WC_BUTTON,L"换种子",0,627,13,79,26);
        widget(w,SAVE,WC_BUTTON,L"保存参考帧",0,718,13,102,26);
        tickbox(w,GHOST,L"粉色对照",831,13,88);
        tickbox(w,LOCK_VIEW,L"固定镜头",18,49,100);
        tickbox(w,BONES,L"骨架",129,49,70);
        tickbox(w,PADS,L"落爪",208,49,70);
        tickbox(w,CENTER,L"估算重心",286,49,101);
        tickbox(w,TRAIL,L"尾迹",398,49,72);
        int found=pin(0);
        EnableWindow(controls[GHOST],found);
        widget(w,REFERENCE,WC_STATIC,found ? note : L"绿 · 着地     橙 · 离地     黄 · 重心     薄荷 · 尾迹",
               SS_CENTERIMAGE,477,49,433,26);
        widget(w,PREV,WC_BUTTON,L"上一帧",0,18,91,68,26);
        widget(w,RUN,WC_BUTTON,L"暂停",0,92,91,68,26);
        widget(w,NEXT,WC_BUTTON,L"下一帧",0,166,91,68,26);
        widget(w,BAR,TRACKBAR_CLASS,L"",TBS_NOTICKS,242,91,331,26);
        widget(w,CLOCK,WC_STATIC,L"",SS_CENTERIMAGE,584,91,132,26);
        choices(w,RATE,716,91,94,rate,4,2);
        tickbox(w,LOOP,L"循环",830,91,88);
        new_range(w);
        previous=GetTickCount64();
        SetTimer(w,1,16,NULL);
        return 0;
    }
    case WM_HSCROLL:
        pause_lab();
        frame=(int)SendMessage(controls[BAR],TBM_GETPOS,0,0);
        refresh(w);
        return 0;
    case WM_COMMAND: {
        int id=LOWORD(wp);
        if(id==SEED && HIWORD(wp)==EN_KILLFOCUS) { commit_seed(w); return 0; }
        if(HIWORD(wp)==CBN_SELCHANGE) {
            if(id==ACTION) { frame=0; fraction=0; }
            new_range(w);
            return 0;
        }
        if(HIWORD(wp)!=BN_CLICKED) break;
        switch(id) {
        case RUN:
            if(playing) pause_lab();
            else {
                if(frame==last) frame=0;
                playing=1;
                SetWindowText(controls[RUN],L"暂停");
            }
            break;
        case PREV: case NEXT:
            pause_lab();
            frame+=id==PREV ? -1 : 1;
            break;
        case CHANGE:
            seed=(seed+1)%10000;
            SetDlgItemInt(w,SEED,(UINT)seed,FALSE);
            break;
        case SAVE: {
            pause_lab();
            int saved=pin(1);
            SetWindowText(controls[REFERENCE],saved ? note : L"参考帧保存失败");
            EnableWindow(controls[GHOST],saved);
            SendMessage(controls[GHOST],BM_SETCHECK,saved ? BST_CHECKED : BST_UNCHECKED,0);
            break;
        }
        }
        refresh(w);
        return 0;
    }
    case WM_TIMER: {
        ULONGLONG now=GetTickCount64(),dt=now-previous;
        previous=now;
        if(playing && !IsIconic(w)) {
            const double speed[]={.25,.5,1,2};
            fraction+=min(100ull,dt)*.06*speed[selected(RATE)];
            int step=(int)fraction;
            fraction-=step;
            if(step>0) {
                frame+=step;
                if(frame>last) {
                    if(checked(LOOP)) frame%=last+1;
                    else pause_lab();
                }
                refresh(w);
            }
        }
        return 0;
    }
    case WM_PAINT: {
        PAINTSTRUCT ps;
        HDC dc=BeginPaint(w,&ps);
        RECT r;
        GetClientRect(w,&r);
        HDC canvas=CreateCompatibleDC(dc);
        HBITMAP image=CreateCompatibleBitmap(dc,r.right,r.bottom);
        HGDIOBJ old=SelectObject(canvas,image);
        FillRect(canvas,&r,GetSysColorBrush(COLOR_BTNFACE));
        SetBkMode(canvas,TRANSPARENT);
        SelectObject(canvas,GetStockObject(DEFAULT_GUI_FONT));
        int slot=selected(SLOT)-1, count=slot==-1 ? 3 : 1;
        int width=(r.right-28)/count;
        int d=max(1,min(width-10,r.bottom-179));
        for(int i=0;i<count;++i) tile(canvas,slot==-1 ? i : slot,14+i*width+(width-d)/2,137,d);
        BitBlt(dc,0,0,r.right,r.bottom,canvas,0,0,SRCCOPY);
        SelectObject(canvas,old);
        DeleteObject(image);
        DeleteDC(canvas);
        EndPaint(w,&ps);
        return 0;
    }
    case WM_DESTROY: KillTimer(w,1); PostQuitMessage(0); return 0;
    }
    return DefWindowProc(w,msg,wp,lp);
}

static int check_lab(HWND w) {
    if(!lab_label(0,0) || last!=660 || selected(MOOD)!=4) return 1;
    SetWindowText(controls[SEED],L"17");
    commit_seed(w);
    if(seed!=17) return 1;
    SetWindowText(controls[SEED],L"64");
    commit_seed(w);
    if(seed!=64) return 1;
    SendMessage(w,WM_COMMAND,PREV,0);
    if(playing || frame!=0) return 1;
    SendMessage(w,WM_COMMAND,NEXT,0);
    if(frame!=1) return 1;
    SendMessage(controls[BAR],TBM_SETPOS,TRUE,173);
    SendMessage(w,WM_HSCROLL,0,0);
    if(frame!=173) return 1;
    float ends[3];
    for(int slot=0;slot<3;++slot) {
        LabPoint a[LAB_POINTS],b[LAB_POINTS];
        PetFrame f;
        if(!get_sample(slot,&f,a) || camera<=6.4f) return 1;
        frame=352;
        if(!get_sample(slot,&f,b)) return 1;
        frame=173;
        if(!get_sample(slot,&f,b) || memcmp(a,b,sizeof a) || a[70].w==0) return 1;
        for(int i=0;i<LAB_POINTS;++i) if(!isfinite(a[i].x)||!isfinite(a[i].y)) return 1;
        const unsigned char *rgba=render_preview(&f,SIDE);
        int visible=0;
        if(!rgba) return 1;
        for(int i=3;i<SIDE*SIDE*4;i+=4) visible+=rgba[i]>190;
        if(visible<50) return 1;
        printf("Lab tip %d at 173  %.6f %.6f %.6f\n",slot,a[32].x,a[32].y,a[32].z);
        ends[slot]=a[32].x;
    }
    if(ends[0]==ends[1] || ends[1]==ends[2]) return 1;
    SendMessage(controls[ACTION],CB_SETCURSEL,3,0);
    frame=210;
    PetFrame scene;
    LabPoint points[LAB_POINTS];
    if(!get_sample(0,&scene,points) || scene.item<0 || scene.item>=16 || scene.itemAlpha<.90f) return 1;
    HDC dc=GetDC(w);
    int ok=draw_prop(dc,&scene,0,0,SIDE);
    ReleaseDC(w,dc);
    if(!ok) return 1;
    puts("PASS Direct3D motion lab, scrub, replay, all three tail lengths and independent box");
    return 0;
}

int main(int argc,char **argv) {
    int check=argc==2 && !strcmp(argv[1],"--check");
    // Double-clicking the standalone inspector should open one window.
    // Keep a calling shell attached for diagnostics and --check.
    DWORD owners[2];
    if(!check && GetConsoleProcessList(owners,2)==1) FreeConsole();
    wasm_rt_init();
    wasm_rt_trap_t trap=wasm_rt_impl_try();
    if(trap) { fprintf(stderr,"%s\n",wasm_rt_strerror(trap)); return 2; }
    ULONG_PTR gdi;
    GdiplusStartupInput startup={.GdiplusVersion=1};
    if(!pet_start(64) || FAILED(renderer_start()) || GdiplusStartup(&gdi,&startup,NULL)!=Ok) return 3;
    INITCOMMONCONTROLSEX init={sizeof(init),ICC_BAR_CLASSES};
    InitCommonControlsEx(&init);
    WNDCLASS cls={.hInstance=GetModuleHandle(NULL),.lpfnWndProc=lab_proc,.style=CS_HREDRAW|CS_VREDRAW,
                  .lpszClassName=L"MikanMotionLab",.hCursor=LoadCursor(NULL,IDC_ARROW)};
    if(!RegisterClass(&cls)) return 4;
    HWND w=CreateWindow(cls.lpszClassName,L"Mikan Motion Lab    /    动作调试台",
                        WS_OVERLAPPEDWINDOW|WS_CLIPCHILDREN,CW_USEDEFAULT,CW_USEDEFAULT,
                        1110,625,NULL,NULL,cls.hInstance,NULL);
    if(!w) return 5;
    int result=0;
    if(check) { result=check_lab(w); DestroyWindow(w); }
    else {
        ShowWindow(w,SW_SHOW);
        MSG msg;
        while(GetMessage(&msg,NULL,0,0)>0) {
            if(msg.message==WM_KEYDOWN && msg.hwnd==controls[SEED] && msg.wParam==VK_RETURN) {
                SetFocus(w);
            } else if(msg.message==WM_KEYDOWN && msg.hwnd!=controls[SEED] &&
                      (msg.wParam==VK_LEFT || msg.wParam==VK_RIGHT || msg.wParam==VK_SPACE) &&
                      !SendMessage(controls[ACTION],CB_GETDROPPEDSTATE,0,0) &&
                      !SendMessage(controls[COAT],CB_GETDROPPEDSTATE,0,0) &&
                      !SendMessage(controls[MOOD],CB_GETDROPPEDSTATE,0,0) &&
                      !SendMessage(controls[SLOT],CB_GETDROPPEDSTATE,0,0) &&
                      !SendMessage(controls[RATE],CB_GETDROPPEDSTATE,0,0)) {
                SendMessage(w,WM_COMMAND,msg.wParam==VK_LEFT ? PREV : msg.wParam==VK_RIGHT ? NEXT : RUN,0);
            } else if(!IsDialogMessage(w,&msg)) { TranslateMessage(&msg); DispatchMessage(&msg); }
        }
    }
    if(atlas) GdipDisposeImage(atlas);
    if(stream) IStream_Release(stream);
    GdiplusShutdown(gdi);
    renderer_stop();
    pet_stop();
    wasm_rt_free();
    return result;
}
