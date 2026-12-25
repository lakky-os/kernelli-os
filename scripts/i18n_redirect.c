/* i18n_redirect.c — LD_PRELOAD-шунт для localedef при сборке rootfs без chroot.
 * Перенаправляет абсолютные пути /usr/lib/locale, /usr/share/locale и /usr/i18n
 * в LOCALE_PREFIX (по умолчанию /home/z/my-project/build/rootfs).
 * Сборка: gcc -shared -fPIC -o i18n_redirect.so i18n_redirect.c -ldl
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdarg.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>

static char g_buf[4096];
static const char *g_prefix;

static const char *prefix(void)
{
    if (!g_prefix) {
        g_prefix = getenv("LOCALE_PREFIX");
        if (!g_prefix || !*g_prefix)
            g_prefix = "/home/z/my-project/build/rootfs";
    }
    return g_prefix;
}

static const char *rw(const char *path)
{
    static const char *dirs[] = { "/usr/lib/locale/", "/usr/share/locale/",
                                  "/usr/share/i18n/", "/usr/i18n/", NULL };
    int i;
    if (!path || path[0] != '/')
        return path;
    if (g_buf[0] && strncmp(g_buf, path, 4096) == 0)
        return g_buf;
    for (i = 0; dirs[i]; i++) {
        size_t n = strlen(dirs[i]);
        if (strncmp(path, dirs[i], n) == 0) {
            snprintf(g_buf, sizeof g_buf, "%s%s", prefix(), path);
            return g_buf;
        }
    }
    return path;
}

int open(const char *path, int flags, ...)
{
    static int (*real_open)(const char *, int, ...) = NULL;
    mode_t m = 0;
    va_list ap;
    if (!real_open)
        real_open = dlsym(RTLD_NEXT, "open");
    if (flags & (O_CREAT | O_TMPFILE)) {
        va_start(ap, flags);
        m = va_arg(ap, mode_t);
        va_end(ap);
    }
    return real_open(rw(path), flags, m);
}

int open64(const char *path, int flags, ...)
{
    static int (*real_open64)(const char *, int, ...) = NULL;
    mode_t m = 0;
    va_list ap;
    if (!real_open64)
        real_open64 = dlsym(RTLD_NEXT, "open64");
    if (flags & (O_CREAT | O_TMPFILE)) {
        va_start(ap, flags);
        m = va_arg(ap, mode_t);
        va_end(ap);
    }
    return real_open64(rw(path), flags, m);
}

int stat(const char *path, struct stat *st)
{
    static int (*real_stat)(const char *, struct stat *) = NULL;
    if (!real_stat)
        real_stat = dlsym(RTLD_NEXT, "stat");
    return real_stat(rw(path), st);
}

int stat64(const char *path, struct stat64 *st)
{
    static int (*real_stat64)(const char *, struct stat64 *) = NULL;
    if (!real_stat64)
        real_stat64 = dlsym(RTLD_NEXT, "stat64");
    return real_stat64(rw(path), st);
}

int lstat(const char *path, struct stat *st)
{
    static int (*real_lstat)(const char *, struct stat *) = NULL;
    if (!real_lstat)
        real_lstat = dlsym(RTLD_NEXT, "lstat");
    return real_lstat(rw(path), st);
}

int mkdir(const char *path, mode_t m)
{
    static int (*real_mkdir)(const char *, mode_t) = NULL;
    if (!real_mkdir)
        real_mkdir = dlsym(RTLD_NEXT, "mkdir");
    return real_mkdir(rw(path), m);
}

int access(const char *path, int mode)
{
    static int (*real_access)(const char *, int) = NULL;
    if (!real_access)
        real_access = dlsym(RTLD_NEXT, "access");
    return real_access(rw(path), mode);
}
