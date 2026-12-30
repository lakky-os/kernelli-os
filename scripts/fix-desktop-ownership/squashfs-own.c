// Шим владения для mksquashfs: возвращает корректные uid/gid по путям.
// Чрут собран "виртуальным root" (файлы реально z:z), поэтому mksquashfs
// без -all-root видел бы 1001. Шим подменяет владельца:
//   /home/user/**                     -> 1000:1000 (live-пользователь)
//   /var/lib/lightdm, /var/cache/...  -> 101:104  (lightdm)
//   /var/spool/mail/user              -> 1000:8   (user:mail)
//   всё остальное                     -> 0:0 (root)
#define _GNU_SOURCE
#define _FILE_OFFSET_BITS 64
#include <unistd.h>
#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <stdlib.h>
#include <dlfcn.h>
#include <sys/stat.h>

static const char *CHROOT;
static uid_t U_USER, G_USER, U_LDM, G_LDM, G_MAIL, G_MESSAGEBUS, G_TTY;

static void init(void) {
    CHROOT = getenv("OWN_CHROOT");
    if (!CHROOT) CHROOT = "/home/z/my-project/kos-build/chroot";
    U_USER = 1000; G_USER = 1000;
    U_LDM  = 101;  G_LDM  = 104;
    G_MAIL = 8;
    G_MESSAGEBUS = 997;
    G_TTY = 5;
}

static void adjust(const char *path, struct stat *st) {
    if (!CHROOT) init();
    if (!path || !st) return;
    size_t cl = strlen(CHROOT);
    if (strncmp(path, CHROOT, cl) != 0) {
        st->st_uid = 0; st->st_gid = 0;
        return;
    }
    const char *p = path + cl;
    if (strncmp(p, "/home/user", 10) == 0 &&
        (p[10] == 0 || p[10] == '/')) {
        st->st_uid = U_USER; st->st_gid = G_USER;
    } else if (strncmp(p, "/var/lib/lightdm", 16) == 0 ||
               strncmp(p, "/var/cache/lightdm", 18) == 0 ||
               strncmp(p, "/var/lib/lightdm-data", 21) == 0) {
        st->st_uid = U_LDM; st->st_gid = G_LDM;
    } else if (strcmp(p, "/var/spool/mail/user") == 0 ||
               strcmp(p, "/var/mail/user") == 0) {
        st->st_uid = U_USER; st->st_gid = G_MAIL;
    } else if (strcmp(p, "/usr/lib/dbus-1.0/dbus-daemon-launch-helper") == 0) {
        /* DBus-активация (KPMCore helper и др.) — обязателен root:messagebus */
        st->st_uid = 0; st->st_gid = G_MESSAGEBUS;
    } else if (strcmp(p, "/usr/bin/wall") == 0 ||
               strcmp(p, "/usr/bin/write") == 0 ||
               strncmp(p, "/usr/lib/x86_64-linux-gnu/utempter/", 35) == 0) {
        /* setgid tty — запись utmp */
        st->st_uid = 0; st->st_gid = G_TTY;
    } else {
        st->st_uid = 0; st->st_gid = 0;
    }
}

int stat(const char *path, struct stat *st) {
    int (*real)(const char *, struct stat *) =
        dlsym(RTLD_NEXT, "stat");
    int r = real(path, st);
    if (r == 0) adjust(path, st);
    return r;
}

int lstat(const char *path, struct stat *st) {
    int (*real)(const char *, struct stat *) =
        dlsym(RTLD_NEXT, "lstat");
    int r = real(path, st);
    if (r == 0) adjust(path, st);
    return r;
}

int fstatat(int dirfd, const char *path, struct stat *st, int flags) {
    int (*real)(int, const char *, struct stat *, int) =
        dlsym(RTLD_NEXT, "fstatat");
    int r = real(dirfd, path, st, flags);
    if (r == 0 && path) {
        char buf[4096];
        if (dirfd == AT_FDCWD || *path == '/') {
            if (*path != '/') {
                if (getcwd(buf, sizeof buf)) {
                    strncat(buf, "/", sizeof buf - strlen(buf) - 1);
                    strncat(buf, path, sizeof buf - strlen(buf) - 1);
                    adjust(buf, st);
                    return r;
                }
            } else adjust(path, st);
        }
    }
    return r;
}

int fstat(int fd, struct stat *st) {
    int (*real)(int, struct stat *) = dlsym(RTLD_NEXT, "fstat");
    int r = real(fd, st);
    if (r == 0) { st->st_uid = 0; st->st_gid = 0; }
    return r;
}
