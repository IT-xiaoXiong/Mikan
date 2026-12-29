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

static void native_fields(void) {
    // Non-activating, empty Win32 test controls. Never inspect another window.
    HWND panel = CreateWindowExW(WS_EX_NOACTIVATE|WS_EX_TOOLWINDOW,L"Static",L"",
                    WS_VISIBLE|WS_POPUP,-4096,-4096,120,80,NULL,NULL,GetModuleHandleW(NULL),NULL);
    CHECK(panel);
    HWND plain = CreateWindowExW(0,L"Edit",L"",WS_CHILD|WS_VISIBLE,0,0,110,25,panel,NULL,NULL,NULL);
    HWND secret = CreateWindowExW(0,L"Edit",L"",WS_CHILD|WS_VISIBLE|ES_PASSWORD,0,35,110,25,panel,NULL,NULL,NULL);
    CHECK(plain && secret && edit_style(panel,plain) && !(edit_style(panel,plain)&ES_PASSWORD));
    CHECK((edit_style(panel,secret)&ES_PASSWORD) && !edit_style(panel,panel) && !edit_style(NULL,secret));
    DestroyWindow(panel);
    printf("Win32 native edit and password flags passed\n");
}

static void migration(void) {
    Preferences legacy = {.coat=5,.size=84,.flags=63,.wait=45,.volume=71,.energy=90,
                          .names={[5]=L"Luna"},.nature={[5]=4},.company=ROAM};
    Preferences current;
    CHECK(!decode_options(&current,&legacy,LEGACY_BYTES-1));
    CHECK(decode_options(&current,&legacy,LEGACY_BYTES));
    CHECK(current.coat==5 && wcscmp(current.names[5],L"Luna")==0 && !current.names[6][0]);
    CHECK(current.company==FOLLOW && current.speed==1 && current.stride==1 && current.scope==BOTH && current.volume==71);
    CHECK(motion_flags(&current)==(63 | (1<<SCOPE_SHIFT) | (1<<SPEED_SHIFT) | (1<<STRIDE_SHIFT)));
    CHECK(decode_options(&current,&legacy,OPTIONS2_BYTES));
    CHECK(current.speed==1 && current.stride==1 && current.coat==5 && current.company==ROAM);
    CHECK(!decode_options(&current,&legacy,OPTIONS2_BYTES-1));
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
    CHECK(fabsf(pet_config(84,5,31|(1<<SPEED_SHIFT)|(1<<STRIDE_SHIFT),10,.85f)-661.35f)<.1f);
    CHECK(fabsf(pet_config(84,5,31|(2<<SPEED_SHIFT)|(2<<STRIDE_SHIFT),10,.85f)-767.63f)<.1f);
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
            // Allow aiming only after the dwell, and restore all pixels
            // when the cat has walked clear of the target.
            if(k<22 || k>=100) CHECK(mark[2]==0 && mark[3]==0);
            if(k>=33 && k<39) CHECK(mark[2]*u>=15.99f && mark[3]>mark[2]);
            CHECK(!p->independent && !p->left && !p->right);
        }
        CHECK(hypotf(x-p->x,y-p->y)>78);
        pet_stop();
        x=560; y=400;
    }
    puts("PASS 12 hover seeds, opaque fly-by, hover clearance and step aside");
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
    event(PROTECT_INPUT, 1);
    for (int i=0; i<150; ++i) {
        if (i%8==0) event(KEY_BEAT,0);
        const PetFrame *p=tick(0,0);
        if (i>90) {
            CHECK(p->independent && p->keyboard==0 && p->fps==24);
            CHECK(p->uniforms[11]>.99f); // eyelids stay shut
        }
    }
    event(PROTECT_INPUT, 0);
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

