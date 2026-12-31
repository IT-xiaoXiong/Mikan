#define UNICODE
#define _UNICODE
#define COBJMACROS
#include <windows.h>
#include <windowsx.h>
#include <shlwapi.h>
#include <gdiplus.h>
#include <mmsystem.h>
#include <stdio.h>
#include <math.h>
#include <shellapi.h>
#include "panel.h"
#include "studio.h"
#include "agenda.h"
#include "agent.h"
#include "office.h"
#include "companion.h"
#include "product.h"
#include "translations.h"
#include "renderer.h"
#include "extras.h"
#include "items.h"

// All coordinates below are device-independent pixels. Only this ordinary
// top-level window takes focus. The pet and pointer decoration stay passive.
enum { W=762, H=510, R=350, NAME=1, SIZE_ID, ENERGY, VOLUME, LISTEN, INVITE_ID,
       CALL, RESET_NAME, MORE, NATURE, TRY_KEYS, SWITCH_INTERACTION, STRICT_TYPING, TAB=20, CAT=30, SHOW=94, TOGGLE=100, WAIT=140,
       MARKER=160, COMPANY=170, BUBBLES=180, SPEED=190, STRIDE=200, SCOPE=210, LESSON=220, GUIDE_OPEN=232, GUIDE_BACK=233, ACCESSORY=240,
       LANG=250, SHORTCUT=260, FULLSCREEN, EXCLUSIONS, START_UP, UPDATE_AUTO, UPDATE_MANUAL, GITHUB, GITEE,
       HOVER_STYLE=270, HOVER_DELAY=280, BAR_SIZE=290, BAR_AVOID=300, BAR_OPTION=310, PERFORM=320, SHUFFLE, TAIL=330, BAR_FILTER=340, BAR_CUSTOM_SIZE=350 };
static const wchar_t *names[]={L"蜜柑",L"奶茶",L"银灰",L"小黑",L"桃酥",L"银杏",L"云朵",L"芝麻糊",L"花卷",L"可可",L"雪梨",L"年糕",L"芋泥",L"栗子"};
static const wchar_t *english[]={L"M I K A N",L"M I L K   T E A",L"S M O K E",L"M I D N I G H T",L"P E A C H",L"G I N K G O",
    L"C L O U D",L"S E S A M E",L"H A N A M I",L"C O C O A",L"O P A L",L"T O A S T",L"L I L A C",L"C H E S T N U T"};
static const wchar_t *fur[]={L"橘白虎斑",L"奶茶色",L"银灰色",L"黑色",L"蜜桃色",L"长毛银渐层",L"蓝双色布偶",L"黑白燕尾服",L"三花短尾",L"暹罗重点色",L"异瞳白长毛",L"短腿金虎斑",L"丁香灰折耳",L"中华狸花猫"};
static const int waits[]={10,20,45,60,120,300};
static const wchar_t *key=L"Software\\Mikan\\Desktop";
enum { CAT_PAGE, INTERACTION_PAGE, PLAY_PAGE, WORK_PAGE, SECTION_COUNT };
static const wchar_t *tabs[SECTION_COUNT]={L"猫咪",L"互动",L"乐园",L"办公"};
#include "demos.h"
static const wchar_t *characters[]={L"默认",L"黏人",L"调皮",L"胆小",L"慵懒",L"好奇",L"高冷"};
static const int defaults[]={5,4,6,3,1,4,1,2,5,1,6,2,4,2};
static const int quick[]={4,13,12,7};
static const wchar_t *companies[]={L"黏人",L"自由",L"安静"};
static const wchar_t *tips[]={L"跟着指针跑，偶尔自己逛逛、吃饭或玩玩具。",L"满屏散步、奔跑和休息，偶尔来找你。",L"常在屏幕底边两侧休息，偶尔换个位置或来找你。"};
_Static_assert(ARRAYSIZE(demos)==DEMO_COUNT && ARRAYSIZE(lessons)==LESSON_COUNT && ARRAYSIZE(names)==CAT_COUNT &&
    ARRAYSIZE(defaults)==CAT_COUNT && ARRAYSIZE(english)==CAT_COUNT && ARRAYSIZE(fur)==CAT_COUNT &&
    CAT+CAT_COUNT<=SHOW && SHOW+4<=TOGGLE && TOGGLE+SOUND<WAIT,
    "Windows catalog or settings control IDs are out of date");
const ARGB ink=0xff302e2b, muted=0xff716e69, white=0xffffffff, track=0xffefefeb;
static const ARGB accents[]={0xffba561f,0xff995630,0xff416b8c,0xff565175,0xffb94e55,0xff087e73,0xff4160a1,0xff514878,0xff9a451d,0xff75443a,0xff597890,0xff995022,0xff745b86,0xff764126};
static const ARGB pastels[]={0xffffd4ab,0xffead1b9,0xffc9dbea,0xffd8d5eb,0xffffd1cf,0xffc0e2da,0xffc1d9f0,0xffd4cfeb,0xffffd6b8,0xffffe1ca,0xffcbdeef,0xffffd397,0xffe1ceed,0xffebd3b7};
_Static_assert(ARRAYSIZE(accents)==CAT_COUNT && ARRAYSIZE(pastels)==CAT_COUNT,"Missing palette");
static ULONG_PTR gdi;
static GpImage *strip;
static IStream *stream;
GpFontFamily *family;
HWND panel;
static HWND edit,marker;
static HFONT editFont;
static HINSTANCE app;
static WNDPROC editProc;
static int section,mode,hot,focus,drag,editing,lastCoat=-1,lesson=-1;
static BOOL showHabits,showAgenda;
static int barDemo;
static const int sizeOrder[]={0,2,1,3};
static BOOL habits_page(void) { return section==INTERACTION_PAGE && showHabits; }
float ratio;
static ULONGLONG start, soundAt;
BOOL panel_qa;
static BOOL practicing;
static int markerStyle,markerSide;
static BYTE audio[sizeof(cue6)];
Preferences prefs={.coat=0,.size=86,.customBarSize=64,.flags=31,.energy=85,.wait=10,.volume=32,.speed=1,.stride=1,.scope=BOTH,.hoverDelay=1};

BOOL in_english(void) {
    return prefs.language==2 || (!prefs.language && PRIMARYLANGID(GetUserDefaultUILanguage())!=LANG_CHINESE);
}
HWND dialog_item(HWND dialog,int id,const wchar_t *type,const wchar_t *text,
                 DWORD style,int x,int y,int width,int height) {
    RECT r={x,y,x+width,y+height};
    MapDialogRect(dialog,&r);
    HWND control=CreateWindowExW(lstrcmpW(type,L"EDIT")==0?WS_EX_CLIENTEDGE:0,type,text,WS_CHILD|WS_VISIBLE|style,
        r.left,r.top,r.right-r.left,r.bottom-r.top,dialog,(HMENU)(INT_PTR)id,GetModuleHandleW(NULL),NULL);
    if(control) SendMessageW(control,WM_SETFONT,SendMessageW(dialog,WM_GETFONT,0,0),TRUE);
    return control;
}

const wchar_t *tr(const wchar_t *s) {
    if (!in_english()) return s;
    int lo=0,hi=ARRAYSIZE(strings);
    while (lo<hi) {
        int mid=(lo+hi)/2;
        int sign=wcscmp(s,strings[mid].source);
        if (sign==0) return strings[mid].translation;
        if (sign<0) hi=mid; else lo=mid+1;
    }
    return s;
}
const wchar_t *pet_name(int i) {return prefs.names[i][0] ? prefs.names[i] : tr(names[i]);}


// A per-appearance DWORD keeps the frozen Options9 and the share code intact.
static wchar_t lifeID[56];
static uint32_t lastNote;
static BOOL deferWrite;
void life_forget(uint32_t localID) {
    if(panel_qa || !localID) return;
    wchar_t name[56];
    swprintf(name,ARRAYSIZE(name),L"Life1-custom-%u",localID);
    RegDeleteKeyValueW(HKEY_CURRENT_USER,key,name);
}
void life_clock(double now) {
    static int lastOfficial=-1;
    static uint32_t lastCustom;
    static double due;
    int index=studio_active();
    uint32_t custom=index>=0 ? studio_cat(index)->localID : 0;
    int official=custom ? -1 : prefs.coat;
    BOOL changed=lastOfficial!=official || lastCustom!=custom;
    if(!changed && now<due) return;
    due=now+45;
    deferWrite=FALSE;
    SYSTEMTIME stamp;
    GetLocalTime(&stamp);
    float hour=(float)floor(wall_time()/3600);
    if(changed) {
        lastOfficial=official;
        lastCustom=custom;
        if(custom) swprintf(lifeID,ARRAYSIZE(lifeID),L"Life1-custom-%u",custom);
        else swprintf(lifeID,ARRAYSIZE(lifeID),L"Life1-official-%d",official);
        DWORD bytes=sizeof(lastNote);
        if(panel_qa || RegGetValueW(HKEY_CURRENT_USER,key,lifeID,RRF_RT_REG_DWORD,NULL,&lastNote,&bytes)!=ERROR_SUCCESS)
            lastNote=0;
        pet_event(LIFE_RESTORE,(int)lastNote,hour,0);
    }
    pet_event(LIFE_CLOCK,stamp.wHour,hour,0);
}

