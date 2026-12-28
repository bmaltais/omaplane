// Test probe for a headless sway: captures what sway composites and injects pointer and keyboard.
// Usage: probe CMD ARGS... [CMD ARGS...]
#include <wayland-client.h>
#include <xkbcommon/xkbcommon.h>

#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <poll.h>
#include <set>
#include <string>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>
#include <vector>

extern "C" {
#include "virtual-keyboard-unstable-v1.h"
#include "wlr-screencopy-unstable-v1.h"
#include "wlr-virtual-pointer-unstable-v1.h"
}

static wl_display *dpy;
static wl_shm *shm;
static wl_seat *seat;
static wl_output *output;
static zwlr_screencopy_manager_v1 *screencopy;
static zwlr_virtual_pointer_manager_v1 *vpm;
static zwp_virtual_keyboard_manager_v1 *vkm;
static zwlr_virtual_pointer_v1 *vp;
static zwp_virtual_keyboard_v1 *vk;
static bool listGlobals;

static void global(void *, wl_registry *r, uint32_t name, const char *iface, uint32_t ver)
{
    const std::string i = iface;
    if (listGlobals) printf("%s %u\n", iface, ver);
    if (i == "wl_shm") shm = (wl_shm *)wl_registry_bind(r, name, &wl_shm_interface, 1);
    else if (i == "wl_seat") seat = (wl_seat *)wl_registry_bind(r, name, &wl_seat_interface, 5);
    else if (i == "wl_output" && !output) output = (wl_output *)wl_registry_bind(r, name, &wl_output_interface, 1);
    else if (i == "zwlr_screencopy_manager_v1")
        screencopy = (zwlr_screencopy_manager_v1 *)wl_registry_bind(r, name, &zwlr_screencopy_manager_v1_interface, 3);
    else if (i == "zwlr_virtual_pointer_manager_v1")
        vpm = (zwlr_virtual_pointer_manager_v1 *)wl_registry_bind(r, name, &zwlr_virtual_pointer_manager_v1_interface, 2);
    else if (i == "zwp_virtual_keyboard_manager_v1")
        vkm = (zwp_virtual_keyboard_manager_v1 *)wl_registry_bind(r, name, &zwp_virtual_keyboard_manager_v1_interface, 1);
}
static void globalRemove(void *, wl_registry *, uint32_t) {}
static const wl_registry_listener regListener = {global, globalRemove};

static double now()
{
    timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec + t.tv_nsec * 1e-9;
}
static uint32_t ms() { return (uint32_t)(now() * 1000); }

// ---- capture ----
struct Frame {
    wl_buffer *buf = nullptr;
    uint8_t *data = nullptr;
    int w = 0, h = 0, stride = 0;
    uint32_t format = 0;
    int bpp = 4;
    bool rgbOrder = false; // first byte is red
    bool yInvert = false, done = false, failed = false, bufferDone = false;
    double stamp = 0;
} F;

