#pragma once
#include <windows.h>
#include "pet_host.h"

enum { SOUND = 32, SETTINGS = 110 };
typedef struct {
    int coat, size, flags, energy, wait, volume, marker;
    wchar_t names[6][26];
} Preferences;

extern Preferences prefs;
const wchar_t *pet_name(int i);
void settings_load(void);
void settings_save(void);
void settings_open(HINSTANCE instance);
void settings_close(void);
void settings_changed(void);
void settings_action(int action);
void settings_refresh(void);
void play_cue(int id);
void marker_update(POINT p, float scale, BOOL visible);
BOOL settings_has_pointer(POINT point);
