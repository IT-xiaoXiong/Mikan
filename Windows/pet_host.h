#pragma once
#include <stdint.h>

enum { OUTLINE = 1, ROLL = 2, STUMBLE = 4, HABITS = 8, TYPING = 16 };
enum { PLACE, BUTTON_DOWN, BUTTON_UP, DRAG, WHEEL, KEY_BEAT, END_INPUT, INVITE, RECALL };
enum { FIELD = 160, VECTORS = 361 };
typedef struct {
    float x, y, fps, independent, walk, run, sleep, stretch;
    float left, right, hop, grip, tuck, dazed, keyboard, invited;
    float uniforms[VECTORS * 4];
} PetFrame;
int pet_start(uint32_t seed);
void pet_stop(void);
void pet_config(float size, int coat, int flags, float nap, float energy);
const PetFrame *pet_preview(int demo, float elapsed, int pixels);
int pet_cue(void);
void pet_event(int kind, int value, float x, float y);
// The returned frame stays valid until the next call into Swift.
const PetFrame *pet_frame(float dt, float x, float y, float width, float height,
                          float pixels, int demo, float age);