void life_save(uint32_t note) {
    if(panel_qa || !lifeID[0] || note==lastNote || deferWrite) return;
    if(RegSetKeyValueW(HKEY_CURRENT_USER,key,lifeID,REG_DWORD,&note,sizeof(note))==ERROR_SUCCESS)
        lastNote=note;
    else deferWrite=TRUE; // Retry on the next clock update, never on every frame.
}

void settings_load(void) {
    panel_qa = GetEnvironmentVariableW(L"MIKAN_WINDOW_TEST",NULL,0)>0;
    if (panel_qa) { prefs.language=1; return; }
    Options9 stored={0};
    const wchar_t *versions[]={L"Options9",L"Options8",L"Options7",L"Options6",L"Options5",L"Options4",L"Options3",L"Options2",L"Options1"};
    const DWORD sizes[]={sizeof(stored),OPTIONS8_BYTES,OPTIONS7_BYTES,OPTIONS6_BYTES,OPTIONS5_BYTES,OPTIONS4_BYTES,OPTIONS3_BYTES,OPTIONS2_BYTES,LEGACY_BYTES};
    for (unsigned i=0;i<ARRAYSIZE(versions);++i) {
        DWORD bytes=sizes[i];
        LSTATUS result=RegGetValueW(HKEY_CURRENT_USER,key,versions[i],RRF_RT_REG_BINARY,NULL,&stored,&bytes);
        if (result==ERROR_FILE_NOT_FOUND) continue;
        if (result==ERROR_SUCCESS && bytes==sizes[i]) decode_options(&prefs,&stored,bytes);
        break;
    }
    DWORD custom, bytes=sizeof(custom);
    if(RegGetValueW(HKEY_CURRENT_USER,key,L"TopCustomSize1",RRF_RT_REG_DWORD,NULL,&custom,&bytes)==ERROR_SUCCESS)
        prefs.customBarSize=bounded((int)custom,32,184);
    DWORD selected;
    bytes=sizeof(selected);
    if(RegGetValueW(HKEY_CURRENT_USER,key,L"ActiveCoat1",RRF_RT_REG_DWORD,NULL,&selected,&bytes)==ERROR_SUCCESS &&
       selected<CAT_COUNT) prefs.coat=(int)selected;
    for(int i=0;i<CAT_COUNT;++i) {
        wchar_t id[40];
        swprintf(id,ARRAYSIZE(id),L"CatPreference1-%d",i);
        CatPreference record;
        bytes=sizeof(record);
        if(RegGetValueW(HKEY_CURRENT_USER,key,id,RRF_RT_REG_BINARY,NULL,&record,&bytes)!=ERROR_SUCCESS ||
           bytes!=sizeof(record)) continue;
        memcpy(prefs.names[i],record.name,sizeof(record.name));
        prefs.names[i][25]=0;
        prefs.nature[i]=bounded(record.nature,0,6);
        prefs.tails[i]=bounded(record.tail,0,3);
    }
}

void settings_save(void) {
    if (panel_qa) return;
    HKEY storage;
    if (RegCreateKeyExW(HKEY_CURRENT_USER,key,0,NULL,REG_OPTION_NON_VOLATILE,KEY_SET_VALUE,
                        NULL,&storage,NULL)==ERROR_SUCCESS) {
        Options9 stored=encode_options9(&prefs);
        RegSetValueExW(storage,L"Options9",0,REG_BINARY,(const BYTE*)&stored,sizeof(stored));
        RegSetValueExW(storage,L"TopCustomSize1",0,REG_DWORD,(const BYTE*)&prefs.customBarSize,sizeof(prefs.customBarSize));
        RegSetValueExW(storage,L"ActiveCoat1",0,REG_DWORD,(const BYTE*)&prefs.coat,sizeof(prefs.coat));
        // 稳定编号来自 Coat.rawValue，单独写值可保留新版本才认识的猫。
        for(int i=0;i<CAT_COUNT;++i) {
            wchar_t id[40];
            swprintf(id,ARRAYSIZE(id),L"CatPreference1-%d",i);
            CatPreference record={.nature=prefs.nature[i],.tail=prefs.tails[i]};
            memcpy(record.name,prefs.names[i],sizeof(record.name));
            RegSetValueExW(storage,id,0,REG_BINARY,(const BYTE*)&record,sizeof(record));
        }
        RegCloseKey(storage);
    }
}

BOOL settings_has_pointer(POINT point) {
    RECT r;
    return panel && !IsIconic(panel) && GetForegroundWindow()==panel &&
           GetWindowRect(panel,&r) && PtInRect(&r,point);
}

void play_cue(int id) {
    static const BYTE *clips[]={cue1,cue2,cue3,cue4,cue5,cue6,cue7,cue8,cue9,cue10,cue11,cue12,cue13,cue14,cue15,cue16,cue17,cue18,cue19,cue20};
    static const size_t bytes[]={sizeof(cue1),sizeof(cue2),sizeof(cue3),sizeof(cue4),sizeof(cue5),sizeof(cue6),sizeof(cue7),sizeof(cue8),sizeof(cue9),sizeof(cue10),sizeof(cue11),sizeof(cue12),sizeof(cue13),sizeof(cue14),sizeof(cue15),sizeof(cue16),sizeof(cue17),sizeof(cue18),sizeof(cue19),sizeof(cue20)};
    if (id<=0 || id>(int)ARRAYSIZE(clips) || GetTickCount64()-soundAt<105 || !prefs.volume) return;
    soundAt=GetTickCount64();
    int n=(int)bytes[id-1];
    if (n<44 || n>(int)sizeof(audio)) return;
    PlaySoundW(NULL,NULL,0);
    memcpy(audio,clips[id-1],n);
    if (id==5 || id==6 || id==10 || id==15 || id==17 || id==18 || id==19) {
        DWORD rate=22800+(prefs.coat*877+1200)%2400, bytesPerSecond=rate*2;
        memcpy(audio+24,&rate,sizeof(rate));
        memcpy(audio+28,&bytesPerSecond,sizeof(bytesPerSecond));
    }
    for(int j=44;j<n;j+=2) {
        short s;
        memcpy(&s,audio+j,2);
        s=(short)((int)s*prefs.volume/100);
        memcpy(audio+j,&s,2);
    }
    PlaySoundW((LPCWSTR)audio,NULL,SND_ASYNC|SND_MEMORY|SND_NODEFAULT);
}

BOOL graphics(void) {
    if (gdi) return TRUE;
    GdiplusStartupInput init={.GdiplusVersion=1};
    if (GdiplusStartup(&gdi,&init,NULL)!=Ok) return FALSE;
    if (GdipCreateFontFamilyFromName(L"Microsoft YaHei UI",NULL,&family)!=Ok)
        GdipGetGenericFontFamilySansSerif(&family);
    stream=SHCreateMemStream(faces,sizeof(faces));
    if (stream) GdipLoadImageFromStream(stream,&strip);
    return TRUE;
}
// Only active objects own a DIB and a transparent, non-activating window.
// Both layers share the atlas and retain their own drawing cache.
static GpImage *atlas;
static IStream *itemStream;
typedef struct {
    HWND window;
    HDC dc;
    HGDIOBJ oldBitmap;
    HBITMAP bitmap;
    BYTE *bits;
    int painted, capacity;
    RECT previous;
    BYTE alpha;
} ItemLayer;
static ItemLayer layers[2]={{.painted=-1},{.painted=-1}};

static BOOL item_draw(GpGraphics *g,int index,int x,int y,int side) {
    if(index<0 || index>=ITEM_COUNT || side<=0) return FALSE;
    if(!atlas) {
        if(!itemStream) itemStream=SHCreateMemStream(itemFrames,sizeof(itemFrames));
        if(!itemStream || GdipLoadImageFromStream(itemStream,&atlas)!=Ok) return FALSE;
    }
    return GdipDrawImageRectRectI(g,atlas,x,y,side,side,index%ITEM_COLUMNS*ITEM_PX,
            index/ITEM_COLUMNS*ITEM_PX,ITEM_PX,ITEM_PX,UnitPixel,NULL,NULL,NULL)==Ok;
}

static void discard_item(ItemLayer *layer) {
    if(layer->bitmap) {
        SelectObject(layer->dc,layer->oldBitmap);
        DeleteObject(layer->bitmap);
        layer->bitmap=NULL;
    }
    if(layer->dc) {DeleteDC(layer->dc);layer->dc=NULL;}
    layer->capacity=0;
    layer->painted=-1;
}

