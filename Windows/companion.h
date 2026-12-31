#pragma once
#include <windows.h>
#include "pet_host.h"
#include "codec.h"

static inline double wall_time(void) {
    FILETIME f;
    GetSystemTimeAsFileTime(&f);
    ULARGE_INTEGER raw;
    raw.LowPart=f.dwLowDateTime;
    raw.HighPart=f.dwHighDateTime;
    return (double)raw.QuadPart/10000000.-11644473600.;
}

static inline int exchange(int op, int value, const void *data, DWORD length) {
    return pet_exchange(op,value,wall_time(),data,length,NULL,0);
}

static inline int cat_change(int op, int value, WireCat *cat) {
    return pet_exchange(op,value,0,cat,sizeof(*cat),cat,sizeof(*cat));
}
static inline int cat_import_status(const char *s, DWORD n, WireCat *cat) {
    WireFields fields;
    int kind=codec_cat(s,n,cat,&fields);
    if(kind<0) return kind;
    if(kind==2) return pet_exchange(CAT_FIELDS,0,0,&fields,sizeof(fields),cat,sizeof(*cat));
    return kind==1 && cat_change(CAT_FORMAT,0,cat);
}
static inline int cat_import(const char *s, DWORD n, WireCat *cat) {
    return cat_import_status(s,n,cat)>0;
}
static inline BOOL cat_valid(WireCat *cat) {
    return cat_change(CAT_FORMAT,0,cat)!=0;
}
static inline BOOL rule_default(int index, WireRule *rule) {
    return pet_exchange(RULE_DEFAULT,index,0,NULL,0,rule,sizeof(*rule))!=0;
}
static inline BOOL script_read(const char *s,DWORD n, WireScript *script) {
    return codec_script(s,n,script) && exchange(SCRIPT_CHECK,0,script,sizeof(*script));
}
static inline int parse_note(const char *s,DWORD n,int op,WireNote *note,double utc) {
    if(!codec_note(s,n,op,note)) return 0;
    return pet_exchange(op,0,utc,note,sizeof(*note),note,sizeof(*note));
}
