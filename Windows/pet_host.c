// AOT-compiled Swift reactor. No filesystem, argv or environment is exposed.
#include "pet_host.h"
#include "pet.h"
#include <windows.h>
#include <bcrypt.h>
#include <string.h>

static w2c_pet core;
typedef struct w2c_wasi__snapshot__preview1 { w2c_pet *core; } Host;
static Host host = { &core };
static struct w2c_mikan { int unused; } wall;

static void *region(uint32_t address, uint32_t n) {
    wasm_rt_memory_t *mem = w2c_pet_memory(&core);
    if ((uint64_t)address + n > mem->size) wasm_rt_trap(WASM_RT_TRAP_OOB);
    return mem->data + address;
}

_Static_assert(sizeof(WirePhoto)<=WIRE_BYTES && sizeof(WireRule)<=WIRE_BYTES &&
               sizeof(WireTeam)<=WIRE_BYTES && sizeof(WireCard)<=WIRE_BYTES && sizeof(WireFields)<=WIRE_BYTES, "Bridge exceeds scratch memory");
int pet_exchange(int op, int value, double utc, const void *in, uint32_t bytes, void *out, uint32_t capacity) {
    if(bytes>WIRE_BYTES || capacity>WIRE_BYTES || (bytes && !in) || (capacity && !out)) return 0;
    u32 address=w2c_pet_pet_buffer(&core);
    if(bytes) memcpy(region(address,bytes),in,bytes);
    int result=w2c_pet_pet_exchange(&core,op,value,utc);
    if(result && capacity && (op!=NOTE_VIEW || value!=result))
        memcpy(out,region(address,capacity),capacity);
    return result;
}

int pet_start(uint32_t seed) {
    wasm2c_pet_instantiate(&core,&wall,&host);
    w2c_pet_0x5Finitialize(&core);
    return w2c_pet_pet_init(&core, seed) == sizeof(((PetFrame*)0)->uniforms);
}
void pet_stop(void) { wasm2c_pet_free(&core); }
float pet_config(float size, int coat, int flags, float nap, float energy) {
    return w2c_pet_pet_config(&core, size, coat, flags, nap, energy);
}
int pet_wants_keys(void) { return w2c_pet_pet_wants_keys(&core); }
int pet_allowed(int scene, int pastime) { return w2c_pet_pet_allowed(&core,scene,pastime); }
int pet_needs_surface(void) { return w2c_pet_pet_needs_surface(&core); }
void pet_event(int kind, int value, float x, float y) {
    w2c_pet_pet_event(&core, kind, value, x, y);
}
const PetFrame *pet_frame(float dt, float x, float y, float w, float h,
                          float pixels, int demo, float age) {
    u32 addr = w2c_pet_pet_frame(&core, dt, x, y, w, h, pixels, FIELD, demo, age);
    return region(addr, sizeof(PetFrame));
}

const PetFrame *pet_guest(int pixels) {
    u32 addr = w2c_pet_pet_guest(&core, pixels, FIELD);
    return addr ? region(addr,sizeof(PetFrame)) : NULL;
}

// Minimal WASI preview1 imports pulled in by the Swift standard library.
#define wasi(symbol) w2c_wasi__snapshot__preview1_##symbol
u32 wasi(random_get)(Host *h, u32 dst, u32 size) {
    return BCryptGenRandom(NULL, region(dst, size), size, BCRYPT_USE_SYSTEM_PREFERRED_RNG) == 0 ? 0 : 29;
}
void wasi(proc_exit)(Host *h, u32 code) { ExitProcess(code); }
u32 wasi(args_sizes_get)(Host *h, u32 count, u32 size) {
    memset(region(count, 4), 0, 4);
    memset(region(size, 4), 0, 4);
    return 0;
}
u32 wasi(environ_sizes_get)(Host *h, u32 count, u32 size) { return wasi(args_sizes_get)(h, count, size); }
u32 wasi(environ_get)(Host *h, u32 a, u32 b) { return 0; }
u32 wasi(args_get)(Host *h, u32 a, u32 b) { return 0; }

enum { WASI_BADF = 8 };
u32 wasi(fd_close)(Host *h, u32 fd) { return WASI_BADF; }
u32 wasi(fd_fdstat_get)(Host *h, u32 fd, u32 dst) { return WASI_BADF; }
u32 wasi(fd_prestat_get)(Host *h, u32 fd, u32 dst) { return WASI_BADF; }
u32 wasi(fd_prestat_dir_name)(Host *h, u32 fd, u32 dst, u32 n) { return WASI_BADF; }
u32 wasi(fd_seek)(Host *h, u32 fd, u64 off, u32 whence, u32 pos) { return WASI_BADF; }
u32 wasi(fd_read)(Host *h, u32 fd, u32 vec, u32 n, u32 dst) { return WASI_BADF; }
u32 wasi(fd_write)(Host *h, u32 fd, u32 vec, u32 n, u32 dst) { return WASI_BADF; }
u32 wasi(path_open)(Host *h, u32 fd, u32 a, u32 b, u32 c, u32 d, u64 e, u64 f, u32 g, u32 dst) {
    return WASI_BADF;
}

const PetFrame *pet_preview(int demo, float elapsed, int pixels) {
    u32 addr = w2c_pet_pet_preview(&core, demo, elapsed, pixels);
    return region(addr, sizeof(PetFrame));
}
int pet_cue(void) { return w2c_pet_pet_cue(&core); }

#ifdef MIKAN_LAB
const char *lab_label(int menu,int index) {
    u32 address=w2c_pet_pet_lab_name(&core,menu,index);
    const char *text=address ? region(address,128) : NULL;
    return text && memchr(text,0,128) ? text : NULL;
}
int lab_sample(int action,int coat,int mood,int seed,int fixed,int slot,int frame,int pixels,
               PetFrame *out,LabPoint *points) {
    u32 address=w2c_pet_pet_lab(&core,action,coat,mood,seed,fixed,slot,frame,pixels);
    if(!address) return 0;
    unsigned char *block=region(address,sizeof(out->uniforms)+(LAB_POINTS+2)*sizeof(LabPoint));
    memset(out,0,sizeof(*out));
    memcpy(out->uniforms,block,sizeof(out->uniforms));
    memcpy(points,block+sizeof(out->uniforms),LAB_POINTS*sizeof(LabPoint));
    LabPoint prop[2];
    memcpy(prop,block+sizeof(out->uniforms)+LAB_POINTS*sizeof(LabPoint),sizeof prop);
    out->item=prop[0].x;
    out->itemX=prop[0].y;
    out->itemY=prop[0].z;
    out->itemSize=prop[0].w;
    out->itemAlpha=prop[1].x;
    return 1;
}
#endif
