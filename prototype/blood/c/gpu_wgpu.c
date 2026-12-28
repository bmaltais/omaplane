/* gpu.h over wgpu-native 29: two pipelines in one 4x MSAA pass into an sRGB-encoded (unorm) target, the
 * WGSL taken as it is. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <webgpu/webgpu.h>
#include <webgpu/wgpu.h>
#include "gpu.h"

enum { GLOBALS, ELEMS, INKS, CURVES, BANDS, SURFS, CELLS, NEAR, COVERS, VERTS, INDEX, BUFFERS };
static uint64_t CAP[BUFFERS] = {
    54 * 16, 2048 * 48, 32768 * 128, 16 << 20, 16 << 20, 8 * 144, (1 << 14) * 8, (1 << 18) * 4, 255 * 32,
    (1 << 20) * 32, (1 << 23) * 4,
};

/* room for the speed test's many desks */
static void more_room(void) {
    CAP[ELEMS] = 4096 * 48;
    CAP[SURFS] = 32 * 144;
    CAP[CELLS] = (1 << 18) * 8;
    CAP[NEAR] = (1 << 22) * 4;
    CAP[VERTS] = (uint64_t)(1 << 22) * 32;
    CAP[INDEX] = (uint64_t)(1 << 24) * 4;
}
static const WGPUBufferUsage USE[BUFFERS] = {
    WGPUBufferUsage_Uniform, WGPUBufferUsage_Storage, WGPUBufferUsage_Storage, WGPUBufferUsage_Storage,
    WGPUBufferUsage_Storage, WGPUBufferUsage_Storage, WGPUBufferUsage_Storage, WGPUBufferUsage_Storage,
    WGPUBufferUsage_Storage, WGPUBufferUsage_Vertex, WGPUBufferUsage_Index,
};

struct OmpGpu {
    WGPUInstance instance;
    WGPUAdapter adapter;
    WGPUDevice device;
    WGPUQueue queue;
    WGPUSurface surface; /* null: offscreen */
    WGPURenderPipeline solid, ink;
    WGPUBindGroup bind;
    WGPUBuffer buf[BUFFERS], readback;
    WGPUTexture atlas[2]; /* coverage, colour */
    /* still: the solid layer kept as a finished picture, its depth in `depth`, for frames where only ink changed */
    WGPUTexture msaa, depth, off, still;
    WGPUTextureView msaa_view, depth_view, off_view, still_view;
    int solid_changed, still_ok;
    WGPUTextureFormat format;
    uint32_t w, h, n_index, n_ink;
    WGPUQuerySet queries;
    WGPUBuffer resolve, times;
    uint32_t timing;
};

static WGPUStringView sv(const char *s) { return (WGPUStringView){s, strlen(s)}; }

static void on_error(WGPUDevice const *d, WGPUErrorType t, WGPUStringView m, void *a, void *b) {
    (void)d, (void)a, (void)b;
    fprintf(stderr, "wgpu error %d: %.*s\n", (int)t, (int)m.length, m.data);
    exit(3);
}
static void on_adapter(WGPURequestAdapterStatus s, WGPUAdapter a, WGPUStringView m, void *out, void *u) {
    (void)u;
    if (s != WGPURequestAdapterStatus_Success)
        fprintf(stderr, "no adapter: %.*s\n", (int)m.length, m.data);
    *(WGPUAdapter *)out = a;
}
static void on_device(WGPURequestDeviceStatus s, WGPUDevice d, WGPUStringView m, void *out, void *u) {
    (void)u;
    if (s != WGPURequestDeviceStatus_Success)
        fprintf(stderr, "no device: %.*s\n", (int)m.length, m.data);
    *(WGPUDevice *)out = d;
}
static void on_map(WGPUMapAsyncStatus s, WGPUStringView m, void *done, void *u) {
    (void)m, (void)u;
    *(int *)done = s == WGPUMapAsyncStatus_Success ? 1 : -1;
}

