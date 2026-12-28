#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>
#include <xkbcommon/xkbcommon.h>
#include "gen/xdg-shell-client-protocol.h"
#include "window.h"

#define QUEUE 256

typedef struct {
    struct wl_display *display;
    struct wl_compositor *compositor;
    struct wl_surface *surface;
    struct xdg_wm_base *base;
    struct wl_seat *seat;
    struct wl_pointer *pointer;
    struct wl_keyboard *keyboard;
    struct xkb_context *xkb;
    struct xkb_keymap *keymap;
    struct xkb_state *state;
    uint32_t w, h, configured;
    float x, y;
    OmpEvent queue[QUEUE];
    uint32_t head, tail;
} Win;

static void push(Win *w, uint32_t kind, uint32_t key, float x, float y) {
    OmpEvent e = {kind, key, x, y};
    /* motions in a row are one */
    if (kind == OMP_MOTION && w->tail != w->head && w->queue[(w->tail - 1) % QUEUE].kind == OMP_MOTION) {
        w->queue[(w->tail - 1) % QUEUE] = e;
        return;
    }
    if (w->tail - w->head < QUEUE) w->queue[w->tail++ % QUEUE] = e;
}

static void p_enter(void *d, struct wl_pointer *p, uint32_t serial, struct wl_surface *s, wl_fixed_t x, wl_fixed_t y) {
    Win *w = d;
    (void)p, (void)serial, (void)s;
    w->x = wl_fixed_to_double(x), w->y = wl_fixed_to_double(y);
    push(w, OMP_MOTION, 0, w->x, w->y);
}
static void p_leave(void *d, struct wl_pointer *p, uint32_t serial, struct wl_surface *s) {
    (void)p, (void)serial, (void)s;
    push(d, OMP_LEAVE, 0, 0, 0);
}
static void p_motion(void *d, struct wl_pointer *p, uint32_t t, wl_fixed_t x, wl_fixed_t y) {
    Win *w = d;
    (void)p, (void)t;
    w->x = wl_fixed_to_double(x), w->y = wl_fixed_to_double(y);
    push(w, OMP_MOTION, 0, w->x, w->y);
}
static void p_button(void *d, struct wl_pointer *p, uint32_t serial, uint32_t t, uint32_t button, uint32_t state) {
    Win *w = d;
    (void)p, (void)serial, (void)t;
    if (button == 0x110) push(w, state ? OMP_DOWN : OMP_UP, 0, w->x, w->y);
}
static void p_axis(void *d, struct wl_pointer *p, uint32_t t, uint32_t a, wl_fixed_t v) {
    (void)d, (void)p, (void)t, (void)a, (void)v;
}
static const struct wl_pointer_listener pointer_listener = {
    .enter = p_enter, .leave = p_leave, .motion = p_motion, .button = p_button, .axis = p_axis,
};

static void k_keymap(void *d, struct wl_keyboard *k, uint32_t format, int32_t fd, uint32_t size) {
    Win *w = d;
    (void)k;
    char *map = format == WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1 ? mmap(NULL, size, PROT_READ, MAP_PRIVATE, fd, 0) : MAP_FAILED;
    close(fd);
    if (map == MAP_FAILED) return;
    if (w->state) xkb_state_unref(w->state), xkb_keymap_unref(w->keymap), w->state = NULL;
    w->keymap = xkb_keymap_new_from_string(w->xkb, map, XKB_KEYMAP_FORMAT_TEXT_V1, XKB_KEYMAP_COMPILE_NO_FLAGS);
    munmap(map, size);
    if (w->keymap) w->state = xkb_state_new(w->keymap);
}
static void k_enter(void *d, struct wl_keyboard *k, uint32_t s, struct wl_surface *f, struct wl_array *keys) {
    (void)d, (void)k, (void)s, (void)f, (void)keys;
}
static void k_leave(void *d, struct wl_keyboard *k, uint32_t s, struct wl_surface *f) { (void)d, (void)k, (void)s, (void)f; }
static void k_key(void *d, struct wl_keyboard *k, uint32_t serial, uint32_t t, uint32_t key, uint32_t state) {
    Win *w = d;
    (void)k, (void)serial, (void)t;
    if (state && w->state) push(w, OMP_KEY, xkb_state_key_get_utf32(w->state, key + 8), w->x, w->y);
}
static void k_mods(void *d, struct wl_keyboard *k, uint32_t s, uint32_t a, uint32_t b, uint32_t c, uint32_t g) {
    Win *w = d;
    (void)k, (void)s;
    if (w->state) xkb_state_update_mask(w->state, a, b, c, 0, 0, g);
}
static const struct wl_keyboard_listener keyboard_listener = {
    .keymap = k_keymap, .enter = k_enter, .leave = k_leave, .key = k_key, .modifiers = k_mods,
};

