/*
 * uname-shim - LD_PRELOAD interposer that reports kernel release "5.10.0".
 *
 * Claude Code ships a Bun-compiled glibc ELF. Bun's HTTP event loop takes an
 * epoll_pwait2 path on kernels >= 5.11 that segfaults on Android (bun#32489),
 * and it picks the path from the kernel version returned by uname(). Reporting
 * a pre-5.11 kernel sends it through the working epoll_pwait path instead.
 *
 * Built freestanding (-nostdlib) so it has no libc dependency and loads under
 * Termux's glibc loader. The raw syscall avoids recursing into the symbol this
 * file interposes. 5.10 is the highest pre-5.11 release, keeping every other
 * kernel feature.
 *
 * aarch64 Termux only: __NR_uname and the svc convention are baked in.
 */

/* glibc struct utsname: six 65-byte fields. */
#define UTS_LEN 65
struct utsname {
  char sysname[UTS_LEN];
  char nodename[UTS_LEN];
  char release[UTS_LEN];
  char version[UTS_LEN];
  char machine[UTS_LEN];
  char domainname[UTS_LEN];
};

static long raw_uname(struct utsname *buf) {
  register long x8 __asm__("x8") = 160; /* __NR_uname on aarch64 */
  register long x0 __asm__("x0") = (long)buf;
  __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8) : "memory");
  return x0;
}

int uname(struct utsname *buf) {
  if (raw_uname(buf) != 0) {
    return -1;
  }
  static const char release[] = "5.10.0";
  for (unsigned i = 0; i < sizeof(release); i++) {
    buf->release[i] = release[i];
  }
  return 0;
}