static void targets(OmpGpu *g) {
    if (g->msaa) {
        wgpuTextureViewRelease(g->msaa_view), wgpuTextureRelease(g->msaa);
        wgpuTextureViewRelease(g->depth_view), wgpuTextureRelease(g->depth);
        wgpuTextureViewRelease(g->still_view), wgpuTextureRelease(g->still);
        if (g->off) {
            wgpuTextureViewRelease(g->off_view), wgpuTextureRelease(g->off);
            wgpuBufferRelease(g->readback);
        }
    }
    WGPUTextureDescriptor t = WGPU_TEXTURE_DESCRIPTOR_INIT;
    t.size = (WGPUExtent3D){g->w, g->h, 1};
    t.usage = WGPUTextureUsage_RenderAttachment;
    t.sampleCount = 4;
    t.format = g->format;
    t.usage = WGPUTextureUsage_RenderAttachment | WGPUTextureUsage_CopyDst;
    g->msaa = wgpuDeviceCreateTexture(g->device, &t);
    g->msaa_view = wgpuTextureCreateView(g->msaa, NULL);
    t.usage = WGPUTextureUsage_RenderAttachment | WGPUTextureUsage_CopySrc;
    g->still = wgpuDeviceCreateTexture(g->device, &t);
    g->still_view = wgpuTextureCreateView(g->still, NULL);
    t.usage = WGPUTextureUsage_RenderAttachment;
    g->still_ok = 0;
    t.format = WGPUTextureFormat_Depth32Float;
    g->depth = wgpuDeviceCreateTexture(g->device, &t);
    g->depth_view = wgpuTextureCreateView(g->depth, NULL);
    if (g->surface) {
        WGPUSurfaceConfiguration c = WGPU_SURFACE_CONFIGURATION_INIT;
        c.device = g->device;
        c.format = g->format;
        c.usage = WGPUTextureUsage_RenderAttachment;
        c.width = g->w;
        c.height = g->h;
        c.alphaMode = WGPUCompositeAlphaMode_Opaque;
        c.presentMode = WGPUPresentMode_Fifo;
        wgpuSurfaceConfigure(g->surface, &c);
        return;
    }
    t.format = g->format;
    t.sampleCount = 1;
    t.usage = WGPUTextureUsage_RenderAttachment | WGPUTextureUsage_CopySrc;
    g->off = wgpuDeviceCreateTexture(g->device, &t);
    g->off_view = wgpuTextureCreateView(g->off, NULL);
    WGPUBufferDescriptor b = WGPU_BUFFER_DESCRIPTOR_INIT;
    b.size = (uint64_t)((g->w * 4 + 255) / 256 * 256) * g->h;
    b.usage = WGPUBufferUsage_CopyDst | WGPUBufferUsage_MapRead;
    g->readback = wgpuDeviceCreateBuffer(g->device, &b);
}

static WGPUShaderModule module(OmpGpu *g, const uint8_t *const *part, const size_t *len, int n) {
    size_t total = 0, at = 0;
    for (int i = 0; i < n; i++) total += len[i];
    char *all = malloc(total + 1);
    for (int i = 0; i < n; i++) memcpy(all + at, part[i], len[i]), at += len[i];
    all[total] = 0;
    WGPUShaderSourceWGSL src = WGPU_SHADER_SOURCE_WGSL_INIT;
    src.code = (WGPUStringView){all, total};
    WGPUShaderModuleDescriptor d = WGPU_SHADER_MODULE_DESCRIPTOR_INIT;
    d.nextInChain = &src.chain;
    WGPUShaderModule m = wgpuDeviceCreateShaderModule(g->device, &d);
    free(all);
    return m;
}

