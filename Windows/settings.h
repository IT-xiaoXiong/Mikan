#pragma once
#include <windows.h>
#include <stddef.h>
#include "pet_host.h"

enum { SOUND = 32, SETTINGS = 110 };
// The on-disk layout depends on the number of coats. Keep the old layout
// independent of the live catalog, including the six-name Options1 prefix.
typedef struct {
    int coat, size, flags, energy, wait, volume, marker;
    wchar_t names[9][26];
    int company, hideBubbles, nature[9];
    int speed, stride, scope;
} StoredNine;

typedef struct {
    int coat, size, flags, energy, wait, volume, marker;
    wchar_t names[13][26];
    int company, hideBubbles, nature[13];
    int speed, stride, scope;
    int accessory, language, fullScreen, hotKey, checkUpdates;
    int hoverStyle, hoverDelay;
    int barSize, barAvoid, barOff, letters;
    uint32_t tails; // Two bits per built-in cat. Custom tails live in their recipes.
    int strictTyping;
} StoredThirteen;

// 发行版 Options9 永远按 14 只猫解码。运行态数组随目录扩容，尾长不再打进单个整数。
typedef struct {
    int coat, size, flags, energy, wait, volume, marker;
    wchar_t names[14][26];
    int company, hideBubbles, nature[14];
    int speed, stride, scope;
    int accessory, language, fullScreen, hotKey, checkUpdates;
    int hoverStyle, hoverDelay;
    int barSize, barAvoid, barOff, letters;
    uint32_t tails; // Two bits per built-in cat. Custom tails live in their recipes.
    int strictTyping;
} Options9;

typedef struct {
    wchar_t name[26];
    int nature, tail;
} CatPreference;

typedef struct {
    int coat, size, flags, energy, wait, volume, marker;
    wchar_t names[CAT_COUNT][26];
    int company, hideBubbles, nature[CAT_COUNT];
    int speed, stride, scope;
    int accessory, language, fullScreen, hotKey, checkUpdates;
    int hoverStyle, hoverDelay;
    int barSize, barAvoid, barOff, letters;
    int strictTyping;
    int tails[CAT_COUNT];
    int customBarSize; // 独立存入注册表，不占用 Options9 的字段
} Preferences;

enum { BAR_WALK=1, BAR_EDGE=2, BAR_TRAY=4, BAR_DAILY=8, BAR_TOYS=16, BAR_HIDE=32, BAR_FULLSCREEN=64 };
enum { OPTIONS8_BYTES = sizeof(StoredThirteen),
       OPTIONS7_BYTES = offsetof(StoredThirteen, strictTyping), OPTIONS6_BYTES = offsetof(StoredThirteen, tails),
       OPTIONS5_BYTES = offsetof(StoredThirteen, barSize), OPTIONS4_BYTES = offsetof(StoredThirteen, hoverStyle),
       OPTIONS2_BYTES = offsetof(StoredNine, speed), OPTIONS3_BYTES = sizeof(StoredNine),
       LEGACY_BYTES = offsetof(StoredNine, names) + 6 * sizeof(((StoredNine*)0)->names[0]) };
_Static_assert(LEGACY_BYTES == 340, "Options1 layout changed");
_Static_assert(OPTIONS2_BYTES==540 && OPTIONS3_BYTES==552, "Options2/3 layout changed");
_Static_assert(OPTIONS4_BYTES==796 && OPTIONS5_BYTES==804 && OPTIONS6_BYTES==820 && OPTIONS7_BYTES==824 &&
               OPTIONS8_BYTES==828, "Options4-8 layout changed");
_Static_assert(sizeof(Options9)==884 && CAT_COUNT>=14 && sizeof(CatPreference)==60 &&
               offsetof(Options9,names)==offsetof(StoredNine,names) &&
               offsetof(Options9,names)==offsetof(StoredThirteen,names) &&
               sizeof(Options9)-offsetof(Options9,speed)==OPTIONS8_BYTES-offsetof(StoredThirteen,speed) &&
               offsetof(Preferences,strictTyping)-offsetof(Preferences,speed)==offsetof(Options9,tails)-offsetof(Options9,speed),
               "Options9 layout changed");
