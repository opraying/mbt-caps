// Programs on macOS and Linux: posix_spawn with a pipe for each stream. The
// parent's ends never block, so reading while the program runs is one poll.
#if defined(__APPLE__)
#define _DARWIN_C_SOURCE
#include <TargetConditionals.h>
#if TARGET_OS_OSX
#define CAPS_PROCESS_POSIX 1
#endif
#elif defined(__linux__) && !defined(__ANDROID__)
#define _GNU_SOURCE
#define CAPS_PROCESS_POSIX 1
#endif
#include <moonbit.h>
#include <stdint.h>

#if defined(CAPS_PROCESS_POSIX)
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <spawn.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

extern char **environ;

static void process_i32_le(uint8_t *dst, int32_t v) {
  uint32_t u = (uint32_t)v;
  for (int i = 0; i < 4; i++) dst[i] = (uint8_t)(u >> (8 * i));
}

// A pipe that programs started meanwhile do not inherit.
static int process_pipe(int fds[2]) {
#if defined(__linux__)
  return pipe2(fds, O_CLOEXEC);
#else
  if (pipe(fds) != 0) return -1;
  fcntl(fds[0], F_SETFD, FD_CLOEXEC);
  fcntl(fds[1], F_SETFD, FD_CLOEXEC);
  return 0;
#endif
}

static void process_unblock(int fd) {
  int fl = fcntl(fd, F_GETFL);
  if (fl >= 0) fcntl(fd, F_SETFL, fl | O_NONBLOCK);
}

// Pointers to the `count` strings in `nul`, each ending in a zero byte.
static char **process_strings(const char *nul, int32_t len, int32_t count, size_t room) {
  char **out = (char **)calloc((size_t)count + room + 1, sizeof(char *));
  if (!out) return NULL;
  const char *p = nul;
  const char *end = nul + len;
  for (int32_t i = 0; i < count; i++) {
    const char *z = p < end ? memchr(p, 0, (size_t)(end - p)) : NULL;
    if (!z) {
      free(out);
      return NULL;
    }
    out[i] = (char *)p;
    p = z + 1;
  }
  return out;
}

static size_t process_name_len(const char *entry) {
  const char *eq = strchr(entry, '=');
  return eq ? (size_t)(eq - entry) : strlen(entry);
}

MOONBIT_FFI_EXPORT int32_t caps_posix_process_supported(void) { return 1; }

