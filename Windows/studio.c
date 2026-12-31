#define UNICODE
#define _UNICODE
#include <windows.h>
#include <commdlg.h>
#include <gdiplus.h>
#include <shellapi.h>
#include <math.h>
#include <stddef.h>
#include "panel.h"
#include "studio.h"
#include "companion.h"
#include "recipes.h"
_Static_assert(ARRAYSIZE(templates)<=PERSONALITY_BASE,"Preset IDs overlap");

// Only a committed recipe changes the desktop cat. Imports always start a
// new draft and cannot overwrite the active recipe, even with the same name.
typedef struct { int count,active; WireCat cats[CAT_LIMIT]; uint32_t lastID; } Catalog;
_Static_assert(offsetof(WireCat,eye2)==180 && offsetof(WireCat,localID)==184,"Legacy cat layout changed");
static Catalog catalog={.active=-1};
static BOOL opened,dirty;
static int page,editing;
static WireCat draft;
static const wchar_t *feedback;
static const wchar_t *store=L"CatCatalog3";

BOOL studio_open(void) {return opened;}
int studio_count(void) {return catalog.count;}
int studio_active(void) {return catalog.active;}
const WireCat *studio_cat(int i) {return (i>=0 && i<catalog.count)?&catalog.cats[i]:NULL;}
const WireCat *studio_shown(void) {return opened ? &draft : studio_cat(catalog.active);}
const wchar_t *studio_subtitle(void) {return patterns[studio_shown()->pattern];}
void studio_menu_name(int i,wchar_t text[128]) {
    const wchar_t *s=catalog.cats[i].name;
    int n=0;
    while(*s) { if(*s==L'&') text[n++]=L'&'; text[n++]=*s++; }
    text[n]=0;
}
static void use_active(void) {
    const WireCat *active=studio_cat(catalog.active);
    exchange(CAT_USE,active!=NULL,active,active?sizeof(*active):0);
}
void studio_load(void) {
    Catalog old={0};
    BOOL migrate=!load_data(store,&old,sizeof(old));
    if(migrate) {
        // v1 没有右眼，v2 没有档案号。按各自原始步长迁移，不改变顺序和选中项。
        struct { int count,active; BYTE cats[CAT_LIMIT][offsetof(WireCat,localID)]; } legacy;
        unsigned stride=offsetof(WireCat,localID);
        if(!load_data(L"CatCatalog2",&legacy,sizeof(legacy))) {
            stride=offsetof(WireCat,eye2);
            if(!load_data(L"CatCatalog1",&legacy,offsetof(Catalog,cats)+CAT_LIMIT*stride)) return;
        }
        old.count=legacy.count;
        old.active=legacy.active;
        for(int i=0;i<CAT_LIMIT;i++) {
            memcpy(&old.cats[i],(BYTE*)legacy.cats+i*stride,stride);
            if(i<old.count) old.cats[i].localID=++old.lastID;
        }
    }
    if(old.count<0 || old.count>CAT_LIMIT) return;
    catalog.lastID=old.lastID;
    for(int i=0;i<old.count;++i) {
        WireCat c=old.cats[i];
        if(!cat_valid(&c)) continue;
        if(i==old.active) catalog.active=catalog.count;
        catalog.cats[catalog.count++]=c;
    }
    if(migrate && !save_data(store,&catalog,sizeof(catalog)))
        MessageBoxW(panel,tr(L"无法保存猫咪。请检查用户设置的写入权限。"),L"Mikan",MB_ICONWARNING);
    use_active();
}
static BOOL commit_catalog(const Catalog *next) {
    if(!save_data(store,next,sizeof(*next))) {
        MessageBoxW(panel,tr(L"无法保存猫咪。请检查用户设置的写入权限。"),L"Mikan",MB_ICONWARNING);
        return FALSE;
    }
    catalog=*next;
    use_active();
    return TRUE;
}
void studio_tail(int style) {
    if(!studio_cat(catalog.active) || style<0 || style>3) return;
    Catalog next=catalog;
    WireCat *c=&next.cats[next.active];
    c->flags=(c->flags&~12)|(style<<2);
    commit_catalog(&next);
}
BOOL studio_select(int i) {
    if(i==catalog.active) return TRUE;
    if(i!=-1 && !studio_cat(i)) return FALSE;
    Catalog next=catalog;
    next.active=i;
    return commit_catalog(&next);
}
static void preview(BOOL changed,const wchar_t *message) {
    if(changed) dirty=TRUE;
    feedback=message;
    exchange(CAT_DRAFT,1,&draft,sizeof(draft));
    settings_refresh();
}
static void new_cat(void) {
    editing=-1;
    cat_change(CAT_PRESET,0,&draft);
    lstrcpynW(draft.name,tr(L"小团子"),ARRAYSIZE(draft.name));
    page=0;
    dirty=FALSE;
    preview(FALSE,NULL);
}
void studio_begin(const WireCat *imported) {
    if(opened) return;
    opened=TRUE; page=0; dirty=FALSE;
    DragAcceptFiles(panel,TRUE);
    editing=imported?-1:catalog.active;
    if(imported) {draft=*imported; preview(TRUE,(draft.flags>>2)&3?L"请核对尾长与花纹后保存。":L"尾长未指定，暂按标准预览。可对照照片再选。");}
    else if(editing<0) new_cat();
    else {draft=catalog.cats[editing]; preview(FALSE,NULL);}
}
void studio_end(void) {
    if(!opened) return;
    opened=dirty=FALSE;
    DragAcceptFiles(panel,FALSE);
    exchange(CAT_DRAFT,0,NULL,0);
}
BOOL studio_leave(void) {
    return !dirty || MessageBoxW(panel,tr(L"放弃尚未保存的修改吗？"),tr(L"捏猫工坊"),
                                  MB_YESNO|MB_DEFBUTTON2|MB_ICONQUESTION)==IDYES;
}
static void commit_draft(BOOL remove) {
    Catalog next=catalog;
    uint32_t removed=0;
    if(remove) {
        if(editing<0 || MessageBoxW(panel,tr(L"从我的猫中删除这只猫吗？"),draft.name,
            MB_YESNO|MB_DEFBUTTON2|MB_ICONQUESTION)!=IDYES) return;
        removed=next.cats[editing].localID;
        --next.count;
        memmove(&next.cats[editing],&next.cats[editing+1],(next.count-editing)*sizeof(draft));
        ZeroMemory(&next.cats[next.count],sizeof(draft));
        if(next.active==editing) next.active=-1;
        else if(next.active>editing) next.active--;
    } else {
        if(!cat_valid(&draft)) {feedback=L"昵称需要 1–8 个字。"; return;}
        if(editing<0 && next.count==CAT_LIMIT) {feedback=L"已保存 24 只猫，请先删除一只再领养。";return;}
        draft.localID=editing<0 ? ++next.lastID : next.cats[editing].localID;
        next.active=editing<0?next.count++:editing;
        next.cats[next.active]=draft;
    }
    if(!commit_catalog(&next)) return;
    if(removed) life_forget(removed);
    studio_end();
    settings_changed();
}
void studio_rename(const wchar_t *name) {
    WireCat c=draft;
    lstrcpynW(c.name,name,ARRAYSIZE(c.name));
    if(!cat_valid(&c)) {feedback=L"昵称需要 1–8 个字。"; return;}
    draft=c;
    preview(TRUE,NULL);
}
static void color_picker(int i) {
    static COLORREF colors[16];
    DWORD rgb=i==4?(draft.eye2&0xffffff):draft.colors[i];
    CHOOSECOLORW choose={.lStructSize=sizeof(choose),.hwndOwner=panel,.lpCustColors=colors,
        .rgbResult=RGB((rgb>>16)&255,(rgb>>8)&255,rgb&255),.Flags=CC_RGBINIT|CC_FULLOPEN};
    if(!ChooseColorW(&choose)) return;
    rgb=choose.rgbResult;
    rgb=RGB(GetBValue(rgb),GetGValue(rgb),GetRValue(rgb));
    if(i==4) draft.eye2=0x1000000|rgb;
    else draft.colors[i]=rgb;
    preview(TRUE,NULL);
}
void studio_photo(const wchar_t *path) {
    if(!opened) return;
    WirePhoto image={.cat=draft};
    GpImage *src=NULL;
    GpBitmap *bmp=NULL;
    GpGraphics *g=NULL;
    BOOL ok=FALSE;
    // Sample locally. Release the file immediately. No photo path or pixel
    // data is part of the recipe saved to the registry or sent to the clipboard.
    if(GdipLoadImageFromFile(path,&src)==Ok &&
       GdipCreateBitmapFromScan0(PHOTO_SIDE,PHOTO_SIDE,PHOTO_SIDE*4,PixelFormat32bppARGB,
                                  (BYTE*)image.argb,&bmp)==Ok &&
       GdipGetImageGraphicsContext((GpImage*)bmp,&g)==Ok) {
        GdipSetInterpolationMode(g,InterpolationModeHighQualityBicubic);
        ok=GdipDrawImageRectI(g,src,0,0,PHOTO_SIDE,PHOTO_SIDE)==Ok;
    }
    if(g) GdipDeleteGraphics(g);
    if(bmp) GdipDisposeImage((GpImage*)bmp);
    if(src) GdipDisposeImage(src);
    if(ok && pet_exchange(CAT_PHOTO,1,0,&image,sizeof(image),&draft,sizeof(draft)))
        preview(TRUE,L"已按照片中央取色，尾长保持不变。");
    else preview(FALSE,L"无法取色，请选择主体居中的猫咪照片。");
}
static void pick_photo(void) {
    wchar_t file[MAX_PATH]={0};
    OPENFILENAMEW dialog={.lStructSize=sizeof(dialog),.hwndOwner=panel,
        .lpstrFile=file,.nMaxFile=ARRAYSIZE(file),.lpstrFilter=L"PNG, JPEG, BMP\0*.png;*.jpg;*.jpeg;*.bmp\0",
        .Flags=OFN_FILEMUSTEXIST|OFN_NOCHANGEDIR|OFN_PATHMUSTEXIST|OFN_HIDEREADONLY};
    if(GetOpenFileNameW(&dialog)) studio_photo(file);
}
static void paste_cat(void) {
    wchar_t *text=malloc((WIRE_BYTES+1)*sizeof(wchar_t));
    char *bytes=malloc(WIRE_BYTES+1);
    WireCat cat={0};
    int n=text && bytes && read_user_text(panel,text,WIRE_BYTES+1)?
        WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,text,-1,bytes,WIRE_BYTES+1,NULL,NULL):0;
    int result=n>1 ? cat_import_status(bytes,n-1,&cat) : 0;
    free(bytes); free(text);
    if(result<0) {feedback=L"暂不支持此分享码版本，请更新蜜柑。";return;}
    if(!result || !cat_valid(&cat)) {feedback=L"未识别配方。请复制完整分享码或 JSON。";return;}
    if(!studio_leave()) return;
    editing=-1; draft=cat; page=0;
    preview(TRUE,(draft.flags>>2)&3?L"请核对尾长与花纹后保存。":L"尾长未指定，暂按标准预览。可对照照片再选。");
}
static void share(BOOL prompt) {
    wchar_t code[2112];
    if(!prompt) {
        char bytes[2112];
        int n=cat_valid(&draft)?codec_share(&draft,bytes,sizeof(bytes)):0;
        if(n<=0 || n>=(int)ARRAYSIZE(code)) {feedback=L"请先检查昵称和配方。";return;}
        for(int i=0;i<n;i++) code[i]=(BYTE)bytes[i];
        code[n]=0;
    }
    feedback=copy_user_text(panel,prompt?aiPrompt:code)?
        (prompt?L"已复制提示词。照片由你决定是否发送。":L"已复制分享码，可在两端粘贴。"):L"暂时无法访问剪贴板。";
}