static void update_layer(ItemLayer *layer,const PetItem *item,POINT origin,float scale) {
    if(!item || item->index<0 || item->alpha<0.004f || item->size<=0) {
        if(layer->window && IsWindowVisible(layer->window)) ShowWindow(layer->window,SW_HIDE);
        return;
    }
    if(!graphics()) return;
    if(!layer->window)
        layer->window=CreateWindowExW(WS_EX_LAYERED|WS_EX_TOOLWINDOW|WS_EX_NOACTIVATE|WS_EX_TRANSPARENT|WS_EX_TOPMOST,
                L"STATIC",layer==layers ? (panel_qa?L"Mikan.Prop.QA":L"Mikan.Prop") :
                (panel_qa?L"Mikan.ExtraProp.QA":L"Mikan.ExtraProp"),WS_POPUP,0,0,1,1,NULL,NULL,GetModuleHandleW(NULL),NULL);
    if(!layer->window) return;
    int side=bounded((int)lroundf(item->size*scale),4,1024);
    int index=(int)item->index;
    BYTE alpha=(BYTE)lroundf(255*item->alpha);
    POINT dst={origin.x+(int)lroundf(item->x*scale)-side/2,origin.y-(int)lroundf(item->y*scale)-side/2};
    if(layer->painted==index && layer->previous.right==side && layer->previous.left==dst.x && layer->previous.top==dst.y &&
            layer->alpha==alpha && IsWindowVisible(layer->window)) return;
    if(side>layer->capacity) {
        discard_item(layer);
        int n=(side+63)&~63;
        BITMAPINFO info={.bmiHeader={.biSize=sizeof(BITMAPINFOHEADER),.biWidth=n,.biHeight=-n,
                                    .biPlanes=1,.biBitCount=32,.biCompression=BI_RGB}};
        layer->dc=CreateCompatibleDC(NULL);
        layer->bitmap=CreateDIBSection(layer->dc,&info,DIB_RGB_COLORS,(void**)&layer->bits,NULL,0);
        if(!layer->dc || !layer->bitmap) {discard_item(layer);return;}
        layer->oldBitmap=SelectObject(layer->dc,layer->bitmap);
        layer->capacity=n;
    }
    if(index!=layer->painted || side!=layer->previous.right) {
        GpBitmap *dest;
        GpGraphics *g;
        if(GdipCreateBitmapFromScan0(side,side,4*layer->capacity,PixelFormat32bppPARGB,layer->bits,&dest)!=Ok) return;
        BOOL ok=FALSE;
        if(GdipGetImageGraphicsContext((GpImage*)dest,&g)==Ok) {
            GdipGraphicsClear(g,0);
            GdipSetInterpolationMode(g,InterpolationModeHighQualityBilinear);
            ok=item_draw(g,index,0,0,side);
            GdipDeleteGraphics(g);
        }
        GdipDisposeImage((GpImage*)dest);
        if(!ok) return;
    }
    SIZE size={side,side};
    POINT src={0};
    BLENDFUNCTION blend={AC_SRC_OVER,0,alpha,AC_SRC_ALPHA};
    if(!UpdateLayeredWindow(layer->window,NULL,&dst,&size,layer->dc,&src,0,&blend,ULW_ALPHA)) return;
    layer->previous=(RECT){dst.x,dst.y,side,side};
    layer->painted=index;
    layer->alpha=alpha;
    if(!IsWindowVisible(layer->window)) ShowWindow(layer->window,SW_SHOWNOACTIVATE);
}

void item_update(const PetFrame *f,POINT origin,float scale) {
    PetItem main={0};
    if(f) main=(PetItem){f->item,f->itemX,f->itemY,f->itemSize,f->itemAlpha};
    update_layer(&layers[0],f?&main:NULL,origin,scale);
    update_layer(&layers[1],f?&f->extra:NULL,origin,scale);
}

void pill(GpGraphics *g,float x,float y,float w,float h,float radius,ARGB color) {
    if(w<=0 || h<=0) return;
    float d=fminf(radius*2,fminf(w,h));
    GpSolidFill *brush;
    GdipCreateSolidFill(color,&brush);
    if (d<=0) GdipFillRectangle(g,(GpBrush*)brush,x,y,w,h);
    else if(d==w && d==h) GdipFillEllipse(g,(GpBrush*)brush,x,y,w,h);
    else {
        GpPath *p;
        GdipCreatePath(FillModeWinding,&p);
        GdipAddPathArc(p,x,y,d,d,180,90);
        GdipAddPathArc(p,x+w-d,y,d,d,270,90);
        GdipAddPathArc(p,x+w-d,y+h-d,d,d,0,90);
        GdipAddPathArc(p,x,y+h-d,d,d,90,90);
        GdipClosePathFigure(p);
        GdipFillPath(g,(GpBrush*)brush,p);
        GdipDeletePath(p);
    }
    GdipDeleteBrush((GpBrush*)brush);
}

void marker_update(POINT p,float scale,BOOL visible) {
    if (!visible || !prefs.marker) {
        if (marker && IsWindowVisible(marker)) ShowWindow(marker,SW_HIDE);
        return;
    }
    if (!graphics()) return;
    if (!marker) marker=CreateWindowExW(WS_EX_LAYERED|WS_EX_TRANSPARENT|WS_EX_TOOLWINDOW|
        WS_EX_NOACTIVATE|WS_EX_TOPMOST,L"STATIC",NULL,WS_POPUP,0,0,1,1,NULL,NULL,GetModuleHandleW(NULL),NULL);
    int n=(int)lroundf(26*scale);
    int x=p.x-n-(int)lroundf(6*scale), y=p.y-n-(int)lroundf(6*scale);
    if (markerStyle!=prefs.marker || markerSide!=n) {
        BITMAPINFO info={.bmiHeader={.biSize=sizeof(BITMAPINFOHEADER),.biWidth=n,.biHeight=-n,
                         .biPlanes=1,.biBitCount=32,.biCompression=BI_RGB}};
        BYTE *data;
        HDC dc=CreateCompatibleDC(NULL);
        HBITMAP bitmap=CreateDIBSection(dc,&info,DIB_RGB_COLORS,(void**)&data,NULL,0);
        if(!bitmap) { DeleteDC(dc); return; }
        HGDIOBJ old=SelectObject(dc,bitmap);
        GpBitmap *image;
        GpGraphics *g;
        GdipCreateBitmapFromScan0(n,n,n*4,PixelFormat32bppPARGB,data,&image);
        GdipGetImageGraphicsContext((GpImage*)image,&g);
        GdipGraphicsClear(g,0);
        GdipSetSmoothingMode(g,SmoothingModeAntiAlias);
        GdipScaleWorldTransform(g,scale,scale,MatrixOrderAppend);
        const float spots[][3]={{8,12,11},{3,8,5},{8,3,5},{14,3,5},{19,8,5}};
        for(int pass=0; pass<2; ++pass) for(int j=0;j<(prefs.marker==1?1:5);++j){
            float pad=pass?0:1.4f, d=spots[j][2]+2*pad;
            pill(g,spots[j][0]-pad,spots[j][1]-pad,d,d,d,pass?0xffed8539:white);
        }
        GdipDeleteGraphics(g);
        GdipDisposeImage((GpImage*)image);
        POINT dst={x,y},src={0};
        SIZE s={n,n}; BLENDFUNCTION blend={AC_SRC_OVER,0,255,AC_SRC_ALPHA};
        UpdateLayeredWindow(marker,NULL,&dst,&s,dc,&src,0,&blend,ULW_ALPHA);
        SelectObject(dc,old); DeleteObject(bitmap); DeleteDC(dc);
        markerStyle=prefs.marker; markerSide=n;
    }
    SetWindowPos(marker,HWND_TOPMOST,x,y,0,0,SWP_NOSIZE|SWP_SHOWWINDOW|SWP_NOACTIVATE);
}

typedef struct {int id,x,y,w,h;} Control;
static Control controls[64];
static int count;
static GpGraphics *canvas;
ARGB accent;

