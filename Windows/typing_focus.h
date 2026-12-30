#pragma once
#include <windows.h>

// This worker receives a process ID and returns a decision, never a key.
typedef enum { FIELD_UNKNOWN, FIELD_ORDINARY, FIELD_PASSWORD, FIELD_OTHER } FieldKind;
unsigned focus_request(DWORD owner);
BOOL focus_reply(unsigned ticket, FieldKind *kind);
void focus_stop(void);
