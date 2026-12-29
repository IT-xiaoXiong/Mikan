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
#include "settings.h"
#include "renderer.h"
#include "extras.h"
#include "items.h"

// All coordinates below are device-independent pixels. Only this ordinary
// top-level window takes focus. The pet and pointer decoration stay passive.
enum { W=762, H=510, R=350, L=380, RW=350, NAME=1, SIZE_ID, ENERGY, VOLUME, LISTEN, INVITE_ID,
       CALL, RESET_NAME, MORE, NATURE, TRY_KEYS, TAB=20, CAT=30, SHOW=40, TOGGLE=70, WAIT=140,
       MARKER=160, COMPANY=170, BUBBLES=180, SPEED=190, STRIDE=200, SCOPE=210, LESSON=220, GUIDE_OPEN=230, GUIDE_BACK=231 };
static const wchar_t *names[]={L"蜜柑",L"奶茶",L"银灰",L"小黑",L"桃酥",L"银杏",L"云朵",L"芝麻糊",L"花卷"};
static const wchar_t *english[]={L"M I K A N",L"M I L K   T E A",L"S M O K E",L"M I D N I G H T",L"P E A C H",L"G I N K G O",
    L"C L O U D",L"S E S A M E",L"H A N A M I"};
static const wchar_t *fur[]={L"橘白虎斑",L"奶茶色",L"银灰色",L"黑色",L"蜜桃色",L"长毛银渐层",L"蓝双色布偶",L"黑白燕尾服",L"三花短尾"};
static const int waits[]={10,20,45,60,120,300};
static const wchar_t *key=L"Software\\Mikan\\Desktop";
static const wchar_t *tabs[]={L"外观",L"动作与声音",L"小心思",L"任务栏"};
static const wchar_t *demos[]={L"追跑",L"拍爪",L"打滚",L"打盹",L"跟打",L"洗脸",L"扑星",L"老吴",L"揣手",L"蹭蹭",
    L"摸头",L"踩奶",L"翻肚皮",L"求抱抱",L"追扑",L"毛线球",L"纸箱",L"探头",L"窗边",L"甩毛",L"挠耳朵",L"追尾巴",L"吐舌头",L"喷嚏",L"拜托啦",L"哈气",L"开饭",L"喝水",L"猫砂盆",L"玩具鱼"};
static const wchar_t *characters[]={L"默认",L"黏人",L"调皮",L"胆小",L"慵懒",L"好奇",L"高冷"};
static const int defaults[]={5,4,6,3,1,4,1,2,5};
static const int quick[]={4,13,12,7};
static const wchar_t *companies[]={L"黏人",L"自由",L"安静"};
static const wchar_t *tips[]={L"跟着指针跑，偶尔自己逛逛、吃饭或玩玩具。",L"满屏散步、奔跑和休息，偶尔来找你。",L"常在屏幕底边两侧休息，偶尔换个位置或来找你。"};
_Static_assert(ARRAYSIZE(demos)==DEMO_COUNT && ARRAYSIZE(names)==CAT_COUNT &&
    ARRAYSIZE(defaults)==CAT_COUNT && ARRAYSIZE(english)==CAT_COUNT && ARRAYSIZE(fur)==CAT_COUNT,
    "Windows catalog is out of date");
static const ARGB ink=0xff302e2b, muted=0xff716e69, white=0xffffffff, track=0xffefefeb;
static const ARGB accents[]={0xffba561f,0xff995630,0xff416b8c,0xff565175,0xffb94e55,0xff087e73,0xff4160a1,0xff514878,0xff9a451d};
static const ARGB pastels[]={0xffffd4ab,0xffead1b9,0xffc9dbea,0xffd8d5eb,0xffffd1cf,0xffc0e2da,0xffc1d9f0,0xffd4cfeb,0xffffd6b8};
static ULONG_PTR gdi;
static GpImage *strip;
static IStream *stream;
static GpFontFamily *family;
static HWND panel,edit,marker;
static HFONT editFont;
static HINSTANCE app;
static WNDPROC editProc;
static int tab,mode,hot,focus,drag,editing,lastCoat=-1,lesson=-1;
static float ratio;
static ULONGLONG start, soundAt;
static BOOL qa,practicing;
static int markerStyle,markerSide;
static BYTE audio[sizeof(cue6)];
Preferences prefs={.coat=0,.size=86,.flags=31,.energy=85,.wait=10,.volume=32,.speed=1,.stride=1,.scope=BOTH};

