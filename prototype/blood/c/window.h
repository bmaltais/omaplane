/* The window: one xdg toplevel, the pointer and the keyboard. Events come one at a time; with none waiting,
 * omp_win_next sleeps, so a still page costs nothing. */
#include <stdint.h>

enum { OMP_MOTION = 1, OMP_DOWN, OMP_UP, OMP_KEY, OMP_SIZE, OMP_FRAME, OMP_CLOSE, OMP_LEAVE };
typedef struct { uint32_t kind; uint32_t key; float x, y; } OmpEvent;

uint64_t omp_win_open(uint32_t w, uint32_t h);
uint64_t omp_win_display(uint64_t win);
uint64_t omp_win_surface(uint64_t win);
void omp_win_next(uint64_t win, OmpEvent *ev);
/* ask for an OMP_FRAME when the next picture may be drawn; goes out with the next present */
void omp_win_frame(uint64_t win);
