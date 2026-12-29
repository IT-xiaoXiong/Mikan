#pragma once
#include <windows.h>

enum { AGENT_EVENT=WM_APP+9, AGENT_CLEANUP=1004, LINK_MESSAGE=0x4d4b4e31 };
enum { LINK_PAGE=550, LINK_SWITCH, LINK_URL, LINK_ROTATE, LINK_COPY, LINK_HELP,
       LINK_SETUP, LINK_JSON, LINK_TOML, LINK_SAMPLE, LINK_PROMPT, LINK_BACK };
void agent_start(HWND owner);
void agent_stop(void);
BOOL agent_handle(UINT msg,WPARAM wp,LPARAM lp,BOOL onBar);
void agent_paint(void);
void agent_command(int command);
BOOL agent_page(void);
BOOL agent_enabled(void);
BOOL agent_link(const wchar_t *link,int count);
BOOL agent_discover(WORD port,BOOL rotate,char token[65]);
void agent_forget(void);
BOOL agent_urls(BOOL enable);