const wchar_t *pet_name(int i) {return prefs.names[i][0] ? prefs.names[i] : names[i];}


void settings_load(void) {
    qa = GetEnvironmentVariableW(L"MIKAN_WINDOW_TEST",NULL,0)>0;
    if (qa) return;
    Preferences stored={0};
    DWORD bytes=sizeof(stored);
    LSTATUS result=RegGetValueW(HKEY_CURRENT_USER,key,L"Options3",RRF_RT_REG_BINARY,NULL,&stored,&bytes);
    if (result==ERROR_FILE_NOT_FOUND) {
        bytes=OPTIONS2_BYTES;
        result=RegGetValueW(HKEY_CURRENT_USER,key,L"Options2",RRF_RT_REG_BINARY,NULL,&stored,&bytes);
        if (result==ERROR_SUCCESS && bytes!=OPTIONS2_BYTES) return;
    } else if (result==ERROR_SUCCESS && bytes!=sizeof(stored)) return;
    if (result==ERROR_FILE_NOT_FOUND) {
        bytes=LEGACY_BYTES;
        result=RegGetValueW(HKEY_CURRENT_USER,key,L"Options1",RRF_RT_REG_BINARY,NULL,&stored,&bytes);
        if (bytes!=LEGACY_BYTES) return;
    }
    if (result==ERROR_SUCCESS) decode_options(&prefs,&stored,bytes);
}

void settings_save(void) {
    if (qa) return;
    HKEY storage;
    if (RegCreateKeyExW(HKEY_CURRENT_USER,key,0,NULL,REG_OPTION_NON_VOLATILE,KEY_SET_VALUE,
                        NULL,&storage,NULL)==ERROR_SUCCESS) {
        RegSetValueExW(storage,L"Options3",0,REG_BINARY,(const BYTE*)&prefs,sizeof(prefs));
        RegCloseKey(storage);
    }
}

BOOL settings_has_pointer(POINT point) {
    RECT r;
    return panel && !IsIconic(panel) && GetForegroundWindow()==panel &&
           GetWindowRect(panel,&r) && PtInRect(&r,point);
}

void play_cue(int id) {
    static const BYTE *clips[]={cue1,cue2,cue3,cue4,cue5,cue6,cue7,cue8,cue9,cue10,cue11,cue12,cue13};
    static const size_t bytes[]={sizeof(cue1),sizeof(cue2),sizeof(cue3),sizeof(cue4),sizeof(cue5),sizeof(cue6),sizeof(cue7),sizeof(cue8),sizeof(cue9),sizeof(cue10),sizeof(cue11),sizeof(cue12),sizeof(cue13)};
    if (id<=0 || id>(int)ARRAYSIZE(clips) || GetTickCount64()-soundAt<105 || !prefs.volume) return;
    soundAt=GetTickCount64();
    int n=(int)bytes[id-1];
    if (n<44 || n>(int)sizeof(audio)) return;
    PlaySoundW(NULL,NULL,0);
    memcpy(audio,clips[id-1],n);
    for(int j=44;j<n;j+=2) {
        short s;
        memcpy(&s,audio+j,2);
        s=(short)((int)s*prefs.volume/100);
        memcpy(audio+j,&s,2);
    }
    PlaySoundW((LPCWSTR)audio,NULL,SND_ASYNC|SND_MEMORY|SND_NODEFAULT);
}

static BOOL graphics(void) {
    if (gdi) return TRUE;
    GdiplusStartupInput init={.GdiplusVersion=1};
    if (GdiplusStartup(&gdi,&init,NULL)!=Ok) return FALSE;
    if (GdipCreateFontFamilyFromName(L"Microsoft YaHei UI",NULL,&family)!=Ok)
        GdipGetGenericFontFamilySansSerif(&family);
    stream=SHCreateMemStream(faces,sizeof(faces));
    if (stream) GdipLoadImageFromStream(stream,&strip);
    return TRUE;
}
// The pet and the item are separate click-through windows. Keeping one small
// cached DIB means a stationary bowl costs no redraws during a long approach.
static HWND itemWindow;
static GpImage *atlas;
static IStream *itemStream;
static HDC itemDC;
static HGDIOBJ oldItemBitmap;
static HBITMAP itemBitmap;
static BYTE *itemBits;
static int painted = -1, itemCapacity;
static RECT previousItem;
static BYTE previousAlpha;

