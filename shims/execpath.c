/*
 * execpath-shim - LD_PRELOAD interposer that keeps Claude's child processes
 * away from the patched binary's bionic LD_PRELOAD.
 *
 * Claude launches its own binary in two ways:
 *   - embedded grep/find wrappers re-exec through CLAUDE_CODE_EXECPATH,
 *   - `claude remote-control` spawns process.execPath directly.
 *
 * Those children inherit the bionic LD_PRELOAD from ~/.claude/settings.json
 * (launcher.so + termux-exec), which the glibc binary's loader cannot use.
 * For any exec of a path inside the versions directory this shim swaps
 * LD_PRELOAD for the glibc-safe shim list, points CLAUDE_CODE_EXECPATH at the
 * binary, and forwards argv untouched so argv[0] dispatch (ugrep/bfs/rg) keeps
 * working. Every other exec passes through unmodified.
 *
 * Freestanding like the other shims: dlsym is left undefined and resolved from
 * libc at load time, deliberately without -ldl, so the object has no
 * DT_NEEDED.
 */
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

#define RTLD_NEXT ((void *)-1L)
extern void *dlsym(void *handle, const char *symbol);

static const char kBinDir[] = BINARY_DIR;
static const char kPreload[] = "LD_PRELOAD=" SHIM_PRELOAD;
static const char kTmp[] = "TMPDIR=" TMPDIR_PATH;
static const char kCTmp[] = "CLAUDE_CODE_TMPDIR=" TMPDIR_PATH;
static const char kAuto[] = "DISABLE_AUTOUPDATER=1";
static const char kSsl[] = "SSL_CERT_FILE=" SSL_CERT_PATH;
static const char kExecKey[] = "CLAUDE_CODE_EXECPATH=";

#define MAX_ENV_ENTRIES 1024
#define PATH_MAX_LEN 1024

static int has_prefix(const char *s, const char *prefix) {
  if (s == 0) {
    return 0;
  }
  for (const char *p = prefix; *p != '\0'; p++, s++) {
    if (*s != *p) {
      return 0;
    }
  }
  return 1;
}

static int env_len(char *const *envp) {
  int n = 0;
  if (envp != 0) {
    while (envp[n] != 0) {
      n++;
    }
  }
  return n;
}

/* Build "CLAUDE_CODE_EXECPATH=<path>" in out. Returns 1 if it fit. */
static int build_exec_entry(char *out, const char *path) {
  int i = 0;
  while (kExecKey[i] != '\0') {
    out[i] = kExecKey[i];
    i++;
  }
  int j = 0;
  while (path[j] != '\0') {
    if (i + j >= PATH_MAX_LEN - 1) {
      return 0;
    }
    out[i + j] = path[j];
    j++;
  }
  out[i + j] = '\0';
  return 1;
}

/*
 * Rewrite envp into out (cap entries, last must be NUL). Returns 1 when out
 * holds the environment to use, 0 to forward the original.
 */
static int rewrite_env(char *const *envp, const char **out, int cap,
                       const char *exec_entry) {
  int n = env_len(envp);
  if (n + 6 >= cap) {
    return 0;
  }
  int have_tmp = 0, have_ctmp = 0, have_auto = 0, have_ssl = 0;
  int have_exec = 0, have_preload = 0;
  int m = 0;
  for (int i = 0; i < n; i++) {
    const char *e = envp[i];
    if (has_prefix(e, "LD_PRELOAD=")) {
      out[m++] = kPreload;
      have_preload = 1;
    } else if (has_prefix(e, kExecKey)) {
      out[m++] = exec_entry;
      have_exec = 1;
    } else if (has_prefix(e, "TMPDIR=")) {
      out[m++] = e;
      have_tmp = 1;
    } else if (has_prefix(e, "CLAUDE_CODE_TMPDIR=")) {
      out[m++] = e;
      have_ctmp = 1;
    } else if (has_prefix(e, "DISABLE_AUTOUPDATER=")) {
      out[m++] = e;
      have_auto = 1;
    } else if (has_prefix(e, "SSL_CERT_FILE=")) {
      out[m++] = e;
      have_ssl = 1;
    } else {
      out[m++] = e;
    }
  }
  if (!have_preload) {
    out[m++] = kPreload;
  }
  if (!have_exec) {
    out[m++] = exec_entry;
  }
  if (!have_tmp) {
    out[m++] = kTmp;
  }
  if (!have_ctmp) {
    out[m++] = kCTmp;
  }
  if (!have_auto) {
    out[m++] = kAuto;
  }
  if (!have_ssl) {
    out[m++] = kSsl;
  }
  out[m] = 0;
  return 1;
}

