/* A virtual pointer that stays for a whole check, one command a line on stdin: `to X Y`, `down`, `up`,
 * `wheel NOTCHES` (up positive), `finger DX DY` and `slide DX DY` (a finger's and a continuous source's lengths in px,
 * right and down positive), `lift` and `rest` (their ends), `sleep MS`. After tools/headless.sh's marker only, so that it can never move a real pointer. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <wayland-client.h>
#include "wlr-virtual-pointer-client-protocol.h"

static struct wl_seat *seat;
static struct zwlr_virtual_pointer_manager_v1 *manager;

static void global(void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t v) {
    (void)d, (void)v;
    if (!strcmp(iface, wl_seat_interface.name)) seat = wl_registry_bind(r, name, &wl_seat_interface, 1);
    else if (!strcmp(iface, zwlr_virtual_pointer_manager_v1_interface.name))
        manager = wl_registry_bind(r, name, &zwlr_virtual_pointer_manager_v1_interface, 1);
}
static void gone(void *d, struct wl_registry *r, uint32_t name) { (void)d, (void)r, (void)name; }
static const struct wl_registry_listener listener = {global, gone};

static uint32_t now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (uint32_t)(t.tv_sec * 1000 + t.tv_nsec / 1000000);
}

/* Both axes of one frame, of `source`: lengths, or with `stop` their ends. wlroots puts a source on the axis
 * named last, so it is said after each. */
static void scroll(struct zwlr_virtual_pointer_v1 *p, uint32_t source, double dx, double dy, int stop) {
    const double length[2] = {dy, dx};
    for (uint32_t axis = 0; axis < 2; axis++) {
        if (!stop && length[axis] == 0) continue;
        if (stop) zwlr_virtual_pointer_v1_axis_stop(p, now(), axis);
        else zwlr_virtual_pointer_v1_axis(p, now(), axis, (wl_fixed_t)(length[axis] * 256));
        zwlr_virtual_pointer_v1_axis_source(p, source);
    }
}

int main(void) {
    const char *mark = getenv("OMAPLANE_HEADLESS"), *run = getenv("XDG_RUNTIME_DIR");
    if (!mark || !*mark || !run || strcmp(mark, run)) {
        fprintf(stderr, "refusing: only inside tools/headless.sh\n");
        return 1;
    }
    struct wl_display *display = wl_display_connect(NULL);
    if (!display) return 1;
    wl_registry_add_listener(wl_display_get_registry(display), &listener, NULL);
    wl_display_roundtrip(display);
    if (!seat || !manager) return 1;
    struct zwlr_virtual_pointer_v1 *p = zwlr_virtual_pointer_manager_v1_create_virtual_pointer(manager, seat);
    wl_display_roundtrip(display);
    char line[128];
    while (fgets(line, sizeof line, stdin)) {
        int x, y, n;
        double dx, dy;
        if (sscanf(line, "to %d %d", &x, &y) == 2)
            zwlr_virtual_pointer_v1_motion_absolute(p, now(), x, y, 1920, 1080);
        else if (!strncmp(line, "down", 4))
            zwlr_virtual_pointer_v1_button(p, now(), 0x110, WL_POINTER_BUTTON_STATE_PRESSED);
        else if (!strncmp(line, "up", 2))
            zwlr_virtual_pointer_v1_button(p, now(), 0x110, WL_POINTER_BUTTON_STATE_RELEASED);
        else if (!strncmp(line, "rdown", 5))
            zwlr_virtual_pointer_v1_button(p, now(), 0x111, WL_POINTER_BUTTON_STATE_PRESSED);
        else if (!strncmp(line, "rup", 3))
            zwlr_virtual_pointer_v1_button(p, now(), 0x111, WL_POINTER_BUTTON_STATE_RELEASED);
        else if (!strncmp(line, "mdown", 5))
            zwlr_virtual_pointer_v1_button(p, now(), 0x112, WL_POINTER_BUTTON_STATE_PRESSED);
        else if (!strncmp(line, "mup", 3))
            zwlr_virtual_pointer_v1_button(p, now(), 0x112, WL_POINTER_BUTTON_STATE_RELEASED);
        else if (sscanf(line, "sweep %d %d %d", &x, &y, &n) == 3) {
            /* n motions rightwards, 4 ms apart, as a mouse sends them */
            for (int i = 1; i <= n; i++) {
                zwlr_virtual_pointer_v1_motion_absolute(p, now(), x + i, y, 1920, 1080);
                zwlr_virtual_pointer_v1_frame(p);
                wl_display_roundtrip(display);
                usleep(4000);
            }
            continue;
        }
        else if (sscanf(line, "wheel %d", &x) == 1)
            zwlr_virtual_pointer_v1_axis(p, now(), WL_POINTER_AXIS_VERTICAL_SCROLL, wl_fixed_from_int(-15 * x));
        else if (sscanf(line, "finger %lf %lf", &dx, &dy) == 2)
            scroll(p, WL_POINTER_AXIS_SOURCE_FINGER, dx, dy, 0);
        else if (sscanf(line, "slide %lf %lf", &dx, &dy) == 2)
            scroll(p, WL_POINTER_AXIS_SOURCE_CONTINUOUS, dx, dy, 0);
        else if (!strncmp(line, "lift", 4))
            scroll(p, WL_POINTER_AXIS_SOURCE_FINGER, 0, 0, 1);
        else if (!strncmp(line, "rest", 4))
            scroll(p, WL_POINTER_AXIS_SOURCE_CONTINUOUS, 0, 0, 1);
        else if (sscanf(line, "sleep %d", &x) == 1)
            usleep(x * 1000);
        else
            continue;
        zwlr_virtual_pointer_v1_frame(p);
        wl_display_roundtrip(display);
        usleep(50000);
    }
    return 0;
}
