// Standalone, noninteractive checks. Only synthetic events and our own D3D surface.
#include "renderer.h"
#include "settings.h"
#include "office.h"
#include "companion.h"
#include "version.h"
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
    HWND multi=CreateWindowExW(0,L"Edit",L"",WS_CHILD|WS_VISIBLE|ES_MULTILINE,0,60,110,20,panel,NULL,NULL,NULL);
    for (int strict=0;strict<=1;strict++) {
        CHECK(multi && letter_field(edit_style(panel,multi),strict));
        CHECK(letter_field(edit_style(panel,plain),strict)==!strict);
        CHECK(!letter_field(edit_style(panel,secret),strict) && !letter_field(edit_style(NULL,multi),strict));
        CHECK(!letter_field(ES_MULTILINE|ES_READONLY,strict) && !letter_field(ES_MULTILINE|ES_PASSWORD,strict));
        CHECK(!letter_field(WS_DISABLED|ES_MULTILINE,strict) && !letter_field(ES_PASSWORD,strict));
    }
    for(int i=0;i<26;i++) CHECK(toy_key('A'+i)==1+i);
    CHECK(toy_key(VK_RETURN)==28 && toy_key(VK_SPACE)==27 && toy_key(VK_OEM_4)=='[' && !toy_key(VK_ESCAPE));
    DestroyWindow(panel);
    printf("Win32 native edit and password flags passed\n");
}

static int has_glyph(const PetFrame *frame,int target) {
    for(int i=52;i<=56;i++) if(frame->uniforms[i*4+3]==target) return TRUE;
    return FALSE;
}
static void typing_modes(void) {
    for (int enabled=0;enabled<=1;enabled++) {
        CHECK(pet_start(8));
        pet_config(86,5,31|(enabled?LETTER_BUBBLES:0),10,.85f);
        event(PLACE,0);
        CHECK(!pet_wants_keys());
        event(INVITE,1);
        BOOL ready=FALSE;
        for(int i=0;i<600;i++) {
            if(i%14==0) event(KEY_BEAT,0);
            const PetFrame *p=tick(0,0);
            if(p->keyboard>.98f) { ready=TRUE; break; }
        }
        CHECK(ready && pet_wants_keys()==enabled);
        for(int i=0;i<10;i++) tick(0,0);
        for(int i=0;i<4;i++) {
            int cap=toy_key("MIAO"[i]);
            event(KEY_BEAT,cap);
            for(int k=0;k<11;k++) tick(0,0);
            CHECK(has_glyph(tick(0,0),cap)==enabled);
        }
        event(HIDE_LETTERS,0);
        for(int i=0;i<4;i++) CHECK(!has_glyph(tick(0,0),toy_key("MIAO"[i])));
        event(PROTECT_INPUT,1);
        event(KEY_BEAT,1);
        CHECK(!pet_wants_keys() && !has_glyph(tick(0,0),1));
        pet_stop();
    }
    puts("PASS opt-in visible toy keys, anonymous defaults, focus change and protected fields");
}

static void migration(void) {
    StoredNine legacy = {.coat=5,.size=84,.flags=63,.wait=45,.volume=71,.energy=90,
                          .names={[5]=L"Luna"},.nature={[5]=4},.company=ROAM};
    Preferences current;
    CHECK(!decode_options(&current,&legacy,LEGACY_BYTES-1));
    CHECK(decode_options(&current,&legacy,LEGACY_BYTES));
    CHECK(!current.letters && !current.strictTyping);
    CHECK(current.coat==5 && wcscmp(current.names[5],L"Luna")==0 && !current.names[6][0]);
    CHECK(current.company==FOLLOW && current.speed==1 && current.stride==1 && current.scope==BOTH && current.volume==71);
    CHECK(motion_flags(&current)==(63 | (1<<DELAY_SHIFT) | (1<<SCOPE_SHIFT) | (1<<SPEED_SHIFT) | (1<<STRIDE_SHIFT)));
    CHECK(decode_options(&current,&legacy,OPTIONS2_BYTES));
    CHECK(current.speed==1 && current.stride==1 && current.coat==5 && current.company==ROAM);
    CHECK(!decode_options(&current,&legacy,OPTIONS2_BYTES-1));
    legacy.hideBubbles=1;
    CHECK(decode_options(&current,&legacy,sizeof(legacy)));
    CHECK(motion_flags(&current)==(63|(1<<DELAY_SHIFT)|(ROAM<<MODE_SHIFT)|HIDE_BUBBLES|(4<<NATURE_SHIFT)));
    legacy.coat=8; legacy.scope=BAR_ONLY; legacy.speed=2; legacy.stride=1;
    legacy.nature[8]=6;
    wcscpy(legacy.names[8],L"星星");
    CHECK(decode_options(&current,&legacy,OPTIONS3_BYTES));
    CHECK(current.coat==8 && current.nature[8]==6 && !wcscmp(current.names[8],L"星星"));
    CHECK(current.speed==2 && current.stride==1 && current.scope==BAR_ONLY);
    CHECK(!current.names[9][0] && !current.nature[9] && current.accessory==0 && !current.fullScreen);
    StoredThirteen prior={.hoverDelay=current.hoverDelay,.company=current.company,.hideBubbles=current.hideBubbles};
    memcpy(prior.nature,current.nature,sizeof(prior.nature));
    prior.coat=12; prior.accessory=2; prior.language=2;
    wcscpy(prior.names[12],L"Lilac");
    Preferences saved;
    CHECK(prior.hoverStyle==HOVER_SOLID && prior.hoverDelay==1);
    prior.hoverStyle=HOVER_INK; prior.hoverDelay=2;
    CHECK(decode_options(&saved,&prior,OPTIONS4_BYTES));
    CHECK(saved.hoverStyle==HOVER_SOLID && saved.hoverDelay==1 && saved.coat==12 &&
          !wcscmp(saved.names[12],L"Lilac") && saved.accessory==2);
    CHECK(decode_options(&saved,&prior,sizeof(prior)));
    CHECK(saved.hoverStyle==HOVER_INK && saved.hoverDelay==2);
    CHECK(((motion_flags(&saved)>>HOVER_SHIFT)&3)==HOVER_INK && (motion_flags(&saved)>>DELAY_SHIFT)==2);
    CHECK(saved.coat==12 && saved.language==2 && !wcscmp(saved.names[12],L"Lilac"));
    CHECK(((motion_flags(&saved)>>ACCESSORY_SHIFT)&3)==2 && saved.nature[8]==6);
    CHECK(!decode_options(&saved,&prior,sizeof(prior)-1));
    prior.letters=1;
    prior.barSize=2; prior.barOff=BAR_DAILY; prior.barAvoid=1; prior.hideBubbles=0;
    CHECK(decode_options(&saved,&prior,OPTIONS5_BYTES));
    CHECK(saved.barOff==0 && !saved.letters && !saved.barSize && !saved.barAvoid && saved.hoverStyle==HOVER_INK);
    CHECK(!saved.strictTyping);
    CHECK(decode_options(&saved,&prior,sizeof(prior)));
    CHECK(saved.barOff==BAR_DAILY && saved.letters && (motion_flags(&saved)&LETTER_BUBBLES) && saved.barSize==2 && saved.barAvoid==1);
    prior.tails=3u<<(2*prior.coat);
    CHECK(decode_options(&saved,&prior,OPTIONS6_BYTES) && coat_tail(&saved)==0 && saved.letters);
    CHECK(saved.strictTyping);
    CHECK(decode_options(&saved,&prior,OPTIONS7_BYTES) && coat_tail(&saved)==3 && saved.letters && saved.strictTyping);
    CHECK(decode_options(&saved,&prior,sizeof(prior)) && coat_tail(&saved)==3 && (motion_flags(&saved)>>TAIL_SHIFT)==3);
    CHECK(saved.letters && !saved.strictTyping);
    int lastCoat=saved.coat;
    saved.coat=4;CHECK(coat_tail(&saved)==0);
    set_coat_tail(&saved,1);CHECK(coat_tail(&saved)==1);
    saved.coat=lastCoat;CHECK(coat_tail(&saved)==3);
    prior.strictTyping=1;
    CHECK(decode_options(&saved,&prior,sizeof(prior)) && saved.letters && saved.strictTyping);
    prior.letters=0;
    CHECK(decode_options(&saved,&prior,OPTIONS7_BYTES) && !saved.letters && !saved.strictTyping);
    CHECK(decode_options(&saved,&prior,sizeof(prior)) && !saved.letters && saved.strictTyping);
    prior.letters=1;
    prior.strictTyping=-1;
    CHECK(decode_options(&saved,&prior,sizeof(prior)) && saved.strictTyping==1);
    prior.strictTyping=2;
    CHECK(decode_options(&saved,&prior,sizeof(prior)) && saved.strictTyping==1);
    prior.letters=2; prior.barOff=-1; prior.barSize=42; prior.barAvoid=-5;
    CHECK(decode_options(&saved,&prior,sizeof(prior)) && !saved.letters && saved.barOff==127 && saved.barSize==2 && !saved.barAvoid);
    prior.letters=1; prior.strictTyping=0; prior.nature[12]=2;
    prior.tails|=3u<<26; // unused bits in Options8 must not set the new cat's tail
    CHECK(decode_options(&saved,&prior,OPTIONS8_BYTES));
    CHECK(saved.nature[12]==2 && !saved.names[13][0] && !saved.nature[13] && !saved.strictTyping);
    saved.coat=13;
    CHECK(coat_tail(&saved)==0);
    wcscpy(saved.names[13],L"栗子");
    saved.nature[13]=5;
    set_coat_tail(&saved,2);
    Options9 frozen=encode_options9(&saved);
    CHECK(sizeof(frozen)==884 && decode_options(&current,&frozen,sizeof(frozen)));
    CHECK(current.customBarSize==64);
    frozen.barSize=3;
    CHECK(decode_options(&current,&frozen,sizeof(frozen)) && current.barSize==3 && current.customBarSize==64);
    CHECK(current.coat==13 && current.nature[13]==5 && current.letters && !current.strictTyping &&
          coat_tail(&current)==2 && !wcscmp(current.names[13],L"栗子"));
    current.coat=12;
    CHECK(coat_tail(&current)==3 && !wcscmp(current.names[12],L"Lilac"));
    CHECK(!decode_options(&current,&frozen,sizeof(frozen)-1));
}

