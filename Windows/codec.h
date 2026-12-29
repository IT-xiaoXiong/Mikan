#pragma once
#include "Bridge/wire.h"

// All text strings below are length-delimited UTF-8. Only the caller talks
// to the clipboard, disk, WinSock, or the reactor.
int codec_cat(const char *data, uint32_t n, WireCat *cat, WireFields *fields);
int codec_share(const WireCat *cat, char *data, uint32_t capacity);
int codec_script(const char *data, uint32_t n, WireScript *script);
int codec_script_json(const WireScript *script,char *out,uint32_t capacity);
int codec_note(const char *data, uint32_t n, int op, WireNote *note);
int codec_response(const WireNote *note, char *data, uint32_t capacity);

// HTTP result is zero while incomplete, a WIRE operation on success,
// or a negative HTTP status. The native host supplies the exact body slice.
enum { HEALTH_ROUTE=100 };
int local_request(const char *bytes,uint32_t length,const char token[64],uint32_t *body);
int local_link(const char *bytes,uint32_t length,char *json,uint32_t *capacity);
int local_config(const uint16_t *path,int toml,uint16_t *text,uint32_t capacity);
