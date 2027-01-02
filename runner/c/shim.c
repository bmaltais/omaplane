/* The runner's only C: one app instance in Wasmtime, behind fuel and memory limits. Every offset and length that
 * comes from the guest is checked against its memory before it is used. A trap ends the app: omaplane starts a
 * new process. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <wasm.h>
#include <wasmtime.h>

#define MEMORY_MOST (64 * 1024 * 1024)
#define FUEL 1000000000ull /* for each call */
#define IN_CAP (2304u * 1024u)   /* IN_MOST of src/main.blood */
#define OUT_CAP (400u * 1024u)
#define OUT_PAGE_CAP (3072u * 1024u) /* of an app that shows a page: its text is long */
#define STATE_MOST (64u * 1024u)
#define DATA_MOST (16u * 1024u * 1024u) /* a file's bytes, either way */
#define BAND (1u << 20) /* of a canvas, at a time */
#define CANVAS_FD 3

static wasmtime_module_t *module;
static wasmtime_context_t *ctx;
static wasmtime_instance_t instance;
static wasmtime_memory_t memory;
static uint32_t state_at, in_at, out_at, data_at, band_at; /* data_at: 0 until a file's bytes are given or asked */
static uint32_t out_cap;
static char *say;
static size_t say_n;

static int tell(const char *what, const char *detail, size_t n) {
    if (say && say_n) {
        memset(say, 0, say_n);
        snprintf(say, say_n - 1, "%s%.*s", what, (int)n, detail);
    }
    return 1;
}

static int failed(const char *what, wasmtime_error_t *error, wasm_trap_t *trap) {
    wasm_byte_vec_t m = {0, NULL};
    if (error) {
        wasmtime_error_message(error, &m);
    } else if (trap) {
        wasmtime_trap_code_t code = 255;
        static const char *names[] = {"stack overflow", "memory out of bounds", "misaligned", "table out of bounds",
            "null call", "bad signature", "integer overflow", "division by zero", "bad conversion",
            "the app's own trap (a failed check, or no memory)", "interrupted", "out of fuel"};
        if (wasmtime_trap_code(trap, &code) && code < sizeof names / sizeof *names)
            return tell(what, names[code], strlen(names[code]));
        wasm_trap_message(trap, &m);
    }
    return tell(what, m.data ? m.data : "", m.size);
}

static int find(const char *name, wasmtime_extern_t *out, uint8_t kind) {
    return wasmtime_instance_export_get(ctx, &instance, name, strlen(name), out) && out->kind == kind;
}

static int call(const char *name, const wasmtime_val_t *args, size_t nargs, wasmtime_val_t *result, size_t nresults) {
    wasmtime_extern_t f;
    if (!find(name, &f, WASMTIME_EXTERN_FUNC)) return tell("the app exports no function ", name, strlen(name));
    wasm_trap_t *trap = NULL;
    wasmtime_error_t *error = wasmtime_context_set_fuel(ctx, FUEL);
    if (!error) error = wasmtime_func_call(ctx, &f.of.func, args, nargs, result, nresults, &trap);
    if (error || trap) return failed("", error, trap);
    return 0;
}

static uint8_t *guest(uint32_t at, uint64_t n) {
    uint64_t size = wasmtime_memory_data_size(ctx, &memory);
    if ((uint64_t)at + n > size || at == 0) return NULL;
    return wasmtime_memory_data(ctx, &memory) + at;
}

static int alloc(uint32_t n, uint32_t *at) {
    wasmtime_val_t args[2] = {{.kind = WASMTIME_I32, .of.i32 = (int32_t)n}, {.kind = WASMTIME_I32, .of.i32 = 16}};
    wasmtime_val_t r;
    if (call("blood_alloc", args, 2, &r, 1)) return 1;
    *at = (uint32_t)r.of.i32;
    uint8_t *p = guest(*at, n);
    if (!p) return tell("the app gave no memory", "", 0);
    memset(p, 0, n);
    return 0;
}

int32_t eng_load(const uint8_t *wasm, size_t n, int32_t page, char *msg, size_t msg_n) {
    say = msg, say_n = msg_n;
    out_cap = page ? OUT_PAGE_CAP : OUT_CAP;
    wasm_config_t *config = wasm_config_new();
    wasmtime_config_consume_fuel_set(config, true);
    wasmtime_config_max_wasm_stack_set(config, 1u << 20);
    wasm_engine_t *engine = wasm_engine_new_with_config(config);
    wasmtime_error_t *error = wasmtime_module_new(engine, wasm, n, &module);
    if (error) return failed("not a WebAssembly program: ", error, NULL);
    wasm_importtype_vec_t imports;
    wasmtime_module_imports(module, &imports);
    if (imports.size) return tell("it asks for what no app is given", "", 0);
    wasmtime_store_t *store = wasmtime_store_new(engine, NULL, NULL);
    ctx = wasmtime_store_context(store);
    wasmtime_store_limiter(store, MEMORY_MOST, 10000, 1, 1, 1);
    error = wasmtime_context_set_fuel(ctx, FUEL);
    if (error) return failed("fuel: ", error, NULL);
    wasm_trap_t *trap = NULL;
    /* Nothing is linked: an app can reach nothing. */
    error = wasmtime_instance_new(ctx, module, NULL, 0, &instance, &trap);
    if (error || trap) return failed("cannot start the app: ", error, trap);
    wasmtime_extern_t m;
    if (!find("memory", &m, WASMTIME_EXTERN_MEMORY)) return tell("the app exports no memory", "", 0);
    memory = m.of.memory;
    wasmtime_val_t r;
    if (call("oa_state_size", NULL, 0, &r, 1)) return 1;
    uint32_t state = (uint32_t)r.of.i32;
    if (state > STATE_MOST) return tell("the app's state is too large", "", 0);
    return alloc(state ? state : 1, &state_at) || alloc(IN_CAP, &in_at) || alloc(out_cap, &out_at);
}