static WGPURenderPipeline pipeline(OmpGpu *g, WGPUPipelineLayout layout, WGPUShaderModule m, const char *vs,
                                   const char *fs, int solid) {
    static const WGPUVertexAttribute attrs[3] = {
        {.format = WGPUVertexFormat_Float32x3, .offset = 0, .shaderLocation = 0},
        {.format = WGPUVertexFormat_Float32x3, .offset = 12, .shaderLocation = 1},
        {.format = WGPUVertexFormat_Uint32x2, .offset = 24, .shaderLocation = 2},
    };
    WGPUVertexBufferLayout vl = WGPU_VERTEX_BUFFER_LAYOUT_INIT;
    vl.arrayStride = 32;
    vl.stepMode = WGPUVertexStepMode_Vertex;
    vl.attributeCount = 3;
    vl.attributes = attrs;
    WGPUBlendState blend = {
        .color = {WGPUBlendOperation_Add, WGPUBlendFactor_SrcAlpha, WGPUBlendFactor_OneMinusSrcAlpha},
        .alpha = {WGPUBlendOperation_Add, WGPUBlendFactor_One, WGPUBlendFactor_OneMinusSrcAlpha},
    };
    WGPUColorTargetState target = WGPU_COLOR_TARGET_STATE_INIT;
    target.format = g->format;
    target.writeMask = WGPUColorWriteMask_Red | WGPUColorWriteMask_Green | WGPUColorWriteMask_Blue;
    target.blend = solid ? NULL : &blend;
    WGPUFragmentState frag = WGPU_FRAGMENT_STATE_INIT;
    frag.module = m;
    frag.entryPoint = sv(fs);
    frag.targetCount = 1;
    frag.targets = &target;
    WGPUDepthStencilState depth = WGPU_DEPTH_STENCIL_STATE_INIT;
    depth.format = WGPUTextureFormat_Depth32Float;
    depth.depthWriteEnabled = solid ? WGPUOptionalBool_True : WGPUOptionalBool_False;
    depth.depthCompare = WGPUCompareFunction_GreaterEqual;
    WGPURenderPipelineDescriptor d = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT;
    d.layout = layout;
    d.vertex.module = m;
    d.vertex.entryPoint = sv(vs);
    d.vertex.bufferCount = solid ? 1 : 0;
    d.vertex.buffers = solid ? &vl : NULL;
    d.primitive.topology = WGPUPrimitiveTopology_TriangleList;
    d.depthStencil = &depth;
    d.multisample.count = 4;
    d.multisample.alphaToCoverageEnabled = solid;
    d.fragment = &frag;
    return wgpuDeviceCreateRenderPipeline(g->device, &d);
}