static void s_caps(void *d, struct wl_seat *seat, uint32_t caps) {
    Win *w = d;
    if ((caps & WL_SEAT_CAPABILITY_POINTER) && !w->pointer) {
        w->pointer = wl_seat_get_pointer(seat);
        wl_pointer_add_listener(w->pointer, &pointer_listener, w);
    } else if (!(caps & WL_SEAT_CAPABILITY_POINTER) && w->pointer) {
        wl_pointer_destroy(w->pointer), w->pointer = NULL;
    }
    if ((caps & WL_SEAT_CAPABILITY_KEYBOARD) && !w->keyboard) {
        w->keyboard = wl_seat_get_keyboard(seat);
        wl_keyboard_add_listener(w->keyboard, &keyboard_listener, w);
    } else if (!(caps & WL_SEAT_CAPABILITY_KEYBOARD) && w->keyboard) {
        wl_keyboard_destroy(w->keyboard), w->keyboard = NULL;
    }
}
static const struct wl_seat_listener seat_listener = {.capabilities = s_caps};

static void base_ping(void *d, struct xdg_wm_base *b, uint32_t serial) { (void)d, xdg_wm_base_pong(b, serial); }
static const struct xdg_wm_base_listener base_listener = {base_ping};

static void global(void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t version) {
    Win *w = d;
    (void)version;
    if (!strcmp(iface, wl_compositor_interface.name)) {
        w->compositor = wl_registry_bind(r, name, &wl_compositor_interface, 4);
    } else if (!strcmp(iface, xdg_wm_base_interface.name)) {
        w->base = wl_registry_bind(r, name, &xdg_wm_base_interface, 1);
        xdg_wm_base_add_listener(w->base, &base_listener, w);
    } else if (!strcmp(iface, wl_seat_interface.name) && !w->seat) {
        w->seat = wl_registry_bind(r, name, &wl_seat_interface, 1);
        wl_seat_add_listener(w->seat, &seat_listener, w);
    }
}
static void global_gone(void *d, struct wl_registry *r, uint32_t name) { (void)d, (void)r, (void)name; }
static const struct wl_registry_listener registry_listener = {global, global_gone};

static void surface_configure(void *d, struct xdg_surface *s, uint32_t serial) {
    Win *w = d;
    xdg_surface_ack_configure(s, serial);
    w->configured = 1;
    push(w, OMP_SIZE, 0, w->w, w->h);
}
static const struct xdg_surface_listener surface_listener = {surface_configure};
static void top_configure(void *d, struct xdg_toplevel *t, int32_t width, int32_t height, struct wl_array *states) {
    Win *w = d;
    (void)t, (void)states;
    if (width > 0 && height > 0) w->w = width, w->h = height;
}
static void top_close(void *d, struct xdg_toplevel *t) { (void)t, push(d, OMP_CLOSE, 0, 0, 0); }
static const struct xdg_toplevel_listener top_listener = {.configure = top_configure, .close = top_close};

uint64_t omp_win_open(uint32_t width, uint32_t height) {
    Win *w = calloc(1, sizeof *w);
    w->w = width, w->h = height;
    w->xkb = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
    w->display = wl_display_connect(NULL);
    if (!w->display) return 0;
    struct wl_registry *r = wl_display_get_registry(w->display);
    wl_registry_add_listener(r, &registry_listener, w);
    wl_display_roundtrip(w->display);
    if (!w->compositor || !w->base) return 0;
    w->surface = wl_compositor_create_surface(w->compositor);
    struct xdg_surface *s = xdg_wm_base_get_xdg_surface(w->base, w->surface);
    xdg_surface_add_listener(s, &surface_listener, w);
    struct xdg_toplevel *t = xdg_surface_get_toplevel(s);
    xdg_toplevel_add_listener(t, &top_listener, w);
    xdg_toplevel_set_title(t, "desk (blood)");
    xdg_toplevel_set_app_id(t, "desk-blood");
    xdg_toplevel_set_fullscreen(t, NULL);
    wl_surface_commit(w->surface);
    while (!w->configured)
        if (wl_display_dispatch(w->display) < 0) return 0;
    return (uint64_t)(uintptr_t)w;
}

#define W(h) ((Win *)(uintptr_t)(h))
uint64_t omp_win_display(uint64_t h) { return (uint64_t)(uintptr_t)W(h)->display; }
uint64_t omp_win_surface(uint64_t h) { return (uint64_t)(uintptr_t)W(h)->surface; }

void omp_win_next(uint64_t h, OmpEvent *ev) {
    Win *w = W(h);
    while (w->head == w->tail) {
        if (wl_display_dispatch(w->display) < 0) {
            *ev = (OmpEvent){OMP_CLOSE, 0, 0, 0};
            return;
        }
    }
    *ev = w->queue[w->head++ % QUEUE];
}

static void frame_done(void *d, struct wl_callback *cb, uint32_t t) {
    (void)t;
    wl_callback_destroy(cb);
    push(d, OMP_FRAME, 0, 0, 0);
}
static const struct wl_callback_listener frame_listener = {frame_done};
void omp_win_frame(uint64_t h) {
    Win *w = W(h);
    wl_callback_add_listener(wl_surface_frame(w->surface), &frame_listener, w);
}
