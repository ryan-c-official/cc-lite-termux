/*
 * launcher-shim - bionic LD_PRELOAD interposer for the shells Claude spawns.
 *
 * Claude's shell snapshot re-execs its embedded grep/find/rg tools through
 * process.execPath (the bare patched binary) or CLAUDE_CODE_EXECPATH. Those
 * child shells carry the bionic LD_PRELOAD from settings.json, which the
 * glibc binary cannot load. This shim catches the execve, swaps LD_PRELOAD
 * for the glibc-safe shim list, keeps argv (and so argv[0]) untouched, and
 * execs the binary directly. No shell wrapper is involved, so ugrep/bfs
 * dispatch via argv[0] keeps working.
 *
 * Unlike the other shims this one links against bionic normally, because it
 * loads into Termux processes (bash, mksh), never into the glibc binary.
 */
#include <dlfcn.h>
#include <errno.h>
#include <stdlib.h>
#include <string.h>

#ifndef BINARY_DIR
#error "BINARY_DIR must be defined at compile time"
#endif
#ifndef SHIM_PRELOAD
#error "SHIM_PRELOAD must be defined at compile time"
#endif
#ifndef TMPDIR_PATH
#error "TMPDIR_PATH must be defined at compile time"
#endif
#ifndef SSL_CERT_PATH
#error "SSL_CERT_PATH must be defined at compile time"
#endif

typedef int (*execve_fn)(const char *, char *const *, char *const *);

extern char **environ;

static int is_bare_binary(const char *path) {
  return path != NULL && strncmp(path, BINARY_DIR, sizeof(BINARY_DIR) - 1) == 0;
}

int execve(const char *path, char *const argv[], char *const envp[]) {
  static execve_fn real = NULL;
  if (real == NULL) {
    real = (execve_fn)dlsym(RTLD_NEXT, "execve");
  }
  if (real == NULL) {
    errno = ENOSYS;
    return -1;
  }
  (void)envp;
  if (is_bare_binary(path)) {
    (void)setenv("LD_PRELOAD", SHIM_PRELOAD, 1);
    (void)setenv("TMPDIR", TMPDIR_PATH, 0);
    (void)setenv("CLAUDE_CODE_TMPDIR", TMPDIR_PATH, 0);
    (void)setenv("DISABLE_AUTOUPDATER", "1", 0);
    (void)setenv("SSL_CERT_FILE", SSL_CERT_PATH, 0);
    (void)setenv("CLAUDE_CODE_EXECPATH", path, 1);
    return real(path, argv, environ);
  }
  return real(path, argv, envp);
}
