// Standalone, noninteractive checks. Only synthetic events and our own D3D surface.
#include "renderer.h"
#include "settings.h"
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

static void migration(void) {
    Preferences legacy = {.coat=5,.size=84,.flags=63,.wait=45,.volume=71,.energy=90,
                          .names={[5]=L"Luna"},.nature={[5]=4},.company=ROAM};
    Preferences current;
    CHECK(!decode_options(&current,&legacy,LEGACY_BYTES-1));
    CHECK(decode_options(&current,&legacy,LEGACY_BYTES));
    CHECK(current.coat==5 && wcscmp(current.names[5],L"Luna")==0 && !current.names[6][0]);
    CHECK(current.company==FOLLOW && motion_flags(&current)==63 && current.volume==71);
    legacy.hideBubbles=1;
    CHECK(decode_options(&current,&legacy,sizeof(legacy)));
    CHECK(motion_flags(&current)==(63|(ROAM<<MODE_SHIFT)|HIDE_BUBBLES|(4<<NATURE_SHIFT)));
}

static void pursuit(void) {
    CHECK(pet_start(56));
    CHECK(fabsf(pet_config(84, 5, 31, 10, .85f)-590.49f)<0.1f);
    x=20; y=25;
    event(PLACE,0);
    for (int i=0;i<180;i++) tick(0,0);
    const PetFrame *p=tick(0,0);
    float a=p->x,b=p->y,top=0;
    int running=0,arrival=0;
    x=1420; y=876;
    for (int i=0;i<430;i++) {
        p=tick(0,0);
        top=fmaxf(top,hypotf(p->x-a,p->y-b)*60);
        a=p->x; b=p->y;
        if (p->run>.93f && p->walk>.9f) running++;
        if (!arrival && hypotf(x-a,y-b)<107) arrival=i;
    }
    printf("Diagonal pursuit peak=%.2f pt/s, running=%d frames, arrival=%.2f s\n",top,running,arrival/60.f);
    CHECK(top>550 && top<591 && running>100 && arrival>140 && arrival<210);
    pet_config(84,8,31|(ROAM<<MODE_SHIFT)|HIDE_BUBBLES,10,.85f);
    x=270; y=440;
    for(int i=0;i<180;i++) {
        p=tick(0,0);
        CHECK(p->independent && hypotf(p->x-a,p->y-b)<2);
    }
    event(CURSOR_ROLE,1);
    event(WHEEL,120);
    CHECK(!tick(0,0)->tuck);
    event(CURSOR_ROLE,0);
    pet_event(LEDGE_START,0,310,80);
    pet_event(LEDGE_END,0,1240,585);
    event(TRICK,8);
    int yowls=0;
    for(int i=0;i<480;i++) {
        tick(0,0);
        if (pet_cue()==6) yowls++;
    }
    CHECK(yowls==1);
    pet_stop();
    x=560; y=400;
}

// Hit the reaction picker on both sides of 2^31. The Swift core runs
// with 32-bit Int on both architectures, including on 64-bit Windows.
static void hover(void) {
    for (int i=0; i<12; ++i) {
        CHECK(pet_start(i));
        pet_config(84, i%CAT_COUNT, 31, 10, .85f);
        event(PLACE, 0);
        const PetFrame *p=NULL;
        for(int k=0;k<180;k++) p=tick(0,0);
        x=p->x; y=p->y;
        event(CURSOR_ROLE,2);
        for(int k=0;k<180;k++) {
            p=tick(k<5 ? 4 : 0,1.50f);
            const float *mark=&p->uniforms[61*4];
            const float u=84.f/3.55f;
            CHECK(fabsf(p->x+mark[0]*u-x)<.01f && fabsf(p->y+mark[1]*u-y)<.01f);
            CHECK(mark[2]*u>=15.99f && mark[3]>mark[2]);
            CHECK(!p->independent && !p->left && !p->right);
        }
        CHECK(hypotf(x-p->x,y-p->y)>78);
        pet_stop();
        x=560; y=400;
    }
    puts("PASS 12 hover seeds, pre-click clearance and step aside");
}

