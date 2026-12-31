#pragma once
#include <windows.h>

enum { AGENT_EVENT=WM_APP+9, AGENT_CLEANUP=1004, LINK_MESSAGE=0x4d4b4e31 };
enum { LINK_PAGE=550, LINK_SWITCH, LINK_JSON, LINK_PROMPT, LINK_TEST, LINK_BACK, LINK_CLEAN, LINK_PARTNER, LINK_PARTY, LINK_JOBS, LINK_PREV, LINK_NEXT };
BOOL agent_tracking(void);
void agent_start(HWND owner);
void agent_stop(void);
BOOL agent_handle(UINT msg,WPARAM wp,LPARAM lp,BOOL onBar);
void agent_paint(void);
void agent_command(int command);
BOOL agent_page(void);
int agent_workmates(void);
BOOL agent_enabled(void);
BOOL agent_link(const wchar_t *link,int count);
BOOL agent_discover(WORD port,BOOL rotate,char token[65]);
void agent_forget(void);
BOOL agent_urls(BOOL enable);