static BOOL item_draw(GpGraphics *g,int index,int x,int y,int side) {
    if(index<0 || index>=ITEM_COUNT || side<=0) return FALSE;
    if(!atlas) {
        if(!itemStream) itemStream=SHCreateMemStream(itemFrames,sizeof(itemFrames));
        if(!itemStream || GdipLoadImageFromStream(itemStream,&atlas)!=Ok) return FALSE;
    }
    return GdipDrawImageRectRectI(g,atlas,x,y,side,side,index%ITEM_COLUMNS*ITEM_PX,
            index/ITEM_COLUMNS*ITEM_PX,ITEM_PX,ITEM_PX,UnitPixel,NULL,NULL,NULL)==Ok;
}

static void discard_item(void) {
    if(itemBitmap) {
        SelectObject(itemDC,oldItemBitmap);
        DeleteObject(itemBitmap);
        itemBitmap=NULL;
    }
    if(itemDC) {DeleteDC(itemDC);itemDC=NULL;}
    itemCapacity=0;
    painted=-1;
}

void item_update(const PetFrame *f,POINT origin,float scale) {
    if(!f || f->item<0 || f->itemAlpha<0.004f || f->itemSize<=0) {
        if(itemWindow && IsWindowVisible(itemWindow)) ShowWindow(itemWindow,SW_HIDE);
        return;
    }
    if(!graphics()) return;
    if(!itemWindow)
        itemWindow=CreateWindowExW(WS_EX_LAYERED|WS_EX_TOOLWINDOW|WS_EX_NOACTIVATE|WS_EX_TRANSPARENT|WS_EX_TOPMOST,
                L"STATIC",qa?L"Mikan.Prop.QA":L"Mikan.Prop",WS_POPUP,0,0,1,1,NULL,NULL,GetModuleHandleW(NULL),NULL);
    if(!itemWindow) return;
    int side=bounded((int)lroundf(f->itemSize*scale),4,1024);
    int index=(int)f->item;
    BYTE alpha=(BYTE)lroundf(255*f->itemAlpha);
    POINT dst={origin.x+(int)lroundf(f->itemX*scale)-side/2,origin.y-(int)lroundf(f->itemY*scale)-side/2};
    if(painted==index && previousItem.right==side && previousItem.left==dst.x && previousItem.top==dst.y &&
            previousAlpha==alpha && IsWindowVisible(itemWindow)) return;
    if(side>itemCapacity) {
        discard_item();
        int n=(side+63)&~63;
        BITMAPINFO info={.bmiHeader={.biSize=sizeof(BITMAPINFOHEADER),.biWidth=n,.biHeight=-n,
                                    .biPlanes=1,.biBitCount=32,.biCompression=BI_RGB}};
        itemDC=CreateCompatibleDC(NULL);
        itemBitmap=CreateDIBSection(itemDC,&info,DIB_RGB_COLORS,(void**)&itemBits,NULL,0);
        if(!itemDC || !itemBitmap) {discard_item();return;}
        oldItemBitmap=SelectObject(itemDC,itemBitmap);
        itemCapacity=n;
    }
    if(index!=painted || side!=previousItem.right) {
        GpBitmap *dest;
        GpGraphics *g;
        if(GdipCreateBitmapFromScan0(side,side,4*itemCapacity,PixelFormat32bppPARGB,itemBits,&dest)!=Ok) return;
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
    if(!UpdateLayeredWindow(itemWindow,NULL,&dst,&size,itemDC,&src,0,&blend,ULW_ALPHA)) return;
    previousItem=(RECT){dst.x,dst.y,side,side};
    painted=index;
    previousAlpha=alpha;
    if(!IsWindowVisible(itemWindow)) ShowWindow(itemWindow,SW_SHOWNOACTIVATE);
}

static void pill(GpGraphics *g,float x,float y,float w,float h,float radius,ARGB color) {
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
static Control controls[40];
static int count;
static GpGraphics *canvas;
static ARGB accent;

static void label(const wchar_t *s,float x,float y,float w,float h,float size,int weight,int align,ARGB color) {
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
    GdipDrawString(canvas,s,-1,font,&box,format,(GpBrush*)brush);
    GdipDeleteBrush((GpBrush*)brush);
    GdipDeleteStringFormat(format);
    GdipDeleteFont(font);
}
static void box(int x,int y,int w,int h,int r,ARGB c){pill(canvas,x,y,w,h,r,c);}
static void hit(int id,int x,int y,int w,int h) {
    if (count < (int)ARRAYSIZE(controls)) controls[count++]=(Control){id,x,y,w,h};
    if (focus==id) {
        GpPen *pen;
        GdipCreatePen1(accent,1.3f,UnitPixel,&pen);
        GdipDrawRectangle(canvas,pen,x+1,y+1,w-2,h-2);
        GdipDeletePen(pen);
    }
}
static void segmented(const wchar_t **labels,int first,int n,int value,int x,int y,int w,int h,int font) {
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
static void slider(int id,const wchar_t *text,int y,int value) {
    wchar_t v[32];
    if(id==ENERGY) swprintf(v,32,L"最高 %d pt/s",(int)lroundf(topSpeed));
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
static void action(int id,const wchar_t *s,int x,int y,int w,BOOL filled) {
    ARGB c=filled?accent:track;
    if(hot==id) c=filled?0xff38332e:0xffe5e7e1;
    box(x,y,w,36,18,c);
    label(s,x,y,w,36,14,1,1,filled?white:ink);
    hit(id,x,y,w,36);
}
static void heading(const wchar_t *l,const wchar_t *r,int y) {
    label(l,L,y,RW-100,26,15,1,0,ink);
    label(r,L+RW-160,y,160,26,13,0,2,muted);
}
static void cats(void) {
    heading(L"选择猫咪",fur[prefs.coat],81);
    for(int i=0;i<CAT_COUNT;i++) {
        int x=L+10+i%5*70, y=111+i/5*72;
        if(i==prefs.coat || hot==CAT+i) {
            box(x,y,48,48,24,i==prefs.coat?accent:0xffdeddd8);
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
        label(pet_name(i),x-10,y+47,68,22,13,i==prefs.coat,1,i==prefs.coat?accent:ink);
        hit(CAT+i,x-8,y,64,68);
    }
    int choice=prefs.nature[prefs.coat];
    wchar_t caption[40];
    swprintf(caption,40,L"%ls%ls  ▾",characters[choice?choice:defaults[prefs.coat]],choice?L"":L" · 默认");
    label(L"性格",L,262,42,32,15,1,0,ink);
    action(NATURE,caption,L+45,260,117,FALSE);
    toggle(L"奶白描边",L+208,262,RW-208,OUTLINE);
    slider(SIZE_ID,L"猫咪大小",308,prefs.size);
    heading(L"光标装饰",L"保留系统指针",378);
    const wchar_t *styles[]={L"系统",L"圆点",L"爪印"};
    segmented(styles,MARKER,3,prefs.marker,L,409,RW,39,14);
}
static void behavior(void) {
    const wchar_t *speeds[]={L"原速",L"轻快",L"飞奔"};
    const wchar_t *strides[]={L"小步",L"舒展",L"大步"};
    label(L"追赶速度",L,86,94,34,15,1,0,ink);
    segmented(speeds,SPEED,3,prefs.speed,L+96,86,RW-96,34,14);
    label(L"步幅",L,126,94,34,15,1,0,ink);
    segmented(strides,STRIDE,3,prefs.stride,L+96,126,RW-96,34,14);
    slider(ENERGY,L"动作活力与摆尾",172,prefs.energy);
    label(L"空闲多久后睡觉",L,238,RW,25,15,1,0,ink);
    const wchar_t *periods[]={L"10 秒",L"20 秒",L"45 秒",L"1 分",L"2 分",L"5 分"};
    int i=0; while(i<5 && waits[i]!=prefs.wait) i++;
    segmented(periods,WAIT,6,i,L,266,RW,34,13);
    toggle(L"滚轮打滚",L,309,154,ROLL);
    toggle(L"晃动摔倒",L+190,309,160,STUMBLE);
    box(L,350,RW,1,0,track);
    toggle(L"互动音效",L,359,158,SOUND);
    action(LISTEN,L"试听",L+262,357,88,FALSE);
    slider(VOLUME,L"音量",403,prefs.volume);
}
static void habits(void) {
    heading(L"陪伴模式",L"",86);
    segmented(companies,COMPANY,3,prefs.company,L,121,RW,38,14);
    label(tips[prefs.company],L,166,RW,25,14,0,0,muted);
    if (prefs.company==FOLLOW) toggle(L"空闲时自己玩",L,199,RW,HABITS);
    box(L,242,RW,1,0,track);
    toggle(prefs.company==QUIET?L"打字时让路":L"打字时让路或跟打",L,254,RW,TYPING);
    const wchar_t *bubbles[]={L"可爱气泡",L"只敲键盘"};
    segmented(bubbles,BUBBLES,2,prefs.hideBubbles,L,296,RW,38,14);
    label(L"跨应用只跟节奏，识别到密码框时会捂眼。",L,342,RW,24,13,0,0,muted);
    label(L"在左侧点「试按键」体验字母、空格和回车。",L,366,RW,24,13,0,0,muted);
    action(INVITE_ID,L"下次一起打字",L,407,166,TRUE);
    action(CALL,L"叫来陪我",L+178,407,RW-178,FALSE);
}

static void taskbar_options(void) {
    const wchar_t *ranges[]={L"只在桌面",L"两边都去",L"只在任务栏"};
    heading(L"活动范围",L"",86);
    segmented(ranges,SCOPE,3,prefs.scope,L,121,RW,38,14);
    label(L"小猫沿任务栏上沿走动，指针靠近时会让路。",L,172,RW,26,14,0,0,muted);
    label(L"没有可用的横向任务栏时，回到桌面活动。",L,198,RW,26,14,0,0,muted);
    box(L,242,RW,1,0,track);
    heading(L"任务栏乐园",L"",259);
    label(L"右键托盘爪印，打开「任务栏乐园」。",L,298,RW,26,14,0,0,muted);
    label(L"可以点名让它探头、追蝴蝶、吃饭或睡个午觉。",L,324,RW,26,14,0,0,muted);
    action(CALL,L"叫回桌面",L,407,166,TRUE);
}

static void guide_view(void) {
    const wchar_t *actions[]={L"摸头",L"求抱抱",L"追扑",L"老吴"};
    const wchar_t *steps[]={L"在额头上轻轻左右来回两次。",L"移到两只耳朵上方，停约 0.7 秒。",
        L"在前爪前慢慢横移，再迅速抽走。",L"快速掠过脸前两次，移到旁边停一下。"};
    label(L"怎么逗猫",L,33,214,38,20,1,0,ink);
    action(GUIDE_BACK,L"返回设置",L+246,34,104,FALSE);
    label(L"等猫醒着停稳，用普通箭头跟着橙点试试，不用按键。",L,78,RW,26,13,0,0,muted);
    for(int i=0;i<4;i++) {
        int y=118+i*75;
        BOOL chosen=i==lesson;
        box(L,y,RW,65,12,chosen?pastels[prefs.coat]:track);
        label(actions[i],L+16,y+4,RW-76,27,15,1,0,ink);
        label(steps[i],L+16,y+30,RW-27,26,13,0,0,ink);
        label(chosen?L"重播":L"播放",L+RW-62,y+5,45,23,12,1,2,accent);
        hit(LESSON+i,L,y,RW,65);
    }
    label(L"选自由模式，或选黏人并打开「空闲时自己玩」。",L,422,RW,27,13,0,0,muted);
    label(L"玩完让它歇一会儿，也可以点托盘菜单的「逗一逗」。",L,449,RW,27,13,0,0,muted);
    label(L"橙点代表鼠标",45,403,260,36,14,1,1,ink);
    action(LESSON+lesson,L"再看一次",115,449,120,FALSE);
}

static void repaint(HDC target) {
    RECT rect;
    GetClientRect(panel,&rect);
    HDC mem=CreateCompatibleDC(target);
    HBITMAP buf=CreateCompatibleBitmap(target,rect.right,rect.bottom);
    HGDIOBJ old=SelectObject(mem,buf);
    if(GdipCreateFromHDC(mem,&canvas)!=Ok) goto done;
    count=0;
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
    if(!edit) {
        label(pet_name(prefs.coat),76,34,198,47,30,1,1,ink);
        label(L"改名",267,45,58,25,13,0,1,accent);
        hit(NAME,36,32,292,50);
    }
    label(english[prefs.coat],0,81,R,23,12,1,1,accent);
    if(prefs.names[prefs.coat][0] && !edit) {
        label(L"恢复默认名",226,82,120,24,12,0,1,muted);
        hit(RESET_NAME,236,83,108,22);
    }
    int side=(int)lroundf(322*ratio);
    ULONGLONG elapsed=GetTickCount64();
    float age=start ? (elapsed-start)/1000.f : 0;
    if(!start) start=elapsed;
    const PetFrame *preview=pet_preview(lesson<0 ? mode : DEMO_COUNT+lesson,age,side);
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
    if(lesson>=0) guide_view();
    else {
        const wchar_t *choices[4];
        int selected=-1;
        for(int j=0;j<4;j++) {
            int k=tab==2?quick[j]:j;
            choices[j]=demos[k];
            if(mode==k) selected=j;
        }
        segmented(choices,SHOW,4,selected,29,407,292,40,14);
        wchar_t caption[48];
        swprintf(caption,48,L"预览 · %ls  ▾",demos[mode]);
        int left=mode==7 || mode==4 ? 29 : 88;
        label(caption,left,456,174,35,14,1,1,accent);
        hit(MORE,left,456,174,35);
        if(mode==7) action(LISTEN,L"试听",213,456,83,FALSE);
        if(mode==4) action(TRY_KEYS,practicing?L"试按中 · Esc":L"试按键",208,456,108,practicing);
        segmented(tabs,TAB,4,tab,L,29,RW,43,14);
        if(tab==0) cats(); else if(tab==1) behavior(); else if(tab==2) habits(); else taskbar_options();
        label(L"怎么逗猫",L,464,105,31,14,1,0,accent);
        hit(GUIDE_OPEN,L,464,105,31);
        label(L"更改自动保存",L+155,468,195,25,12,0,2,muted);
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
        wchar_t text[26]={0};
        GetWindowTextW(input,text,26);
        StrTrimW(text,L" \t\r\n");
        wcscpy(prefs.names[editing],text);
        settings_changed();
        settings_save();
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

static void rename_cat(void) {
    editing=prefs.coat;
    edit=CreateWindowExW(WS_EX_CLIENTEDGE,L"EDIT",pet_name(editing),
        WS_CHILD|WS_VISIBLE|ES_CENTER|ES_AUTOHSCROLL,(int)(60*ratio),(int)(40*ratio),
        (int)(230*ratio),(int)(34*ratio),panel,NULL,app,NULL);
    if(!edit) return;
    editFont=CreateFontW(-(int)(21*ratio),0,0,0,FW_BOLD,FALSE,FALSE,FALSE,DEFAULT_CHARSET,
                         0,0,CLEARTYPE_QUALITY,0,L"Microsoft YaHei UI");
    SendMessageW(edit,WM_SETFONT,(WPARAM)editFont,TRUE);
    SendMessageW(edit,EM_SETLIMITTEXT,24,0);
    SendMessageW(edit,EM_SETSEL,0,-1);
    editProc=(WNDPROC)SetWindowLongPtrW(edit,GWLP_WNDPROC,(LONG_PTR)edit_handler);
    SetFocus(edit);
}

static BOOL is_slider(int id) {return id==SIZE_ID || id==ENERGY || id==VOLUME;}
static void slide(int id,int x,int direction) {
    float t=(x-L-9)/(float)(RW-18);
    int *v=id==SIZE_ID?&prefs.size:id==ENERGY?&prefs.energy:&prefs.volume;
    int lo=id==SIZE_ID?56:0, hi=id==SIZE_ID?184:100, step=id==SIZE_ID?2:id==ENERGY?5:1;
    *v=bounded(direction ? *v+direction*step:lo+(int)lroundf(t*(hi-lo)/step)*step,lo,hi);
    settings_changed();
    settings_refresh();
}

static int choose(int id,const wchar_t **items,int length,int current) {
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
        AppendMenuW(menu,MF_STRING|(i==current?MF_CHECKED:0),1+i,items[i]);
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

// Only WM_KEYDOWN sent to the focused settings panel can reach this
// function, after explicitly clicking the practice button. No global hook.
static int practice_key(WPARAM k) {
    if(k>='A' && k<='Z') return (int)k-'A'+1;
    if(k>='0' && k<='9') return (int)k;
    switch(k) {
    case VK_SPACE: return 27;
    case VK_RETURN: return 28;
    case VK_BACK: case VK_DELETE: return 29;
    case VK_TAB: return 30;
    case VK_LEFT: return 128;
    case VK_RIGHT: return 129;
    case VK_UP: return 130;
    case VK_DOWN: return 131;
    default: return 0;
    }
}

static void activate(int id) {
    if(id==TRY_KEYS) { practice(!practicing); return; }
    practice(FALSE);
    if(id==GUIDE_OPEN || id==GUIDE_BACK || (id>=LESSON && id<LESSON+4)) {
        lesson=id==GUIDE_BACK ? -1 : id==GUIDE_OPEN ? 0 : id-LESSON;
        start=0;
        focus=0;
        settings_refresh();
        return;
    }
    if(id==NAME) { rename_cat(); return; }
    if(id==RESET_NAME) prefs.names[prefs.coat][0]=0;
    if(id>=SCOPE && id<SCOPE+3) prefs.scope=id-SCOPE;
    if(id>=TAB && id<TAB+4) {tab=id-TAB;mode=tab==2?4:0;start=0;}
    if(id>=SHOW && id<SHOW+4) {mode=tab==2?quick[id-SHOW]:id-SHOW;start=0;}
    if(id==MORE) {mode=choose(MORE,demos,DEMO_COUNT,mode);start=0;}
    if(id==NATURE) prefs.nature[prefs.coat]=choose(NATURE,characters,7,prefs.nature[prefs.coat]);
    if(id>=SPEED && id<SPEED+3) {prefs.speed=id-SPEED;mode=0;start=0;}
    if(id>=STRIDE && id<STRIDE+3) {prefs.stride=id-STRIDE;mode=0;start=0;}
    if(id>=COMPANY && id<COMPANY+3) prefs.company=id-COMPANY;
    if(id>=BUBBLES && id<BUBBLES+2) {prefs.hideBubbles=id-BUBBLES;mode=4;start=0;}
    if(id>=CAT && id<CAT+CAT_COUNT) prefs.coat=id-CAT;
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
        if(!IsIconic(w) && panel) repaint(dc);
        EndPaint(w,&ps);
        return 0;
    }
    case WM_PRINTCLIENT: if(panel) repaint((HDC)wp); return 0;
    case WM_TIMER: if(!IsIconic(w)) settings_refresh(); return 0;
    case WM_DPICHANGED: end_edit(TRUE); resize_panel(w,(RECT*)lp); return 0;
    case WM_COMMAND:
        if(edit && (HWND)lp==edit && HIWORD(wp)==EN_KILLFOCUS) PostMessageW(w,WM_APP+2,0,lp);
        return 0;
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
                int key=practice_key(wp);
                if(key) pet_event(PRACTICE_TAP,key,(GetKeyState(VK_SHIFT)&0x8000)?1:0,0);
            }
            return 0;
        }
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
    case WM_DESTROY:
        lesson=-1;
        practice(FALSE);KillTimer(w,1);end_edit(TRUE);panel=NULL;focus=hot=drag=0;return 0;
    }
    return DefWindowProcW(w,msg,wp,lp);
}

void settings_open(HINSTANCE instance) {
    if(panel) { ShowWindow(panel,SW_RESTORE); SetForegroundWindow(panel); return; }
    if(!graphics()) return;
    app=instance;
    WNDCLASSW wc={.lpfnWndProc=panel_proc,.hInstance=app,.lpszClassName=qa?L"Mikan.Windows.Settings.QA":L"Mikan.Windows.Settings",
                  .hIcon=LoadIconW(app,MAKEINTRESOURCEW(1)),.hCursor=LoadCursorW(NULL,IDC_ARROW)};
    RegisterClassW(&wc);
    POINT p;
    GetCursorPos(&p);
    ratio=1;
    panel=CreateWindowExW(0,wc.lpszClassName,L"蜜柑设置",WS_OVERLAPPED|WS_CAPTION|WS_SYSMENU|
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
    if(panel) activate(GUIDE_OPEN);
}

void settings_close(void) {
    if(panel) DestroyWindow(panel);
    if(marker) DestroyWindow(marker);
    if(itemWindow) DestroyWindow(itemWindow);
    discard_item();
    if(atlas) GdipDisposeImage(atlas);
    if(itemStream) IStream_Release(itemStream);
    PlaySoundW(NULL,NULL,0);
    if(strip) GdipDisposeImage(strip);
    if(stream) IStream_Release(stream);
    if(family) GdipDeleteFontFamily(family);
    if(gdi) GdiplusShutdown(gdi);
}