static inline int bounded(int v,int lo,int hi) {return v<lo ? lo : v>hi ? hi : v;}
static inline BOOL decode_options(Preferences *target, const void *data, DWORD bytes) {
    Options9 s = {.hoverDelay=1};
    if (bytes == sizeof(s)) {
        memcpy(&s,data,bytes);
        s.coat = bounded(s.coat,0,13);
    } else if (bytes == OPTIONS8_BYTES || bytes == OPTIONS7_BYTES || bytes == OPTIONS6_BYTES ||
               bytes == OPTIONS5_BYTES || bytes == OPTIONS4_BYTES) {
        // The two growing arrays shift company and speed independently.
        StoredThirteen old = {.hoverDelay=1};
        memcpy(&old,data,bytes);
        memcpy(&s,&old,offsetof(StoredThirteen,company));
        s.coat = bounded(old.coat,0,12);
        s.company = old.company;
        s.hideBubbles = old.hideBubbles;
        memcpy(s.nature,old.nature,sizeof(old.nature));
        memcpy((BYTE*)&s+offsetof(Options9,speed),(BYTE*)&old+offsetof(StoredThirteen,speed),
               sizeof(old)-offsetof(StoredThirteen,speed));
        s.tails &= (1u << (2*ARRAYSIZE(old.names)))-1;
    } else {
        if (bytes != LEGACY_BYTES && bytes != OPTIONS2_BYTES && bytes != OPTIONS3_BYTES) return FALSE;
        StoredNine old = {0};
        memcpy(&old,data,bytes);
        memcpy(&s,&old,offsetof(StoredNine,company));
        s.coat = bounded(s.coat,0,bytes == LEGACY_BYTES ? 5 : 8);
        s.company = old.company;
        s.hideBubbles = old.hideBubbles;
        memcpy(s.nature,old.nature,sizeof(old.nature));
        s.speed = old.speed;
        s.stride = old.stride;
        s.scope = old.scope;
    }
    if (s.hoverStyle<HOVER_SOLID || s.hoverStyle>HOVER_INK) s.hoverStyle=HOVER_SOLID;
    if (s.hoverDelay<0 || s.hoverDelay>2) s.hoverDelay=1;
    // Preserve the previous multiline-only consent. An invalid switch also stays strict.
    s.strictTyping = bytes < OPTIONS8_BYTES ? s.letters == 1 : s.strictTyping != 0;
    s.letters = s.letters==1 && !s.hideBubbles;
    s.barSize = bounded(s.barSize,0,bytes==sizeof(Options9) ? 3 : 2);
    s.barAvoid = bounded(s.barAvoid,0,2);
    s.barOff &= 127;
    s.accessory = bounded(s.accessory,0,2);
    s.language = bounded(s.language,0,2);
    s.hotKey = !!s.hotKey;
    s.fullScreen = !!s.fullScreen;
    s.checkUpdates = !!s.checkUpdates;
    s.size = bounded(s.size,56,184);
    s.energy = bounded(s.energy,0,100);
    s.volume = bounded(s.volume,0,100);
    s.wait = bounded(s.wait,10,300);
    s.marker = bounded(s.marker,0,2);
    if (bytes <= OPTIONS2_BYTES) {
        s.speed = s.stride = 1;
        s.scope = BOTH;
    }
    if (s.scope<DESKTOP_ONLY || s.scope>BAR_ONLY) s.scope=BOTH;
    s.speed = bounded(s.speed,0,2);
    s.stride = bounded(s.stride,0,2);
    s.flags &= 63;
    if (s.company < FOLLOW || s.company > QUIET) s.company = FOLLOW;
    s.hideBubbles = !!s.hideBubbles;
    Preferences live = {.customBarSize=64};
    memcpy(&live,&s,offsetof(Options9,company));
    live.company=s.company;
    live.hideBubbles=s.hideBubbles;
    memcpy((BYTE*)&live+offsetof(Preferences,speed),(BYTE*)&s+offsetof(Options9,speed),
           offsetof(Options9,tails)-offsetof(Options9,speed));
    live.strictTyping=s.strictTyping;
    for (unsigned i=0;i<ARRAYSIZE(s.names);++i) {
        live.names[i][25] = 0;
        live.nature[i] = s.nature[i]>=0 && s.nature[i]<=6 ? s.nature[i] : 0;
        live.tails[i] = (s.tails>>(2*i))&3;
    }
    *target = live;
    return TRUE;
}