uint64_t omp_gpu_open(const uint8_t *common, size_t common_n, const uint8_t *surface, size_t surface_n,
                      const uint8_t *slug, size_t slug_n, const uint8_t *ink, size_t ink_n,
                      uint64_t wl_display, uint64_t wl_surface, uint32_t w, uint32_t h, uint32_t room) {
    if (room) more_room();
    OmpGpu *g = calloc(1, sizeof *g);
    g->w = w, g->h = h;
    g->format = WGPUTextureFormat_RGBA8Unorm;

    WGPUInstanceExtras extras = {.chain = {.sType = (WGPUSType)WGPUSType_InstanceExtras},
                                 .backends = WGPUInstanceBackend_Vulkan};
    WGPUInstanceDescriptor id = WGPU_INSTANCE_DESCRIPTOR_INIT;
    id.nextInChain = &extras.chain;
    g->instance = wgpuCreateInstance(&id);

    if (wl_surface) {
        WGPUSurfaceSourceWaylandSurface src = WGPU_SURFACE_SOURCE_WAYLAND_SURFACE_INIT;
        src.display = (void *)(uintptr_t)wl_display;
        src.surface = (void *)(uintptr_t)wl_surface;
        WGPUSurfaceDescriptor sd = WGPU_SURFACE_DESCRIPTOR_INIT;
        sd.nextInChain = &src.chain;
        g->surface = wgpuInstanceCreateSurface(g->instance, &sd);
    }

    WGPURequestAdapterOptions ao = WGPU_REQUEST_ADAPTER_OPTIONS_INIT;
    ao.powerPreference = WGPUPowerPreference_HighPerformance;
    ao.compatibleSurface = g->surface;
    WGPURequestAdapterCallbackInfo aci = {.mode = WGPUCallbackMode_AllowProcessEvents,
                                          .callback = on_adapter,
                                          .userdata1 = &g->adapter};
    wgpuInstanceRequestAdapter(g->instance, &ao, aci);
    wgpuInstanceProcessEvents(g->instance);
    if (!g->adapter) return 0;

    WGPUDeviceDescriptor dd = WGPU_DEVICE_DESCRIPTOR_INIT;
    dd.uncapturedErrorCallbackInfo.callback = on_error;
    static const WGPUFeatureName timestamps = WGPUFeatureName_TimestampQuery;
    if (wgpuAdapterHasFeature(g->adapter, timestamps)) {
        dd.requiredFeatureCount = 1;
        dd.requiredFeatures = &timestamps;
    }
    WGPURequestDeviceCallbackInfo dci = {.mode = WGPUCallbackMode_AllowProcessEvents,
                                         .callback = on_device,
                                         .userdata1 = &g->device};
    wgpuAdapterRequestDevice(g->adapter, &dd, dci);
    wgpuInstanceProcessEvents(g->instance);
    if (!g->device) return 0;
    g->queue = wgpuDeviceGetQueue(g->device);

    if (g->surface) {
        WGPUSurfaceCapabilities caps = WGPU_SURFACE_CAPABILITIES_INIT;
        wgpuSurfaceGetCapabilities(g->surface, g->adapter, &caps);
        /* a unorm target: the shaders write sRGB themselves */
        for (size_t i = 0; i < caps.formatCount; i++)
            if (caps.formats[i] == WGPUTextureFormat_BGRA8Unorm || caps.formats[i] == WGPUTextureFormat_RGBA8Unorm) {
                g->format = caps.formats[i];
                break;
            }
        wgpuSurfaceCapabilitiesFreeMembers(caps);
    }

    const uint8_t *solid_parts[] = {common, surface};
    size_t solid_len[] = {common_n, surface_n};
    const uint8_t *ink_parts[] = {common, slug, ink};
    size_t ink_len[] = {common_n, slug_n, ink_n};
    WGPUShaderModule solid_m = module(g, solid_parts, solid_len, 2), ink_m = module(g, ink_parts, ink_len, 3);

    for (int i = 0; i < BUFFERS; i++) {
        WGPUBufferDescriptor b = WGPU_BUFFER_DESCRIPTOR_INIT;
        b.size = CAP[i];
        b.usage = USE[i] | WGPUBufferUsage_CopyDst;
        g->buf[i] = wgpuDeviceCreateBuffer(g->device, &b);
    }

    WGPUTextureDescriptor t = WGPU_TEXTURE_DESCRIPTOR_INIT;
    t.usage = WGPUTextureUsage_TextureBinding | WGPUTextureUsage_CopyDst;
    t.mipLevelCount = 3;
    WGPUTextureView atlas[2];
    for (int i = 0; i < 2; i++) {
        t.size = (WGPUExtent3D){i ? 1024 : 2048, i ? 1024 : 2048, 1};
        t.format = i ? WGPUTextureFormat_RGBA8Unorm : WGPUTextureFormat_R8Unorm;
        g->atlas[i] = wgpuDeviceCreateTexture(g->device, &t);
        atlas[i] = wgpuTextureCreateView(g->atlas[i], NULL);
    }
    WGPUSamplerDescriptor sd = WGPU_SAMPLER_DESCRIPTOR_INIT;
    sd.magFilter = sd.minFilter = WGPUFilterMode_Linear;
    sd.mipmapFilter = WGPUMipmapFilterMode_Linear;
    WGPUSampler sampler = wgpuDeviceCreateSampler(g->device, &sd);

    /* binding: the buffer, or -1 mask, -2 colour, -3 sampler */
    static const int AT[12] = {GLOBALS, ELEMS, INKS, CURVES, BANDS, -1, -2, -3, SURFS, CELLS, NEAR, COVERS};
    WGPUBindGroupLayoutEntry le[12];
    WGPUBindGroupEntry be[12];
    for (int i = 0; i < 12; i++) {
        le[i] = (WGPUBindGroupLayoutEntry)WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT;
        le[i].binding = i;
        le[i].visibility = WGPUShaderStage_Vertex | WGPUShaderStage_Fragment;
        be[i] = (WGPUBindGroupEntry)WGPU_BIND_GROUP_ENTRY_INIT;
        be[i].binding = i;
        if (AT[i] >= 0) {
            le[i].buffer.type = AT[i] == GLOBALS ? WGPUBufferBindingType_Uniform : WGPUBufferBindingType_ReadOnlyStorage;
            be[i].buffer = g->buf[AT[i]];
            be[i].size = CAP[AT[i]];
        } else if (AT[i] == -3) {
            le[i].sampler.type = WGPUSamplerBindingType_Filtering;
            be[i].sampler = sampler;
        } else {
            le[i].texture.sampleType = WGPUTextureSampleType_Float;
            le[i].texture.viewDimension = WGPUTextureViewDimension_2D;
            be[i].textureView = atlas[AT[i] == -1 ? 0 : 1];
        }
    }
    WGPUBindGroupLayoutDescriptor bld = WGPU_BIND_GROUP_LAYOUT_DESCRIPTOR_INIT;
    bld.entryCount = 12;
    bld.entries = le;
    WGPUBindGroupLayout bl = wgpuDeviceCreateBindGroupLayout(g->device, &bld);
    WGPUBindGroupDescriptor bgd = WGPU_BIND_GROUP_DESCRIPTOR_INIT;
    bgd.layout = bl;
    bgd.entryCount = 12;
    bgd.entries = be;
    g->bind = wgpuDeviceCreateBindGroup(g->device, &bgd);
    WGPUPipelineLayoutDescriptor pld = WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT;
    pld.bindGroupLayoutCount = 1;
    pld.bindGroupLayouts = &bl;
    WGPUPipelineLayout pl = wgpuDeviceCreatePipelineLayout(g->device, &pld);
    g->solid = pipeline(g, pl, solid_m, "vs_surface", "fs_surface", 1);
    g->ink = pipeline(g, pl, ink_m, "vs_ink", "fs_ink", 0);
    targets(g);
    return (uint64_t)(uintptr_t)g;
}