static void screen_crossing(void) {
    CHECK(pet_start(23));
    pet_config(86,11,31,10,.85f);
    x=420; y=385;
    event(PLACE,0);
    pet_event(SCREEN_MIN,0,1440,-180);
    pet_event(SCREEN_MAX,0,3360,900);
    int step=0;
    float last=0;
    for (;step<520;step++) {
        const PetFrame *p=pet_frame(1.f/60,2022,490,1440,900,SIDE,0,0);
        CHECK(p->crossing==1 || p->crossing==2);
        if (step) CHECK(fabsf(p->x-last)<13);
        last=p->x;
        if (p->crossing==2) {
            CHECK(step>60 && p->run>.7 && p->entryU>=0 && p->entryU<.01 && p->entryV>0 && p->entryV<1);
            float y2=p->entryV*720;
            pet_event(ENTER_SCREEN,0,p->entryU,p->entryV);
            const PetFrame *q=pet_frame(1.f/60,388,446.67f,1280,720,SIDE,0,0);
            CHECK(q->crossing==0 && q->x<24 && fabsf(q->y-y2)<13 && q->run>.64);
            break;
        }
    }
    CHECK(step<520);
    pet_stop();
    x=560; y=400;
    puts("PASS mixed DPI crossing with an uninterrupted run");
}

