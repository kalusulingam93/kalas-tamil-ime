/* Kalas_Tamil (OT) engine - C ABI.
 *
 * All text is UTF-16, the native form on Windows, macOS and Android.
 * An engine belongs to one input context; do not share it between threads.
 * Every function accepts a NULL engine and then behaves as "not handled".
 */
#ifndef KALAS_TAMIL_CORE_H
#define KALAS_TAMIL_CORE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct KteEngine KteEngine;

#define KTE_COMMIT_CAP 64
#define KTE_PREEDIT_CAP 32

/* Apply in this order: insert `commit`, show `preedit` as composing text (an
 * empty preedit ends composition), then pass the key on if !consumed. */
typedef struct KteOutput {
    uint16_t commit[KTE_COMMIT_CAP];
    uint16_t preedit[KTE_PREEDIT_CAP];
    uint32_t commit_len;
    uint32_t preedit_len;
    uint32_t consumed;
} KteOutput;

/* Values for kte_set_context besides a Unicode code point. */
#define KTE_CONTEXT_UNKNOWN (-1)
#define KTE_CONTEXT_START 0

/* Create an engine from the layout JSON (UTF-8). Returns NULL on failure and
 * writes a NUL-terminated UTF-8 message to `error` if it is not NULL. */
KteEngine *kte_engine_new(const uint8_t *json, size_t json_len, char *error, size_t error_cap);
void kte_engine_free(KteEngine *engine);

void kte_process(KteEngine *engine, uint32_t ch, KteOutput *out);
void kte_backspace(KteEngine *engine, KteOutput *out);
void kte_flush(KteEngine *engine, KteOutput *out);
void kte_reset(KteEngine *engine);

/* Code point before the cursor, or one of the KTE_CONTEXT_ values. */
void kte_set_context(KteEngine *engine, int32_t code_point);

uint32_t kte_would_consume(const KteEngine *engine, uint32_t ch);
uint32_t kte_is_composing(const KteEngine *engine);
/* Composing text is only a prefix sign: erase it, never leave it behind. */
uint32_t kte_is_pending(const KteEngine *engine);

/* US QWERTY character for a set-1 scan code / evdev code, 0 if not mapped. */
uint32_t kte_physical_char(const KteEngine *engine, uint32_t scan, uint32_t shift, uint32_t caps);

/* Key cap text. Returns its UTF-16 length, 0 if the layout has no such key. */
size_t kte_legend(const KteEngine *engine, uint32_t ch, uint16_t *buffer, size_t cap);

#ifdef __cplusplus
}
#endif
#endif