#define G(h) ((OmpGpu *)(uintptr_t)(h))

static void put(OmpGpu *g, int which, const void *data, size_t bytes) {
    if (bytes > CAP[which]) {
        fprintf(stderr, "the page does not fit buffer %d: %zu bytes\n", which, bytes);
        exit(3);
    }
    if (bytes) wgpuQueueWriteBuffer(g->queue, g->buf[which], 0, data, bytes);
    if (which != INKS) g->solid_changed = 1;
}

void omp_gpu_resize(uint64_t h, uint32_t w, uint32_t hh) {
    OmpGpu *g = G(h);
    if (w == g->w && hh == g->h) return;
    g->w = w, g->h = hh;
    targets(g);
}
void omp_gpu_globals(uint64_t g, const float *v, size_t n) { put(G(g), GLOBALS, v, n * 4); }
void omp_gpu_mesh(uint64_t h, const void *verts, size_t nv, const uint32_t *index, size_t ni) {
    OmpGpu *g = G(h);
    put(g, VERTS, verts, nv * 32);
    put(g, INDEX, index, ni * 4);
    g->n_index = (uint32_t)ni;
}
void omp_gpu_shade(uint64_t h, const void *elems, size_t ne, const void *surfs, size_t ns, const uint32_t *cells,
                   size_t nc, const uint32_t *near, size_t nn, const void *covers, size_t ncov) {
    OmpGpu *g = G(h);
    put(g, ELEMS, elems, ne * 48);
    put(g, SURFS, surfs, ns * 144);
    put(g, CELLS, cells, nc * 4);
    put(g, NEAR, near, nn * 4);
    put(g, COVERS, covers, ncov * 32);
}
void omp_gpu_ink(uint64_t h, const void *inks, size_t n) {
    OmpGpu *g = G(h);
    put(g, INKS, inks, n * 128);
    g->n_ink = (uint32_t)n;
}