void studio_slide(int id,int x,int direction) {
    if(!opened || id<STUDIO_TRAITS || id>=STUDIO_TRAITS+5) return;
    float *v=&draft.traits[id-STUDIO_TRAITS];
    int pos=direction?(int)lroundf(*v*100)+direction:(int)lroundf((x-L-9)*100.f/(RW-18));
    *v=bounded(pos,0,100)*.01f;
    preview(TRUE,NULL);
}
void studio_command(int id) {
    if(id==STUDIO_OPEN || id==STUDIO_PICK) {panel_studio(NULL);return;}
    if(id==MY_CATS) {
        const wchar_t *list[CAT_LIMIT];
        wchar_t names[CAT_LIMIT][128];
        for(int i=0;i<catalog.count;i++) {studio_menu_name(i,names[i]);list[i]=names[i];}
        int i=choose(id,list,catalog.count,catalog.active);
        if(i>=0 && studio_select(i)) settings_changed();
        return;
    }
    if(!opened) return;
    if(id==STUDIO_CANCEL) {if(studio_leave()) studio_end();return;}
    if(id==STUDIO_NEW) {if(studio_leave()) new_cat();return;}
    if(id==STUDIO_REMOVE || id==STUDIO_APPLY) {commit_draft(id==STUDIO_REMOVE);return;}
    if(id==STUDIO_IMPORT) {paste_cat();return;}
    if(id==STUDIO_COPY || id==STUDIO_PROMPT) {share(id==STUDIO_PROMPT);return;}
    if(id==STUDIO_PHOTO) {pick_photo();return;}
    if(id>=STUDIO_TAB && id<STUDIO_TAB+3) {page=id-STUDIO_TAB;feedback=NULL;return;}
    if(id>=STUDIO_COLOR && id<STUDIO_COLOR+5) {color_picker(id-STUDIO_COLOR);return;}
    if(id==STUDIO_STYLE) {
        int chosen=choose(id,templates,ARRAYSIZE(templates),-1);
        WireCat sample={0};
        if(chosen<0 || !cat_change(CAT_PRESET,chosen,&sample)) return;
        sample.localID=draft.localID;
        sample.hat=draft.hat; sample.neck=draft.neck;
        sample.flags=(sample.flags&~12)|(draft.flags&12);
        memcpy(sample.traits,draft.traits,sizeof(draft.traits));
        memcpy(sample.name,draft.name,sizeof(draft.name));
        draft=sample;
    } else if(id>=STUDIO_PATTERN && id<STUDIO_PATTERN+(int)ARRAYSIZE(patterns)) draft.pattern=id-STUDIO_PATTERN;
    else if(id>=STUDIO_HAT && id<STUDIO_HAT+5) draft.hat=id-STUDIO_HAT;
    else if(id>=STUDIO_NECK && id<STUDIO_NECK+4) draft.neck=id-STUDIO_NECK;
    else if(id>=STUDIO_TAIL && id<STUDIO_TAIL+4) draft.flags=(draft.flags&~12)|((id-STUDIO_TAIL)<<2);
    else if(id==STUDIO_ODD) draft.eye2=draft.eye2?0:0x1ffba48;
    else if(id==STUDIO_FOLD) draft.flags^=16;
    else if(id==STUDIO_SHORT) draft.flags^=32;
    else if(id>=STUDIO_BUILD && id<STUDIO_BUILD+3) draft.flags=(draft.flags&~192)|((id-STUDIO_BUILD)<<6);
    else if(id==STUDIO_HAIR) draft.flags^=2;
    else if(id==STUDIO_SOCKS) draft.flags^=1|CHIN_DIFFERS;
    else if(id==STUDIO_CHIN) draft.flags^=CHIN_DIFFERS;
    else if(id==STUDIO_PRESET) {
        int i=choose(id,traits,ARRAYSIZE(traits),-1);
        if(i<0 || !cat_change(CAT_PRESET,PERSONALITY_BASE+i,&draft)) return;
    } else return;
    preview(TRUE,NULL);
}
static void appearance(void) {
    action(STUDIO_STYLE,L"灵感预设 ▾",L,95,169,FALSE);
    action(STUDIO_PHOTO,L"从照片取色",L+178,95,172,FALSE);
    const wchar_t *tiles[ARRAYSIZE(patterns)];
    for(unsigned i=0;i<ARRAYSIZE(tiles);i++) tiles[i]=(i==2 && !in_english())?L"双色":patterns[i];
    segmented(tiles,STUDIO_PATTERN,ARRAYSIZE(tiles),draft.pattern,L,135,RW,29,in_english()?11:12);
    const wchar_t *names[]={L"底色",L"花纹",L"点缀",draft.eye2?L"左眼":L"眼睛",L"右眼"};
    int count=draft.eye2?5:4, width=RW/count;
    for(int i=0;i<count;i++) {
        int x=L+i*width;
        box(x,169,width-3,29,10,track);
        box(x+4,174,19,19,10,0xff000000|(i==4?draft.eye2:draft.colors[i]));
        label(names[i],x+23,169,width-26,29,11,1,1,ink);
        hit(STUDIO_COLOR+i,x,169,width-3,29);
    }
    action(STUDIO_HAIR,L"长毛",L,204,82,draft.flags&2);
    action(STUDIO_SOCKS,L"白袜",L+88,204,82,draft.flags&1);
    action(STUDIO_CHIN,L"白下巴",L+176,204,82,!!(draft.flags&1)!=!!(draft.flags&CHIN_DIFFERS));
    action(STUDIO_ODD,L"异瞳",L+264,204,86,draft.eye2!=0);
    action(STUDIO_FOLD,L"折耳",L,244,170,draft.flags&16);
    action(STUDIO_SHORT,L"短腿",L+180,244,170,draft.flags&32);
    const wchar_t *builds[]={L"标准",L"苗条",L"圆润"};
    label(L"体型",L,283,56,30,13,1,0,ink);
    segmented(builds,STUDIO_BUILD,3,(draft.flags>>6)&3,L+58,283,RW-58,30,12);
    const wchar_t *tails[]={L"未指定",L"短尾",L"标准",L"长尾"};
    label(L"尾长",L,319,56,30,13,1,0,ink);
    segmented(tails,STUDIO_TAIL,4,(draft.flags>>2)&3,L+58,319,RW-58,30,12);
    label(L"头饰",L,355,56,30,13,1,0,ink);
    segmented(hats,STUDIO_HAT,5,draft.hat,L+58,355,RW-58,30,12);
    label(L"颈饰",L,391,56,30,13,1,0,ink);
    segmented(necks,STUDIO_NECK,4,draft.neck,L+58,391,RW-58,30,12);
}
static void personality(void) {
    label(L"性格预设",L,95,120,34,15,1,0,ink);
    action(STUDIO_PRESET,L"挑选一种性格 ▾",L+135,94,RW-135,FALSE);
    const wchar_t *axes[]={L"食欲",L"爱玩",L"慵懒",L"黏人",L"胆小"};
    for(int i=0;i<5;i++) slider(STUDIO_TRAITS+i,axes[i],137+58*i,(int)lroundf(draft.traits[i]*100));
}
static void sharing(void) {
    heading(L"分享这只猫",draft.flags&CHIN_DIFFERS?L"MIKAN2":L"MIKAN1",108);
    label(L"分享码包含昵称、外观和性格，不含照片。",L,137,RW,26,13,0,0,muted);
    action(STUDIO_COPY,L"复制分享码",L,175,RW,FALSE);
    action(STUDIO_IMPORT,L"粘贴分享码或 JSON",L,221,RW,TRUE);
    box(L,278,RW,1,0,track);
    heading(L"借助 AI 捏猫",L"",296);
    label(L"把提示词和照片交给你选择的工具。",L,327,RW,22,13,0,0,muted);
    label(L"把返回的 JSON 粘贴到上方，先看预览。",L,349,RW,22,13,0,0,muted);
    action(STUDIO_PROMPT,L"复制 AI 提示词",L,391,RW,FALSE);
}
void studio_paint(void) {
    label(L"捏猫工坊",L,12,145,35,19,1,0,ink);
    if(editing>=0) {
        label(L"删除",L+157,13,68,35,13,1,1,0xffad3938);
        hit(STUDIO_REMOVE,L+157,13,68,35);
    }
    action(STUDIO_NEW,L"新建",L+240,12,110,FALSE);
    const wchar_t *tabs[]={L"外观",L"性格",L"分享"};
    segmented(tabs,STUDIO_TAB,3,page,L,56,RW,34,14);
    if(page==0) appearance();
    else if(page==1) personality();
    else sharing();
    const wchar_t *hint=page==0 && !((draft.flags>>2)&3)?L"尾长未指定，暂按标准预览。可对照照片再选。":L"点左侧名字改名。保存前只在预览中生效。";
    label(feedback?feedback:hint,L,430,RW,24,12,0,0,feedback?accent:muted);
    action(STUDIO_CANCEL,L"返回",L,458,117,FALSE);
    action(STUDIO_APPLY,editing<0?L"保存并领养":L"保存修改",L+129,458,RW-129,TRUE);
}