static void shelf_and_items(void) {
    CHECK(pet_start(13));
    pet_config(84,5,31|(BOTH<<SCOPE_SHIFT),10,.85f);
    event(PLACE,0);
    pet_event(TASKBAR,1,0,48);
    const int scenes[]={0,1,2,5,8,9,10,11,12,13,14,15,16,17,18};
    int objects=0;
    for (unsigned i=0;i<ARRAYSIZE(scenes);++i) {
        int scene=scenes[i];
        event(GO_TO_BAR,scene);
        const PetFrame *f=NULL;
        for (int k=0;k<28;k++) {
            f=pet_frame(1.f/60,700,510,1440,900,SIDE,0,0);
            CHECK(f->scene==scene && f->y>=48 && f->y<140 && f->side>0 && f->side<SIDE);
            CHECK(f->side==f->uniforms[0] && f->independent);
        }
        if(f->item>=0) {CHECK(f->itemSize>0 && f->itemAlpha>0);objects++;}
    }
    CHECK(objects>=5);
    pet_event(TASKBAR,-1,0,48);
    CHECK(tick(0,0)->scene<0);
    pet_event(TASKBAR,0,0,0);
    pet_config(84,5,31|(BAR_ONLY<<SCOPE_SHIFT),10,.85f);
    CHECK(tick(0,0)->scene<0);
    pet_event(TASKBAR,2,0,43);
    const PetFrame *top=pet_frame(.02f,x,y,1440,900,SIDE,0,0);
    CHECK(top->scene>=0 && top->y<900 && top->y>855);
    pet_event(TASKBAR,0,0,0);
    pet_config(84,5,31,10,.85f);
    event(RECALL,0);
    for (int k=0;k<360;k++) tick(0,0);
    int items[]={14,15,25,26,27,28};
    for(unsigned i=0;i<ARRAYSIZE(items);++i) {
        event(TRICK,items[i]);
        BOOL seen=FALSE, done=FALSE;
        const int litter = items[i]==27;
        int edge=0, crossings=0;
        for (int k=0;k<(litter ? 2600 : 1400);k++) {
            const PetFrame *f=pet_frame(1.f/60,x,y,1440,900,SIDE,0,0);
            if(litter && seen && f->item<0) {
                int side=f->x<90 ? -1 : f->x>1350 ? 1 : 0;
                if(side && side!=edge) {edge=side; crossings++;}
            }
            if(k==1400) CHECK(seen && f->item<0 && crossings>=3);
            if(f->item>=0) {
                CHECK(f->itemX>=0 && f->itemX<=1440 && f->itemY>=0 && f->itemY<=900);
                if(f->itemAlpha>.9f) seen=TRUE;
            }
            if(seen && !f->independent && f->item<0) {done=TRUE;break;}
        }
        CHECK(seen && done);
        if(litter) CHECK(crossings==4 || crossings==6);
    }
    pet_stop();
    puts("PASS taskbar: 15 scenes, upper/lower edge, fullscreen, no bar and six desktop objects");
}

static void guide_and_click(void) {
    pet_config(86,0,31,10,.85f);
    event(PLACE,0);
    for(int k=0;k<180;k++) tick(0,0);
    event(BUTTON_DOWN,0);
    for(int k=0;k<20;k++) {
        if(k==4) event(BUTTON_UP,0);
        const PetFrame *f=tick(0,0);
        CHECK(f->uniforms[61*4+3]==0);
    }
    for(int i=0;i<4;i++) {
        const PetFrame *g=pet_preview(DEMO_COUNT+i,.86f,SIDE);
        float *cursor=(float*)g->uniforms+61*4;
        CHECK(cursor[3]<-.96f && cursor[2]>.07f);
        CHECK(SUCCEEDED(render(g,SIDE)));
        int dx=(int)((.5f+cursor[0]/g->uniforms[1])*SIDE);
        int dy=(int)((.5f-cursor[1]/g->uniforms[1])*SIDE);
        CHECK(dx>=0 && dy>=0 && dx<SIDE && dy<SIDE);
        const unsigned char *ink=pixels()+4*(dy*SIDE+dx);
        CHECK(ink[3]>245 && ink[2]>225 && ink[1]<145 && ink[0]<70);
    }
    puts("PASS opaque mouse taps and visible D3D11 gesture cursor in all four lessons");
}

int main(int argc, char **argv) {
    wasm_rt_init();
    wasm_rt_trap_t trap = wasm_rt_impl_try();
    if (trap) { fprintf(stderr, "%s\n", wasm_rt_strerror(trap)); return 2; }
    migration();
    native_fields();
    shelf_and_items();
    pursuit();
    hover();
    ledges();
    for (int i = 0; i < CAT_COUNT; ++i) scenario(i);
    CHECK(pet_start(42));
    HRESULT hr = renderer_start();
    printf("D3D11 %s HRESULT %08lx\n", using_warp() ? "WARP" : "hardware", hr);
    CHECK(SUCCEEDED(hr));
    hotspot();
    guide_and_click();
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
    // Desktop yarn preview. Measure the head height and raised paw pads,
    // then check that the call only appears once the feet have landed.
    for (int i=0; i<CAT_COUNT; ++i) {
        pet_config(84,i,31,10,.85f);
        const float floorY=pet_preview(15,4.29f,SIDE)->uniforms[12*4+1];
        const PetFrame *air=pet_preview(15,4.59f,SIDE);
        const float *peak=air->uniforms;
        CHECK(peak[12*4+1] > floorY+1.f && peak[16*4+3] == 0);
        CHECK(fmaxf(peak[27*4+3],peak[28*4+3]) > .7f);
        CHECK(fmaxf(peak[29*4+3],peak[30*4+3]) > .45f);
        paint(air,NULL);
        const PetFrame *ground=pet_preview(15,4.87f,SIDE);
        const float *land=ground->uniforms;
        CHECK(land[12*4+1] < floorY+.4f && land[16*4+3] == 0);
        paint(ground,NULL);
        CHECK(pet_preview(15,5.60f,SIDE)->uniforms[16*4+3] > .95f);
    }
    puts("PASS D3D11 yarn rebound lift, front/rear pads, landing and delayed yowl");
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