void raw_label(const wchar_t *s,float x,float y,float w,float h,float size,int weight,int align,ARGB color) {
    GpFont *font=NULL;
    GpStringFormat *format=NULL;
    GpSolidFill *brush=NULL;
    GpRectF box={x,y,w,h};
    GdipCreateFont(family,size,weight?FontStyleBold:FontStyleRegular,UnitPixel,&font);
    GdipCreateSolidFill(color,&brush);
    GdipCreateStringFormat(StringFormatFlagsNoWrap,0,&format);
    GdipSetStringFormatAlign(format,align);
    GdipSetStringFormatLineAlign(format,StringAlignmentCenter);
    GdipSetStringFormatTrimming(format,StringTrimmingEllipsisCharacter);
    if (in_english() && w<260 && size>=11) {
        GpRectF available={0,0,2048,h}, measured;
        if (GdipMeasureString(canvas,s,-1,font,&available,format,&measured,NULL,NULL)==Ok && measured.Width>w-1) {
            GdipDeleteFont(font);
            float adjusted=fmaxf(9.25f,size*(w-2)/measured.Width);
            GdipCreateFont(family,adjusted,weight?FontStyleBold:FontStyleRegular,UnitPixel,&font);
        }
    }
    GdipDrawString(canvas,s,-1,font,&box,format,(GpBrush*)brush);
    GdipDeleteBrush((GpBrush*)brush);
    GdipDeleteStringFormat(format);
    GdipDeleteFont(font);
}
void label(const wchar_t *s,float x,float y,float w,float h,float size,int weight,int align,ARGB color) {
    raw_label(tr(s),x,y,w,h,size,weight,align,color);
}
void box(int x,int y,int w,int h,int r,ARGB c){pill(canvas,x,y,w,h,r,c);}
void hit(int id,int x,int y,int w,int h) {
    if (count < (int)ARRAYSIZE(controls)) controls[count++]=(Control){id,x,y,w,h};
    if (focus==id) {
        GpPen *pen;
        GdipCreatePen1(accent,1.3f,UnitPixel,&pen);
        GdipDrawRectangle(canvas,pen,x+1,y+1,w-2,h-2);
        GdipDeletePen(pen);
    }
}
void segmented(const wchar_t **labels,int first,int n,int value,int x,int y,int w,int h,int font) {
    box(x,y,w,h,h/2,first==SHOW?0x78ffffff:track);
    for (int j=0;j<n;++j) {
        int a=x+4+j*(w-8)/n,b=x+4+(j+1)*(w-8)/n;
        if(j==value || hot==first+j) box(a,y+4,b-a,h-8,h/2,j==value?white:0x93ffffff);
        label(labels[j],a,y,b-a,h,font,j==value,1,j==value?accent:ink);
        hit(first+j,a,y+2,b-a,h-4);
    }
}
static void toggle(const wchar_t *title,int x,int y,int w,int flag) {
    BOOL on=prefs.flags&flag;
    BOOL disabled=flag==TYPING && prefs.company==FOLLOW && !(prefs.flags&HABITS);
    label(title,x,y,w-45,32,15,1,0,disabled?0xffaaa9a5:ink);
    box(x+w-42,y+5,42,23,13,disabled?0xffe6e4e0:on?accent:0xffc2c4bf);
    box(x+w-(on?22:39),y+8,17,17,9,white);
    if(!disabled) hit(TOGGLE+flag,x,y,w,32);
}
void slider(int id,const wchar_t *text,int y,int value) {
    wchar_t v[32];
    if(id==ENERGY) swprintf(v,32,tr(L"最高 %d pt/s"),(int)lroundf(topSpeed));
    else swprintf(v,32,id==SIZE_ID?L"%d pt":L"%d%%",value);
    float t=id==SIZE_ID?(value-56)/128.f:value/100.f;
    int x=L+9+(int)lroundf(t*(RW-18));
    label(text,L,y,260,24,15,1,0,ink);
    label(v,L+209,y,RW-209,24,14,1,2,accent);
    box(L+8,y+41,RW-16,5,3,0xffe6e6e2);
    box(L+8,y+41,x-L-8,5,3,accent);
    box(x-11,y+33,22,22,11,0x22938573);
    box(x-10,y+33,20,20,10,accent);
    box(x-7,y+36,14,14,7,white);
    hit(id,L,y+27,RW,32);
}
void action(int id,const wchar_t *s,int x,int y,int w,BOOL filled) {
    ARGB c=filled?accent:track;
    if(hot==id) c=filled?0xff38332e:0xffe5e7e1;
    box(x,y,w,36,18,c);
    label(s,x,y,w,36,14,1,1,filled?white:ink);
    hit(id,x,y,w,36);
}
void heading(const wchar_t *l,const wchar_t *r,int y) {
    label(l,L,y,RW-100,26,15,1,0,ink);
    label(r,L+RW-160,y,160,26,13,0,2,muted);
}
static void cats(void) {
    BOOL custom=studio_active()>=0;
    label(L"选择猫咪",L,60,110,34,15,1,0,ink);
    if(studio_count()) action(MY_CATS,L"我的猫 ▾",L+104,59,106,custom);
    action(STUDIO_OPEN,L"捏猫工坊 ›",L+217,59,133,!custom);
    for(int i=0;i<CAT_COUNT;i++) {
        int x=L+1+i%7*50, y=111+i/7*72;
        if((!custom && i==prefs.coat) || hot==CAT+i) {
            box(x,y,48,48,24,(!custom && i==prefs.coat)?accent:0xffdeddd8);
            box(x+2,y+2,44,44,22,white);
        }
        if(strip) {
            GpPath *circle;
            GdipCreatePath(FillModeWinding,&circle);
            GdipAddPathEllipse(circle,x+4,y+4,40,40);
            GdipSetClipPath(canvas,circle,CombineModeReplace);
            GdipDrawImageRectRectI(canvas,strip,x+4,y+4,40,40,i*144,0,144,144,UnitPixel,NULL,NULL,NULL);
            GdipResetClip(canvas);
            GdipDeletePath(circle);
        }
        raw_label(pet_name(i),x-1,y+47,50,22,in_english()?11:12,(!custom && i==prefs.coat),1,(!custom && i==prefs.coat)?accent:ink);
        hit(CAT+i,x,y,48,68);
    }
    if(custom) {
        action(STUDIO_PICK,L"编辑这只猫",L,260,176,FALSE);
    } else {
        int choice=prefs.nature[prefs.coat];
        wchar_t caption[40];
        swprintf(caption,40,L"%ls%ls  ▾",tr(characters[choice?choice:defaults[prefs.coat]]),choice?L"":tr(L" · 默认"));
        label(in_english()?L"Trait":L"性格",L,262,53,32,15,1,0,ink);
        action(NATURE,caption,L+55,260,142,FALSE);
    }
    slider(SIZE_ID,L"猫咪大小",297,prefs.size);
    const wchar_t *lengths[]={custom?L"未指定":L"原样",L"短尾",L"标准",L"长尾"};
    int length=custom?(studio_shown()->flags>>2)&3:coat_tail(&prefs);
    label(L"尾巴长度",L,356,82,31,14,1,0,ink);
    segmented(lengths,TAIL,4,length,L+85,356,RW-85,31,12);
    const wchar_t *accessories[]={L"无",L"小蜜柑",L"蝴蝶结"};
    label(L"配饰",L,392,82,32,14,1,0,ink);
    if(custom) action(STUDIO_OPEN,L"去工坊搭配",L+85,390,RW-85,FALSE);
    else segmented(accessories,ACCESSORY,3,prefs.accessory,L+85,392,RW-85,32,14);
    toggle(L"奶白描边",L+208,262,RW-208,OUTLINE);
    label(L"光标",L,428,75,32,15,1,0,ink);
    const wchar_t *styles[]={L"系统",L"圆点",L"爪印"};
    segmented(styles,MARKER,3,prefs.marker,L+85,428,RW-85,32,14);
}
static void behavior(void) {
    const wchar_t *speeds[]={L"原速",L"轻快",L"飞奔"};
    const wchar_t *strides[]={L"小步",L"舒展",L"大步"};
    label(L"追赶速度",L,86,94,34,15,1,0,ink);
    segmented(speeds,SPEED,3,prefs.speed,L+96,86,RW-96,34,14);
    label(L"步幅",L,126,94,34,15,1,0,ink);
    segmented(strides,STRIDE,3,prefs.stride,L+96,126,RW-96,34,14);
    slider(ENERGY,L"动作活力与摆尾",162,prefs.energy);
    const wchar_t *periods[]={L"10 秒",L"20 秒",L"45 秒",L"1 分",L"2 分",L"5 分"};
    int i=0; while(i<5 && waits[i]!=prefs.wait) i++;
    label(L"空闲多久后睡觉",L,222,108,29,13,1,0,ink);
    segmented(periods,WAIT,6,i,L+108,222,RW-108,30,12);
    toggle(L"滚轮互动",L,254,154,ROLL);
    toggle(L"晃动摔倒",L+190,254,160,STUMBLE);
    const wchar_t *styles[]={L"实体让位",L"局部擦除",L"细线稿"};
    label(L"鼠标悬停",L,288,84,31,15,1,0,ink);
    segmented(styles,HOVER_STYLE,3,prefs.hoverStyle,L+84,288,RW-84,31,13);
    if(prefs.hoverStyle==HOVER_SOLID) {
        label(L"猫咪会让开，始终保持实体。",L,322,RW,28,13,0,0,muted);
    } else {
        const wchar_t *delays[]={L"0.25 s",L"0.45 s",L"0.80 s"};
        label(L"停留时间",L,322,84,31,15,1,0,ink);
        segmented(delays,HOVER_DELAY,3,prefs.hoverDelay,L+84,322,RW-84,31,13);
    }
    box(L,355,RW,1,0,track);
    toggle(L"互动音效",L,359,158,SOUND);
    action(LISTEN,L"试听",L+262,357,88,FALSE);
    slider(VOLUME,L"音量",403,prefs.volume);
}
static void habits(void) {
    heading(L"陪伴模式",L"",86);
    segmented(companies,COMPANY,3,prefs.company,L,121,RW,38,14);
    label(tips[prefs.company],L,166,RW,25,14,0,0,muted);
    if (prefs.company==FOLLOW) toggle(L"空闲时自己玩",L,199,RW,HABITS);
    box(L,236,RW,1,0,track);
    toggle(prefs.company==QUIET?L"打字时让路":L"打字时让路或跟打",L,242,RW,TYPING);
    const wchar_t *bubbles[]={L"可爱气泡",L"实际字母",L"只敲键盘"};
    segmented(bubbles,BUBBLES,3,prefs.hideBubbles?2:prefs.letters,L,280,RW,38,14);
    if(prefs.letters) {
        desk_toggle(STRICT_TYPING,L"严格识别输入框",323,prefs.strictTyping);
        label(prefs.strictTyping?L"仅普通多行框显示 A–Z，部分窗口只冒爱心。":L"支持单行和桌面空打，敏感框漏判可能显示字母。",
              L,356,RW,20,12,0,0,muted);
        label(L"识别到密码框会捂眼。共享屏幕前请选「可爱气泡」。",L,376,RW,20,12,0,0,muted);
        label(typing_hint(),L,396,RW,20,12,0,0,muted);
    } else {
        label(L"跨应用只跟节奏，识别到密码框时会捂眼。",L,342,RW,24,12,0,0,muted);
        label(L"在左侧点「试按键」体验字母、空格和回车。",L,366,RW,24,13,0,0,muted);
    }
    action(INVITE_ID,L"下次一起打字",L,422,166,TRUE);
    action(CALL,L"叫来陪我",L+178,422,RW-178,FALSE);
}

