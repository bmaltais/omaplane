/* `ui`'s native window host. An app's code for its own window comes with it into the box and is never called there
 * (the desk is the window), so these only have to be there when the box is linked. Native builds get nothing. */
#ifdef __wasm__
typedef __UINT8_TYPE__ uint8_t;
typedef __UINT64_TYPE__ uint64_t;
typedef __SIZE_TYPE__ size_t;

uint64_t blood_ui_a11y_update(uint64_t host, const void *nodes, size_t n, const uint64_t *removed, size_t removed_n,
                              const uint8_t *text, size_t text_n, uint64_t focus, uint64_t focus_changed) { return 0; }
uint64_t blood_ui_field_offsets(uint64_t host, const uint8_t *text, size_t text_n, float size, uint64_t face,
                                const uint64_t *bytes, size_t bytes_n, float *out, size_t out_n) { return 0; }
uint64_t blood_ui_font_metrics(uint64_t host, float size, uint64_t face, float *out, size_t out_n) { return 0; }
uint64_t blood_ui_gpu_fence(uint64_t host, uint64_t token) { return 0; }
float blood_ui_measure_text(uint64_t host, const uint8_t *text, size_t text_n, float size, uint64_t weight,
                            const uint8_t *family, size_t family_n) { return 0; }
uint64_t blood_ui_present_frame(uint64_t host, const void *quads, size_t quads_n, const void *tris, size_t tris_n,
                                const void *icons, size_t icons_n, const void *runs, size_t runs_n,
                                const uint8_t *text, size_t text_n, const void *strokes, size_t strokes_n,
                                const void *images, size_t images_n, const void *clips, size_t clips_n,
                                uint64_t flags, uint64_t sidebar_w) { return 0; }
uint64_t blood_ui_set_ime_cursor(uint64_t host, const void *cursor, size_t n) { return 0; }
uint64_t blood_ui_set_overlay_hits(uint64_t host, const void *rects, size_t n, uint64_t blocking) { return 0; }
uint64_t blood_ui_toggle_fullscreen(uint64_t host) { return 0; }
#endif
