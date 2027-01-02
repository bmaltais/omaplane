/* What the box's disk (`Disk`) hands on to Blood's system one names these of a C library, which the box has none of:
 * they answer "failed". Native builds get nothing. */
#ifdef __wasm__
int lstat(const char *path, void *out) { return -1; }
int fstatat(int dir, const char *path, void *out, int flags) { return -1; }
int mkdir(const char *path, unsigned int mode) { return -1; }
#endif