static void bar_check(int i,const wchar_t *name,int x,int y,int w,BOOL enabled) {
    BOOL on=(prefs.barOff&(1<<i))==0;
    box(x,y+7,17,17,5,enabled && on?accent:track);
    if(on) raw_label(L"✓",x,y+5,17,20,13,1,1,enabled?white:muted);
    label(name,x+23,y,w-23,31,13,0,0,enabled?ink:muted);
    if(enabled) hit(BAR_OPTION+i,x,y,w,31);
}
static void taskbar_options(void) {
    const wchar_t *ranges[]={L"只在桌面",L"两边都去",L"只在任务栏"};
    const wchar_t *sizes[]={L"贴合任务栏",L"舒适大号",L"保持原大小",L"自定义"};
    const wchar_t *avoid[]={L"反方向避让",L"原地淡出",L"关闭"};
    heading(L"活动范围",L"",63);
    segmented(ranges,SCOPE,3,prefs.scope,L,90,RW,34,13);
    heading(L"任务栏体型",L"",131);
    segmented(sizes,BAR_SIZE,4,sizeOrder[prefs.barSize],L,158,RW,34,12);
    int dy=prefs.barSize==3 ? 26 : 0;
    if(dy) {
        wchar_t value[16];
        swprintf(value,ARRAYSIZE(value),L"%d pt",prefs.customBarSize);
        label(L"顶部大小",L,194,102,26,13,1,0,ink);
        raw_label(value,L+RW-60,194,60,26,13,1,2,accent);
        int x=L+113+(int)lroundf((prefs.customBarSize-32)*(RW-190)/152.f);
        box(L+113,205,RW-190,4,2,track);
        if(x>L+113) box(L+113,205,x-L-113,4,2,accent);
        box(x-8,199,16,16,8,accent);
        box(x-6,201,12,12,6,white);
        hit(BAR_CUSTOM_SIZE,L+103,194,RW-170,26);
    }
    heading(L"指针靠近时",L"",199+dy);
    segmented(avoid,BAR_AVOID,3,prefs.barAvoid,L,226+dy,RW,34,13);
    heading(L"活动区域",(prefs.barOff&7)==7?L"请保留一个区域":L"",268+dy);
    bar_check(0,L"自由活动",L,294+dy,118,TRUE);
    bar_check(1,L"边缘",L+122,294+dy,106,TRUE);
    bar_check(2,L"托盘区",L+232,294+dy,118,TRUE);
    const wchar_t *filters[]={L"全部",L"起居与陪伴",L"玩具与惊喜",prefs.barOff&BAR_WALK?L"原地坐着":L"只巡逻"};
    int bits=prefs.barOff&31;
    wchar_t hint[96];
    swprintf(hint,96,tr(barChoices[bits].hint),barChoices[bits].count);
    heading(L"乐园活动",L"",321+dy);
    segmented(filters,BAR_FILTER,4,barChoices[bits].filter,L,346+dy,RW,32,11);
    raw_label(hint,L,378+dy,RW,20,12,0,0,muted);
    bar_check(5,L"连续追赶时躲到屏幕边缘",L,398+dy,RW,!prefs.barAvoid && !(prefs.barOff&BAR_EDGE));
    bar_check(6,L"全屏遮住任务栏时暂停",L,427+dy,RW,TRUE);
    label(L"没有可用的横向任务栏时，回到桌面活动。",L,457+dy,RW,22,12,0,0,muted);
}

static BOOL startup;
void desk_toggle(int id,const wchar_t *title,int y,BOOL on) {
    label(title,L,y,RW-46,32,14,1,0,ink);
    box(L+RW-42,y+5,42,23,13,on?accent:0xffc2c4bf);
    box(L+RW-(on?22:39),y+8,17,17,9,white);
    hit(id,L,y,RW,32);
}
static void office_options(void) {
    const wchar_t *choices[]={L"跟随系统",L"简体中文",L"English"};
    segmented(choices,LANG,3,prefs.language,L,83,RW,34,13);
    desk_toggle(SHORTCUT,L"暂停或继续    Ctrl + Alt + M",130,prefs.hotKey);
    if (prefs.hotKey && !office_shortcut_ready())
        label(L"快捷键不可用，请检查其他软件。",L,158,RW,19,12,0,0,accent);
    desk_toggle(FULLSCREEN,L"前台窗口全屏时隐藏",178,prefs.fullScreen);
    action(EXCLUSIONS,L"管理免打扰应用…",L,219,RW,FALSE);
    desk_toggle(START_UP,L"登录时启动",262,startup);
    box(L,304,RW,1,0,track);
    desk_toggle(UPDATE_AUTO,L"每天检查新版本",310,prefs.checkUpdates);
    label(L"Mikan " MIKAN_VERSION_W,L,346,RW-108,24,14,1,0,ink);
    label(update_status(),L,369,RW-104,24,12,0,0,muted);
    action(UPDATE_MANUAL,L"检查更新",L+RW-104,352,104,FALSE);
    action(GITHUB,L"GitHub ↗",L,410,167,FALSE);
    action(GITEE,L"Gitee ↗",L+179,410,171,FALSE);
}

static void guide_view(void) {
    label(L"怎么逗猫",L,33,214,38,20,1,0,ink);
    action(GUIDE_BACK,L"返回设置",L+246,34,104,FALSE);
    label(L"跟着橙点移动普通箭头，不用点击。",L,64,RW,24,13,0,0,muted);
    for(int i=0;i<LESSON_COUNT;i++) {
        int y=95+(i/2)*44, x=L+(i%2)*(RW/2+3), w=RW/2-4;
        BOOL chosen=i==lesson;
        box(x,y,w,38,10,chosen?pastels[prefs.coat]:track);
        label(lessons[i].name,x+9,y,w-18,38,13,1,1,chosen?accent:ink);
        hit(LESSON+i,x,y,w,38);
    }
    label(lessons[lesson].name,L,368,RW,23,15,1,0,ink);
    label(lessons[lesson].hint,L,392,RW,36,13,0,0,ink);
    label(L"选自由模式，或选黏人并打开「空闲时自己玩」。",L,450,RW,23,12,0,0,muted);
    label(L"玩完让它歇一会儿，也可以点托盘菜单的「逗一逗」。",L,472,RW,21,12,0,0,muted);
    label(L"橙点代表鼠标",45,403,260,36,14,1,1,ink);
    action(LESSON+lesson,L"再看一次",115,449,120,FALSE);
}

