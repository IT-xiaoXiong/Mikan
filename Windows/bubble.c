#define UNICODE
#define _UNICODE
#include <windows.h>
#include <windowsx.h>
#include <gdiplus.h>
#include <shellapi.h>
#include <math.h>
#include <stdio.h>
#include "panel.h"
#include "bubble.h"
#include "agenda.h"
#include "companion.h"

// A non-activating speech panel. Only actual actions take mouse input.
// Reuse its premultiplied bitmap while following a moving cat.
enum { CARD_W=324, TAIL=14, MAX_H=258, DONE=1, LATER, OPEN };
static const DWORD green=0xff08796f, amber=0xffb64524;
static HWND popup;
static WireCard card;
static int revision,pressed,pressRevision,hover;
static float density;
static int height,tip,direction;
static SIZE drawn;
static RECT actions[4];
static HDC bitmapDC;
static HBITMAP bitmap;
static HGDIOBJ original;
static BYTE *pixels;
static int px(float x) {return (int)lroundf(x*density);}
static int text(GpGraphics *g,const wchar_t *value,int x,int y,int w,int h,int pt,BOOL strong,
                ARGB c,BOOL center,BOOL measure) {
    if(!*value) return 0;
    GpFont *font=NULL;
    GpStringFormat *fmt=NULL;
    GpSolidFill *brush=NULL;
    GpRectF r={x,y,w,h},bounds={0};
    if(GdipCreateFont(family,pt,strong?FontStyleBold:FontStyleRegular,UnitPixel,&font)!=Ok) return 0;
    GdipCreateStringFormat(center?StringFormatFlagsNoWrap:StringFormatFlagsLineLimit,0,&fmt);
    GdipSetStringFormatTrimming(fmt,StringTrimmingEllipsisCharacter);
    if(center) {
        GdipSetStringFormatAlign(fmt,StringAlignmentCenter);
        GdipSetStringFormatLineAlign(fmt,StringAlignmentCenter);
    }
    if(measure) GdipMeasureString(g,value,-1,font,&r,fmt,&bounds,NULL,NULL);
    else {
        GdipCreateSolidFill(c,&brush);
        GdipDrawString(g,value,-1,font,&r,fmt,(GpBrush*)brush);
        GdipDeleteBrush((GpBrush*)brush);
    }
    GdipDeleteStringFormat(fmt);
    GdipDeleteFont(font);
    return bounded((int)ceilf(bounds.Height)+2,0,h);
}
static void button(GpGraphics *g,int i,const wchar_t *s,int x,int y,int w,int h,BOOL primary) {
    ARGB tint=card.kind==1?amber:green;
    actions[i]=(RECT){px(x),px(y),px(x+w),px(y+h)};
    pill(g,x,y,w,h,12,primary?(hover==i?ink:tint):(hover==i?0xffe1dfd8:0xfff4f2ec));
    text(g,s,x,y,w,h,13,TRUE,primary?white:tint,TRUE,FALSE);
}
static int compose(GpGraphics *g,BOOL measure) {
    const WireNote *n=&card.note;
    BOOL local=card.kind==0, approval=card.kind==1, brief=card.kind==3;
    BOOL buttons=!brief || n->callback[0];
    const wchar_t *title=n->title,*body=n->body;
    if((approval && !wcscmp(title,L"等待审批")) || (*body && !wcscmp(title,n->source))) title=L"";
    // Keep names, typed content and Agent-provided strings literal.
    if(local && !wcsncmp(n->id,L"local-",6)) {
        int preset=_wtoi(n->id+6);
        title=rule_string(preset,FALSE,title); body=rule_string(preset,TRUE,body);
    } else if(approval && !wcscmp(body,L"请回到会话查看并决定是否允许。")) body=tr(body);
    int y=direction>0?TAIL:0;
    int a=text(g,title,18,0,CARD_W-36,47,16,TRUE,ink,FALSE,TRUE);
    int b=text(g,body,18,0,CARD_W-36,84,14,FALSE,ink,FALSE,TRUE);
    int h=47+a+(a && b?3:0)+b+(buttons?46:15);
    if(measure) return h;
    ZeroMemory(actions,sizeof(actions));
    for(int i=4;i>0;i--) pill(g,5-i,y+5-i,CARD_W-10+i*2,h-10+i*2,17+i,0x0e4a4034);
    pill(g,4,y+3,CARD_W-8,h-8,18,white);
    pill(g,6,y+5,CARD_W-12,h-12,16,0xfffff9ec);
    if(direction) {
        int base=direction>0?y+6:y+h-8;
        GpPointF triangle[]={{tip-13,base},{tip+16,base},{tip-3,base-18*direction}};
        GpSolidFill *brush;
        GdipCreateSolidFill(0xfffff9ec,&brush);
        GdipFillPolygon(g,(GpBrush*)brush,triangle,3,FillModeWinding);
        GdipDeleteBrush((GpBrush*)brush);
    }
    int tag=approval?96:card.pending?148:230;
    tag=bounded((int)wcslen(n->source)*13+22,64,tag);
    pill(g,18,y+14,tag,23,12,n->sticky?0xfffce6d8:0xffddeee5);
    text(g,local?tr(n->source):n->source,19,y+14,tag-2,23,12,TRUE,n->sticky?amber:green,TRUE,FALSE);
    if(approval) {
        pill(g,25+tag,y+14,87,23,12,amber);
        text(g,tr(L"等待审批"),25+tag,y+14,87,23,12,TRUE,white,TRUE,FALSE);
    }
    if(card.pending>0) {
        wchar_t value[32];
        swprintf(value,32,tr(L"还有 %d 条"),card.pending);
        text(g,value,brief?189:220,y+14,88,23,12,FALSE,muted,TRUE,FALSE);
    }
    if(brief) button(g,DONE,L"×",279,y+11,28,28,FALSE);
    int top=y+44;
    if(a) text(g,title,18,top,CARD_W-36,a,16,TRUE,ink,FALSE,FALSE);
    if(b) text(g,body,18,top+a+(a?3:0),CARD_W-36,b,14,FALSE,ink,FALSE,FALSE);
    int row=y+h-46;
    if(local) {
        wchar_t label[48];
        swprintf(label,48,tr(L"%d 分钟后"),n->snooze);
        button(g,DONE,tr(L"✓ 已完成"),18,row,105,28,TRUE);
        button(g,LATER,label,130,row,106,28,FALSE);
    } else if(!brief) button(g,DONE,tr(L"知道了"),18,row,94,28,FALSE);
    if(n->callback[0]) button(g,OPEN,tr(approval?L"去审批 ↗":L"跳转会话 ↗"),179,row,126,28,approval);
    return h;
}
static void discard(void) {
    if(bitmapDC) {
        SelectObject(bitmapDC,original);
        DeleteObject(bitmap);
        DeleteDC(bitmapDC);
    }
    bitmapDC=NULL; bitmap=NULL; pixels=NULL;
}
static BOOL surface(float scale) {
    if(bitmapDC && density==scale) return TRUE;
    discard();
    density=scale;
    BITMAPINFO info={0};
    info.bmiHeader=(BITMAPINFOHEADER){.biSize=sizeof(BITMAPINFOHEADER),.biWidth=px(CARD_W),
        .biHeight=-px(MAX_H),.biPlanes=1,.biBitCount=32,.biCompression=BI_RGB};
    bitmapDC=CreateCompatibleDC(NULL);
    if(!bitmapDC) return FALSE;
    bitmap=CreateDIBSection(bitmapDC,&info,DIB_RGB_COLORS,(void**)&pixels,NULL,0);
    if(!bitmap) {discard();return FALSE;}
    original=SelectObject(bitmapDC,bitmap);
    return TRUE;
}
static BOOL paint(BOOL measure) {
    GpBitmap *img=NULL;
    GpGraphics *g=NULL;
    if(GdipCreateBitmapFromScan0(px(CARD_W),px(MAX_H),px(CARD_W)*4,
                                 PixelFormat32bppPARGB,pixels,&img)!=Ok) return FALSE;
    BOOL ok=GdipGetImageGraphicsContext((GpImage*)img,&g)==Ok;
    if(ok) {
        GdipSetPageUnit(g,UnitPixel);
        GdipScaleWorldTransform(g,density,density,MatrixOrderAppend);
        GdipSetSmoothingMode(g,SmoothingModeAntiAlias);
        GdipSetTextRenderingHint(g,TextRenderingHintAntiAliasGridFit);
        if(!measure) GdipGraphicsClear(g,0);
        height=compose(g,measure);
        GdipDeleteGraphics(g);
    }
    GdipDisposeImage((GpImage*)img);
    return ok;
}
static BOOL place(POINT pos) {
    POINT src={0};
    BLENDFUNCTION blend={AC_SRC_OVER,0,255,AC_SRC_ALPHA};
    return UpdateLayeredWindow(popup,NULL,&pos,&drawn,bitmapDC,&src,0,&blend,ULW_ALPHA);
}
static int target(POINT p) {
    for(int i=DONE;i<=OPEN;i++) if(PtInRect(&actions[i],p)) return i;
    return 0;
}
BOOL bubble_hit(POINT cursor) {
    return popup && IsWindowVisible(popup) && ScreenToClient(popup,&cursor) && target(cursor);
}
void bubble_hide(void) {
    if(popup && IsWindowVisible(popup)) ShowWindow(popup,SW_HIDE);
    pressed=revision=hover=0;
}
void bubble_close(void) {
    if(popup) DestroyWindow(popup);
    popup=NULL;
    discard();
}
static LRESULT CALLBACK dispatch(HWND w,UINT msg,WPARAM wp,LPARAM lp) {
    POINT point={GET_X_LPARAM(lp),GET_Y_LPARAM(lp)};
    switch(msg) {
    case WM_NCHITTEST:
        ScreenToClient(w,&point);
        return target(point)?HTCLIENT:HTTRANSPARENT;
    case WM_MOUSEACTIVATE: return MA_NOACTIVATE;
    case WM_SETCURSOR: SetCursor(LoadCursorW(NULL,IDC_HAND));return TRUE;
    case WM_MOUSEMOVE:
    case WM_MOUSELEAVE: {
        int next=msg==WM_MOUSELEAVE?0:target(point);
        if(next!=hover) {
            hover=next;
            TRACKMOUSEEVENT t={sizeof(t),TME_LEAVE,w,0};
            if(hover) TrackMouseEvent(&t);
            RECT frame;
            if(GetWindowRect(w,&frame) && paint(FALSE)) place((POINT){frame.left,frame.top});
        }
        return 0;
    }
    case WM_LBUTTONDOWN: pressed=target(point);pressRevision=revision;return 0;
    case WM_LBUTTONUP: {
        int id=pressed;
        pressed=0;
        if(!id || id!=target(point) || pressRevision!=revision || !revision) return 0;
        if(id==OPEN) {
            // Only shared-validated URLs, only as a direct button action.
            if(!panel_qa && card.note.callback[0]) ShellExecuteW(w,L"open",card.note.callback,NULL,NULL,SW_SHOWNORMAL);
        } else if(exchange(NOTE_RESPOND,id==LATER?-revision:revision,NULL,0)) bubble_hide();
        return 0;
    }
    case WM_APP+7:
        if(panel_qa && wp==4 && pixels) return pixels[4*(px(35)*drawn.cx+px(155))+3];
        if(panel_qa) return wp==0?direction:wp==1?card.kind:wp==2?actions[DONE].top:revision;
        break;
    case WM_APP+8:
        // PrintWindow returns black for UpdateLayeredWindow on some guests.
        // Expose only this QA process's own composited DIB, never the desktop.
        if(panel_qa && pixels && revision && wp==(WPARAM)drawn.cx && lp==drawn.cy) {
            wchar_t name[80];
            swprintf(name,80,L"Local\\Mikan.Speech.QA.%lu",GetCurrentProcessId());
            HANDLE mapping=OpenFileMappingW(FILE_MAP_WRITE,FALSE,name);
            if(!mapping) return 0;
            size_t bytes=(size_t)drawn.cx*drawn.cy*4;
            void *data=MapViewOfFile(mapping,FILE_MAP_WRITE,0,0,bytes);
            if(data) {memcpy(data,pixels,bytes);UnmapViewOfFile(data);}
            CloseHandle(mapping);
            return data!=NULL;
        }
        break;
    }
    return DefWindowProcW(w,msg,wp,lp);
}