static inline Options9 encode_options9(const Preferences *live) {
    Options9 s={0};
    memcpy(&s,live,offsetof(Options9,company));
    if(s.coat>=14) s.coat=0;
    s.company=live->company;
    s.hideBubbles=live->hideBubbles;
    memcpy(s.nature,live->nature,sizeof(s.nature));
    memcpy((BYTE*)&s+offsetof(Options9,speed),(const BYTE*)live+offsetof(Preferences,speed),
           offsetof(Options9,tails)-offsetof(Options9,speed));
    s.strictTyping=live->strictTyping;
    for(unsigned i=0;i<ARRAYSIZE(s.names);++i) s.tails|=(uint32_t)live->tails[i]<<(2*i);
    return s;
}
static inline int coat_tail(const Preferences *s) {
    return s->tails[s->coat];
}
static inline void set_coat_tail(Preferences *s,int tail) {
    s->tails[s->coat]=tail&3;
}
static inline int motion_flags(const Preferences *s) {
    return s->flags | s->company << MODE_SHIFT | (s->hideBubbles ? HIDE_BUBBLES : 0)
        | s->nature[s->coat] << NATURE_SHIFT
        | s->speed << SPEED_SHIFT | s->stride << STRIDE_SHIFT | s->scope << SCOPE_SHIFT | s->accessory << ACCESSORY_SHIFT
        | s->hoverStyle << HOVER_SHIFT | s->hoverDelay << DELAY_SHIFT
        | (s->letters && !s->hideBubbles ? LETTER_BUBBLES : 0) | coat_tail(s) << TAIL_SHIFT;
}
static inline BOOL allows_typing(const Preferences *s) {
    return (s->flags & TYPING) && (s->company!=FOLLOW || (s->flags & HABITS));
}

// Only a visible native edit control in the foreground. Inspect styles,
// never query text, send window messages or install a keyboard hook.
static inline LONG_PTR edit_style(HWND front, HWND focus) {
    wchar_t name[64];
    if (!focus || GetAncestor(focus,GA_ROOT)!=front || !IsWindowVisible(focus) ||
        !GetClassNameW(focus,name,ARRAYSIZE(name))) return 0;
    if (lstrcmpiW(name,L"Edit") && lstrcmpiW(name,L"RichEdit20W") &&
        lstrcmpiW(name,L"RICHEDIT50W") && lstrcmpiW(name,L"RichEditD2DPT")) return 0;
    return GetWindowLongPtrW(focus,GWL_STYLE);
}

static inline BOOL letter_field(LONG_PTR style, BOOL strict) {
    return style && (!strict || (style & ES_MULTILINE)) &&
           !(style & (ES_READONLY|ES_PASSWORD|WS_DISABLED));
}

// Positions on the shared toy keyboard. Only A-Z have visible glyphs.
static inline int toy_key(unsigned k) {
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
    case VK_OEM_MINUS: return '-';
    case VK_OEM_PLUS: return '=';
    case VK_OEM_1: return ';';
    case VK_OEM_2: return '/';
    case VK_OEM_3: return 96;
    case VK_OEM_4: return '[';
    case VK_OEM_5: return 92;
    case VK_OEM_6: return ']';
    case VK_OEM_7: return 39;
    case VK_OEM_COMMA: return ',';
    case VK_OEM_PERIOD: return '.';
    default: return 0;
    }
}
// Shared native text dialogs scale with the system font (dialog units).
typedef struct {
    DLGTEMPLATE dialog;
    WORD menu,windowClass,caption,points;
    wchar_t font[9];
} TextDialog;
HWND dialog_item(HWND dialog,int id,const wchar_t *type,const wchar_t *text,
                 DWORD style,int x,int y,int width,int height);
extern Preferences prefs;
const wchar_t *typing_hint(void);
extern float topSpeed;
const wchar_t *tr(const wchar_t *s);
const wchar_t *pet_name(int i);
void settings_load(void);
void life_clock(double now);
void life_save(uint32_t note);
void life_forget(uint32_t localID);
void settings_save(void);
void settings_open(HINSTANCE instance);
void settings_guide(HINSTANCE instance);
void settings_close(void);
void item_update(const PetFrame *frame, POINT origin, float scale);
void settings_changed(void);
void settings_action(int action);
void settings_play(int index,BOOL taskbar);
BOOL settings_can_play(int index,BOOL taskbar);
void settings_refresh(void);
void play_cue(int id);
void marker_update(POINT p, float scale, BOOL visible);
BOOL settings_has_pointer(POINT point);