static void patience(void) {
    CHECK(pet_start(545));
    float limit=pet_config(86,0,31|(1<<SPEED_SHIFT),10,.85f);
    x=720; y=450;
    event(PLACE,0);
    for(int i=0;i<90;i++) tick(0,0);
    int faces=0, walked=0, huffs=0, returned=0;
    float stopX=0, stopY=0;
    for(int i=0;i<1850;i++) {
        x=720+562*cosf(i*3.14f/60);
        y=450+348*sinf(i*3.14f/60);
        const PetFrame *f=tick(0,0);
        if(pet_cue()==19) huffs++;
        if(f->uniforms[59*4+1]<-.92f) {
            if(!faces) { stopX=f->x; stopY=f->y; }
            CHECK(f->independent && hypotf(f->x-stopX,f->y-stopY)<0.1f);
            ++faces;
        }
        if(faces && f->independent && f->walk>.8f && f->run<.1f &&
           hypotf(f->x-stopX,f->y-stopY)>140) walked=1;
        if(walked && !f->independent && f->run>.79f) returned=1;
    }
    CHECK(limit>600 && faces>45 && huffs==1 && walked && returned);
    pet_stop();
    x=560; y=400;
    puts("PASS long chase, huff, independent walk and resumed follow");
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

static void roam_sleep(void) {
    CHECK(pet_start(10));
    pet_config(84,5,31|(ROAM<<MODE_SHIFT),10,.85f);
    event(PLACE,0);
    const PetFrame *p=NULL;
    for(int i=0;i<7200;i++) {
        p=pet_frame(.1f,x,y,1440,900,SIDE,0,0);
        if(p->sleep>.999f) break;
    }
    CHECK(p && p->sleep>.999f && p->fps==12);
    // At the sleeping frame rate the shortest nap must still last 20 s,
    // allowing for the fraction of a second before our first sample.
    for(int i=0;i<238;i++) {
        p=pet_frame(1.f/12,x,y,1440,900,SIDE,0,0);
        CHECK(p->sleep>.999f && p->fps==12 && p->item<0 && p->pastime<0);
    }
    float cx=p->x,cy=p->y;
    pet_event(BUTTON_DOWN,0,cx,cy);
    pet_event(BUTTON_UP,0,cx,cy);
    int stretched=0;
    for(int i=0;i<90;i++) {
        p=pet_frame(1.f/60,cx,cy,1440,900,SIDE,0,0);
        if(p->stretch>.6f) stretched=1;
    }
    CHECK(stretched && p->sleep<.01f);
    pet_stop();
    puts("PASS uninterrupted roam sleep at 12 FPS and click-to-wake stretch");
}

// Hit the reaction picker on both sides of 2^31. The Swift core runs
// with 32-bit Int on both architectures, including on 64-bit Windows.
static void hover(void) {
    for (int i=0; i<12; ++i) {
        CHECK(pet_start(i));
        int style=i%3, delay=(i/3)%3;
        pet_config(84, i%CAT_COUNT, 31 | (style<<HOVER_SHIFT) | (delay<<DELAY_SHIFT), 10, .85f);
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
            int wait=delay==0 ? 15 : delay==1 ? 27 : 48;
            if(style==HOVER_SOLID || k<wait || k>=115) CHECK(mark[2]==0 && mark[3]==0);
            if(k>=wait+9 && k<wait+12 && delay!=2) {
                if(style==HOVER_ERASER) CHECK(mark[2]*u>=15.99f && mark[3]>mark[2]);
                if(style==HOVER_INK) CHECK(-mark[2]*u>=15.99f && mark[3]==1);
            }
            CHECK(!p->independent && !p->left && !p->right);
        }
        CHECK(hypotf(x-p->x,y-p->y)>78);
        pet_stop();
        x=560; y=400;
    }
    puts("PASS 12 hover seeds, solid default, deliberate cutout and ink, step aside");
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

// Check both scroll axes in the final GPU packet. The portable core chooses
// a rake for seed 4 and a roll for seed 43 in the per-coat scenario below.
static void wheel_scenario(void) {
    for (int axis=0;axis<4;axis++) {
        CHECK(pet_start(3));
        pet_config(86, 5, OUTLINE|ROLL, 10, .85f);
        event(PLACE, 0);
        int last=0, lifts=0, sign=axis%2 ? -1 : 1;
        int horizontal=axis>=2;
        for (int frame=-60;frame<252;frame++) {
            if (frame>=0 && frame<156 && frame%3==0)
                event(horizontal?HORIZONTAL_WHEEL:WHEEL,sign*120);
            const PetFrame *p=tick(0,0);
            CHECK(p->tuck==0);
            const float *u=p->uniforms;
            int side=0;
            if (horizontal) {
                side=(u[27*4+3]>.38f)-(u[28*4+3]>.38f);
                if (side) {
                    float left=u[39*4+3], right=u[40*4];
                    CHECK(side>0 ? left<.06f && right>.12f : right<.06f && left>.12f);
                    CHECK(u[16*4]*sign>.74f);
                }
            } else if (frame>=32 && frame<156 && u[39*4]<.026f) {
                // The head and tail must point opposite ways. Compare actual
                // fingertip positions rather than assuming screen left/right.
                CHECK(sign*(u[12*4+1]-u[41*4+1])>1.9f);
                CHECK(u[16*4+2]*sign<-.67f);
                float x1=u[20*4+2], x2=u[21*4];
                CHECK(x1*x2<0 && fabsf(x1+x2)<.19f);
                CHECK(fabsf(x1)>.28f && fabsf(x1)<.54f && fabsf(x2)>.28f && fabsf(x2)<.54f);
                float delta=sign*(u[20*4+3]-u[21*4+1]);
                side=(delta>.71f)-(delta<-.71f);
            }
            if (side && last!=side) { last=side; lifts++; }
            if (frame>235) CHECK(!side && u[39*4+3]>.12f && u[40*4]>.12f);
        }
        CHECK(lifts>=5 && lifts<=9);
        printf("PASS wheel %s %+d, alternating paws and release (%d strokes)\n",
               horizontal?"horizontal":"vertical",sign,lifts);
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
    // Exercise a full silhouette, including both the pale and dark strokes.
    // The opaque body goes clear, with no RGB leakage into empty pixels.
    for(int coat=0;coat<CAT_COUNT;coat++) {
        pet_config(84,coat,31,10,.85f);
        PetFrame p=*pet_preview(0,0,SIDE);
        float *mark=&p.uniforms[61*4];
        mark[2]=-.64f; mark[3]=1;
        CHECK(SUCCEEDED(render(&p,SIDE)));
        const unsigned char *data=pixels();
        int dark=0, light=0, filled=0;
        for(int j=0; j<SIDE*SIDE; j++) {
            const unsigned char *v=data+j*4;
            for(int c=0;c<3;c++) CHECK(v[c]<=v[3]+1);
            if(v[3]>32) filled++;
            if(v[3]>100 && v[2]<v[3]*.50f) dark++;
            if(v[3]>80 && v[2]>v[3]*.86f) light++;
        }
        CHECK(dark>180 && light>80 && filled<SIDE*SIDE/12);
        CHECK(data[4*(SIDE*SIDE/2+SIDE/2)+3]==0);
    }
    puts("PASS D3D11 hollow ink silhouette with light and dark edges on all coats");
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

static void recipes(void) {
    const char *code="MIKAN1-i1Z60bURiJR0lLRL9TPNCzy1g0IMnQuSzYIcywOdHMttbZV0og30TE11DPQsgdgIxDAHM2JjATLd_Es";
    WireCat cat={0},back;
    CHECK(cat_import(code,strlen(code),&cat));
    CHECK(!wcscmp(cat.name,L"花花") && cat.colors[0]==0xfaefe2 && cat.pattern==3 && cat.hat==4 && cat.neck==1 && cat.flags==3);
    char own[2049];
    CHECK(codec_share(&cat,own,sizeof(own))>0);
    CHECK(cat_import(own,strlen(own),&back) && !memcmp(&cat,&back,sizeof(cat)));
    printf("QA generated %s\n",own);
    own[11]=own[11]=='X'?'Y':'X';
    CHECK(!cat_import(own,strlen(own),&back));
    const char *json="here {not-json} {\"recipe\":{\"name\":\"Daisy\",\"fur\":\"#fca\",\"pattern\":\"shaded\",\"hat\":\"orange\",\"personality\":{\"appetite\":0.95}}}";
    CHECK(cat_import(json,strlen(json),&back));
    CHECK(back.pattern==5 && back.colors[0]==0xffccaa && back.hat==1 && back.traits[0]>.94f);
    const char *genes="{\"earStyle\":\"fold\",\"legStyle\":\"munchkin\",\"bodyBuild\":\"chubby\",\"eye2\":\"#00aabb\"}";
    CHECK(cat_import(genes,strlen(genes),&back) && (back.flags&240)==176 && back.eye2==0x100aabb);
    CHECK(codec_share(&back,own,sizeof(own))>0 && cat_import(own,strlen(own),&back));
    CHECK((back.flags&240)==176 && back.eye2==0x100aabb);
    WireCat tabby={0};
    CHECK(cat_change(CAT_PRESET,8,&tabby) && tabby.pattern==6 && !(tabby.flags&3));
    CHECK(codec_share(&tabby,own,sizeof(own))>0 && cat_import(own,strlen(own),&back));
    CHECK(back.pattern==6 && back.colors[0]==tabby.colors[0] && back.colors[1]==tabby.colors[1]);
    const char *lihua="{\"pattern\":\"Li Hua\",\"socks\":true}";
    CHECK(cat_import(lihua,strlen(lihua),&back) && back.pattern==6 && (back.flags&1));
    CHECK(back.colors[0]==tabby.colors[0] && back.colors[1]==tabby.colors[1]);
    const char *tails[]={"{\"pattern\":\"calico\"}","{\"tailLength\":\"short\"}",
                         "{\"tailLength\":\"standard\"}","{\"pattern\":\"calico\",\"tailLength\":\"long\"}"};
    for(int t=0;t<4;t++) {
        WireCat a={0};
        CHECK(cat_import(tails[t],strlen(tails[t]),&a) && (a.flags>>2)==t);
        CHECK(codec_share(&a,own,sizeof(own))>0 && cat_import(own,strlen(own),&back));
        CHECK(back.flags==a.flags);
        if(t==3) printf("QA long tail %s\n",own);
    }
    WirePhoto photo={.cat=cat};
    photo.cat.flags|=12;
    for(unsigned i=0;i<ARRAYSIZE(photo.argb);i++) photo.argb[i]=0xffcc3333;
    CHECK(pet_exchange(CAT_PHOTO,1,0,&photo,sizeof(photo),&back,sizeof(back)));
    CHECK(back.pattern==1 && back.colors[0]==0xcc3333 && back.hat==4 && back.neck==1 && back.flags==14);
    pet_config(86,3,31,10,.85f);
    for(int i=0;i<8;i++) {
        CHECK(cat_change(CAT_PRESET,PERSONALITY_BASE+i,&back));
        CHECK(back.traits[1]>0 && back.traits[2]>0);
    }
    for(int i=0;i<7;i++) {
        cat.pattern=i;
        CHECK(exchange(CAT_DRAFT,1,&cat,sizeof(cat)));
        const PetFrame *p=pet_preview(0,0,SIDE);
        if(i==6) CHECK(p->uniforms[60*4]==13);
        CHECK(p->uniforms[63*4]==i && p->uniforms[63*4+2]==4 && p->uniforms[64*4+3]==1);
        paint(p,NULL);
        CHECK(tick(0,0)->uniforms[64*4+3]==0);
    }
    CHECK(exchange(CAT_DRAFT,0,NULL,0));
    cat.localID=37;
    CHECK(cat_change(CAT_FORMAT,0,&cat) && cat.localID==37);
    CHECK(exchange(CAT_USE,1,&cat,sizeof(cat)));
    CHECK(tick(0,0)->uniforms[64*4+3]==1 && pet_preview(0,0,SIDE)->uniforms[63*4]==6);
    CHECK(exchange(CAT_USE,0,NULL,0));
    CHECK(tick(0,0)->uniforms[64*4+3]==0);
    puts("PASS shared studio presets, draft isolation, 7 D3D styles, photo palette and MIKAN1");
}
static const PetFrame *card_frame(void) {
    const PetFrame *f=pet_frame(1.f/60,x,y,1440,900,SIDE,0,0);
    CHECK(f->uniforms[0]==f->side && f->side>=32 && f->side<=SIDE && f->uniforms[6]==FIELD);
    return f;
}
static int view_card(double t,WireCard *out) {
    pet_exchange(NOTE_SYNC,0,t,NULL,0,NULL,0);
    card_frame();
    return pet_exchange(NOTE_VIEW,0,t,NULL,0,out,sizeof(*out));
}
static void scrolling_panel(PetFrame frame) {
    // Freeze the paws and sample between taps, before any contact ripples.
    // At 1.8 rows per beat the strips travel about two pixels in this interval.
    int shift=(int)roundf(.14f*1.8f*.164f*SIDE/frame.uniforms[1]);
    CHECK(shift>0 && shift<SIDE/2);
    int mint=0, warm=0, up[2]={0}, still[2]={0}, down[2]={0};
    for(int beat=0;beat<16;beat+=4) {
        frame.uniforms[67*4+1]=beat+.12f;
        const unsigned char *before=render_preview(&frame,SIDE);
        CHECK(before);
        frame.uniforms[67*4+1]=beat+.26f;
        paint(&frame,NULL);
        const unsigned char *after=pixels();
        for(int j=shift;j<SIDE-shift;j++) for(int k=0;k<SIDE;k++) {
            float u=((k+.5f)/SIDE-.5f)*frame.uniforms[1];
            float v=(.5f-(j+.5f)/SIDE)*frame.uniforms[1];
            if(fabsf(u)>1.28f || fabsf(v+1.09f-.048f*u*u)>.30f) continue;
            int i=4*(j*SIDE+k);
            const unsigned char *ink=after+i;
            if(ink[1]>155 && ink[0]>145 && ink[1]>ink[2]+35) mint++;
            if(ink[2]>155 && (ink[2]>ink[1]+25 || ink[2]>ink[0]+35)) warm++;
            // Check the former icon area separately. In the earlier BGRA
            // surface the same strip should be lower (larger screen Y).
            int region=u<-.65f ? 0 : 1;
            for(int c=0;c<3;c++) {
                up[region]+=abs(ink[c]-before[i+c+4*SIDE*shift]);
                still[region]+=abs(ink[c]-before[i+c]);
                down[region]+=abs(ink[c]-before[i+c-4*SIDE*shift]);
            }
        }
    }
    CHECK(mint>30 && warm>30);
    for(int r=0;r<2;r++) CHECK(up[r]<still[r] && up[r]<down[r]);
}
static void work_friends(PetFrame frame) {
    CHECK(frame.uniforms[46*4]==-1);
    // Freeze the rig and advance only the simulation clock. Check for a
    // moving companion in each corner, outside the keyboard and visor.
    const unsigned char *a=render_preview(&frame,SIDE);
    CHECK(a);
    frame.uniforms[2]+=1.1f;
    paint(&frame,NULL);
    const unsigned char *b=pixels();
    int moved[4]={0};
    for(int j=0;j<SIDE;j++) for(int k=0;k<SIDE;k++) {
        float u=((k+.5f)/SIDE-.5f)*frame.uniforms[1];
        float v=(.5f-(j+.5f)/SIDE)*frame.uniforms[1];
        if(fabsf(u)<1.74f || fabsf(u)>2.53f || fabsf(v)<.22f || fabsf(v)>1.35f) continue;
        int i=4*(j*SIDE+k);
        if(abs(a[i]-b[i])+abs(a[i+1]-b[i+1])+abs(a[i+2]-b[i+2])>70)
            moved[(u>0)+2*(v>0)]++;
    }
    for(int i=0;i<4;i++) CHECK(moved[i]>50);
}
static void solo_pixels(PetFrame frame,int slot) {
    // Compare exactly the same rig and console with the visitor hidden.
    float tag=frame.uniforms[46*4];
    frame.uniforms[46*4]=.18f;
    const unsigned char *before=render_preview(&frame,SIDE);
    CHECK(before);
    frame.uniforms[46*4]=tag;
    paint(&frame,NULL);
    const unsigned char *after=pixels();
    int changed[2]={0};
    for(int j=0;j<SIDE;j++) for(int k=0;k<SIDE;k++) {
        int i=4*(j*SIDE+k);
        if(abs(after[i]-before[i])+abs(after[i+1]-before[i+1])+abs(after[i+2]-before[i+2])>60)
            changed[k>=SIDE/2]++;
    }
    CHECK(changed[slot%2]>80 && changed[1-slot%2]==0);
}
static void parallel_tasks(void) {
    const double now=1780963300;
    const char *jobs[]={
        "{\"state\":\"working\",\"source\":\"Codex\",\"task_id\":\"gui\"}",
        "{\"state\":\"working\",\"source\":\"Codex\",\"task_id\":\"test\"}",
        "{\"state\":\"working\",\"source\":\"Antigravity\"}"};
    WireNote note;
    WireTeam team;
    pet_config(86,4,31|(1<<WORKMATE_SHIFT),10,.85f);
    event(PLACE,0);
    for(int i=0;i<3;i++) CHECK(parse_note(jobs[i],strlen(jobs[i]),NOTE_STATE,&note,now));
    CHECK(pet_exchange(NOTE_TEAM,0,now,NULL,0,&team,sizeof(team)) && team.total==3);
    CHECK(team.jobs[0].state==2 && !wcscmp((wchar_t*)team.jobs[1].label,L"Codex · test"));
    for(int i=0;i<160;i++) {
        pet_exchange(NOTE_SYNC,0,now+i/60.,NULL,0,NULL,0);
        const PetFrame *f=card_frame();
        if(i==159) {
            CHECK(f->uniforms[46*4]==-1 && f->uniforms[68*4+3]==5);
            // Codex and Antigravity share the left column. No right-side helper.
            solo_pixels(*f,0);
        }
    }
    const char *waiting="{\"state\":\"waitingApproval\",\"source\":\"Codex\",\"task_id\":\"gui\",\"callbackUrl\":\"vscode://edit\"}";
    const char *beat="{\"state\":\"working\",\"source\":\"Codex\",\"task_id\":\"gui\",\"heartbeat\":true}";
    const char *idle="{\"state\":\"idle\",\"source\":\"Codex\",\"task_id\":\"test\"}";
    CHECK(parse_note(waiting,strlen(waiting),NOTE_STATE,&note,now+3));
    CHECK(parse_note(beat,strlen(beat),NOTE_STATE,&note,now+4));
    CHECK(parse_note(idle,strlen(idle),NOTE_STATE,&note,now+5));
    WireCard card;
    CHECK(view_card(now+5,&card) && !wcscmp((wchar_t*)card.note.id,L"status@gui/Codex"));
    CHECK(!wcscmp((wchar_t*)card.note.callback,L"vscode://edit"));
    const char *clear="{\"state\":\"idle\",\"source\":\"Codex\",\"task_id\":\"gui\"}";
    const char *stop="{\"state\":\"idle\",\"source\":\"Antigravity\"}";
    CHECK(parse_note(clear,strlen(clear),NOTE_STATE,&note,now+6));
    CHECK(parse_note(stop,strlen(stop),NOTE_STATE,&note,now+6));
    CHECK(!view_card(now+6,&card));
    CHECK(pet_exchange(NOTE_TEAM,0,now+6,NULL,0,&team,sizeof(team)) && !team.total);
    pet_config(86,4,31,10,.85f);
    puts("PASS task isolation, stale heartbeat, approval, callback and D3D11 active helpers");
}
static void workmate_modes(void) {
    const char *sources[]={"Codex","Claude Code","Antigravity","DeepSeek","Agent"};
    for(int slot=0;slot<5;slot++) {
        double now=1780963220+slot*10;
        char json[128];
        WireNote note;
        pet_config(86,4,31,10,.85f);
        event(PLACE,0);
        snprintf(json,sizeof(json),"{\"state\":\"working\",\"source\":\"%s\"}",sources[slot]);
        CHECK(parse_note(json,strlen(json),NOTE_STATE,&note,now));
        int stage=0;
        for(int i=0;i<270;i++) {
            pet_exchange(NOTE_SYNC,0,now+i/60.,NULL,0,NULL,0);
            const PetFrame *f=card_frame();
            const float *scene=f->uniforms+46*4;
            if(!stage && f->uniforms[67*4]>.99f) {
                CHECK(scene[0]>0);
                pet_config(86,4,31|(1<<WORKMATE_SHIFT),10,.85f);
                stage=1;
            } else if(stage==1 && scene[0]<-1 && scene[2]>.99f) {
                int picked=-(int)scene[0]-2;
                CHECK(scene[1]==1 && picked>=0 && picked<4 && (slot==4 || picked==slot));
                solo_pixels(*f,picked);
                stage=2;
            } else if(stage==2 && scene[0]>0) {
                CHECK(f->uniforms[67*4]>.99f);
                stage=3;
            }
        }
        CHECK(stage==3);
        event(RECALL,0);
        for(int i=0;i<30;i++) {
            pet_exchange(NOTE_SYNC,0,now+4.5+i/60.,NULL,0,NULL,0);
            CHECK(card_frame()->uniforms[67*4]==0);
        }
        snprintf(json,sizeof(json),"{\"state\":\"idle\",\"source\":\"%s\"}",sources[slot]);
        CHECK(parse_note(json,strlen(json),NOTE_STATE,&note,now+5));
        pet_exchange(NOTE_SYNC,0,now+5,NULL,0,NULL,0);
        CHECK(card_frame()->uniforms[46*4]>0);
    }
    pet_config(86,4,31,10,.85f);
    printf("PASS D3D11 clean, single helper for four sources and unknown fallback, quiet after visit\n");
}
static void work_panel(void) {
    const double now=1780963200;
    const char *busy="{\"state\":\"working\",\"source\":\"QA\",\"ttl\":10}";
    const char *idle="{\"state\":\"idle\",\"source\":\"QA\"}";
    WireNote note;
    pet_config(86,4,31|(2<<WORKMATE_SHIFT),10,.85f);
    event(PLACE,0);
    CHECK(parse_note(busy,strlen(busy),NOTE_STATE,&note,now));
    int sides=0, taps=0, last=-1;
    for(int i=0;i<480;i++) {
        pet_exchange(NOTE_SYNC,0,now+i/60.,NULL,0,NULL,0);
        const PetFrame *f=card_frame();
        const float *panel=f->uniforms+67*4;
        CHECK(f->keyboard==0 && f->uniforms[45*4]==0);
        int beat=(int)panel[1];
        float stroke=panel[1]-beat;
        if(panel[0]>.99f && stroke>=.46f && stroke<.55f && beat!=last) {
            int side=panel[2]>0 ? 1 : 2;
            CHECK(beat==(last+1)%16 && side==(beat%2 ? 2 : 1));
            CHECK(fabsf(panel[2])<=1.21f && fabsf(panel[3]+1.09f-.048f*panel[2]*panel[2])<.25f);
            paint(f,NULL);
            if(!taps) {
                scrolling_panel(*f);
                work_friends(*f);
            }
            if(fabsf(panel[2])>.95f) sides|=side;
            last=beat;
            taps++;
        }
    }
    CHECK(sides==3 && taps>=13 && taps<=16 && parse_note(idle,strlen(idle),NOTE_STATE,&note,now+8));
    pet_exchange(NOTE_SYNC,0,now+8,NULL,0,NULL,0);
    const float *cleared=card_frame()->uniforms+67*4;
    CHECK(cleared[0]==0 && cleared[1]==0 && cleared[2]==0 && cleared[3]==0);
    printf("PASS D3D code panel, colored rows scroll up, %d alternating taps without keyboard, clear on idle\n",taps);
}
static void completion_hops(void) {
    const double t=1780963200;
    const char *done="{\"state\":\"done\",\"source\":\"QA\"}";
    CHECK(pet_start(10));
    pet_config(84,5,31,10,.85f);
    event(PLACE,0);
    WireNote note;
    CHECK(parse_note(done,strlen(done),NOTE_STATE,&note,t));
    int jumps=0,airborne=0;
    for(int i=0;i<900;i++) {
        if(i==100 || i==600) pet_exchange(NOTE_RESUME,0,t+i/60.,NULL,0,NULL,0);
        pet_exchange(NOTE_SYNC,0,t+i/60.,NULL,0,NULL,0);
        const PetFrame *p=card_frame();
        int up=p->hop>.1f && p->item>=0;
        if(up && !airborne) jumps++;
        airborne=up;
        if(i>550) CHECK(p->item<0 && !p->independent);
    }
    CHECK(jumps>=3 && jumps<=5);
    pet_stop();
    printf("PASS %d completion hops, no replay on resume\n",jumps);
}
static void reminders(void) {
    CHECK(pet_start(17));
    pet_config(86,4,31|(BOTH<<SCOPE_SHIFT),10,.85f);
    event(PLACE,0);
    const double t=1780963200;
    WireRule r;
    WireCard card;
    for(int i=0;i<5;i++) CHECK(rule_default(i,&r) && !r.enabled);
    CHECK(rule_default(0,&r) && r.interval==50);
    r.enabled=1; r.interval=1;
    CHECK(exchange(RULES_START,0,NULL,0) && exchange(RULES_ADD,0,&r,sizeof(r)));
    for(int i=1;i<=3;i++) {
        WireRule a;
        CHECK(rule_default(i,&a));
        a.enabled=1;
        CHECK(exchange(RULES_ADD,0,&a,sizeof(a)));
    }
    CHECK(pet_exchange(RULES_APPLY,0,t,NULL,0,NULL,0));
    CHECK(!view_card(t+59,&card));
    int v=view_card(t+60,&card);
    CHECK(v && card.kind==0 && card.note.snooze==1 && !wcscmp(card.note.id,L"local-1"));
    CHECK(pet_exchange(NOTE_RESPOND,-v,t+60,NULL,0,NULL,0));
    CHECK(!view_card(t+119,&card) && view_card(t+120,&card)>v && card.pending==0);
    WireNote input;
    const char *approval="{\"state\":\"waitingApproval\",\"source\":\"Codex\"}";
    CHECK(parse_note(approval,strlen(approval),NOTE_STATE,&input,t+121));
    CHECK(view_card(t+121,&card) && card.kind==1 && card.pending==1 && card.note.sticky);
    CHECK(!pet_exchange(NOTE_RESPOND,v,t+121,NULL,0,NULL,0));
    CHECK(view_card(t+183,&card) && card.kind==1);
    const char *idle="{\"state\":\"idle\",\"source\":\"Codex\"}";
    CHECK(parse_note(idle,strlen(idle),NOTE_STATE,&input,t+184));
    CHECK(view_card(t+184,&card) && card.kind==0);
    CHECK(exchange(RULES_START,0,NULL,0) && exchange(RULES_APPLY,0,NULL,0));
    CHECK(!view_card(t+185,&card));
    const char *bad="{\"title\":\"blocked\",\"callback\":\"file:\\/\\/\\/C:/test.txt\"}";
    CHECK(!parse_note(bad,strlen(bad),NOTE_PUSH,&input,t+186));
    WireScript script;
    const char *good="{\"steps\":[{\"op\":\"say\",\"text\":\"Hello\",\"duration\":1}]}";
    CHECK(script_read(good,strlen(good),&script));
    const char *pause="{\"steps\":[{\"op\":\"say\",\"text\":\" \",\"duration\":1.25}]}";
    CHECK(!script_read(pause,strlen(pause),&script));
    CHECK(rule_default(1,&r) && codec_script(pause,strlen(pause),&r.script));
    r.enabled=1; r.action=8;
    CHECK(!exchange(RULES_ADD,0,&r,sizeof(r)) && !exchange(NOTE_SCRIPT,0,&r.script,sizeof(r.script)));
    CHECK(pet_exchange(RULE_RESTORE,0,0,&r,sizeof(r),&r,sizeof(r)));
    CHECK(r.enabled && r.script.steps[0].op==4 && r.script.steps[0].duration==1.25f && !r.script.steps[0].arg[0]);
    CHECK(exchange(SCRIPT_CHECK,0,&r.script,sizeof(r.script)));
    CHECK(exchange(RULES_START,0,NULL,0));
    const char *expanded="{\"steps\":[{\"op\":\"pose\",\"kind\":\"console\",\"duration\":1},"
                         "{\"op\":\"prop\",\"kind\":\"butterfly\",\"duration\":2}]}";
    CHECK(script_read(expanded,strlen(expanded),&script));
    const char *internal="{\"steps\":[{\"op\":\"pose\",\"kind\":\"listen\",\"duration\":1}]}";
    CHECK(!script_read(internal,strlen(internal),&script));
    const char *longScript="{\"steps\":[{\"op\":\"wait\",\"seconds\":31}]}";
    CHECK(!script_read(longScript,strlen(longScript),&script));
    script.count=10;
    for(int i=0;i<10;++i) {
        script.steps[i].op=1;
        script.steps[i].duration=i==9?1.2f:3.2f;
        lstrcpyW((wchar_t *)script.steps[i].arg,i==9?L"hop":L"keyboard");
    }
    CHECK(exchange(SCRIPT_CHECK,0,&script,sizeof(script)));
    script.steps[9].duration=1.2001f;
    CHECK(!exchange(SCRIPT_CHECK,0,&script,sizeof(script)));
    pet_event(TASKBAR,1,0,48); event(GO_TO_BAR,1);
    for (int i=0;i<90;i++) card_frame();
    CHECK(card_frame()->scene==1);
    CHECK(rule_default(0,&r));
    CHECK(pet_exchange(RULE_DEMO,0,t+187,&r,sizeof(r),NULL,0));
    for(int i=0;i<50;i++) CHECK(!view_card(t+187+i/60.,&card));
    for(int i=0;i<30;i++) view_card(t+188+i/60.,&card);
    CHECK(view_card(t+189,&card) && card.kind==0 && tick(0,0)->scene<0);
    pet_stop();
    puts("PASS reminders: calendar, snooze, protected callbacks, approvals, stale clicks, scripts and landing before speech");
}

static void shelf_and_items(void) {
    CHECK(pet_start(13));
    pet_config(84,5,31|(BOTH<<SCOPE_SHIFT),10,.85f);
    event(PLACE,0);
    pet_event(TASKBAR,1,0,48);
    const int scenes[]={0,1,2,5,8,9,10,11,12,13,14,15,16,17,18,
                        19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36,37,38};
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
    pet_event(BAR_OPTIONS,0,3,0);
    const int sizes[]={32,64,120,184};
    for(unsigned i=0;i<ARRAYSIZE(sizes);i++) {
        pet_event(BAR_SIZE_PT,sizes[i],0,0);
        const PetFrame *f=pet_frame(1.f/60,x,y,1440,900,SIDE,0,0);
        float ratio=SIDE/roundf(84*6.4f/3.55f);
        CHECK(f->scene>=0 && f->side==roundf(roundf(sizes[i]*6.4f/3.55f)*ratio));
    }
    CHECK(pet_allowed(0,0) && pet_allowed(15,0) && pet_allowed(10,1) && !pet_allowed(9999,0));
    pet_event(BAR_OPTIONS,BAR_TOYS,1,2);
    CHECK(pet_allowed(0,0) && !pet_allowed(15,0) && !pet_allowed(14,1));
    event(GO_TO_BAR,1);
    CHECK(tick(0,0)->side==SIDE);
    event(GO_TO_BAR,15);
    CHECK(tick(0,0)->scene==1);
    pet_event(BAR_OPTIONS,BAR_EDGE|BAR_TRAY,0,0);
    CHECK(!pet_allowed(0,0) && !pet_allowed(1,0) && pet_allowed(15,0));
    pet_event(BAR_OPTIONS,0,0,0);
    pet_event(TASKBAR,-1,0,48);
    CHECK(tick(0,0)->scene<0);
    pet_event(TASKBAR,0,0,0);
    pet_config(84,5,31|(BAR_ONLY<<SCOPE_SHIFT),10,.85f);
    CHECK(tick(0,0)->scene<0);
    pet_event(TASKBAR,2,0,43);
    const PetFrame *top=pet_frame(.02f,x,y,1440,900,SIDE,0,0);
    CHECK(top->scene>=0 && top->y<900 && top->y>855);
    event(TRICK,10); // 踩奶复用顶部动作，保持仅任务栏模式。
    CHECK(pet_frame(.02f,x,y,1440,900,SIDE,0,0)->scene==22);
    pet_event(TASKBAR,0,0,0);
    pet_config(84,5,31,10,.85f);
    event(RECALL,0);
    for (int k=0;k<360;k++) tick(0,0);
    int items[]={14,15,25,26,27,28,32};
    for(unsigned i=0;i<ARRAYSIZE(items);++i) {
        event(TRICK,items[i]);
        BOOL seen=FALSE, done=FALSE;
        const int litter = items[i]==27;
        int edge=0, crossings=0;
        BOOL grounded=FALSE, peck=FALSE, flying=FALSE;
        int stops=0, held=0;
        float birdLastX=0, birdLastY=0, rush=0;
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
                if(items[i]==32) {
                    if(f->item>=256 && f->item<288) {
                        CHECK(!flying);
                        if(grounded) {
                            // Count full stops in desktop coordinates. A faster
                            // gait or a play-in-place pose alone must not pass.
                            float speed=hypotf(f->x-birdLastX,f->y-birdLastY)*60;
                            if(speed>rush) rush=speed;
                            if(speed<0.6f) {
                                if(++held==21 && rush>110) { stops++; rush=0; }
                            } else held=0;
                        }
                        birdLastX=f->x; birdLastY=f->y;
                        grounded=TRUE;
                        if ((int)f->item%16>=12) peck=TRUE;
                    } else {
                        CHECK(grounded && f->item>=64 && f->item<96);
                        flying=TRUE;
                    }
                }
            }
            if(seen && !f->independent && f->item<0) {done=TRUE;break;}
        }
        CHECK(seen && done);
        if(litter) CHECK(crossings==4 || crossings==6);
        if(items[i]==32) {
            CHECK(grounded && peck && stops==2 && flying);
            puts("PASS bird hunt: two dashes, two planted stops and lift-off");
        }
    }
    pet_stop();
    puts("PASS taskbar: 35 scenes, upper/lower edge, fullscreen, no bar and seven desktop encounters");
}

static void eyelids(void) {
    pet_config(86,0,31,10,.85f);
    PetFrame frame=*pet_preview(0,0,SIDE);
    frame.uniforms[2*4+3]=1; // shut
    frame.uniforms[10*4]=0;  // no crescent smile
    frame.uniforms[68*4+2]=0;
    const unsigned char *closed=render_preview(&frame,SIDE);
    CHECK(closed);
    int centers[2]={0};
    for(int side=0;side<2;side++) {
        frame.uniforms[68*4+2]=side?.54f:-.54f;
        paint(&frame,NULL);
        const unsigned char *open=pixels();
        int changed=0;
        for(int i=0;i<SIDE*SIDE;i++) {
            int n=4*i;
            if(abs(open[n]-closed[n])+abs(open[n+1]-closed[n+1])+abs(open[n+2]-closed[n+2])>60) {
                changed++;
                centers[side]+=i%SIDE;
            }
        }
        CHECK(changed>18);
        centers[side]/=changed;
    }
    CHECK(abs(centers[1]-centers[0])>10);
    puts("PASS distinct left and right eyelid movement on D3D11");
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
    for(int i=0;i<LESSON_COUNT;i++) {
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
    const PetFrame *angry=pet_preview(DEMO_COUNT+7,2.70f,SIDE);
    CHECK(angry->uniforms[59*4+1]<-.92f && SUCCEEDED(render(angry,SIDE)));
    puts("PASS opaque taps, visible D3D11 cursor in eleven lessons and the annoyed face");
}

static void visiting_cat(void) {
    WireVisit v={0};
    pet_config(86,0,31,10,.85f);
    event(PLACE,0);
    CHECK(!pet_guest(SIDE) && !exchange(VISIT_START,0,&v,sizeof(v)));
    CHECK(exchange(VISIT_START,5,&v,sizeof(v)));
    // A slow display, WARP or an open menu can split one host tick into
    // eight small steps. A second motor must still fit on the WASI stack.
    const float delays[]={1.f/30,1.f/24,.109f,.12f,.45f};
    for(unsigned i=0;i<sizeof(delays)/sizeof(delays[0]);i++) {
        const PetFrame *resident=pet_frame(delays[i],x,y,1440,900,SIDE,0,0);
        CHECK(resident && isfinite(resident->x) && isfinite(resident->y));
        const PetFrame *other=pet_guest(SIDE);
        CHECK(other && isfinite(other->x) && isfinite(other->y));
    }
    for(int i=0;i<80;i++) tick(0,0);
    const PetFrame *friend=pet_guest(SIDE);
    CHECK(friend && friend->side==SIDE && friend->uniforms[64*4+3]==0);
    paint(friend,NULL);
    CHECK(exchange(VISIT_END,0,NULL,0) && !pet_guest(SIDE));
    const char *fixture="{\"name\":\"QA\",\"pattern\":\"calico\",\"tailLength\":\"short\"}";
    CHECK(cat_import(fixture,strlen(fixture),&v.cat));
    char code[2048];
    int bytes=codec_share(&v.cat,code,sizeof(code));
    CHECK(bytes>0 && cat_import(code,bytes,&v.cat));
    v.cat.localID=51;
    CHECK(exchange(VISIT_START,-1,&v,sizeof(v)));
    BOOL shared=FALSE, asleep=FALSE;
    for(int i=0;i<60*45;i++) {
        PetFrame main=*tick(0,0);
        CHECK(main.uniforms[64*4+3]==0);
        friend=pet_guest(SIDE);
        CHECK(friend && friend->uniforms[64*4+3]==1 && friend->uniforms[63*4]==3);
        CHECK(friend->item<0 && friend->keyboard==0 && friend->scene<0);
        if(main.item>=96 && main.item<128 && main.itemAlpha>.98f) {
            CHECK((main.itemX-friend->x)*(main.itemX-main.x)<0);
            if(!shared) {paint(&main,NULL);paint(friend,NULL);}
            shared=TRUE;
        }
        if(main.sleep>.94f && friend->sleep>.94f) asleep=TRUE;
    }
    CHECK(shared && asleep && exchange(VISIT_ACTIVE,0,NULL,0));
    event(PROTECT_INPUT,1);
    CHECK(!pet_guest(SIDE) && !exchange(VISIT_ACTIVE,0,NULL,0));
    CHECK(!exchange(VISIT_START,5,&v,sizeof(v)));
    event(PROTECT_INPUT,0);
    CHECK(exchange(VISIT_START,5,&v,sizeof(v)));
    event(RECALL,0);
    CHECK(!pet_guest(SIDE) && !exchange(VISIT_ACTIVE,0,NULL,0));
    puts("PASS visiting cat, shared yarn, nap, custom code, protected input and exit");
}

static void tail_pursuit(void) {
    // Actual desktop rig in WASM, not a preview or a synthetic heading.
    // tailInfo.xy is the projected tip sent to the D3D renderer.
    x=730; y=462;
    for (int style=1; style<=3; style++) {
        CHECK(pet_start(63));
        pet_config(86,0,31|(style<<TAIL_SHIFT),10,.85f);
        event(PLACE,0);
        event(TRICK,20);
        int frames=0,finished=0;
        float prevX=0,prevY=0,peak=0,lo=10,hi=-10;
        // Include the seated ending and the turn home. The last link
        // used to snap upright after the old six-second sample ended.
        for (int i=0; i<720; i++) {
            const PetFrame *f=tick(0,0);
            if(f->pastime!=20) {
                if(frames) { finished=1; break; }
                continue;
            }
            const float *tip=f->uniforms+41*4;
            if(frames) peak=fmaxf(peak,hypotf(tip[0]-prevX,tip[1]-prevY));
            prevX=tip[0]; prevY=tip[1];
            lo=fminf(lo,tip[0]); hi=fmaxf(hi,tip[0]);
            frames++;
        }
        CHECK(finished && frames>330 && peak<.45f);
        if(style==3) CHECK(hi-lo>3);
        // The preview for a custom skit must honor the selected tail too.
        // A bobtail checks its other shoulder during the second half.
        WireScript script;
        const char *chase="{\"steps\":[{\"op\":\"pose\",\"kind\":\"tail\",\"duration\":3.8}]}";
        CHECK(script_read(chase,strlen(chase),&script) && exchange(SCRIPT_PREVIEW,1,&script,sizeof(script)));
        float look=0;
        for(int i=0;i<160;i++) look=pet_preview(108,i/60.f,SIDE)->uniforms[6*4+3];
        CHECK(style==1 ? look>.5f : look<-.5f);
        pet_stop();
    }
    x=560; y=400;
    CHECK(pet_start(63));
    // Desktop settings ID 21. The original calico has a bobtail even
    // without a style override. Changing to a long tail restores the spin.
    pet_config(86,8,31,10,.85f);
    CHECK(pet_preview(21,2.65f,SIDE)->uniforms[6*4+3]>.5f);
    pet_config(86,8,31|(3<<TAIL_SHIFT),10,.85f);
    CHECK(pet_preview(21,2.65f,SIDE)->uniforms[6*4+3]<-.5f);
    pet_stop();
    puts("PASS smooth tail pursuit across all three tail lengths and live settings");

    // Change the live mailbox during a spin. The panel takes over after
    // releasing the old pose, without teleporting its tip on the first tick.
    CHECK(pet_start(1));
    pet_config(86,0,31|(3<<TAIL_SHIFT),10,.85f);
    event(PLACE,0);
    event(TRICK,20);
    const PetFrame *chasing=NULL;
    for(int i=0;i<181;i++) chasing=tick(0,0);
    CHECK(chasing->pastime==20);
    float tipX=chasing->uniforms[41*4], tipY=chasing->uniforms[41*4+1];
    const char *work="{\"source\":\"Codex\",\"task_id\":\"tail\",\"state\":\"working\"}";
    const double now=1780963500;
    WireNote note;
    CHECK(parse_note(work,strlen(work),NOTE_STATE,&note,now));
    int visible=0;
    for(int i=0;i<200;i++) {
        pet_exchange(NOTE_SYNC,0,now+i/60.,NULL,0,NULL,0);
        const PetFrame *f=card_frame();
        const float *tip=f->uniforms+41*4;
        if(i<12) CHECK(hypotf(tip[0]-tipX,tip[1]-tipY)<.30f);
        tipX=tip[0]; tipY=tip[1];
        if(f->uniforms[67*4]>.94f) {
            CHECK(f->pastime!=20);
            visible=1;
        }
    }
    CHECK(visible);
    pet_stop();
    puts("PASS hand a live tail chase to the working panel");
}

static void office_handoff(void) {
    // Follow one job through the real status bridge. Resume while the
    // beetle is still visible and verify that the exact same sprite runs off.
    CHECK(pet_start(62));
    x=736; y=482;
    pet_config(86,0,31|(1<<WORKMATE_SHIFT),10,.85f);
    event(PLACE,0);
    const char *failure="{\"source\":\"Codex\",\"task_id\":\"panel\",\"state\":\"error\"}";
    const char *work="{\"source\":\"Codex\",\"task_id\":\"panel\",\"state\":\"working\"}";
    const char *done="{\"source\":\"Codex\",\"task_id\":\"panel\",\"state\":\"done\"}";
    const double start=1780963550;
    WireNote note;
    CHECK(parse_note(failure,strlen(failure),NOTE_STATE,&note,start));
    int hits=0, restart=-1, airborne=0, jumps=0, removed=0;
    float fromX=0, fromY=0, run=0;
    for(int i=0;i<1150;i++) {
        const double t=start+i/60.;
        if(i==restart && restart>0) CHECK(parse_note(work,strlen(work),NOTE_STATE,&note,t));
        if(restart>0 && i==restart+150) CHECK(parse_note(done,strlen(done),NOTE_STATE,&note,t));
        pet_exchange(NOTE_SYNC,0,t,NULL,0,NULL,0);
        const PetFrame *f=card_frame();
        const float *p=f->uniforms+67*4;
        int bug=f->item>=368 && f->item<384;
        if(restart<0) {
            if(!bug || p[0]<.97f) continue;
            if(p[1]>=.46f && p[1]<=.55f) hits|=1;
            if(p[1]>=1.46f && p[1]<=1.55f) {
                hits|=2;
                fromX=f->itemX; fromY=f->itemY;
                restart=i+1;
            }
        } else if(i<restart+150) {
            if(bug) {
                float distance=hypotf(f->itemX-fromX,f->itemY-fromY);
                if(i==restart) CHECK(distance<1);
                run=fmaxf(run,distance);
            }
            if(i>=restart+75) CHECK(!bug && p[0]>.99f);
        } else {
            if(p[0]>.15f && p[0]<.97f) removed=1;
            int up=f->hop>.1f && f->item>=0;
            if(up && !airborne) jumps++;
            airborne=up;
            if(i>restart+720 && !f->independent) break;
        }
    }
    CHECK(hits==3 && restart>0 && run>30 && removed && jumps>=3 && jumps<=5);
    pet_stop();
    puts("PASS two repair taps, same-task beetle escape, screen fade and one celebration");
}

static void shared_life(void) {
    const uint32_t stamp=499000;
    const uint32_t remembered=0x40000000u | (stamp-10)<<8 | 32u | 2u;
    x=736; y=482;
    CHECK(pet_start(60));
    pet_config(86,0,31,10,.85f);
    event(PLACE,0);
    pet_event(LIFE_RESTORE,(int)remembered,(float)stamp,0);
    pet_event(LIFE_CLOCK,14,(float)stamp,0);
    BOOL cuddled=FALSE;
    for(int i=0;i<420;++i) {
        const PetFrame *f=tick(0,0);
        CHECK((f->lifeNote>>8 & 0x1fffff)==stamp);
        if(f->item>=96 && f->item<128 && f->uniforms[2*4+3]>.92f) cuddled=TRUE;
        CHECK(f->extra.index<0);
    }
    CHECK(cuddled);
    event(PLAY_TOGETHER,3);
    BOOL rolling=FALSE;
    float paperX=0, paperY=0;
    for(int i=0;i<240;++i) {
        const PetFrame *f=tick(0,0);
        if(i==239) {
            CHECK(f->item>=320 && f->item<336);
            paperX=f->itemX; paperY=f->itemY;
        }
        if(f->item>=320 && f->item<336 && f->itemAlpha>.6f) {
            CHECK(f->itemSize>18 && (f->lifeNote&3)==3);
            rolling=TRUE;
        }
    }
    CHECK(rolling);
    pet_config(86,0,31|(1<<WORKMATE_SHIFT),10,.85f);
    const double now=1780963300;
    const char *work="{\"source\":\"QA\",\"task_id\":\"pair\",\"state\":\"working\"}";
    const char *error="{\"source\":\"QA\",\"task_id\":\"pair\",\"state\":\"error\"}";
    const char *idle="{\"source\":\"QA\",\"task_id\":\"pair\",\"state\":\"idle\"}";
    WireNote note;
    CHECK(parse_note(work,strlen(work),NOTE_STATE,&note,now));
    BOOL parked=FALSE, dual=FALSE, resumed=FALSE;
    for(int i=0;i<600;i++) {
        double t=now+i/60.;
        if(i==0) { x=paperX; y=paperY; }
        if(i==45) { x=paperX>720?144:1296; y=450; }
        if(i==200) CHECK(parse_note(error,strlen(error),NOTE_STATE,&note,t));
        if(i==400) CHECK(parse_note(idle,strlen(idle),NOTE_STATE,&note,t));
        pet_exchange(NOTE_SYNC,0,t,NULL,0,NULL,0);
        const PetFrame *f=tick(0,0);
        BOOL paper=f->extra.index>=320 && f->extra.index<336 && f->extra.alpha>.5f;
        if(i==40) CHECK(f->extra.index<0 && f->extra.alpha==0);
        if(i==120) CHECK(paper && f->extra.x==paperX && f->extra.y==paperY);
        if(i<200 && paper && f->item<0 && f->uniforms[67*4]>.9f) parked=TRUE;
        if(i>=200 && i<400 && paper && f->item>=368 && f->item<384 && f->itemAlpha>.8f) dual=TRUE;
        if(i>=400 && f->extra.index<0 && f->item>=320 && f->item<336 && f->itemAlpha>.6f) resumed=TRUE;
    }
    CHECK(parked && dual && resumed);
    event(LURE,0);
    for(int i=0;i<40;++i) {
        const PetFrame *f=tick(0,0);
        CHECK(f->item<0 && f->extra.index<0 && (f->lifeNote&3)==3);
    }
    event(PLAY_TOGETHER,2);
    for(int i=0;i<65;++i) tick(0,0);
    const PetFrame *yarn=tick(0,0);
    CHECK(yarn->item>=96 && yarn->item<128);
    event(RECALL,0);
    for(int i=0;i<70;++i) CHECK(tick(0,0)->item<0);
    // A menu selection after typing replaces the parked game. Only new
    // input may withdraw that selection, even inside the typing timeout.
    event(PLAY_TOGETHER,3);
    for(int i=0;i<80;++i) tick(0,0);
    const PetFrame *paper=tick(0,0);
    CHECK(paper->item>=320 && paper->item<336);
    for(int i=0;i<86;++i) {
        if(i<42 && i%7==0) event(KEY_BEAT,0);
        tick(0,0);
    }
    event(LURE,2);
    for(int i=0;i<75;++i) tick(0,0);
    const PetFrame *feather=tick(0,0);
    CHECK(feather->item>=240 && feather->item<256 && feather->extra.index<0);
    event(KEY_BEAT,0);
    for(int i=0;i<115;++i) tick(0,0);
    const PetFrame *retired=tick(0,0);
    CHECK(retired->item<0 && retired->extra.index<0);
    puts("PASS keyboard to feather handoff and withdrawal on fresh input");
    event(PROTECT_INPUT,1);
    event(LURE,2);
    event(PLAY_TOGETHER,2);
    for(int i=0;i<80;++i) CHECK(tick(0,0)->item<0);
    pet_stop();
    x=560; y=400;
    puts("PASS overnight yarn, paper, parked toy fading under the pointer, bug, return, recall and protected input on the live bridge");
}

int main(int argc, char **argv) {
    wasm_rt_init();
    wasm_rt_trap_t trap = wasm_rt_impl_try();
    if (trap) { fprintf(stderr, "%s\n", wasm_rt_strerror(trap)); return 2; }
    migration();
    tail_pursuit();
    office_handoff();
    shared_life();
    CHECK(monitor_rate(120,144,0)==120 && monitor_rate(120,75,0)==75 &&
          monitor_rate(120,0,0)==60 && monitor_rate(120,120,1)==30 && monitor_rate(12,120,0)==12);
    RECT display={-1920,-120,0,960}, work={-1920,-120,0,912};
    CHECK(screen_covered(display,display) && !screen_covered(work,display));
    const char *next="{\"tag_name\": \"v2.10.1\",\"assets\":[{\"name\":\"Mikan-Windows-arm64.zip\"}]}";
    CHECK(release_compare(next,"2.9.9","Mikan-Windows-arm64.zip")==1);
    CHECK(release_compare(next,"2.10.1","Mikan-Windows-arm64.zip")==0);
    CHECK(release_compare(next,"3.0.0","Mikan-Windows-arm64.zip")==0);
    CHECK(release_compare(next,"2.9.9","Mikan-Windows-x64.zip")==-1);
    CHECK(release_compare("{\"tag_name\":\"v2.10.1-rc1\"}","2.1.1","tag_name")==-1);
    CHECK(release_compare("{\"tag_name\":\"v4294967296.2.3\"}","2.0.0","tag_name")==-1);
    CHECK(release_compare("{\"tag_name\":\"v2.5","2.0.0","tag_name")==-1);
    const char *name="Mikan-Windows-x64.zip";
    CHECK(release_compare("{\"tag_name\":\"v3.0.0\",\"assets\":[],\"body\":\"Mikan-Windows-x64.zip\"}","2.0.0",name)==-1);
    CHECK(release_compare("{\"tag_name\":\"v3.0.0\",\"assets\":[{\"name\":\"Mikan-Windows-x64.zip.sha256\"}]}","2.0.0",name)==-1);
    #define HAS_X64 "\"assets\":[{\"name\":\"Mikan-Windows-x64.zip\"}]"
    CHECK(release_compare("{\"tag_name\":\"v3.0.0\",\"prerelease\":true," HAS_X64 "}","2.0.0",name)==-1);
    CHECK(release_compare("{\"tag_name\":\"v3.0.0\",\"draft\":true," HAS_X64 "}","2.0.0",name)==-1);
    CHECK(release_compare("{\"tag_name\":\"v3.0.0\"," HAS_X64,"2.0.0",name)==-1);
    CHECK(release_compare("{\"tag_name\":\"v3.0.0-rc1\"," HAS_X64 "}","2.0.0",name)==-1);
    CHECK(release_compare("{\"tag_name\":\"v99999999999.0.0\"," HAS_X64 "}","2.0.0",name)==-1);
    CHECK(release_compare("{\"obj\":{\"tag_name\":\"v3.0.0\"}," HAS_X64 "}","2.0.0",name)==-1);
    CHECK(release_compare(" {\"body\":\"\\\"tag_name\\\": \\\"v1.0.0\\\"\"," HAS_X64 ",\"tag_name\": \"v3.0.0\"} ","2.0.0",name)==1);
    const char *setup="Mikan-Windows-x64-Setup.exe";
    const char *installed="{\"tag_name\":\"v2.5.1\",\"assets\":[{\"name\":\"Mikan-Windows-x64-Setup.exe\"}]}";
    CHECK(release_windows(installed,"2.5.0",setup,name)==2);
    CHECK(release_windows(installed,"2.5.1",setup,name)==0);
    CHECK(release_windows(installed,"2.5.0","Mikan-Windows-arm64-Setup.exe","Mikan-Windows-arm64.zip")==-1);
    CHECK(release_windows("{\"tag_name\":\"v2.5.1\"," HAS_X64 "}","2.5.0",setup,name)==1);
    CHECK(release_windows("{\"tag_name\":\"v2.5.1\",\"body\":\"Mikan-Windows-x64-Setup.exe\"}","2.5.0",setup,name)==-1);
    #undef HAS_X64
    puts("PASS Options1-8, typing privacy, per-cat tails, DND, display rates and release metadata");
    native_fields();
    typing_modes();
    reminders();
    screen_crossing();
    shelf_and_items();
    pursuit();
    roam_sleep();
    completion_hops();
    patience();
    hover();
    ledges();
    wheel_scenario();
    for (int i = 0; i < CAT_COUNT; ++i) scenario(i);
    CHECK(pet_start(42));
    HRESULT hr = renderer_start();
    printf("D3D11 %s HRESULT %08lx\n", using_warp() ? "WARP" : "hardware", hr);
    CHECK(SUCCEEDED(hr));
    visiting_cat();
    pet_stop();
    CHECK(pet_start(42));
    recipes();
    work_panel();
    workmate_modes();
    parallel_tasks();
    hotspot();
    eyelids();
    guide_and_click();
    FILE *sheet = NULL;
    if (argc == 2) { sheet = fopen(argv[1], "wb"); CHECK(sheet); }
    for (int i = 0; i < CAT_COUNT; ++i) {
        pet_config(86, i, 31, 10, .85f);
        event(PLACE, 0);
        for (int k = 0; k < 165; ++k) tick(0, 0);
        paint(tick(0, 0), sheet);
    }
    int props=0;
    for(int i=0;i<35;i++) {
        int appeared=0;
        for(int j=0;j<150;j++) {
            const PetFrame *f=pet_preview(-1-i,j/30.f,SIDE);
            CHECK(f->uniforms[0]==SIDE);
            if(f->item>=0 && f->itemAlpha>.1f) appeared=1;
        }
        props+=appeared;
        paint(pet_preview(-1-i,5.0f,SIDE),NULL);
    }
    CHECK(props>=5);
    printf("PASS 35 taskbar previews, %d with props\n",props);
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
    // The shared settings catalog appends three entries, keeping the old
    // preview indices intact. Sample the actual WASM buffers before painting.
    for (int i=0; i<CAT_COUNT; ++i) {
        pet_config(84,i,31,10,.85f);
        const float high=pet_preview(34,0,SIDE)->uniforms[12*4+1];
        const PetFrame *flat=pet_preview(34,1.9f,SIDE);
        CHECK(flat->uniforms[12*4+1]<high-.55f && flat->uniforms[8*4]==0);
        paint(flat,NULL);
        const PetFrame *rim=pet_preview(35,1.9f,SIDE);
        CHECK(rim->uniforms[39*4]==0 && rim->uniforms[41*4+2]<.40f && rim->uniforms[8*4]==0);
        paint(rim,NULL);
        const PetFrame *shy=pet_preview(36,1.16f,SIDE);
        CHECK(shy->uniforms[42*4+3]>.65f && shy->uniforms[43*4+3]>.55f);
        paint(shy,NULL);
    }
    puts("PASS D3D11 awake sploot, window lounge and wary tail tuck on all coats");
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