static void repaint(HDC target, BOOL previewOnly) {
    RECT rect;
    GetClientRect(panel,&rect);
    if (previewOnly) rect.right=(int)(R*ratio);
    HDC mem=CreateCompatibleDC(target);
    HBITMAP buf=CreateCompatibleBitmap(target,rect.right,rect.bottom);
    HGDIOBJ old=SelectObject(mem,buf);
    if(GdipCreateFromHDC(mem,&canvas)!=Ok) goto done;
    if (!previewOnly) count=0;
    accent=accents[prefs.coat];
    GdipSetPageUnit(canvas,UnitPixel);
    GdipScaleWorldTransform(canvas,ratio,ratio,MatrixOrderAppend);
    GdipSetSmoothingMode(canvas,SmoothingModeAntiAlias);
    GdipSetTextRenderingHint(canvas,TextRenderingHintAntiAliasGridFit);
    GdipSetInterpolationMode(canvas,InterpolationModeHighQualityBicubic);
    GdipGraphicsClear(canvas,0xfffffefb);
    GpPointF a={0,-30},b={R,H+20};
    GpLineGradient *grad;
    GdipCreateLineBrush(&a,&b,0xfffffcf2,pastels[prefs.coat],WrapModeTile,&grad);
    GdipFillRectangle(canvas,(GpBrush*)grad,0,0,R,H);
    GdipDeleteBrush((GpBrush*)grad);
    box(37,118,276,276,138,0x74ffffff);
    const WireCat *shown=studio_shown();
    if(!edit) {
        raw_label(shown ? shown->name : pet_name(prefs.coat),76,34,198,47,30,1,1,ink);
        if(editor_page()<0) {
            label(L"改名",267,45,58,25,13,0,1,accent);
            if (!previewOnly) hit(NAME,36,32,292,50);
        }
    }
    const wchar_t *subtitle=shown?studio_subtitle():in_english()?fur[prefs.coat]:english[prefs.coat];
    if(!shown && in_english() && prefs.coat==8 && coat_tail(&prefs)>=2) subtitle=L"三花";
    label(subtitle,0,81,R,23,12,1,1,accent);
    if(editor_page()<0 && !shown && prefs.names[prefs.coat][0] && !edit) {
        label(L"恢复默认名",226,82,120,24,12,0,1,muted);
        if (!previewOnly) hit(RESET_NAME,236,83,108,22);
    }
    int side=(int)lroundf(322*ratio);
    ULONGLONG elapsed=GetTickCount64();
    float age=start ? (elapsed-start)/1000.f : 0;
    if(!start) start=elapsed;
    BOOL bar=section==PLAY_PAGE;
    int previewID=editor_page()>=0?editor_demo():lesson>=0 ? DEMO_COUNT+lesson : bar ? -barDemo-1 : mode;
    const PetFrame *preview=pet_preview(previewID,age,side);
    if(bar && lesson<0) box(42,330,265,4,2,0x56ffffff);
    const BYTE *data=render_preview(preview,side);
    if(data) {
        GpBitmap *image;
        if(GdipCreateBitmapFromScan0(side,side,side*4,PixelFormat32bppPARGB,(BYTE*)data,&image)==Ok) {
            GdipDrawImageRectI(canvas,(GpImage*)image,14,95,322,322);
            GdipDisposeImage((GpImage*)image);
        }
    }
    if(preview->item>=0 && preview->itemAlpha>0.01f) {
        int s=(int)lroundf(preview->itemSize*322);
        item_draw(canvas,(int)preview->item,14+(int)(preview->itemX*322)-s/2,
                  417-(int)(preview->itemY*322)-s/2,s);
    }
    if(previewOnly) {
        // Only the live stage was invalidated. All control hit boxes remain valid.
    } else if(editor_page()>=0) editor_paint();
    else if(lesson>=0) guide_view();
    else {
        const wchar_t *choices[4];
        int selected=-1;
        for(int j=0;j<4;j++) {
            int k=bar?barQuick[j]:habits_page()?quick[j]:j;
            choices[j]=bar?(j==3 ? L"蝴蝶" : shelfNames[k]):demos[k];
            if((bar?barDemo:mode)==k) selected=j;
        }
        segmented(choices,SHOW,4,selected,29,407,292,40,14);
        wchar_t caption[48];
        swprintf(caption,48,tr(L"预览 · %ls  ▾"),tr(bar?shelfNames[barDemo]:demos[mode]));
        int left=24;
        label(caption,left,456,174,35,14,1,1,accent);
        hit(MORE,left,456,174,35);
        if(!bar && mode==4) action(TRY_KEYS,practicing?L"试按中 · Esc":L"试按键",208,456,108,practicing);
        else if(!bar && mode==7) action(LISTEN,L"试听",213,456,83,FALSE);
        else if(!studio_open() && settings_can_play(bar?barDemo:mode,bar)) action(PERFORM,L"让它做",206,456,115,FALSE);
        else action(SHUFFLE,L"换一个",206,456,115,FALSE);
        if(studio_open()) studio_paint();
        else {
        segmented(tabs,TAB,SECTION_COUNT,section,L,15,RW,38,14);
        switch(section) {
        case CAT_PAGE: cats(); break;
        case INTERACTION_PAGE:
            label(showHabits?L"小心思":L"动作与声音",L,55,187,27,15,1,0,ink);
            box(L+RW-148,56,148,25,12,hot==SWITCH_INTERACTION?pastels[prefs.coat]:track);
            label(showHabits?L"动作与声音":L"小心思",L+RW-145,56,124,25,13,1,1,accent);
            raw_label(L"›",L+RW-23,54,18,27,18,1,1,accent);
            hit(SWITCH_INTERACTION,L+RW-148,55,148,27);
            if(showHabits) habits(); else behavior();
            break;
        case PLAY_PAGE: taskbar_options(); break;
        case WORK_PAGE:
            label(showAgenda?L"提醒与协同":L"通用设置",L,55,186,27,15,1,0,ink);
            box(L+RW-149,56,149,25,12,hot==SWITCH_AGENDA?pastels[prefs.coat]:track);
            label(showAgenda?L"通用设置":L"提醒与协同",L+RW-146,56,126,25,13,1,1,accent);
            raw_label(L"›",L+RW-23,54,18,27,18,1,1,accent);
            hit(SWITCH_AGENDA,L+RW-149,55,149,27);
            if(showAgenda) agenda_paint(); else office_options();
            break;
        }
        label(L"怎么逗猫",L,464,105,31,14,1,0,accent);
        hit(GUIDE_OPEN,L,464,105,31);
        label(L"更改自动保存",L+155,468,195,25,12,0,2,muted);
        }
    }
    GdipDeleteGraphics(canvas);
    BitBlt(target,0,0,rect.right,rect.bottom,mem,0,0,SRCCOPY);
done:
    SelectObject(mem,old); DeleteObject(buf); DeleteDC(mem);
}

void settings_refresh(void) {
    if(!panel) return;
    if(lastCoat!=prefs.coat) { lastCoat=prefs.coat; start=0; }
    InvalidateRect(panel,NULL,FALSE);
}

static void end_edit(BOOL save) {
    if(!edit) return;
    HWND input=edit;
    edit=NULL;
    if(save) {
        wchar_t text[64]={0};
        GetWindowTextW(input,text,editing<0?64:26);
        StrTrimW(text,L" \t\r\n");
        if(editing<0) studio_rename(text);
        else {
            wcscpy(prefs.names[editing],text);
            settings_changed();
            settings_save();
        }
    }
    DestroyWindow(input);
    DeleteObject(editFont);
    editFont=NULL;
    settings_refresh();
}

static LRESULT CALLBACK edit_handler(HWND w,UINT m,WPARAM wp,LPARAM lp) {
    if (m==WM_KEYDOWN && (wp==VK_RETURN || wp==VK_ESCAPE)) {
        end_edit(wp==VK_RETURN);
        SetFocus(panel);
        return 0;
    }
    return CallWindowProcW(editProc,w,m,wp,lp);
}

void rename_cat(void) {
    if(studio_shown() && !studio_open()) panel_studio(NULL);
    editing=studio_open()?-1:prefs.coat;
    edit=CreateWindowExW(WS_EX_CLIENTEDGE,L"EDIT",editing<0?studio_shown()->name:pet_name(editing),
        WS_CHILD|WS_VISIBLE|ES_CENTER|ES_AUTOHSCROLL,(int)(60*ratio),(int)(40*ratio),
        (int)(230*ratio),(int)(34*ratio),panel,NULL,app,NULL);
    if(!edit) return;
    editFont=CreateFontW(-(int)(21*ratio),0,0,0,FW_BOLD,FALSE,FALSE,FALSE,DEFAULT_CHARSET,
                         0,0,CLEARTYPE_QUALITY,0,L"Microsoft YaHei UI");
    SendMessageW(edit,WM_SETFONT,(WPARAM)editFont,TRUE);
    SendMessageW(edit,EM_SETLIMITTEXT,editing<0?63:24,0);
    SendMessageW(edit,EM_SETSEL,0,-1);
    editProc=(WNDPROC)SetWindowLongPtrW(edit,GWLP_WNDPROC,(LONG_PTR)edit_handler);
    SetFocus(edit);
}

static BOOL is_slider(int id) {return (id>=STUDIO_TRAITS && id<STUDIO_TRAITS+5) || id==SIZE_ID || id==BAR_CUSTOM_SIZE || id==ENERGY || id==VOLUME;}
static void slide(int id,int x,int direction) {
    if(id>=STUDIO_TRAITS) {studio_slide(id,x,direction); return;}
    BOOL custom=id==BAR_CUSTOM_SIZE, points=custom || id==SIZE_ID;
    float t=custom ? (x-L-113)/(float)(RW-190) : (x-L-9)/(float)(RW-18);
    int *v=custom?&prefs.customBarSize:id==SIZE_ID?&prefs.size:id==ENERGY?&prefs.energy:&prefs.volume;
    int lo=custom?32:id==SIZE_ID?56:0, hi=points?184:100, step=points?2:id==ENERGY?5:1;
    *v=bounded(direction ? *v+direction*step:lo+(int)lroundf(t*(hi-lo)/step)*step,lo,hi);
    settings_changed();
    settings_refresh();
}

