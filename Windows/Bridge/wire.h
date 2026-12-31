#pragma once
#include <stdint.h>

// Fixed-width data shared by the native host and the Swift reactor. No
// OS pointers, handles, clipboard access or filesystem paths cross the ABI.
enum { CAT_LIMIT=24, WIRE_FIELD_COUNT=64, CHIN_DIFFERS=256, PERSONALITY_BASE=100, PHOTO_SIDE=72, CARD_BODY=2048, MAX_STEPS=16, WIRE_BYTES=65536 };
enum {
    CAT_USE=1, CAT_DRAFT, CAT_PRESET, CAT_PHOTO, CAT_FORMAT, CAT_FIELDS,
    RULES_START, RULES_ADD, RULES_APPLY, RULE_DEMO, RULE_DEFAULT,
    NOTE_PUSH, NOTE_STATE, NOTE_SCRIPT, NOTE_DISMISS, NOTE_RESPOND, NOTE_SYNC,
    NOTE_VIEW, NOTE_RESUME, SCRIPT_CHECK, CLOCK_TEST, SCRIPT_PREVIEW, NOTE_LAYOUT,
    RULE_RESTORE, NOTE_TEAM, VISIT_START, VISIT_END, VISIT_ACTIVE
};
typedef struct {
    uint32_t colors[4]; // fur, marking, accent, eyes (0xRRGGBB)
    int32_t pattern, hat, neck, flags; // socks 0, long hair 1, tail 2-3, folded 4, short 5, slim 6 / chubby 7, chin differs from socks 8
    float traits[5];
    uint16_t name[64];
    uint32_t eye2; // 0 = 同色，0x01RRGGBB = 自定义右眼
    uint32_t localID; // 本地档案编号，0 仅用于未保存的草稿，不进入分享码
} WireCat;
typedef struct { int32_t nature, tail; WireCat cat; } WireVisit;
typedef struct { uint16_t key[32], value[128]; } WireField;
typedef struct { WireField pair[WIRE_FIELD_COUNT]; } WireFields;
typedef struct { WireCat cat; uint32_t argb[PHOTO_SIDE*PHOTO_SIDE]; } WirePhoto;
typedef struct {
    int32_t op;
    float duration;
    uint16_t arg[512];
} WireStep;
typedef struct { int32_t count; WireStep steps[MAX_STEPS]; } WireScript;
typedef struct {
    int32_t id, enabled, cycle, interval, fromHour, toHour, days, timeCount;
    uint16_t times[1440];
    int32_t action, sticky, retry;
    uint16_t title[128], body[512];
    WireScript script;
} WireRule;
typedef struct {
    // 0/1/2 placement = default, follow, pinned. Explicit TTL is seconds.
    int32_t action, state, sticky, urgent, ttl, retry, snooze, placement;
    uint16_t id[256], source[196], title[256], body[CARD_BODY], callback[2048];
    uint16_t taskID[65];
    int32_t heartbeat;
} WireNote;
enum { JOBS_PER_PAGE=6 };
typedef struct { int32_t state; uint16_t label[196]; } WireJob;
typedef struct { int32_t total, page; WireJob jobs[JOBS_PER_PAGE]; } WireTeam;
typedef struct {
    float x, y, size, width, height, left, bottom, right, top, tip;
    int32_t onTop, pinned, direction;
    float catLeft, catBottom, catRight, catTop; // 悬停锁定与气泡定位共用同一帧净空
} WireBubble;
typedef struct {
    WireNote note;
    int32_t kind, pending, revision;
} WireCard;
#ifdef __wasm__
__attribute__((import_module("mikan"),import_name("calendar")))
double mikan_calendar(double utc, int32_t hour, int32_t minute, int32_t weekday);
#endif