void omp_gpu_atlas(uint64_t h, uint32_t which, uint32_t level, uint32_t x, uint32_t y, uint32_t w, uint32_t hh,
                   const uint8_t *pixels, size_t n) {
    OmpGpu *g = G(h);
    WGPUTexelCopyTextureInfo to = WGPU_TEXEL_COPY_TEXTURE_INFO_INIT;
    to.texture = g->atlas[which != 0];
    to.mipLevel = level;
    to.origin = (WGPUOrigin3D){x, y, 0};
    WGPUTexelCopyBufferLayout rows = {.offset = 0, .bytesPerRow = w * (which ? 4 : 1), .rowsPerImage = hh};
    WGPUExtent3D size = {w, hh, 1};
    wgpuQueueWriteTexture(g->queue, &to, pixels, n, &rows, &size);
}
/* text's outlines only feed the ink: not put(), which would draw the solid layer again */
static void append(OmpGpu *g, int which, uint32_t at, const void *data, size_t n) {
    if (((uint64_t)at + n) * 4 > CAP[which]) {
        fprintf(stderr, "the outlines do not fit buffer %d\n", which);
        exit(3);
    }
    if (n) wgpuQueueWriteBuffer(g->queue, g->buf[which], (uint64_t)at * 4, data, n * 4);
}
void omp_gpu_curves(uint64_t g, uint32_t at, const float *data, size_t n) { append(G(g), CURVES, at, data, n); }
void omp_gpu_bands(uint64_t g, uint32_t at, const uint32_t *data, size_t n) { append(G(g), BANDS, at, data, n); }

enum { SOLID = 1, INK = 2, KEEP = 4, OVER = 8 }; /* KEEP: store for later; OVER: onto what is there */
enum { FIRST = 1, LAST = 2 };                  /* which of the frame's two timestamps the pass writes */
struct Pass {
    WGPUTextureView target, resolve;
    WGPUColor canvas;
    int what, stamp;
};

static void pass(OmpGpu *g, WGPUCommandEncoder e, struct Pass how) {
    WGPURenderPassColorAttachment c = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT;
    c.view = how.target;
    c.resolveTarget = how.resolve;
    c.loadOp = how.what & OVER ? WGPULoadOp_Load : WGPULoadOp_Clear;
    c.storeOp = how.what & KEEP ? WGPUStoreOp_Store : WGPUStoreOp_Discard;
    c.clearValue = how.canvas;
    WGPURenderPassDepthStencilAttachment d = WGPU_RENDER_PASS_DEPTH_STENCIL_ATTACHMENT_INIT;
    d.view = g->depth_view;
    if (how.what & OVER) {
        d.depthReadOnly = 1; /* the ink tests against the kept depth and writes none */
    } else {
        d.depthLoadOp = WGPULoadOp_Clear;
        d.depthStoreOp = how.what & KEEP ? WGPUStoreOp_Store : WGPUStoreOp_Discard;
        d.depthClearValue = 0.0f;
    }
    WGPURenderPassDescriptor pd = WGPU_RENDER_PASS_DESCRIPTOR_INIT;
    pd.colorAttachmentCount = 1;
    pd.colorAttachments = &c;
    pd.depthStencilAttachment = &d;
    WGPUPassTimestampWrites tw = WGPU_PASS_TIMESTAMP_WRITES_INIT;
    if (g->timing) {
        tw.querySet = g->queries;
        tw.beginningOfPassWriteIndex = how.stamp & FIRST ? 0 : WGPU_QUERY_SET_INDEX_UNDEFINED;
        tw.endOfPassWriteIndex = how.stamp & LAST ? 1 : WGPU_QUERY_SET_INDEX_UNDEFINED;
        pd.timestampWrites = &tw;
    }
    WGPURenderPassEncoder p = wgpuCommandEncoderBeginRenderPass(e, &pd);
    wgpuRenderPassEncoderSetBindGroup(p, 0, g->bind, 0, NULL);
    if (how.what & SOLID) {
        wgpuRenderPassEncoderSetPipeline(p, g->solid);
        wgpuRenderPassEncoderSetVertexBuffer(p, 0, g->buf[VERTS], 0, CAP[VERTS]);
        wgpuRenderPassEncoderSetIndexBuffer(p, g->buf[INDEX], WGPUIndexFormat_Uint32, 0, CAP[INDEX]);
        wgpuRenderPassEncoderDrawIndexed(p, g->n_index, 1, 0, 0, 0);
    }
    if (how.what & INK) {
        wgpuRenderPassEncoderSetPipeline(p, g->ink);
        wgpuRenderPassEncoderDraw(p, 6, g->n_ink, 0, 0);
    }
    wgpuRenderPassEncoderEnd(p);
    wgpuRenderPassEncoderRelease(p);
}

