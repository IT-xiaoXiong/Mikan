#pragma once
#include "settings.h"

// Shared drawing and interaction primitives for the three settings views.
enum { L=380, RW=350 };
extern HWND panel;
extern const DWORD ink,muted,white,track;
extern DWORD accent;
extern BOOL panel_qa;
extern float ratio;
#ifdef PixelFormat32bppPARGB
extern GpFontFamily *family;
BOOL graphics(void);
void pill(GpGraphics *g,float x,float y,float w,float h,float radius,ARGB color);
#endif
BOOL in_english(void);
void raw_label(const wchar_t *s,float x,float y,float w,float h,float size,int weight,int align,DWORD color);
void label(const wchar_t *s,float x,float y,float w,float h,float size,int weight,int align,DWORD color);
void box(int x,int y,int w,int h,int r,DWORD c);
void hit(int id,int x,int y,int w,int h);
void segmented(const wchar_t **labels,int first,int n,int value,int x,int y,int w,int h,int font);
void slider(int id,const wchar_t *text,int y,int value);
void action(int id,const wchar_t *s,int x,int y,int w,BOOL filled);
void heading(const wchar_t *l,const wchar_t *r,int y);
void desk_toggle(int id,const wchar_t *title,int y,BOOL on);
int choose(int id,const wchar_t **items,int length,int current);
void panel_studio(const WireCat *imported);
void rename_cat(void);
BOOL copy_user_text(HWND owner,const wchar_t *text);
BOOL read_user_text(HWND owner,wchar_t *dst,int capacity);
BOOL save_data(const wchar_t *name,const void *data,DWORD bytes);
DWORD stored_bytes(const wchar_t *name);
BOOL load_data(const wchar_t *name,void *data,DWORD bytes);