static void ledges(void) {
    for (int field=0; field<=1; ++field) {
        CHECK(pet_start(11));
        pet_config(84,5,31,10,.85f);
        event(PLACE,0);
        for(int i=0;i<240;i++) tick(0,0);
        CHECK(!pet_needs_surface());
        event(TRICK,17);
        CHECK(pet_needs_surface());
        pet_event(LEDGE_START,field,310,field ? 530 : 80);
        pet_event(LEDGE_END,field,1240,585);
        float a=1440,b=0;
        int left=0, interrupted=0;
        for (int i=0; i<1100; ++i) {
            const PetFrame *p=tick(0,0);
            if (interrupted && !p->independent) { left=1; break; }
            if (!interrupted && fabsf(p->y-585-1.28f*84/3.55f)<.5f) {
                a=fminf(a,p->x); b=fmaxf(b,p->x);
                if (b-a>95) {
                    if (field) event(KEY_BEAT,0);
                    else pet_event(LEDGE_START,0,0,0);
                    interrupted=1;
                }
            }
        }
        CHECK(interrupted && left && !pet_needs_surface());
        printf("PASS %s rim walk %.1f pt and interrupted return\n",field ? "editor" : "window",b-a);
        pet_stop();
    }
}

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

// Verify the final premultiplied pixels, not just a CPU-side radius.
static void hotspot(void) {
    const float dx=.12f,dy=.22f,clear=.64f;
    int covered=0,tested=0;
    for (int coat=0;coat<CAT_COUNT;coat++) {
        pet_config(84,coat,31,10,.85f);
        PetFrame p=*pet_preview(0,0,SIDE);
        for (int pass=0;pass<2;pass++) {
            if (pass) {
                float *mark=&p.uniforms[61*4];
                mark[0]=dx; mark[1]=dy; mark[2]=clear; mark[3]=1.4f;
            }
            CHECK(SUCCEEDED(render(&p,SIDE)));
            const unsigned char *data=pixels();
            for(int j=0;j<SIDE;j++) for(int i=0;i<SIDE;i++) {
                float u=((i+.5f)/SIDE-.5f)*p.uniforms[1]-dx;
                float v=(.5f-(j+.5f)/SIDE)*p.uniforms[1]-dy;
                if (u*u+v*v>(clear-.002f)*(clear-.002f)) continue;
                const unsigned char *pixel=data+4*(j*SIDE+i);
                if (pass) { CHECK(!(pixel[0]|pixel[1]|pixel[2]|pixel[3])); tested++; }
                else if (pixel[3]>200) covered++;
            }
        }
    }
    CHECK(covered>5000 && tested>=covered);
    printf("PASS D3D11 cleared %d hotspot pixels (%d previously opaque)\n",tested,covered);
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
    migration();
    pursuit();
    hover();
    ledges();
    for (int i = 0; i < CAT_COUNT; ++i) scenario(i);
    CHECK(pet_start(42));
    HRESULT hr = renderer_start();
    printf("D3D11 %s HRESULT %08lx\n", using_warp() ? "WARP" : "hardware", hr);
    CHECK(SUCCEEDED(hr));
    hotspot();
    FILE *sheet = NULL;
    if (argc == 2) { sheet = fopen(argv[1], "wb"); CHECK(sheet); }
    for (int i = 0; i < CAT_COUNT; ++i) {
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
    // Sample both stretches and the quiet beat in the real settings
    // preview. The raised toes must stay distinct on the D3D path too.
    const float bellyTimes[] = {1.66f, 2.07f, 2.56f};
    for (int i=0; i<CAT_COUNT; ++i) {
        pet_config(84,i,31,10,.85f);
        for (int k=0; k<3; ++k) {
            const PetFrame *p = pet_preview(12,bellyTimes[k],SIDE);
            const float *u=p->uniforms;
            CHECK(u[57*4+2]>.98f && u[60*4+2]>.98f);
            CHECK(hypotf(u[20*4+2]-u[21*4],u[20*4+3]-u[21*4+1])>.33f);
            paint(p,NULL);
        }
    }
    puts("PASS D3D11 belly roll, both kicks and rest for every coat");
    for (int demo = 0; demo < DEMO_COUNT; ++demo) {
        for (int k = 0; k < 75; ++k) pet_preview(demo, k/30.f, SIDE);
        paint(pet_preview(demo, 2.5f, SIDE), NULL);
    }
    DWORD start = GetTickCount();
    for (int i = 0; i < 120; ++i) {
        x = 650 + 280*sinf(i/26.f);
        paint(tick(0, 0), NULL);
    }
    printf("PASS %d coats, gestures, typing, recall, %d previews. 120 offscreen frames at %d px in %lu ms\n",
           CAT_COUNT,DEMO_COUNT,SIDE,GetTickCount()-start);
    renderer_stop();
    pet_stop();
    wasm_rt_free();
    return 0;
}
