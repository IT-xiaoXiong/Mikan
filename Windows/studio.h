#pragma once
#include "settings.h"
enum { STUDIO_OPEN=400, MY_CATS, STUDIO_APPLY, STUDIO_CANCEL, STUDIO_REMOVE, STUDIO_NEW,
       STUDIO_PICK, STUDIO_HAIR, STUDIO_SOCKS, STUDIO_PHOTO, STUDIO_IMPORT, STUDIO_COPY, STUDIO_PROMPT,
       STUDIO_FOLD, STUDIO_SHORT, STUDIO_ODD, STUDIO_BUILD=416,
       STUDIO_TAB=420, STUDIO_STYLE=430, STUDIO_PATTERN=440, STUDIO_COLOR=450, STUDIO_HAT=460,
       STUDIO_NECK=470, STUDIO_TRAITS=480, STUDIO_PRESET=490, STUDIO_TAIL=491, STUDIO_CHIN=495 };
void studio_load(void);
BOOL studio_open(void);
int studio_count(void);
int studio_active(void);
const WireCat *studio_cat(int index);
const WireCat *studio_shown(void);
const wchar_t *studio_subtitle(void);
BOOL studio_select(int index);
void studio_tail(int style);
BOOL studio_leave(void);
void studio_menu_name(int i,wchar_t text[128]);
void studio_begin(const WireCat *imported);
void studio_end(void);
void studio_paint(void);
void studio_command(int id);
void studio_rename(const wchar_t *name);
void studio_slide(int id,int x,int direction);
void studio_photo(const wchar_t *path);
