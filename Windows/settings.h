#pragma once
#include <windows.h>
#include <stddef.h>
#include "pet_host.h"

enum { SOUND = 32, SETTINGS = 110 };
typedef struct {
    int coat, size, flags, energy, wait, volume, marker;
    // Preserve the entire Options1 prefix, including the six original nicknames.
    wchar_t names[CAT_COUNT][26];
    int company, hideBubbles, nature[CAT_COUNT];
    int speed, stride, scope;
} Preferences;

enum { OPTIONS2_BYTES = offsetof(Preferences, speed), LEGACY_BYTES = offsetof(Preferences, names) + 6 * sizeof(((Preferences*)0)->names[0]) };
_Static_assert(LEGACY_BYTES == 340, "Options1 layout changed");
static inline int bounded(int v,int lo,int hi) {return v<lo ? lo : v>hi ? hi : v;}
static inline BOOL decode_options(Preferences *target, const Preferences *data, DWORD bytes) {
    if (bytes != LEGACY_BYTES && bytes != OPTIONS2_BYTES && bytes != sizeof(Preferences)) return FALSE;
    Preferences s = {0};
    memcpy(&s,data,bytes);
    s.coat = bounded(s.coat,0,bytes == LEGACY_BYTES ? 5 : CAT_COUNT-1);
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
    for (int i=0;i<CAT_COUNT;++i) {
        s.names[i][25] = 0;
        if (s.nature[i]<0 || s.nature[i]>6) s.nature[i]=0;
    }
    *target = s;
    return TRUE;
}
static inline int motion_flags(const Preferences *s) {
    return s->flags | s->company << MODE_SHIFT | (s->hideBubbles ? HIDE_BUBBLES : 0)
        | s->nature[s->coat] << NATURE_SHIFT
        | s->speed << SPEED_SHIFT | s->stride << STRIDE_SHIFT | s->scope << SCOPE_SHIFT;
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

extern Preferences prefs;
extern float topSpeed;
const wchar_t *pet_name(int i);
void settings_load(void);
void settings_save(void);
void settings_open(HINSTANCE instance);
void settings_guide(HINSTANCE instance);
void settings_close(void);
void item_update(const PetFrame *frame, POINT origin, float scale);
void settings_changed(void);
void settings_action(int action);
void settings_refresh(void);
void play_cue(int id);
void marker_update(POINT p, float scale, BOOL visible);
BOOL settings_has_pointer(POINT point);