// Writes stdin, stdout, stderr and the process id to `out_meta` (4 x i32) and
// returns 0, or the negative errno.
MOONBIT_FFI_EXPORT int32_t caps_posix_process_spawn(
    moonbit_bytes_t argv_b, int32_t argc, moonbit_bytes_t env_b, int32_t envc,
    int32_t clear_env, moonbit_bytes_t cwd_b, int32_t own_group,
    moonbit_bytes_t out_meta) {
  if (argc < 1 || envc < 0 || Moonbit_array_length(out_meta) < 16) return -EINVAL;
  char **argv = process_strings((const char *)argv_b, Moonbit_array_length(argv_b), argc, 0);
  if (!argv) return -EINVAL;
  size_t inherited = 0;
  if (!clear_env) while (environ && environ[inherited]) inherited++;
  char **env = process_strings((const char *)env_b, Moonbit_array_length(env_b), envc, inherited);
  if (!env) {
    free(argv);
    return -EINVAL;
  }
  size_t n = (size_t)envc;
  for (size_t i = 0; i < inherited; i++) {
    size_t len = process_name_len(environ[i]);
    int replaced = 0;
    for (int32_t j = 0; j < envc && !replaced; j++) {
      replaced = process_name_len(env[j]) == len && memcmp(env[j], environ[i], len) == 0;
    }
    if (!replaced) env[n++] = environ[i];
  }

  int in[2] = {-1, -1}, out[2] = {-1, -1}, err[2] = {-1, -1};
  int rc = 0;
  pid_t pid = -1;
  if (process_pipe(in) != 0 || process_pipe(out) != 0 || process_pipe(err) != 0) rc = errno;
  if (rc == 0) {
    posix_spawn_file_actions_t acts;
    posix_spawnattr_t attr;
    posix_spawn_file_actions_init(&acts);
    posix_spawnattr_init(&attr);
    posix_spawn_file_actions_adddup2(&acts, in[0], 0);
    posix_spawn_file_actions_adddup2(&acts, out[1], 1);
    posix_spawn_file_actions_adddup2(&acts, err[1], 2);
    if (Moonbit_array_length(cwd_b) > 0 && cwd_b[0] != 0) {
      rc = posix_spawn_file_actions_addchdir_np(&acts, (const char *)cwd_b);
    }
    short flags = POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF;
    sigset_t none, defaults;
    sigemptyset(&none);
    sigemptyset(&defaults);
    sigaddset(&defaults, SIGPIPE);
    posix_spawnattr_setsigmask(&attr, &none);
    posix_spawnattr_setsigdefault(&attr, &defaults);
    if (own_group) {
      flags |= POSIX_SPAWN_SETPGROUP;
      posix_spawnattr_setpgroup(&attr, 0);
    }
#if defined(__APPLE__)
    flags |= POSIX_SPAWN_CLOEXEC_DEFAULT;
#endif
    posix_spawnattr_setflags(&attr, flags);
    if (rc == 0) rc = posix_spawnp(&pid, argv[0], &acts, &attr, argv, env);
    posix_spawn_file_actions_destroy(&acts);
    posix_spawnattr_destroy(&attr);
  }
  free(argv);
  free(env);
  if (in[0] >= 0) close(in[0]);
  if (out[1] >= 0) close(out[1]);
  if (err[1] >= 0) close(err[1]);
  if (rc != 0) {
    if (in[1] >= 0) close(in[1]);
    if (out[0] >= 0) close(out[0]);
    if (err[0] >= 0) close(err[0]);
    return -rc;
  }
  process_unblock(in[1]);
  process_unblock(out[0]);
  process_unblock(err[0]);
#if defined(__APPLE__)
  fcntl(in[1], F_SETNOSIGPIPE, 1);
#endif
  process_i32_le(out_meta, in[1]);
  process_i32_le(out_meta + 4, out[0]);
  process_i32_le(out_meta + 8, err[0]);
  process_i32_le(out_meta + 12, (int32_t)pid);
  return 0;
}

// What is there now, at most `max` bytes. `out_open[0]` becomes 0 at the end of
// the stream.
MOONBIT_FFI_EXPORT moonbit_bytes_t caps_posix_process_read(int32_t fd, int32_t max,
                                                           moonbit_bytes_t out_open) {
  uint8_t buf[16384];
  if (max <= 0 || fd < 0) return moonbit_make_bytes(0, 0);
  if (max > (int32_t)sizeof(buf)) max = (int32_t)sizeof(buf);
  ssize_t n;
  do n = read(fd, buf, (size_t)max);
  while (n < 0 && errno == EINTR);
  if (n == 0 || (n < 0 && errno != EAGAIN && errno != EWOULDBLOCK)) out_open[0] = 0;
  if (n <= 0) return moonbit_make_bytes(0, 0);
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)n);
  memcpy(out, buf, (size_t)n);
  return out;
}

// Bytes taken, 0 when the pipe is full, or the negative errno.
MOONBIT_FFI_EXPORT int32_t caps_posix_process_write(int32_t fd, moonbit_bytes_t data) {
  int32_t len = Moonbit_array_length(data);
  if (fd < 0) return -EPIPE;
  if (len == 0) return 0;
#if defined(__linux__)
  // A program that is gone answers with SIGPIPE; take it as the error it is.
  sigset_t pipe_set, before, pending;
  sigemptyset(&pipe_set);
  sigaddset(&pipe_set, SIGPIPE);
  sigpending(&pending);
  int had = sigismember(&pending, SIGPIPE);
  pthread_sigmask(SIG_BLOCK, &pipe_set, &before);
#endif
  ssize_t n;
  do n = write(fd, data, (size_t)len);
  while (n < 0 && errno == EINTR);
  int e = n < 0 ? errno : 0;
#if defined(__linux__)
  if (e == EPIPE && !had) {
    struct timespec zero = {0, 0};
    sigtimedwait(&pipe_set, NULL, &zero);
  }
  pthread_sigmask(SIG_SETMASK, &before, NULL);
#endif
  if (e == EAGAIN || e == EWOULDBLOCK) return 0;
  return e ? -e : (int32_t)n;
}

