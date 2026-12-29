#pragma once
#include <windows.h>
#include "Bridge/wire.h"
enum { SWITCH_AGENDA=500, AGENDA_FIRST, AGENDA_END=600 };
void agenda_load(HWND owner);
int agenda_count(void);
void agenda_paint(void);
void agenda_command(int id);
BOOL agenda_pinned(void);
const wchar_t *rule_string(int id,BOOL body,const wchar_t *text);
BOOL agenda_save(int index, const WireRule *rule);
void edit_rule(int index, const WireRule *rule);
enum { FORM_BACK=600, FORM_SAVE, FORM_ENABLED, FORM_TEST, FORM_STICKY, FORM_ACT,
       FORM_SCRIPT, FORM_APPLY, FORM_CYCLE=610, FORM_DAY=620, FORM_ACTION=630, FORM_INPUT=650, FORM_END=700 };
void close_editor(void);
int editor_page(void);
int editor_demo(void);
void editor_paint(void);
void editor_command(int id);
void editor_layout(void);
void editor_notify(int id,int event);
void editor_snapshot(HDC dc);
BOOL agenda_dispatch(MSG *msg);
void agenda_close(void);
