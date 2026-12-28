"""Buffers and sync objects of the graphics card for the test clients: libgbm, EGL, GLES and libdrm by ctypes.
A test tool; the host is Blood."""
import ctypes as C
import os
from wire import bind, events, new, send

XRGB8888 = 0x34325258
gbm, egl, gl, drm = (C.CDLL(n) for n in ("libgbm.so.1", "libEGL.so.1", "libGLESv2.so.2", "libdrm.so.2"))
V, I, U, Q = C.c_void_p, C.c_int, C.c_uint, C.c_uint64


def fn(lib, name, result, *args):
    f = getattr(lib, name)
    f.restype, f.argtypes = result, args
    return f


gbm_device = fn(gbm, "gbm_create_device", V, I)
gbm_bo = fn(gbm, "gbm_bo_create_with_modifiers", V, V, U, U, U, V, U)
bo_fd = fn(gbm, "gbm_bo_get_fd", I, V)
bo_stride = fn(gbm, "gbm_bo_get_stride", U, V)
bo_modifier = fn(gbm, "gbm_bo_get_modifier", Q, V)
bo_destroy = fn(gbm, "gbm_bo_destroy", None, V)
proc = fn(egl, "eglGetProcAddress", V, C.c_char_p)
render = os.open("/dev/dri/renderD128", os.O_RDWR | os.O_CLOEXEC)


class Gl:
    """A context without a window, to fill buffers with a colour."""

    def __init__(self):
        self.device = gbm_device(render)
        platform = C.CFUNCTYPE(V, U, V, V)(proc(b"eglGetPlatformDisplayEXT"))
        self.display = platform(0x31D7, self.device, None)
        assert fn(egl, "eglInitialize", U, V, V, V)(self.display, None, None), "eglInitialize"
        fn(egl, "eglBindAPI", U, U)(0x30A0)
        two = (C.c_int * 3)(0x3098, 2, 0x3038)
        context = fn(egl, "eglCreateContext", V, V, V, V, V)(self.display, None, None, two)
        assert context, "eglCreateContext"
        assert fn(egl, "eglMakeCurrent", U, V, V, V, V)(self.display, None, None, context), "eglMakeCurrent"


def modifiers(dmabuf):
    """The layouts the server takes for XRGB8888 (linux-dmabuf below version 4: said on binding)."""
    out = []
    for obj, op, body in events():
        if obj == dmabuf and op == 1:
            fourcc, hi, lo = (int.from_bytes(body[i : i + 4], "little") for i in (0, 4, 8))
            if fourcc == XRGB8888:
                out.append(hi << 32 | lo)
    assert out, "no layout offered"
    return out


class Buffer:
    """A buffer of the card, `w` by `h`, in one of the layouts `offered`, with its framebuffer."""

    def __init__(self, card, w, h, offered):
        self.w, self.h = w, h
        self.bo = gbm_bo(card.device, w, h, XRGB8888, (Q * len(offered))(*offered), len(offered))
        assert self.bo, "gbm_bo_create"
        self.fd, self.stride, self.modifier = bo_fd(self.bo), bo_stride(self.bo), bo_modifier(self.bo)
        a = (C.c_int * 17)(0x3057, w, 0x3056, h, 0x3271, XRGB8888, 0x3272, self.fd, 0x3273, 0, 0x3274, self.stride,
                           0x3443, C.c_int(self.modifier & 0xFFFFFFFF), 0x3444, C.c_int(self.modifier >> 32), 0x3038)
        create = C.CFUNCTYPE(V, V, V, U, V, V)(proc(b"eglCreateImageKHR"))
        image = create(card.display, None, 0x3270, None, C.cast(a, V))
        assert image, "eglCreateImageKHR"
        rb, self.fbo = U(), U()
        fn(gl, "glGenRenderbuffers", None, I, V)(1, C.byref(rb))
        fn(gl, "glBindRenderbuffer", None, U, U)(0x8D41, rb)
        C.CFUNCTYPE(None, U, V)(proc(b"glEGLImageTargetRenderbufferStorageOES"))(0x8D41, image)
        fn(gl, "glGenFramebuffers", None, I, V)(1, C.byref(self.fbo))
        fn(gl, "glBindFramebuffer", None, U, U)(0x8D40, self.fbo)
        fn(gl, "glFramebufferRenderbuffer", None, U, U, U, U)(0x8D40, 0x8CE0, 0x8D41, rb)

    def fill(self, r, g, b):
        fn(gl, "glBindFramebuffer", None, U, U)(0x8D40, self.fbo)
        fn(gl, "glClearColor", None, C.c_float, C.c_float, C.c_float, C.c_float)(r, g, b, 1.0)
        fn(gl, "glClear", None, U)(0x4000)
        fn(gl, "glFinish", None)()


class Timeline:
    """A sync object of our own, and its object at the server."""

    def __init__(self, manager):
        self.handle = C.c_uint32()
        assert fn(drm, "drmSyncobjCreate", I, I, U, V)(render, 0, C.byref(self.handle)) == 0
        fd = C.c_int()
        assert fn(drm, "drmSyncobjHandleToFD", I, I, C.c_uint32, V)(render, self.handle, C.byref(fd)) == 0
        self.id = new()
        send(manager, 2, self.id, fd=fd.value)
        os.close(fd.value)

    def signal(self, point):
        f = fn(drm, "drmSyncobjTimelineSignal", I, I, V, V, C.c_uint32)
        assert f(render, C.byref(self.handle), C.byref(Q(point)), 1) == 0

    def signalled(self):
        """The last point passed."""
        point = Q()
        assert fn(drm, "drmSyncobjQuery", I, I, V, V, C.c_uint32)(render, C.byref(self.handle), C.byref(point), 1) == 0
        return point.value


def params(dmabuf, b, fd=None, offset=0, stride=None, modifier=None, plane=0):
    """A params object with one plane of `b`, or with what is given in its place."""
    p = new()
    send(dmabuf, 1, p)
    m = b.modifier if modifier is None else modifier
    send(p, 1, plane, offset, b.stride if stride is None else stride, m >> 32, m, fd=b.fd if fd is None else fd)
    return p


def wl_buffer(dmabuf, b, flags=0, **said):
    """The wl_buffer of `b` (create_immed); `flags` 1: its first row is the bottom one."""
    p, i = params(dmabuf, b, **said), new()
    send(p, 3, i, b.w, b.h, XRGB8888, flags)
    send(p, 0)
    return i


class Window:
    def __init__(self, compositor, wm):
        self.surface, xdg, top = new(), new(), new()
        self.xdg, self.top = xdg, top
        send(compositor, 0, self.surface)
        send(wm, 2, xdg, self.surface)
        send(xdg, 1, top)
        send(self.surface, 6)
        for obj, op, body in events():
            if obj == xdg:
                send(xdg, 4, int.from_bytes(body[:4], "little"))

    def commit(self, buffer, sync=None, acquire=None, release=None):
        """Attaches and commits with a frame callback, whose number it returns. `acquire` and `release` are
        (timeline, point) for the sync object `sync` of this surface."""
        if acquire:
            send(sync, 1, acquire[0].id, acquire[1] >> 32, acquire[1])
        if release:
            send(sync, 2, release[0].id, release[1] >> 32, release[1])
        done = new()
        send(self.surface, 1, buffer, 0, 0)
        send(self.surface, 9, 0, 0, 8192, 8192)
        send(self.surface, 3, done)
        send(self.surface, 6)
        return done
