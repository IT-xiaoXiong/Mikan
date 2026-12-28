// Standalone, noninteractive checks. Only synthetic events and our own D3D surface.
#include "renderer.h"
#include "wasm-rt-impl.h"
#include "wasm-rt-exceptions.h"
#include <stdio.h>
#include <stdlib.h>
#include <math.h>

#define CHECK(ok) do { if (!(ok)) { fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#ok); exit(1); } } while (0)
enum { SIDE = 320 };
static float x = 560, y = 400;
static const PetFrame *tick(int demo, float t) {
    const PetFrame *p = pet_frame(1.f/60, x, y, 1440, 900, SIDE, demo, t);
    CHECK(p->x >= 0 && p->x <= 1440 && p->y >= 0 && p->y <= 900);
    for (unsigned i = 0; i < VECTORS*4; ++i) CHECK(isfinite(p->uniforms[i]));
    CHECK(p->uniforms[0] == SIDE && p->uniforms[6] == FIELD);
    return p;
}
static void event(int kind, int v) { pet_event(kind, v, x, y); }

static void scenario(int coat) {
    CHECK(pet_start(42));
    pet_config(86, coat, OUTLINE|ROLL|STUMBLE, 10, .85f);
    event(PLACE, 0);
    int seen = 0;
    for (int i = 0; i < 1620; ++i) {
        if (i > 30 && i <= 110) x += 6;
        if (i == 180 || i == 240 || i == 300) event(BUTTON_DOWN, (i-180)/60);
        if (i == 185 || i == 245 || i == 305) event(BUTTON_UP, (i-185)/60);
        if (i == 360) event(BUTTON_DOWN, 0);
        if (i > 360 && i < 400) { x -= 3; event(DRAG, 0); }
        if (i == 401) event(BUTTON_UP, 0);
        if (i == 450) event(WHEEL, 120);
        if (i >= 510 && i <= 546 && i % 6 == 0) x += i % 12 ? 85 : -85;
        if (i == 1360) x -= 350;
        const PetFrame *p = tick(0, 0);
        CHECK(p->uniforms[7] == coat);
        if (p->run > .6 && p->walk > .6) seen |= 1;
        if (p->left > .5 && !p->right) seen |= 2;
        if (p->right > .5 && !p->left) seen |= 4;
        if (p->hop > .4 && p->left && p->right) seen |= 8;
        if (p->grip > .6) seen |= 16;
        if (p->tuck > .6) seen |= 32;
        if (p->dazed > .6) seen |= 64;
        if (p->sleep > .99 && p->fps == 12) seen |= 128;
        if (p->stretch > .6) seen |= 256;
    }
    printf("coat=%d gesture flags=0x%03x\n", coat, seen);
    CHECK(seen == 511);
    pet_config(86, coat, 31, 10, .85f);
    event(INVITE, 1);
    int keyboard = 0;
    for (int i = 0; i < 720; ++i) {
        if (i % 10 == 0) event(KEY_BEAT, 0);
        const PetFrame *p = tick(0, 0);
        if (p->keyboard > .9f && p->independent) {
            keyboard++;
            if (keyboard == 1) event(WHEEL, -120);
            CHECK(p->tuck == 0);
        }
    }
    CHECK(keyboard > 30);
    event(END_INPUT, 0);
    event(RECALL, 0);
    for (int i = 0; i < 300; ++i) tick(0, 0);
    CHECK(!tick(0, 0)->independent);
    pet_stop();
    x = 560;
}

static void paint(const PetFrame *p, FILE *out) {
    HRESULT hr = render(p, SIDE);
    if (FAILED(hr)) fprintf(stderr, "render HRESULT %08lx\n", hr);
    CHECK(SUCCEEDED(hr));
    const unsigned char *data = pixels();
    int solid = 0, blank = 0;
    for (int i = 0; i < SIDE*SIDE; ++i) {
        solid += data[4*i+3] > 240;
        blank += data[4*i+3] == 0;
    }
    CHECK(solid > SIDE*SIDE/50 && blank > SIDE*SIDE/2);
    if (out) CHECK(fwrite(data, SIDE*SIDE*4, 1, out) == 1);
}

int main(int argc, char **argv) {
    wasm_rt_init();
    wasm_rt_trap_t trap = wasm_rt_impl_try();
    if (trap) { fprintf(stderr, "%s\n", wasm_rt_strerror(trap)); return 2; }
    for (int i = 0; i < 6; ++i) scenario(i);
    CHECK(pet_start(42));
    HRESULT hr = renderer_start();
    printf("D3D11 %s HRESULT %08lx\n", using_warp() ? "WARP" : "hardware", hr);
    CHECK(SUCCEEDED(hr));
    FILE *sheet = NULL;
    if (argc == 2) { sheet = fopen(argv[1], "wb"); CHECK(sheet); }
    for (int i = 0; i < 6; ++i) {
        pet_config(86, i, 31, 10, .85f);
        event(PLACE, 0);
        for (int k = 0; k < 165; ++k) tick(0, 0);
        paint(tick(0, 0), sheet);
    }
    for (int demo = 4; demo <= 9; ++demo) {
        for (int k = 0; k < 105; ++k) tick(demo, k/60.f);
        paint(tick(demo, 1.75f), sheet);
    }
    if (sheet) fclose(sheet);
    for (int demo = 0; demo < 10; ++demo) {
        for (int k = 0; k < 75; ++k) pet_preview(demo, k/30.f, SIDE);
        paint(pet_preview(demo, 2.5f, SIDE), NULL);
    }
    DWORD start = GetTickCount();
    for (int i = 0; i < 120; ++i) {
        x = 650 + 280*sinf(i/26.f);
        paint(tick(0, 0), NULL);
    }
    printf("PASS 6 coats, gestures, typing, recall, previews. 120 offscreen frames at %d px in %lu ms\n",
           SIDE, GetTickCount()-start);
    renderer_stop();
    pet_stop();
    wasm_rt_free();
    return 0;
}
