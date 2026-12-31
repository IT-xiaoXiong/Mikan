#pragma once
#include <stdint.h>
#include "Bridge/wire.h"

enum { OUTLINE = 1, ROLL = 2, STUMBLE = 4, HABITS = 8, TYPING = 16 };
enum { PLACE, BUTTON_DOWN, BUTTON_UP, DRAG, WHEEL, KEY_BEAT, END_INPUT, INVITE, RECALL,
       TRICK, CURSOR_ROLE, LEDGE_START, LEDGE_END, PRACTICE, PRACTICE_TAP, TASKBAR, GO_TO_BAR, PROTECT_INPUT, LURE,
       SCREEN_MIN, SCREEN_MAX, ENTER_SCREEN, BAR_OPTIONS, HIDE_LETTERS, HORIZONTAL_WHEEL, BAR_SIZE_PT, PLAY_TOGETHER, LIFE_RESTORE, LIFE_CLOCK };
enum { FOLLOW, ROAM, QUIET };
enum { CAT_COUNT = 14, DEMO_COUNT = 37, LESSON_COUNT = 11 };
enum { MODE_SHIFT = 6, HIDE_BUBBLES = 256, NATURE_SHIFT = 9, SPEED_SHIFT = 12, STRIDE_SHIFT = 14, SCOPE_SHIFT = 16,
       ACCESSORY_SHIFT = 18, HOVER_SHIFT = 20, DELAY_SHIFT = 22, LETTER_BUBBLES = 1<<24, TAIL_SHIFT = 25, WORKMATE_SHIFT = 27 };
enum { HOVER_SOLID, HOVER_ERASER, HOVER_INK };
enum { DESKTOP_ONLY, BOTH, BAR_ONLY };
enum { FIELD = 160, VECTORS = 373 };
typedef struct { float index,x,y,size,alpha; } PetItem;
typedef struct {
    float x, y, fps, independent, walk, run, sleep, stretch;
    float left, right, hop, grip, tuck, dazed, keyboard, invited;
    float uniforms[VECTORS * 4];
    float item, itemX, itemY, itemSize, itemAlpha, side, scene, pastime;
    float crossing, entryU, entryV;
    PetItem extra;
    uint32_t lifeNote;
} PetFrame;
#ifdef MIKAN_LAB
typedef struct { float x,y,z,w; } LabPoint;
enum { LAB_POINTS = 71 };
const char *lab_label(int menu,int index);
int lab_sample(int action,int coat,int mood,int seed,int fixed,int slot,int frame,int pixels,
               PetFrame *out,LabPoint *points);
#endif
int pet_start(uint32_t seed);
int pet_exchange(int op, int value, double utc, const void *in, uint32_t bytes, void *out, uint32_t capacity);
void pet_stop(void);
float pet_config(float size, int coat, int flags, float nap, float energy);
int pet_needs_surface(void);
int pet_allowed(int scene, int pastime);
int pet_wants_keys(void);
const PetFrame *pet_preview(int demo, float elapsed, int pixels);
const PetFrame *pet_guest(int pixels);
int pet_cue(void);
void pet_event(int kind, int value, float x, float y);
// The returned frame stays valid until the next call into Swift.
const PetFrame *pet_frame(float dt, float x, float y, float width, float height,
                          float pixels, int demo, float age);