// Wait until one of the streams has something, for at most `ms`. A stream that
// is done is given as -1.
MOONBIT_FFI_EXPORT void caps_posix_process_poll(int32_t out_fd, int32_t err_fd, int32_t ms) {
  struct pollfd fds[2] = {{out_fd, POLLIN, 0}, {err_fd, POLLIN, 0}};
  poll(fds, 2, ms);
}

MOONBIT_FFI_EXPORT double caps_posix_process_now_ms(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (double)t.tv_sec * 1000.0 + (double)t.tv_nsec / 1e6;
}

// 1 once the program has ended, with its exit code (or minus the signal).
MOONBIT_FFI_EXPORT int32_t caps_posix_process_try_wait(int32_t pid, moonbit_bytes_t out_code) {
  int st = 0;
  pid_t r;
  do r = waitpid((pid_t)pid, &st, WNOHANG);
  while (r < 0 && errno == EINTR);
  if (r == 0) return 0;
  int32_t code = -1;
  if (r > 0) {
    if (WIFEXITED(st)) code = WEXITSTATUS(st);
    else if (WIFSIGNALED(st)) code = -WTERMSIG(st);
    else return 0;
  }
  process_i32_le(out_code, code);
  return 1;
}

MOONBIT_FFI_EXPORT int32_t caps_posix_process_kill(int32_t pid, int32_t group) {
  if (pid <= 1) return 0;
  return kill(group ? -(pid_t)pid : (pid_t)pid, SIGKILL) == 0;
}

MOONBIT_FFI_EXPORT void caps_posix_process_close(int32_t fd) {
  if (fd >= 0) close(fd);
}

#else

MOONBIT_FFI_EXPORT int32_t caps_posix_process_supported(void) { return 0; }
MOONBIT_FFI_EXPORT int32_t caps_posix_process_spawn(moonbit_bytes_t a, int32_t b, moonbit_bytes_t c,
                                                    int32_t d, int32_t e, moonbit_bytes_t f,
                                                    int32_t g, moonbit_bytes_t h) {
  (void)a; (void)b; (void)c; (void)d; (void)e; (void)f; (void)g; (void)h;
  return -1;
}
MOONBIT_FFI_EXPORT moonbit_bytes_t caps_posix_process_read(int32_t a, int32_t b, moonbit_bytes_t c) {
  (void)a; (void)b;
  c[0] = 0;
  return moonbit_make_bytes(0, 0);
}
MOONBIT_FFI_EXPORT int32_t caps_posix_process_write(int32_t a, moonbit_bytes_t b) {
  (void)a; (void)b;
  return -1;
}
MOONBIT_FFI_EXPORT void caps_posix_process_poll(int32_t a, int32_t b, int32_t c) {
  (void)a; (void)b; (void)c;
}
MOONBIT_FFI_EXPORT double caps_posix_process_now_ms(void) { return 0.0; }
MOONBIT_FFI_EXPORT int32_t caps_posix_process_try_wait(int32_t a, moonbit_bytes_t b) {
  (void)a; (void)b;
  return 1;
}
MOONBIT_FFI_EXPORT int32_t caps_posix_process_kill(int32_t a, int32_t b) {
  (void)a; (void)b;
  return 0;
}
MOONBIT_FFI_EXPORT void caps_posix_process_close(int32_t a) { (void)a; }

#endif