int choose(int id,const wchar_t **items,int length,int current) {
    HMENU menu=CreatePopupMenu();
    if(!menu) return current;
    POINT pos={0,0};
    for(int i=0;i<count;i++) if(controls[i].id==id) {
        pos.x=(LONG)(controls[i].x*ratio);
        pos.y=(LONG)((controls[i].y+controls[i].h)*ratio);
        break;
    }
    ClientToScreen(panel,&pos);
    for(int i=0;i<length;i++) {
        if(id==MORE && (i==4 || i==10 || i==19)) AppendMenuW(menu,MF_SEPARATOR,0,NULL);
        AppendMenuW(menu,MF_STRING|(i==current?MF_CHECKED:0),1+i,id==MY_CATS?items[i]:tr(items[i]));
    }
    int picked=TrackPopupMenuEx(menu,TPM_RETURNCMD|TPM_NONOTIFY,pos.x,pos.y,panel,NULL);
    DestroyMenu(menu);
    return picked ? picked-1 : current;
}

static void practice(BOOL enabled) {
    if(practicing==enabled) return;
    practicing=enabled;
    pet_event(PRACTICE,enabled,0,0);
    start=0;
    settings_refresh();
}

void panel_studio(const WireCat *imported) {
    if(!panel) settings_open(GetModuleHandleW(NULL));
    if(!panel) return;
    if(IsIconic(panel)) ShowWindow(panel,SW_SHOWNOACTIVATE);
    end_edit(TRUE);
    practice(FALSE);
    lesson=-1; section=CAT_PAGE;
    mode=0; start=0; focus=hot=0;
    studio_begin(imported);
    settings_refresh();
}

static void activate(int id) {
    if(id==TRY_KEYS) { practice(!practicing); return; }
    practice(FALSE);
    if(id==SWITCH_AGENDA) {showAgenda=!showAgenda; focus=0; settings_refresh(); return;}
    if(id>=AGENDA_FIRST && id<AGENDA_END) {
        agenda_command(id); focus=0;
        if(editor_page()>=0) start=0;
        settings_refresh(); return;
    }
    if(id>=FORM_BACK && id<FORM_END) {
        editor_command(id); focus=0;
        if(editor_page()<0 || (id>=FORM_ACTION && id<FORM_ACTION+9)) start=0;
        settings_refresh(); return;
    }
    if(id>=STUDIO_OPEN && id<500) {studio_command(id); focus=0; settings_refresh(); return;}
    if(id==GUIDE_OPEN || id==GUIDE_BACK || (id>=LESSON && id<LESSON+LESSON_COUNT)) {
        lesson=id==GUIDE_BACK ? -1 : id==GUIDE_OPEN ? 0 : id-LESSON;
        start=0;
        focus=0;
        settings_refresh();
        return;
    }
    if(id==NAME) { rename_cat(); return; }
    if(id==RESET_NAME) prefs.names[prefs.coat][0]=0;
    if(id>=SCOPE && id<SCOPE+3) prefs.scope=id-SCOPE;
    if(id>=BAR_SIZE && id<BAR_SIZE+4) prefs.barSize=sizeOrder[id-BAR_SIZE];
    if(id>=BAR_AVOID && id<BAR_AVOID+3) prefs.barAvoid=id-BAR_AVOID;
    if(id>=BAR_FILTER && id<BAR_FILTER+4) {
        static const int off[]={0,BAR_TOYS,BAR_DAILY,BAR_DAILY|BAR_TOYS};
        prefs.barOff=(prefs.barOff&~(BAR_DAILY|BAR_TOYS))|off[id-BAR_FILTER];
    }
    if(id>=BAR_OPTION && id<BAR_OPTION+7) prefs.barOff^=1<<(id-BAR_OPTION);
    if((id>=TAB && id<TAB+SECTION_COUNT) || id==SWITCH_INTERACTION) {
        if(id==SWITCH_INTERACTION) showHabits=!showHabits;
        else section=id-TAB;
        mode=habits_page()?4:0;
        start=0;
        if(section==WORK_PAGE) startup=office_startup();
        settings_refresh();
        return;
    }
    if(id>=LANG && id<LANG+3) {
        prefs.language=id-LANG;
        SetWindowTextW(panel,tr(L"蜜柑设置"));
    }
    if(id==SHORTCUT) prefs.hotKey=!prefs.hotKey;
    if(id==FULLSCREEN) prefs.fullScreen=!prefs.fullScreen;
    if(id==EXCLUSIONS) office_apps(panel);
    if(id==START_UP && !panel_qa) {
        if (!office_switch_startup())
            MessageBoxW(panel,tr(L"无法更改登录启动，请检查应用路径和权限。"),L"Mikan",MB_ICONWARNING);
        startup=office_startup();
    }
    if(id==UPDATE_AUTO) prefs.checkUpdates=!prefs.checkUpdates;
    if(id==UPDATE_MANUAL) update_check(TRUE);
    if(id==GITHUB || id==GITEE) update_open(id==GITEE);
    if(id>=SHOW && id<SHOW+4) {
        if(section==PLAY_PAGE) barDemo=barQuick[id-SHOW];
        else mode=habits_page()?quick[id-SHOW]:id-SHOW;
        start=0;
    }
    if(id==MORE) {
        if(section==PLAY_PAGE) barDemo=choose(MORE,shelfNames,ARRAYSIZE(shelfNames),barDemo);
        else mode=choose(MORE,demos,DEMO_COUNT,mode);
        start=0;
    }
    if(id==SHUFFLE) {
        int *selection=section==PLAY_PAGE?&barDemo:&mode;
        int n=section==PLAY_PAGE?(int)ARRAYSIZE(shelfNames):DEMO_COUNT;
        *selection=(*selection+1+GetTickCount64()%(n-1))%n;
        start=0;
    }
    if(id==PERFORM) {
        BOOL bar=section==PLAY_PAGE;
        if(settings_can_play(bar?barDemo:mode,bar)) {
            settings_play(bar?barDemo:mode,bar);
            ShowWindow(panel,SW_MINIMIZE);
        }
        return;
    }
    if(id==NATURE) prefs.nature[prefs.coat]=choose(NATURE,characters,7,prefs.nature[prefs.coat]);
    if(id>=SPEED && id<SPEED+3) {prefs.speed=id-SPEED;mode=0;start=0;}
    if(id>=STRIDE && id<STRIDE+3) {prefs.stride=id-STRIDE;mode=0;start=0;}
    if(id>=HOVER_STYLE && id<HOVER_STYLE+3) prefs.hoverStyle=id-HOVER_STYLE;
    if(id>=HOVER_DELAY && id<HOVER_DELAY+3 && prefs.hoverStyle!=HOVER_SOLID) prefs.hoverDelay=id-HOVER_DELAY;
    if(id>=COMPANY && id<COMPANY+3) prefs.company=id-COMPANY;
    if(id>=BUBBLES && id<BUBBLES+3) {
        prefs.hideBubbles=id==BUBBLES+2;
        prefs.letters=id==BUBBLES+1;
        mode=4; start=0;
    }
    if(id==STRICT_TYPING && prefs.letters) prefs.strictTyping=!prefs.strictTyping;
    if(id>=CAT && id<CAT+CAT_COUNT) {if(studio_select(-1)) prefs.coat=id-CAT;}
    if(id>=TAIL && id<TAIL+4) {
        if(studio_active()>=0) studio_tail(id-TAIL);
        else set_coat_tail(&prefs,id-TAIL);
    }
    if(id>=ACCESSORY && id<ACCESSORY+3) prefs.accessory=id-ACCESSORY;
    if(id>=WAIT && id<WAIT+6) prefs.wait=waits[id-WAIT];
    if(id>=MARKER && id<MARKER+3) prefs.marker=id-MARKER;
    if(id>=TOGGLE && id<=TOGGLE+SOUND) {
        prefs.flags^=(id-TOGGLE);
        if(id==TOGGLE+SOUND && !(prefs.flags&SOUND)) PlaySoundW(NULL,NULL,0);
    }
    if(id==LISTEN) play_cue(mode==7?6:5);
    if(id==INVITE_ID || id==CALL) {
        settings_action(id==INVITE_ID);
        ShowWindow(panel,SW_MINIMIZE);
    }
    settings_changed();
    settings_save();
    settings_refresh();
}

static int find_control(int x,int y) {
    for(int i=0;i<count;i++) {
        Control c=controls[i];
        if(x>=c.x && x<c.x+c.w && y>=c.y && y<c.y+c.h) return c.id;
    }
    return 0;
}

static void resize_panel(HWND w,RECT *bounds) {
    UINT dpi=GetDpiForWindow(w);
    ratio=dpi/96.f;
    RECT r={0,0,(int)lroundf(W*ratio),(int)lroundf(H*ratio)};
    AdjustWindowRectExForDpi(&r,(DWORD)GetWindowLongW(w,GWL_STYLE),FALSE,0,dpi);
    int width=r.right-r.left,height=r.bottom-r.top;
    MONITORINFO info={.cbSize=sizeof(info)};
    GetMonitorInfoW(MonitorFromWindow(w,MONITOR_DEFAULTTONEAREST),&info);
    RECT a=info.rcWork;
    int x=bounds?bounds->left:(a.left+a.right-width)/2;
    int y=bounds?bounds->top:(a.top+a.bottom-height)/2;
    SetWindowPos(w,NULL,bounded(x,a.left,max(a.left,a.right-width)),bounded(y,a.top,max(a.top,a.bottom-height)),
                 width,height,SWP_NOZORDER|SWP_NOACTIVATE);
}

