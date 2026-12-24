/*
 * resolv-shim - LD_PRELOAD interposer that redirects opens of /etc/resolv.conf
 * to Termux's resolv.conf.
 *
 * Android maps /etc to /system/etc, which has no resolv.conf, so Bun's bundled
 * c-ares resolver (some HTTP paths) hangs until timeout. Rewriting the open to
 * $PREFIX/etc/resolv.conf fixes DNS for those paths.
 *
 * Freestanding: the real functions are reached via dlsym(RTLD_NEXT, ...) with
 * no -ldl, so the object carries no DT_NEEDED and loads under glibc's ld.so.
 * RESOLV_SRC/RESOLV_DST are baked in at compile time.
 */
#define _GNU_SOURCE
#include <fcntl.h>
#include <stdarg.h>

#ifndef RESOLV_SRC
#error "RESOLV_SRC must be defined at compile time"
#endif
#ifndef RESOLV_DST
#error "RESOLV_DST must be defined at compile time"
#endif

typedef struct _IO_FILE FILE;

#define RTLD_NEXT ((void *)-1L)
extern void *dlsym(void *handle, const char *symbol);

static int str_eq(const char *a, const char *b) {
  while (*a != '\0' && *a == *b) {
    a++;
    b++;
  }
  return *a == *b;
}

static const char *redirect(const char *path) {
  if (path != 0 && str_eq(path, RESOLV_SRC)) {
    return RESOLV_DST;
  }
  return path;
}

typedef FILE *(*fopen_fn)(const char *, const char *);
typedef int (*open_fn)(const char *, int, ...);
typedef int (*openat_fn)(int, const char *, int, ...);

static int needs_mode(int flags) {
  return (flags & O_CREAT) != 0 || (flags & O_TMPFILE) == O_TMPFILE;
}

FILE *fopen(const char *path, const char *mode) {
  static fopen_fn real = 0;
  if (real == 0) {
    real = (fopen_fn)dlsym(RTLD_NEXT, "fopen");
  }
  if (real == 0) {
    return 0;
  }
  return real(redirect(path), mode);
}

int open(const char *path, int flags, ...) {
  static open_fn real = 0;
  if (real == 0) {
    real = (open_fn)dlsym(RTLD_NEXT, "open");
  }
  if (real == 0) {
    return -1;
  }
  if (!needs_mode(flags)) {
    return real(redirect(path), flags);
  }
  va_list ap;
  va_start(ap, flags);
  int mode = va_arg(ap, int);
  va_end(ap);
  return real(redirect(path), flags, mode);
}

int openat(int dirfd, const char *path, int flags, ...) {
  static openat_fn real = 0;
  if (real == 0) {
    real = (openat_fn)dlsym(RTLD_NEXT, "openat");
  }
  if (real == 0) {
    return -1;
  }
  if (!needs_mode(flags)) {
    return real(dirfd, redirect(path), flags);
  }
  va_list ap;
  va_start(ap, flags);
  int mode = va_arg(ap, int);
  va_end(ap);
  return real(dirfd, redirect(path), flags, mode);
}

/* The LFS aliases are ABI-identical on aarch64. */
FILE *fopen64(const char *, const char *) __attribute__((alias("fopen")));
int open64(const char *, int, ...) __attribute__((alias("open")));
int openat64(int, const char *, int, ...) __attribute__((alias("openat")));
