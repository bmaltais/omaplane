/* The whole of what Blood knows about the graphics card. Another backend (Vulkan with SPIR-V built from the
 * WGSL) implements these functions and nothing else changes. Slices arrive as (pointer, count). */
#include <stddef.h>
#include <stdint.h>

typedef struct OmpGpu OmpGpu;

/* wl_display/wl_surface 0: draw offscreen, for omp_gpu_read. Returns 0 on failure. */
uint64_t omp_gpu_open(const uint8_t *common, size_t common_n, const uint8_t *surface, size_t surface_n,
                      const uint8_t *slug, size_t slug_n, const uint8_t *ink, size_t ink_n,
                      uint64_t wl_display, uint64_t wl_surface, uint32_t w, uint32_t h, uint32_t room);
void omp_gpu_resize(uint64_t g, uint32_t w, uint32_t h);
void omp_gpu_globals(uint64_t g, const float *v, size_t n);
/* 8 words a vertex */
void omp_gpu_mesh(uint64_t g, const void *verts, size_t nv, const uint32_t *index, size_t ni);
/* what the shaders shade by: elements (12 words), surfaces (36), tile cells (2 a cell, nc words), near list (1), covers (8) */
void omp_gpu_shade(uint64_t g, const void *elems, size_t ne, const void *surfs, size_t ns, const uint32_t *cells,
                   size_t nc, const uint32_t *near, size_t nn, const void *covers, size_t ncov);
/* 32 words a quad */
void omp_gpu_ink(uint64_t g, const void *inks, size_t n);
/* text's uploads. A rectangle of the atlas the ink shader reads: which 0 is coverage (1 byte a texel, 2048
 * square), 1 colour (4 bytes, 1024 square); levels 0 to 2; rows packed. */
void omp_gpu_atlas(uint64_t g, uint32_t which, uint32_t level, uint32_t x, uint32_t y, uint32_t w, uint32_t h,
                   const uint8_t *pixels, size_t n);
/* glyph outlines: n words written from word `at` of the curve or band buffer (16 MiB each) */
void omp_gpu_curves(uint64_t g, uint32_t at, const float *data, size_t n);
void omp_gpu_bands(uint64_t g, uint32_t at, const uint32_t *data, size_t n);
/* 1 drawn (and presented, with a window), 0 nothing could be drawn now */
uint32_t omp_gpu_draw(uint64_t g, float r, float gr, float b);
/* offscreen only: the last picture, 4 bytes a pixel, rows packed */
void omp_gpu_read(uint64_t g, uint8_t *rgba, size_t n);
void omp_gpu_close(uint64_t g);
/* for the speed test: while on, every draw is timed on the card and nothing is copied back */
void omp_gpu_timing(uint64_t g, uint32_t on);
/* waits for the last draw; its time in the pass, ns */
uint64_t omp_gpu_time(uint64_t g);