/* the frame's first timestamp when no pass of ours comes first: an empty compute pass carries it */
static void stamp(OmpGpu *g, WGPUCommandEncoder e) {
    WGPUPassTimestampWrites tw = WGPU_PASS_TIMESTAMP_WRITES_INIT;
    tw.querySet = g->queries;
    tw.beginningOfPassWriteIndex = 0;
    tw.endOfPassWriteIndex = WGPU_QUERY_SET_INDEX_UNDEFINED;
    WGPUComputePassDescriptor d = WGPU_COMPUTE_PASS_DESCRIPTOR_INIT;
    d.timestampWrites = &tw;
    WGPUComputePassEncoder p = wgpuCommandEncoderBeginComputePass(e, &d);
    wgpuComputePassEncoderEnd(p);
    wgpuComputePassEncoderRelease(p);
}

uint32_t omp_gpu_draw(uint64_t h, float r, float gr, float b) {
    OmpGpu *g = G(h);
    WGPUTextureView view = g->off_view;
    WGPUSurfaceTexture st = WGPU_SURFACE_TEXTURE_INIT;
    if (g->surface) {
        wgpuSurfaceGetCurrentTexture(g->surface, &st);
        if (st.status != WGPUSurfaceGetCurrentTextureStatus_SuccessOptimal &&
            st.status != WGPUSurfaceGetCurrentTextureStatus_SuccessSuboptimal) {
            if (st.texture) wgpuTextureRelease(st.texture);
            targets(g);
            return 0;
        }
        view = wgpuTextureCreateView(st.texture, NULL);
    }
    WGPUCommandEncoder e = wgpuDeviceCreateCommandEncoder(g->device, NULL);
    WGPUColor canvas = {r, gr, b, 1.0};
    if (g->solid_changed) {
        /* one pass, both layers, nothing kept: as cheap as it gets when everything changes */
        g->still_ok = 0;
        pass(g, e, (struct Pass){g->msaa_view, view, canvas, SOLID | INK, FIRST | LAST});
    } else {
        /* only the ink changed: the solid layer is drawn once into `still`, then copied under each new ink */
        if (!g->still_ok) pass(g, e, (struct Pass){g->still_view, NULL, canvas, SOLID | KEEP, FIRST});
        else if (g->timing) stamp(g, e);
        WGPUTexelCopyTextureInfo from = WGPU_TEXEL_COPY_TEXTURE_INFO_INIT, to = WGPU_TEXEL_COPY_TEXTURE_INFO_INIT;
        from.texture = g->still;
        to.texture = g->msaa;
        WGPUExtent3D size = {g->w, g->h, 1};
        wgpuCommandEncoderCopyTextureToTexture(e, &from, &to, &size);
        pass(g, e, (struct Pass){g->msaa_view, view, canvas, INK | OVER, LAST});
        g->still_ok = 1;
    }
    g->solid_changed = 0;
    if (g->timing) {
        wgpuCommandEncoderResolveQuerySet(e, g->queries, 0, 2, g->resolve, 0);
        wgpuCommandEncoderCopyBufferToBuffer(e, g->resolve, 0, g->times, 0, 16);
    }
    if (!g->surface && !g->timing) {
        WGPUTexelCopyTextureInfo from = WGPU_TEXEL_COPY_TEXTURE_INFO_INIT;
        from.texture = g->off;
        WGPUTexelCopyBufferInfo to = WGPU_TEXEL_COPY_BUFFER_INFO_INIT;
        to.buffer = g->readback;
        to.layout.bytesPerRow = (g->w * 4 + 255) / 256 * 256;
        to.layout.rowsPerImage = g->h;
        WGPUExtent3D size = {g->w, g->h, 1};
        wgpuCommandEncoderCopyTextureToBuffer(e, &from, &to, &size);
    }
    WGPUCommandBuffer cb = wgpuCommandEncoderFinish(e, NULL);
    wgpuQueueSubmit(g->queue, 1, &cb);
    wgpuCommandBufferRelease(cb);
    wgpuCommandEncoderRelease(e);
    if (g->surface) {
        wgpuSurfacePresent(g->surface);
        wgpuTextureViewRelease(view);
        wgpuTextureRelease(st.texture);
        wgpuDevicePoll(g->device, 0, NULL);
    }
    return 1;
}

