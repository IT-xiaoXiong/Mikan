#pragma once
#include <windows.h>
#include "pet_host.h"

// One renderer per message loop. The returned pixels are premultiplied BGRA.
HRESULT renderer_start(void);
void renderer_stop(void);
HRESULT render(const PetFrame *frame, int side);
BOOL present(HWND hwnd, int x, int y);
const unsigned char *pixels(void);
int using_warp(void);
const unsigned char *render_preview(const PetFrame *frame, int side);