static const char *redirect_path(const char *path) {
  return has_prefix(path, kBinDir) ? path : path;
}

typedef int (*execve_fn)(const char *, char *const *, char *const *);
typedef int (*spawn_fn)(int *, const char *, const void *, const void *,
                        char *const *, char *const *);

static int run_exec(execve_fn real, const char *path, char *const argv[],
                    char *const envp[]) {
  if (!has_prefix(path, kBinDir)) {
    return real(path, argv, envp);
  }
  char exec_entry[PATH_MAX_LEN];
  for (int i = 0; i < PATH_MAX_LEN; i++) {
    exec_entry[i] = 0;
  }
  if (!build_exec_entry(exec_entry, path)) {
    return real(path, argv, envp);
  }
  const char *buf[MAX_ENV_ENTRIES + 8];
  if (!rewrite_env(envp, buf, MAX_ENV_ENTRIES, exec_entry)) {
    return real(path, argv, envp);
  }
  return real(redirect_path(path), argv, (char *const *)buf);
}

int execve(const char *path, char *const argv[], char *const envp[]) {
  static execve_fn real = 0;
  if (real == 0) {
    real = (execve_fn)dlsym(RTLD_NEXT, "execve");
  }
  if (real == 0) {
    return -1;
  }
  return run_exec(real, path, argv, envp);
}

int execvpe(const char *file, char *const argv[], char *const envp[]) {
  static execve_fn real = 0;
  if (real == 0) {
    real = (execve_fn)dlsym(RTLD_NEXT, "execvpe");
  }
  if (real == 0) {
    return -1;
  }
  return run_exec(real, file, argv, envp);
}

static int run_spawn(spawn_fn real, int *pid, const char *path,
                     const void *file_actions, const void *attrp,
                     char *const argv[], char *const envp[]) {
  if (!has_prefix(path, kBinDir)) {
    return real(pid, path, file_actions, attrp, argv, envp);
  }
  char exec_entry[PATH_MAX_LEN];
  for (int i = 0; i < PATH_MAX_LEN; i++) {
    exec_entry[i] = 0;
  }
  if (!build_exec_entry(exec_entry, path)) {
    return real(pid, path, file_actions, attrp, argv, envp);
  }
  const char *buf[MAX_ENV_ENTRIES + 8];
  if (!rewrite_env(envp, buf, MAX_ENV_ENTRIES, exec_entry)) {
    return real(pid, path, file_actions, attrp, argv, envp);
  }
  return real(pid, redirect_path(path), file_actions, attrp, argv,
              (char *const *)buf);
}

int posix_spawn(int *pid, const char *path, const void *file_actions,
                const void *attrp, char *const argv[], char *const envp[]) {
  static spawn_fn real = 0;
  if (real == 0) {
    real = (spawn_fn)dlsym(RTLD_NEXT, "posix_spawn");
  }
  if (real == 0) {
    return -1;
  }
  return run_spawn(real, pid, path, file_actions, attrp, argv, envp);
}

int posix_spawnp(int *pid, const char *file, const void *file_actions,
                 const void *attrp, char *const argv[], char *const envp[]) {
  static spawn_fn real = 0;
  if (real == 0) {
    real = (spawn_fn)dlsym(RTLD_NEXT, "posix_spawnp");
  }
  if (real == 0) {
    return -1;
  }
  return run_spawn(real, pid, file, file_actions, attrp, argv, envp);
}