static void onBuffer(void *, zwlr_screencopy_frame_v1 *, uint32_t format, uint32_t w, uint32_t h, uint32_t stride)
{
    if (F.buf && (int)w == F.w && (int)h == F.h) return;
    F.format = format; F.w = w; F.h = h; F.stride = stride;
    F.bpp = stride / w;
    F.rgbOrder = format == WL_SHM_FORMAT_XBGR8888 || format == WL_SHM_FORMAT_ABGR8888 || format == WL_SHM_FORMAT_BGR888;
    fprintf(stderr, "capture %ux%u format=0x%08x bpp=%d\n", w, h, format, F.bpp);
    const int size = stride * h;
    int fd = memfd_create("probe", 0);
    if (ftruncate(fd, size)) exit(1);
    F.data = (uint8_t *)mmap(nullptr, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    wl_shm_pool *pool = wl_shm_create_pool(shm, fd, size);
    F.buf = wl_shm_pool_create_buffer(pool, 0, w, h, stride, format);
    wl_shm_pool_destroy(pool);
    close(fd);
}
static void onFlags(void *, zwlr_screencopy_frame_v1 *, uint32_t flags) { F.yInvert = flags & 1; }
static void onReady(void *, zwlr_screencopy_frame_v1 *, uint32_t hi, uint32_t lo, uint32_t ns)
{
    F.stamp = ((uint64_t)hi << 32 | lo) + ns * 1e-9;
    F.done = true;
}
static long failures;
static void onFailed(void *, zwlr_screencopy_frame_v1 *) { F.failed = true; failures++; }
static void onDamage(void *, zwlr_screencopy_frame_v1 *, uint32_t, uint32_t, uint32_t, uint32_t) {}
static void onDmabuf(void *, zwlr_screencopy_frame_v1 *, uint32_t, uint32_t, uint32_t) {}
static void onBufferDone(void *, zwlr_screencopy_frame_v1 *) { F.bufferDone = true; }
static const zwlr_screencopy_frame_v1_listener frameListener = {onBuffer, onFlags, onReady, onFailed,
                                                                onDamage, onDmabuf, onBufferDone};

// Dispatch with a deadline; returns false on timeout.
static bool dispatchUntil(double deadline)
{
    while (wl_display_prepare_read(dpy)) wl_display_dispatch_pending(dpy);
    wl_display_flush(dpy);
    pollfd p{wl_display_get_fd(dpy), POLLIN, 0};
    const int left = (int)((deadline - now()) * 1000);
    if (left <= 0 || poll(&p, 1, left) <= 0) { wl_display_cancel_read(dpy); return left > 0; }
    wl_display_read_events(dpy);
    wl_display_dispatch_pending(dpy);
    return true;
}

static zwlr_screencopy_frame_v1 *pending;
// withDamage: wait for the next frame in which something changed. Returns false if none before the deadline.
static bool capture(bool withDamage, double deadline)
{
    if (!pending) {
        F.done = F.failed = F.bufferDone = false;
        pending = zwlr_screencopy_manager_v1_capture_output(screencopy, 0, output);
        zwlr_screencopy_frame_v1_add_listener(pending, &frameListener, nullptr);
        while (!F.bufferDone && !F.failed)
            if (wl_display_dispatch(dpy) < 0) exit(1);
        if (withDamage) zwlr_screencopy_frame_v1_copy_with_damage(pending, F.buf);
        else zwlr_screencopy_frame_v1_copy(pending, F.buf);
    }
    while (!F.done && !F.failed)
        if (!dispatchUntil(deadline)) return false; // stays pending
    zwlr_screencopy_frame_v1_destroy(pending);
    pending = nullptr;
    return F.done;
}
static void dropPending()
{
    if (pending) zwlr_screencopy_frame_v1_destroy(pending);
    pending = nullptr;
}

static const uint8_t *raw(int x, int y)
{
    if (F.yInvert) y = F.h - 1 - y;
    return F.data + (size_t)y * F.stride + x * F.bpp;
}
struct Rgb { uint8_t r, g, b; };
static Rgb px(int x, int y)
{
    const uint8_t *p = raw(x, y);
    return F.rgbOrder ? Rgb{p[0], p[1], p[2]} : Rgb{p[2], p[1], p[0]};
}

static void savePpm(const std::string &file)
{
    FILE *f = fopen(file.c_str(), "wb");
    if (!f) { perror(file.c_str()); exit(1); }
    fprintf(f, "P6\n%d %d\n255\n", F.w, F.h);
    std::vector<uint8_t> row(F.w * 3);
    for (int y = 0; y < F.h; y++) {
        for (int x = 0; x < F.w; x++) {
            const Rgb p = px(x, y);
            row[x * 3] = p.r; row[x * 3 + 1] = p.g; row[x * 3 + 2] = p.b;
        }
        fwrite(row.data(), 1, row.size(), f);
    }
    fclose(f);
}

// ---- frame counter markers: a magenta square, then 16 bits and their complements ----
static bool magenta(int x, int y)
{
    const Rgb p = px(x, y);
    return p.r > 180 && p.g < 80 && p.b > 180;
}
struct Marker { int x, y; int value; }; // value < 0: cells unreadable or half drawn
static std::vector<Marker> markers()
{
    std::vector<Marker> out;
    std::vector<std::pair<int, int>> seen;
    for (int y = 0; y < F.h; y += 5)
        for (int x = 0; x < F.w; x += 5) {
            if (!magenta(x, y)) continue;
            int l = x, t = y;
            while (l > 0 && magenta(l - 1, y)) l--;
            while (t > 0 && magenta(l, t - 1)) t--;
            if (std::find(seen.begin(), seen.end(), std::make_pair(l, t)) != seen.end()) continue;
            seen.push_back({l, t});
            int w = 0, h = 0;
            while (l + w < F.w && magenta(l + w, t)) w++;
            while (t + h < F.h && magenta(l, t + h)) h++;
            if (w < 6 || h < 6 || w > 40 || abs(w - h) > 2) continue;
            double cell = w * 8.0 / 12.0;
            // A cyan square ends the video's markers: the cell width is exact even when the video is scaled.
            const int mid = t + h / 2;
            for (int e = l + w + (int)(27 * cell); e < std::min(F.w, l + w + (int)(37 * cell)); e++) {
                const Rgb p = px(e, mid);
                if (p.r < 128 && p.g > 128 && p.b > 128 && px(e - 1, mid).r > 128) { cell = (e - l - w) / 32.0; break; }
                if (p.r < 80 && p.g > 180 && p.b > 180) { cell = (e - l - w) / 32.0; break; }
            }
            if (l + w + 32 * cell >= F.w) continue;
            unsigned bits = 0, inv = 0;
            bool bad = false;
            for (int i = 0; i < 32; i++) {
                const Rgb p = px((int)(l + w + (i + 0.5) * cell), t + h / 2);
                const int lum = (p.r + p.g + p.b) / 3;
                if (lum > 60 && lum < 195) bad = true;
                const unsigned b = lum >= 128;
                if (i < 16) bits |= b << i;
                else inv |= b << (i - 16);
            }
            if ((bits ^ inv) != 0xffff) bad = true;
            out.push_back({l, t, bad ? -1 : (int)bits});
        }
    return out;
}

static void record(double seconds, const std::string &prefix)
{
    const double end = now() + seconds;
    long captures = 0, withMarkers = 0, noMarkers = 0, torn = 0, invalid = 0, backwards = 0, repeats = 0,
         steps1 = 0, skipped = 0, skipEvents = 0, stalls = 0, saved = 0, maxBack = 0;
    int prev = -1, mostMarkers = 0;
    double prevStamp = 0, worstGap = 0;
    std::vector<std::string> notes;
    std::set<long> layouts; // where the markers sit: more than one means the app really was resized
    while (now() < end) {
        const double t0 = now();
        if (!capture(true, std::min(end, now() + 1.0))) {
            if (now() - t0 > 0.9) stalls++; // a whole second with nothing new on screen
            continue;
        }
        captures++;
        if (prevStamp > 0) worstGap = std::max(worstGap, F.stamp - prevStamp);
        prevStamp = F.stamp;
        const auto m = markers();
        mostMarkers = std::max(mostMarkers, (int)m.size());
        long layout = 0;
        for (auto &k : m) layout = layout * 31 + k.x * 4096 + k.y;
        if (!m.empty()) layouts.insert(layout);
        std::vector<int> vals;
        bool bad = false;
        for (auto &k : m) {
            if (k.value < 0) bad = true;
            else vals.push_back(k.value);
        }
        std::string why;
        if (m.empty()) { noMarkers++; if (withMarkers) why = "nomarkers"; }
        else withMarkers++;
        if (bad) { invalid++; why = "invalid"; }
        if (!vals.empty()) {
            const auto [lo, hi] = std::minmax_element(vals.begin(), vals.end());
            if (*lo != *hi) { torn++; why = "torn"; }
            const int v = *hi;
            if (prev >= 0) {
                int d = (v - prev) & 0xffff;
                if (d >= 0x8000) d -= 0x10000;
                if (d < 0) { backwards++; maxBack = std::max(maxBack, (long)-d); why = "backwards"; }
                else if (d == 0) repeats++;
                else if (d == 1) steps1++;
                else { skipEvents++; skipped += d - 1; }
            }
            prev = v;
        }
        if (!why.empty()) {
            if (notes.size() < 8) {
                std::string n = why + " capture=" + std::to_string(captures) + " values=";
                for (auto &k : m) n += std::to_string(k.value) + " ";
                notes.push_back(n);
            }
            if (saved < 3) savePpm(prefix + "-" + why + "-" + std::to_string(++saved) + ".ppm");
        }
    }
    printf("FAILED_CAPTURES %ld\n", failures);
    printf("RESULT seconds=%.0f captures=%ld withMarkers=%ld noMarkers=%ld maxMarkers=%d torn=%ld invalid=%ld "
           "backwards=%ld maxBack=%ld repeats=%ld inOrder=%ld skipEvents=%ld skippedValues=%ld stalls1s=%ld worstGapMs=%.0f\n",
           seconds, captures, withMarkers, noMarkers, mostMarkers, torn, invalid, backwards, maxBack, repeats, steps1,
           skipEvents, skipped, stalls, worstGap * 1000);
    printf("  marker layouts seen=%zu\n", layouts.size());
    for (auto &n : notes) printf("  %s\n", n.c_str());
}

// ---- input ----
static void setupInput()
{
    vp = zwlr_virtual_pointer_manager_v1_create_virtual_pointer(vpm, seat);
    vk = zwp_virtual_keyboard_manager_v1_create_virtual_keyboard(vkm, seat);
    xkb_context *ctx = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
    xkb_rule_names names{"evdev", "pc105", "us", "", ""};
    xkb_keymap *map = xkb_keymap_new_from_names(ctx, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
    char *s = xkb_keymap_get_as_string(map, XKB_KEYMAP_FORMAT_TEXT_V1);
    const size_t len = strlen(s) + 1;
    int fd = memfd_create("keymap", 0);
    if (write(fd, s, len) != (ssize_t)len) exit(1);
    zwp_virtual_keyboard_v1_keymap(vk, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd, len);
    wl_display_roundtrip(dpy);
}
static void flushSleep(int msec)
{
    const double end = now() + msec / 1000.0;
    wl_display_flush(dpy);
    while (now() < end)
        if (!dispatchUntil(end)) break;
}
static void moveTo(int x, int y)
{
    zwlr_virtual_pointer_v1_motion_absolute(vp, ms(), x, y, F.w ? F.w : 1920, F.h ? F.h : 1080);
    zwlr_virtual_pointer_v1_frame(vp);
    wl_display_flush(dpy);
}
static void button(uint32_t b, bool down)
{
    zwlr_virtual_pointer_v1_button(vp, ms(), b, down);
    zwlr_virtual_pointer_v1_frame(vp);
    wl_display_flush(dpy);
}
static void key(int code, bool down)
{
    zwp_virtual_keyboard_v1_key(vk, ms(), code, down);
    wl_display_flush(dpy);
}
static void mods(uint32_t m)
{
    zwp_virtual_keyboard_v1_modifiers(vk, m, 0, 0, 0);
    wl_display_flush(dpy);
}
static void tap(int code, uint32_t m = 0)
{
    if (m & 1) key(42, true);
    if (m & 4) key(29, true);
    if (m) mods(m);
    key(code, true);
    flushSleep(12);
    key(code, false);
    if (m & 4) key(29, false);
    if (m & 1) key(42, false);
    if (m) mods(0);
    flushSleep(12);
}
static void typeText(const char *text)
{
    static const char *rows[] = {"1234567890-=", "qwertyuiop[]", "asdfghjkl;'", "zxcvbnm,./"};
    static const char *shifted[] = {"!@#$%^&*()_+", "QWERTYUIOP{}", "ASDFGHJKL:\"", "ZXCVBNM<>?"};
    static const int first[] = {2, 16, 30, 44};
    for (const char *c = text; *c; c++) {
        if (*c == ' ') { tap(57); continue; }
        for (int r = 0; r < 4; r++) {
            if (const char *p = strchr(rows[r], *c)) tap(first[r] + (p - rows[r]));
            else if (const char *q = strchr(shifted[r], *c)) tap(first[r] + (q - shifted[r]), 1);
        }
    }
}

// Press a key and time how long until the region changes on screen.
static void delay(int n, int code, int rx, int ry, int rw, int rh)
{
    std::vector<double> t;
    auto snap = [&] {
        std::vector<uint8_t> v;
        for (int y = ry; y < ry + rh; y++) v.insert(v.end(), raw(rx, y), raw(rx, y) + rw * F.bpp);
        return v;
    };
    for (int i = 0; i < n; i++) {
        flushSleep(250 + (i * 7) % 17); // vary the phase against the refresh
        dropPending();
        capture(false, now() + 1);
        const auto before = snap();
        capture(true, now() + 0.05); // arm a damage capture
        flushSleep((i * 7) % 17);    // and press at every phase of the 16 ms output frame
        const double start = now();
        key(code, true);
        const double end = start + 1;
        bool hit = false;
        while (now() < end && !hit)
            if (capture(true, end)) hit = snap() != before;
        if (hit) t.push_back((F.stamp - start) * 1000);
        key(code, false);
    }
    std::sort(t.begin(), t.end());
    if (t.empty()) { printf("DELAY no change seen\n"); return; }
    printf("DELAY n=%zu/%d medianMs=%.1f p10=%.1f p90=%.1f min=%.1f max=%.1f\n", t.size(), n, t[t.size() / 2],
           t[t.size() / 10], t[t.size() * 9 / 10], t.front(), t.back());
}

int main(int argc, char **argv)
{
    setvbuf(stdout, nullptr, _IOLBF, 0);
    listGlobals = argc > 1 && !strcmp(argv[1], "globals");
    dpy = wl_display_connect(nullptr);
    if (!dpy) { fprintf(stderr, "no display\n"); return 1; }
    wl_registry *reg = wl_display_get_registry(dpy);
    wl_registry_add_listener(reg, &regListener, nullptr);
    wl_display_roundtrip(dpy);
    if (listGlobals) return 0;
    setupInput();
    capture(false, now() + 2); // learn the output size

    int i = 1;
    auto next = [&]() -> const char * {
        if (i >= argc) { fprintf(stderr, "missing argument\n"); exit(1); }
        return argv[i++];
    };
    auto num = [&] { return atoi(next()); };
    while (i < argc) {
        const std::string c = next();
        if (c == "shot") { dropPending(); flushSleep(30); capture(false, now() + 2); savePpm(next()); }
        else if (c == "move") { int x = num(), y = num(); moveTo(x, y); flushSleep(40); }
        else if (c == "click") {
            const bool right = std::string(next()) == "right";
            button(right ? 0x111 : 0x110, true); flushSleep(40);
            button(right ? 0x111 : 0x110, false); flushSleep(80);
        }
        else if (c == "down") { button(0x110, true); flushSleep(40); }
        else if (c == "up") { button(0x110, false); flushSleep(40); }
        else if (c == "scroll") {
            const int n = num();
            for (int k = 0; k < abs(n); k++) {
                zwlr_virtual_pointer_v1_axis_source(vp, WL_POINTER_AXIS_SOURCE_WHEEL);
                zwlr_virtual_pointer_v1_axis_discrete(vp, ms(), 0, wl_fixed_from_int(n > 0 ? 15 : -15), n > 0 ? 1 : -1);
                zwlr_virtual_pointer_v1_frame(vp);
                flushSleep(60);
            }
        }
        else if (c == "type") typeText(next());
        else if (c == "key") tap(num());
        else if (c == "ckey") tap(num(), 4);
        else if (c == "cskey") tap(num(), 5);
        else if (c == "sleep") flushSleep(num());
        else if (c == "record") { const int s = num(); dropPending(); record(s, next()); dropPending(); }
        else if (c == "count") {
            const int s = num();
            dropPending();
            const double end = now() + s;
            long n = 0;
            while (now() < end) n += capture(true, end);
            dropPending();
            printf("COUNT seconds=%d damagedFrames=%ld fps=%.2f\n", s, n, (double)n / s);
        }
        else if (c == "wiggle") { // pointer moves inside a box for N seconds; counts output frames meanwhile
            const int s = num(), x = num(), y = num();
            dropPending();
            const double end = now() + s;
            long n = 0, moves = 0;
            while (now() < end) {
                moveTo(x + (moves % 60), y + (moves % 30));
                moves++;
                n += capture(true, now() + 0.008);
                flushSleep(6);
            }
            dropPending();
            printf("WIGGLE seconds=%d moves=%ld damagedFrames=%ld fps=%.2f\n", s, moves, n, (double)n / s);
        }
        else if (c == "delay") { int n = num(), code = num(), x = num(), y = num(), w = num(), h = num(); delay(n, code, x, y, w, h); }
        else { fprintf(stderr, "unknown command %s\n", c.c_str()); return 1; }
    }
    wl_display_roundtrip(dpy);
    return 0;
}