static LRESULT CALLBACK panel_proc(HWND w,UINT msg,WPARAM wp,LPARAM lp) {
    switch(msg) {
    case WM_ERASEBKGND: return 1;
    case WM_PAINT: {
        PAINTSTRUCT ps;
        HDC dc=BeginPaint(w,&ps);
        BOOL stage=count>0 && ps.rcPaint.right<=(int)(R*ratio) && ps.rcPaint.top>=(int)(104*ratio)
            && ps.rcPaint.bottom<=(int)(402*ratio);
        if(!IsIconic(w) && panel) repaint(dc,stage);
        EndPaint(w,&ps);
        return 0;
    }
    case WM_PRINTCLIENT:
        if(panel) {repaint((HDC)wp,FALSE);editor_snapshot((HDC)wp);}
        return 0;
    case WM_CTLCOLOREDIT:
        if(editor_page()>=0) {
            SetTextColor((HDC)wp,RGB(48,46,43));
            SetBkColor((HDC)wp,RGB(255,255,255));
            return (LRESULT)GetStockObject(WHITE_BRUSH);
        }
        break;
    case WM_APP+4:
        if(editor_page()>=0) {
            focus=(int)wp;
            SendMessageW(w,WM_KEYDOWN,VK_TAB,0);
            if(focus>=FORM_INPUT && focus<FORM_END) editor_command(focus);
        }
        return 0;
    case WM_TIMER: {
        // Portraits, labels, hover and control geometry change on input only.
        RECT stage={(int)(3*ratio),(int)(104*ratio),(int)((R-1)*ratio),(int)(402*ratio)};
        static ULONGLONG nextUpdate;
        BOOL refresh=section==WORK_PAGE && showAgenda && agent_tracking() && GetTickCount64()>=nextUpdate;
        if(refresh) nextUpdate=GetTickCount64()+1000;
        if(!IsIconic(w)) InvalidateRect(w,refresh?NULL:&stage,FALSE);
        return 0;
    }
    case WM_DROPFILES: {
        HDROP drop=(HDROP)wp;
        wchar_t path[MAX_PATH];
        if(studio_open() && DragQueryFileW(drop,0,NULL,0)<ARRAYSIZE(path) &&
           DragQueryFileW(drop,0,path,ARRAYSIZE(path))) studio_photo(path);
        DragFinish(drop);
        return 0;
    }
    case WM_DPICHANGED: end_edit(TRUE); resize_panel(w,(RECT*)lp); editor_layout(); return 0;
    case WM_COMMAND:
        editor_notify(LOWORD(wp),HIWORD(wp));
        if(edit && (HWND)lp==edit && HIWORD(wp)==EN_KILLFOCUS) PostMessageW(w,WM_APP+2,0,lp);
        return 0;
    case WM_APP+7:
        // Only the isolated QA panel answers navigation checks.
        if(panel_qa && wp==1) return prefs.barOff | (prefs.barSize<<8) | (prefs.barAvoid<<12);
        if(panel_qa && wp==2) return studio_count()*100+studio_active()+1;
        if(panel_qa && wp==3) return agenda_count();
        if(panel_qa && wp==4) return studio_shown()?(studio_shown()->flags>>2)&3:coat_tail(&prefs);
        if(panel_qa && wp==6) return agent_workmates();
        if(panel_qa && wp==7) return lesson+1;
        if(panel_qa && wp==5) {
            wchar_t text[2048];
            if(!read_user_text(w,text,ARRAYSIZE(text)) || !wcsstr(text,L"\"mcpServers\"") ||
               !wcsstr(text,L"\"python3\"") || !wcsstr(text,L"mikan_mcp.py")) return 0;
            return wcsstr(text,L"mikan_set_status")?2:text[0]==L'{'?1:0;
        }
        if(panel_qa && editor_page()>=0) return 8+editor_page();
        if(panel_qa && section==WORK_PAGE && showAgenda) return agent_page()?11:7;
        if(panel_qa) return studio_open()?6:habits_page()?5:section+1;
        break;
    case WM_APP+2: if(edit==(HWND)lp && GetFocus()!=edit) end_edit(TRUE); return 0;
    case WM_LBUTTONDOWN:
    case WM_MOUSEMOVE: {
        int x=(int)(GET_X_LPARAM(lp)/ratio), y=(int)(GET_Y_LPARAM(lp)/ratio);
        int id=find_control(x,y);
        if(drag) {slide(drag,x,0);return 0;}
        if(id!=hot) {hot=id;settings_refresh();}
        if(msg==WM_MOUSEMOVE) {
            SetCursor(LoadCursorW(NULL,is_slider(id)?IDC_SIZEWE:id?IDC_HAND:IDC_ARROW));
            return 0;
        }
        end_edit(TRUE);
        if(id!=TRY_KEYS) practice(FALSE);
        SetFocus(w);
        focus=0;
        if(is_slider(id)) {drag=id;SetCapture(w);slide(drag,x,0);}
        else if(id) activate(id);
        return 0;
    }
    case WM_LBUTTONUP:
    case WM_CAPTURECHANGED:
        if(drag) {drag=0; if(GetCapture()==w) ReleaseCapture();settings_save();}
        return 0;
    case WM_KILLFOCUS:
        practice(FALSE);
        return 0;
    case WM_KEYDOWN:
        if(practicing) {
            if(wp==VK_ESCAPE) {practice(FALSE);return 0;}
            if(mode==4 && GetFocus()==w && !(lp&(1L<<30)) && !(GetKeyState(VK_CONTROL)&0x8000)) {
                int key=toy_key((unsigned)wp);
                if(key) pet_event(PRACTICE_TAP,key,(GetKeyState(VK_SHIFT)&0x8000)?1:0,0);
            }
            return 0;
        }
        if(wp==VK_ESCAPE && editor_page()>=0) {activate(FORM_BACK);return 0;}
        if(wp==VK_ESCAPE && studio_open()) {activate(STUDIO_CANCEL);return 0;}
        if(wp==VK_ESCAPE && lesson>=0) {activate(GUIDE_BACK);return 0;}
        if(wp==VK_ESCAPE) {DestroyWindow(w);return 0;}
        if(wp==VK_TAB && count) {
            int i=0;
            while(i<count && controls[i].id!=focus) ++i;
            int step=(GetKeyState(VK_SHIFT)&0x8000)?-1:1;
            focus=controls[i==count?0:(i+step+count)%count].id;
            settings_refresh(); return 0;
        }
        if(focus && is_slider(focus) && (wp==VK_LEFT || wp==VK_RIGHT)) {
            slide(focus,0,wp==VK_LEFT?-1:1);settings_save();return 0;
        }
        if(focus && (wp==VK_RETURN || wp==VK_SPACE)) {activate(focus);return 0;}
        break;
    case WM_CLOSE:
        if(studio_open() && !studio_leave()) return 0;
        break;
    case WM_DESTROY:
        lesson=-1;
        close_editor();practice(FALSE);KillTimer(w,1);end_edit(TRUE); studio_end();panel=NULL;focus=hot=drag=0;return 0;
    }
    return DefWindowProcW(w,msg,wp,lp);
}

void settings_open(HINSTANCE instance) {
    if(panel) { ShowWindow(panel,SW_RESTORE); SetForegroundWindow(panel); return; }
    if(!graphics()) return;
    app=instance;
    WNDCLASSW wc={.lpfnWndProc=panel_proc,.hInstance=app,.lpszClassName=panel_qa?L"Mikan.Windows.Settings.QA":L"Mikan.Windows.Settings",
                  .hIcon=LoadIconW(app,MAKEINTRESOURCEW(1)),.hCursor=LoadCursorW(NULL,IDC_ARROW)};
    RegisterClassW(&wc);
    POINT p;
    GetCursorPos(&p);
    ratio=1;
    panel=CreateWindowExW(0,wc.lpszClassName,tr(L"蜜柑设置"),WS_OVERLAPPED|WS_CAPTION|WS_SYSMENU|
                         WS_MINIMIZEBOX|WS_CLIPCHILDREN,p.x,p.y,1,1,NULL,NULL,app,NULL);
    if(!panel) return;
    start=0;
    resize_panel(panel,NULL);
    SetTimer(panel,1,33,NULL);
    ShowWindow(panel,SW_SHOWNORMAL);
    SetForegroundWindow(panel);
}

void settings_guide(HINSTANCE instance) {
    settings_open(instance);
    if(panel && !studio_open() && editor_page()<0) activate(GUIDE_OPEN);
}

void settings_close(void) {
    if(panel) DestroyWindow(panel);
    if(marker) DestroyWindow(marker);
    for(int i=0;i<2;++i) {
        if(layers[i].window) DestroyWindow(layers[i].window);
        discard_item(&layers[i]);
    }
    if(atlas) GdipDisposeImage(atlas);
    if(itemStream) IStream_Release(itemStream);
    PlaySoundW(NULL,NULL,0);
    if(strip) GdipDisposeImage(strip);
    if(stream) IStream_Release(stream);
    if(family) GdipDeleteFontFamily(family);
    if(gdi) GdiplusShutdown(gdi);
}
