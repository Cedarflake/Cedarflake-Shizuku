// Keep struct stat, errno, open flags and atomic exchange inside the host ABI.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/xattr.h>
#include <unistd.h>
#ifdef __APPLE__
#include <copyfile.h>
#elif defined(__linux__)
#include <sys/syscall.h>
#include <sys/sysmacros.h>
#endif

#define EXPORT __attribute__((visibility("default"), used))

typedef struct {
  int64_t device;
  int64_t inode;
  int64_t size;
  int64_t modified_ms;
  int64_t changed_ns;
  int64_t links;
  int64_t mode;
  int64_t birth_ns;
  int64_t modified_ns;
} FileInfo;

EXPORT int shizuku_inspect(const char* path, int fd, FileInfo* result) {
#if defined(__linux__) && defined(SYS_statx) && defined(STATX_BTIME)
  // Use one snapshot for identity and birth time. Older kernels, restricted
  // environments and filesystems without statx still have lstat below.
  if (fd < 0) {
    struct statx x;
    const unsigned int required = STATX_TYPE | STATX_MODE | STATX_NLINK |
                                  STATX_INO | STATX_SIZE | STATX_MTIME | STATX_CTIME;
    if (syscall(SYS_statx, AT_FDCWD, path, AT_SYMLINK_NOFOLLOW | AT_NO_AUTOMOUNT,
                required | STATX_BTIME, &x) == 0 &&
        (x.stx_mask & required) == required) {
      if (!S_ISREG(x.stx_mode) && !S_ISDIR(x.stx_mode)) return EINVAL;
      *result = (FileInfo){
          makedev(x.stx_dev_major, x.stx_dev_minor), x.stx_ino, x.stx_size,
          x.stx_mtime.tv_sec * 1000 + x.stx_mtime.tv_nsec / 1000000,
          x.stx_ctime.tv_sec * 1000000000LL + x.stx_ctime.tv_nsec,
          x.stx_nlink, x.stx_mode,
          (x.stx_mask & STATX_BTIME)
              ? x.stx_btime.tv_sec * 1000000000LL + x.stx_btime.tv_nsec
              : 0,
          x.stx_mtime.tv_sec * 1000000000LL + x.stx_mtime.tv_nsec};
      return 0;
    }
  }
#endif
  struct stat s;
  if ((fd < 0 ? lstat(path, &s) : fstat(fd, &s)) != 0) return errno;
  if (!S_ISREG(s.st_mode) && !S_ISDIR(s.st_mode)) return EINVAL;
#ifdef __APPLE__
  const struct timespec modified = s.st_mtimespec;
  const struct timespec changed = s.st_ctimespec;
  const int64_t birth = s.st_birthtimespec.tv_sec * 1000000000LL +
                        s.st_birthtimespec.tv_nsec;
#else
  const struct timespec modified = s.st_mtim;
  const struct timespec changed = s.st_ctim;
  const int64_t birth = 0;
#endif
  *result = (FileInfo){
      s.st_dev, s.st_ino, s.st_size,
      modified.tv_sec * 1000 + modified.tv_nsec / 1000000,
      changed.tv_sec * 1000000000LL + changed.tv_nsec, s.st_nlink, s.st_mode,
      birth, modified.tv_sec * 1000000000LL + modified.tv_nsec};
  return 0;
}

// Advisory locks protect competing Shizuku editors. Other writers need a
// second comparison of the open descriptor and directory entry before swap.
EXPORT int shizuku_lock(const char* path) {
  int fd = open(path, O_RDWR | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC);
  if (fd < 0) return errno == EACCES || errno == EROFS ? -2 : -1;
  if (flock(fd, LOCK_EX | LOCK_NB) == 0) return fd;
  close(fd);
  return -3;
}

EXPORT void shizuku_release(int fd) { close(fd); }

static int exchange(const char* path, const char* staged) {
#ifdef __APPLE__
  return renamex_np(path, staged, RENAME_SWAP);
#else
  return renameat2(AT_FDCWD, path, AT_FDCWD, staged, RENAME_EXCHANGE);
#endif
}

static int same_entry(const struct stat* a, const struct stat* b) {
  return a->st_dev == b->st_dev && a->st_ino == b->st_ino;
}

EXPORT int shizuku_exchange(const char* path, const char* staged,
                            int original, int update, int64_t changed) {
  struct stat a, b, source, replacement;
  if (fstat(original, &a) || fstat(update, &b)) return -1;
  if (!S_ISREG(a.st_mode) || !S_ISREG(b.st_mode) || a.st_nlink != 1 ||
      b.st_nlink != 1 || a.st_uid != b.st_uid || (a.st_mode & 07000)) return -2;
  if (a.st_gid != b.st_gid && fchown(update, -1, a.st_gid)) return -2;
#ifdef __APPLE__
  if (fcopyfile(original, update, NULL, COPYFILE_ACL | COPYFILE_XATTR)) return -2;
#else
  // Never silently drop ACLs or extended attributes we cannot preserve.
  if (flistxattr(original, NULL, 0) != 0 ||
      flistxattr(update, NULL, 0) != 0) return -2;
#endif
  if (fchmod(update, a.st_mode & 0777) || fsync(update)) return -1;
  FileInfo current;
  if (lstat(path, &source) || !same_entry(&a, &source) ||
      lstat(staged, &replacement) || !same_entry(&b, &replacement) ||
      shizuku_inspect(path, original, &current) ||
      current.changed_ns != changed || current.links != 1) return -3;
  if (exchange(path, staged)) return -1;
  // The displaced file remains under the private staging directory until
  // the caller has confirmed both identities and retired the old version.
  if (lstat(path, &source) || !same_entry(&b, &source)) return -3;
  if (lstat(staged, &replacement)) return -3;
  if (!same_entry(&a, &replacement)) {
    exchange(path, staged);
    return -3;
  }
  return 0;
}
