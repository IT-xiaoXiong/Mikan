#pragma once
#include <string.h>

// Only three decimal components are eligible, in the same form as the
// project's release tags. Network data never becomes a command or URL.
static inline int release_number(const char **s) {
    const char *p=*s;
    if (*p<'0' || *p>'9') return -1;
    int n=0;
    do {
        n=n*10+(*p++-'0');
        if (n>65535) return -1;
    } while (*p>='0' && *p<='9');
    *s=p;
    return n;
}
// Both release services expose tag_name and assets[].name. Only consider
// those fields at their actual depth. Release notes can mention any file.
typedef struct {
    const char *tag, *file;
    int assets, found;
} ReleaseInfo;
enum ReleaseScope { RELEASE_ROOT, RELEASE_ASSETS, RELEASE_FILE, RELEASE_SKIP };

static inline const char *release_space(const char *p) {
    return p+strspn(p," \t\r\n");
}
static inline const char *release_string(const char *p) {
    if (*p++!='"') return NULL;
    while (*p!='"') {
        if ((unsigned char)*p<32) return NULL;
        if (*p++!='\\') continue;
        if (!*p) return NULL;
        if (*p=='u') {
            p++;
            if (strspn(p,"0123456789abcdefABCDEF")<4) return NULL;
            p+=4;
        } else if (!strchr("\"\\/bfnrt",*p++)) return NULL;
    }
    return p+1;
}
static inline int release_equal(const char *start, const char *end, const char *word) {
    size_t n=strlen(word);
    return (size_t)(end-start)==n+2 && !memcmp(start+1,word,n);
}
static const char *release_read(const char *p, ReleaseInfo *r, enum ReleaseScope scope, int depth) {
    if (depth>24) return NULL;
    if (scope==RELEASE_ASSETS && *p!='[') return NULL;
    if ((scope==RELEASE_ROOT || scope==RELEASE_FILE) && *p!='{') return NULL;
    if (*p=='"') return release_string(p);
    if (*p!='[' && *p!='{') {
        if (!strncmp(p,"null",4) || !strncmp(p,"true",4)) return p+4;
        if (!strncmp(p,"false",5)) return p+5;
        if (*p=='-') p++;
        if (*p<'0' || *p>'9') return NULL;
        p+=*p=='0' ? 1 : strspn(p,"0123456789");
        if (*p=='.') {
            p++;
            if (*p<'0' || *p>'9') return NULL;
            p+=strspn(p,"0123456789");
        }
        if (*p=='e' || *p=='E') {
            p++;
            if (*p=='+' || *p=='-') p++;
            if (*p<'0' || *p>'9') return NULL;
            p+=strspn(p,"0123456789");
        }
        return p;
    }
    char end=(*p=='[' ? ']' : '}');
    p=release_space(p+1);
    if (*p==end) return p+1;
    for (;;) {
        enum ReleaseScope next=scope==RELEASE_ASSETS ? RELEASE_FILE : RELEASE_SKIP;
        if (end=='}') {
            const char *key=p, *after=release_string(p);
            if (!after) return NULL;
            p=release_space(after);
            if (*p!=':') return NULL;
            p=release_space(p+1);
            if (scope==RELEASE_ROOT) {
                if (release_equal(key,after,"tag_name")) {
                    if (r->tag || *p!='"') return NULL;
                    r->tag=p+1;
                } else if (release_equal(key,after,"assets")) {
                    if (r->assets++) return NULL;
                    next=RELEASE_ASSETS;
                } else if (release_equal(key,after,"draft") || release_equal(key,after,"prerelease")) {
                    if (strncmp(p,"false",5)) return NULL;
                }
            } else if (scope==RELEASE_FILE && release_equal(key,after,"name")) {
                const char *nameEnd=release_string(p);
                if (!nameEnd) return NULL;
                if (release_equal(p,nameEnd,r->file)) r->found=1;
            }
        }
        p=release_read(p,r,next,depth+1);
        if (!p) return NULL;
        p=release_space(p);
        if (*p==end) return p+1;
        if (*p!=',') return NULL;
        p=release_space(p+1);
    }
}
static inline int release_compare(const char *json, const char *local, const char *file) {
    ReleaseInfo r={.file=file};
    const char *end=release_read(release_space(json),&r,RELEASE_ROOT,0);
    if (!end || *release_space(end) || !r.tag || !r.found) return -1;
    const char *p=r.tag;
    if (*p++!='v') return -1;
    int order=0;
    for (int i=0;i<3;i++) {
        int remote=release_number(&p), installed=release_number(&local);
        if (remote<0 || installed<0) return -1;
        if (!order) order=remote>installed ? 1 : remote<installed ? -1 : 0;
        if (i<2 && (*p++!='.' || *local++!='.')) return -1;
    }
    if (*p!='"' || *local) return -1;
    return order>0;
}

// Prefer the matching setup wizard. Older releases have only portable archives.
// This controls a label. The only clickable targets are the two fixed release pages.
static inline int release_windows(const char *json, const char *local, const char *setup, const char *portable) {
    int result=release_compare(json,local,setup);
    return result<0 ? release_compare(json,local,portable) : result*2;
}