int32_t eng_call(int32_t first, const uint8_t *ev, size_t ev_n, uint8_t *out, size_t cap, uint64_t *len, char *msg, size_t msg_n) {
    say = msg, say_n = msg_n;
    uint8_t *in = ev_n <= IN_CAP ? guest(in_at, ev_n) : NULL;
    if (!in) return tell("the event is too long", "", 0);
    memcpy(in, ev, ev_n);
    uint32_t at[5] = {state_at, in_at, (uint32_t)ev_n, out_at, out_cap};
    wasmtime_val_t args[5], r;
    for (int i = 0; i < 5; i++) args[i] = (wasmtime_val_t){.kind = WASMTIME_I32, .of.i32 = (int32_t)at[i]};
    if (call(first ? "oa_start" : "oa_event", args, 5, &r, 1)) return 1;
    uint32_t n = (uint32_t)r.of.i32;
    uint8_t *from = n <= out_cap && n <= cap ? guest(out_at, n) : NULL;
    if (!from) return tell("the app's answer is too long", "", 0);
    memcpy(out, from, n);
    *len = n;
    return 0;
}

static int data_room(void) {
    return data_at ? 0 : alloc(DATA_MOST, &data_at);
}

/* A file's bytes, to `oa_data_in(state, bytes)`. */
int32_t eng_give(const uint8_t *data, size_t n, char *msg, size_t msg_n) {
    say = msg, say_n = msg_n;
    if (n > DATA_MOST) return tell("the file is too large", "", 0);
    if (data_room()) return 1;
    uint8_t *to = guest(data_at, n);
    if (!to) return tell("the app gave no memory", "", 0);
    if (n) memcpy(to, data, n);
    wasmtime_val_t args[3] = {{.kind = WASMTIME_I32, .of.i32 = (int32_t)state_at}, {.kind = WASMTIME_I32, .of.i32 = (int32_t)data_at}, {.kind = WASMTIME_I32, .of.i32 = (int32_t)n}};
    wasmtime_val_t r;
    return call("oa_data_in", args, 3, &r, 1);
}

/* The bytes of a file to be written: `oa_data_out(state, room)` says how many it put in the room. */
int32_t eng_take(uint8_t *out, size_t cap, uint64_t *len, char *msg, size_t msg_n) {
    say = msg, say_n = msg_n;
    if (data_room()) return 1;
    wasmtime_val_t args[3] = {{.kind = WASMTIME_I32, .of.i32 = (int32_t)state_at}, {.kind = WASMTIME_I32, .of.i32 = (int32_t)data_at}, {.kind = WASMTIME_I32, .of.i32 = (int32_t)DATA_MOST}};
    wasmtime_val_t r;
    if (call("oa_data_out", args, 3, &r, 1)) return 1;
    uint32_t n = (uint32_t)r.of.i32;
    uint8_t *from = n <= DATA_MOST && n <= cap ? guest(data_at, n) : NULL;
    if (!from) return tell("the app's file is too large", "", 0);
    if (n) memcpy(out, from, n);
    *len = n;
    return 0;
}

/* The caller has checked that the rectangle lies in a canvas `wide` pixels wide and no side is over 4096: a row
 * fits a band many times, and the last byte written lies within the file omaplane made. */
int32_t eng_paint(uint32_t x, uint32_t y, uint32_t w, uint32_t h, uint32_t wide, char *msg, size_t msg_n) {
    say = msg, say_n = msg_n;
    wasmtime_extern_t f;
    if (!find("oa_paint", &f, WASMTIME_EXTERN_FUNC)) return tell("it says it painted, but exports no oa_paint", "", 0);
    if (!band_at && alloc(BAND, &band_at)) return 1;
    size_t line = (size_t)w * 4;
    uint32_t rows = BAND / (uint32_t)line;
    for (uint32_t done = 0; done < h;) {
        uint32_t n = h - done < rows ? h - done : rows;
        /* oa_paint(state, x, y, w, h, out): `out` is Blood's slice, its place and length */
        uint32_t at[7] = {state_at, x, y + done, w, n, band_at, (uint32_t)(line * n)};
        wasmtime_val_t args[7];
        for (int i = 0; i < 7; i++) args[i] = (wasmtime_val_t){.kind = WASMTIME_I32, .of.i32 = (int32_t)at[i]};
        if (call("oa_paint", args, 7, NULL, 0)) return 1;
        /* asked again: the app's memory may have grown and moved */
        uint8_t *from = guest(band_at, line * n);
        if (!from) return tell("the app gave no memory", "", 0);
        for (uint32_t r = 0; r < n; r++) {
            off_t to = ((off_t)(y + done + r) * wide + x) * 4;
            if (pwrite(CANVAS_FD, from + r * line, line, to) != (ssize_t)line) return tell("there is no canvas to paint to", "", 0);
        }
        done += n;
    }
    return 0;
}
