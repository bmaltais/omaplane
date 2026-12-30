// For bars.sh: its Hyprland asks for xdg_wm_base 6, the sway around it offers 5. Loaded before libwayland-client.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdarg.h>
#include <string.h>
#include <wayland-client-core.h>
#include <wayland-util.h>
struct wl_proxy *wl_proxy_marshal_flags(struct wl_proxy *p, uint32_t op, const struct wl_interface *in, uint32_t ver, uint32_t fl, ...) {
  const struct wl_interface *me = *(const struct wl_interface **)p; // wl_object.interface comes first
  union wl_argument a[20]; int n = 0; va_list v; va_start(v, fl);
  for (const char *s = me->methods[op].signature; *s; s++) {
    if (strchr("iufh", *s)) a[n++].i = va_arg(v, int);
    else if (strchr("sona", *s)) a[n++].o = va_arg(v, void *);
  }
  va_end(v);
  if (in && !strcmp(in->name, "xdg_wm_base") && ver > 5) { ver = 5; a[2].u = 5; }
  return wl_proxy_marshal_array_flags(p, op, in, ver, fl, a);
}