void bubble_layout(HMONITOR monitor,POINT center,int side,float scale,BOOL onBar,POINT pointer) {
    int next=pet_exchange(NOTE_VIEW,revision,wall_time(),NULL,0,&card,sizeof(card));
    if(!next) {if(revision) bubble_hide();return;}
    if(!popup) {
        if(!graphics()) return;
        HINSTANCE app=GetModuleHandleW(NULL);
        WNDCLASSW cls={.hInstance=app,.lpfnWndProc=dispatch,
            .lpszClassName=panel_qa?L"Mikan.Speech.QA":L"Mikan.Speech"};
        RegisterClassW(&cls);
        popup=CreateWindowExW(WS_EX_LAYERED|WS_EX_TOOLWINDOW|WS_EX_NOACTIVATE|WS_EX_TOPMOST,
            cls.lpszClassName,L"Mikan",WS_POPUP,0,0,1,1,NULL,NULL,app,NULL);
        if(!popup) return;
    }
    MONITORINFO mi={.cbSize=sizeof(mi)};
    if(!GetMonitorInfoW(monitor,&mi)) {bubble_hide();return;}
    RECT work=mi.rcWork,frame;
    scale=fminf(scale,fminf((work.right-work.left)/(CARD_W+24.f),(work.bottom-work.top)/(MAX_H+24.f)));
    BOOL changed=next!=revision || scale!=density;
    if(!GetWindowRect(popup,&frame)) return;
    BOOL pinned=card.note.placement==2;
    float size=side*3.55f/6.4f;
    if(changed) {
        pressed=hover=0;
        if(!surface(scale) || !paint(TRUE)) {bubble_hide();return;}
    }
    InflateRect(&work,-px(12),-px(12));
    drawn=(SIZE){px(CARD_W),px(height+(pinned?0:TAIL))};
    // Win32 向下为正。换成逻辑点后沿用 Core 的猫咪净空与停靠顺序。
    WireBubble box={.x=center.x/density,.y=-center.y/density,.size=size/density,
        .width=drawn.cx/density,.height=drawn.cy/density,.left=work.left/density,
        .right=work.right/density,.bottom=-work.bottom/density,.top=-work.top/density,
        .onTop=onBar && center.y<(work.top+work.bottom)/2,.pinned=pinned};
    if(!pet_exchange(NOTE_LAYOUT,0,0,&box,sizeof(box),&box,sizeof(box))) {bubble_hide();return;}
    // Swift 已按当前姿态算好脚掌、面板和头饰的边界，悬停期间同样不得遮住它们。
    if(!changed && !onBar && !pinned && IsWindowVisible(popup)) {
        RECT cat={(LONG)floorf(box.catLeft*density),(LONG)floorf(-box.catTop*density),
                  (LONG)ceilf(box.catRight*density),(LONG)ceilf(-box.catBottom*density)},cross;
        RECT hoverZone=frame;
        InflateRect(&hoverZone,px(38),px(38));
        if(PtInRect(&hoverZone,pointer) && !IntersectRect(&cross,&frame,&cat) &&
           frame.left>=mi.rcWork.left && frame.right<=mi.rcWork.right &&
           frame.top>=mi.rcWork.top && frame.bottom<=mi.rcWork.bottom) return;
    }
    int x=px(box.x),y=px(-box.y)-drawn.cy,dir=box.direction;
    int offset=dir?bounded((int)lroundf(box.tip),32,CARD_W-34):0;
    if(changed || direction!=dir || tip!=offset) {
        direction=dir; tip=offset;
        if(!paint(FALSE) || !place((POINT){x,y})) {bubble_hide();return;}
    } else if(x!=frame.left || y!=frame.top) {
        SetWindowPos(popup,NULL,x,y,0,0,SWP_NOACTIVATE|SWP_NOSIZE|SWP_NOZORDER);
    }
    revision=next;
    if(!IsWindowVisible(popup)) ShowWindow(popup,SW_SHOWNOACTIVATE);
}
