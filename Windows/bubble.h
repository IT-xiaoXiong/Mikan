#pragma once
#include <windows.h>

void bubble_layout(HMONITOR monitor,POINT center,int side,float scale,BOOL onBar,POINT pointer);
void bubble_hide(void);
void bubble_close(void);
BOOL bubble_hit(POINT cursor);