void omp_gpu_timing(uint64_t h, uint32_t on) {
    OmpGpu *g = G(h);
    g->timing = on;
    if (!on || g->queries) return;
    WGPUQuerySetDescriptor q = WGPU_QUERY_SET_DESCRIPTOR_INIT;
    q.type = WGPUQueryType_Timestamp;
    q.count = 2;
    g->queries = wgpuDeviceCreateQuerySet(g->device, &q);
    WGPUBufferDescriptor b = WGPU_BUFFER_DESCRIPTOR_INIT;
    b.size = 16;
    b.usage = WGPUBufferUsage_QueryResolve | WGPUBufferUsage_CopySrc;
    g->resolve = wgpuDeviceCreateBuffer(g->device, &b);
    b.usage = WGPUBufferUsage_CopyDst | WGPUBufferUsage_MapRead;
    g->times = wgpuDeviceCreateBuffer(g->device, &b);
}

uint64_t omp_gpu_time(uint64_t h) {
    OmpGpu *g = G(h);
    int done = 0;
    WGPUBufferMapCallbackInfo ci = {.mode = WGPUCallbackMode_AllowProcessEvents, .callback = on_map, .userdata1 = &done};
    wgpuBufferMapAsync(g->times, WGPUMapMode_Read, 0, 16, ci);
    while (!done) {
        wgpuDevicePoll(g->device, 1, NULL);
        wgpuInstanceProcessEvents(g->instance);
    }
    const uint64_t *t = wgpuBufferGetConstMappedRange(g->times, 0, 16);
    uint64_t ns = (uint64_t)((double)(t[1] > t[0] ? t[1] - t[0] : 0) * wgpuQueueGetTimestampPeriod(g->queue));
    wgpuBufferUnmap(g->times);
    return ns;
}

void omp_gpu_read(uint64_t h, uint8_t *rgba, size_t n) {
    OmpGpu *g = G(h);
    size_t row = (g->w * 4 + 255) / 256 * 256, size = row * g->h;
    if (g->surface || n < (size_t)g->w * 4 * g->h) return;
    int done = 0;
    WGPUBufferMapCallbackInfo ci = {.mode = WGPUCallbackMode_AllowProcessEvents, .callback = on_map, .userdata1 = &done};
    wgpuBufferMapAsync(g->readback, WGPUMapMode_Read, 0, size, ci);
    while (!done) {
        wgpuDevicePoll(g->device, 1, NULL);
        wgpuInstanceProcessEvents(g->instance);
    }
    const uint8_t *data = wgpuBufferGetConstMappedRange(g->readback, 0, size);
    for (uint32_t y = 0; y < g->h; y++) memcpy(rgba + (size_t)y * g->w * 4, data + y * row, (size_t)g->w * 4);
    wgpuBufferUnmap(g->readback);
}

void omp_gpu_close(uint64_t h) {
    OmpGpu *g = G(h);
    /* the process ends with it: only the surface has to go before the window does */
    wgpuDevicePoll(g->device, 1, NULL);
    if (g->surface) wgpuSurfaceRelease(g->surface);
}
