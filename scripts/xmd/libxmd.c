/* libxmd.c — реализация библиотеки XMD-приложений */
#include "xmd.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <locale.h>
#include <unistd.h>
#include <dirent.h>
#include <sys/stat.h>

static int xmd_ini(const char *path, XmdApp *a)
{
    FILE *f = fopen(path, "r");
    if (!f) return -1;
    char line[512];
    int in_sec = 0;
    memset(a, 0, sizeof *a);
    snprintf(a->name, sizeof a->name, "%s", "Без имени");
    while (fgets(line, sizeof line, f)) {
        char *s = line;
        while (*s == ' ' || *s == '\t') s++;
        if (*s == '#' || *s == ';') continue;
        if (*s == '[') { in_sec = (strncmp(s, "[XMD-App]", 9) == 0); continue; }
        if (!in_sec) continue;
        char *eq = strchr(s, '=');
        if (!eq) continue;
        *eq = 0;
        char *v = eq + 1;
        char *nl = v + strlen(v);
        while (nl > v && (nl[-1] == '\n' || nl[-1] == '\r')) *--nl = 0;
        char *k = s;
        while (*k == ' ' || *k == '\t') k++;
        char *ke = k + strlen(k);
        while (ke > k && (ke[-1] == ' ' || ke[-1] == '\t')) *--ke = 0;
        if (!strcmp(k, "Name")) snprintf(a->name, sizeof a->name, "%s", v);
        else if (!strcmp(k, "Exec")) snprintf(a->exec, sizeof a->exec, "%s", v);
        else if (!strcmp(k, "Icon")) snprintf(a->icon, sizeof a->icon, "%s", v);
        else if (!strcmp(k, "Comment")) snprintf(a->comment, sizeof a->comment, "%s", v);
        else if (!strcmp(k, "Category")) snprintf(a->category, sizeof a->category, "%s", v);
    }
    fclose(f);
    return *a->exec ? 0 : -1;
}

static int cmp_app(const void *pa, const void *pb)
{
    const XmdApp *a = pa, *b = pb;
    return strcmp(a->name, b->name);
}

XmdApp *xmd_app_list(int *count)
{
    DIR *d = opendir(XMD_APPS_DIR);
    if (!d) { if (count) *count = 0; return NULL; }
    struct dirent *e;
    XmdApp *list = NULL;
    int n = 0, cap = 0;
    while ((e = readdir(d))) {
        size_t len = strlen(e->d_name);
        if (len < 6 || strcmp(e->d_name + len - 5, ".xapp")) continue;
        char path[512];
        snprintf(path, sizeof path, XMD_APPS_DIR "/%s", e->d_name);
        XmdApp a;
        if (xmd_ini(path, &a)) continue;
        if (n == cap) { cap = cap ? cap * 2 : 8; list = realloc(list, cap * sizeof *list); }
        list[n++] = a;
    }
    closedir(d);
    if (n > 1) qsort(list, n, sizeof *list, cmp_app);
    if (count) *count = n;
    return list;
}

int xmd_app_run(const XmdApp *app)
{
    pid_t pid = fork();
    if (pid < 0) return -1;
    if (pid == 0) {
        setsid();
        execl("/bin/sh", "sh", "-c", app->exec, (char *)0);
        _exit(127);
    }
    return 0;
}

int xmd_app_run_named(const char *name)
{
    int n;
    XmdApp *l = xmd_app_list(&n);
    if (!l) return -1;
    for (int i = 0; i < n; i++) {
        if (!strcmp(l[i].name, name) ||
            !strncmp(l[i].name, name, strlen(name))) {
            int r = xmd_app_run(&l[i]);
            free(l);
            return r;
        }
    }
    free(l);
    return -1;
}

int xmd_app_init(int *argc, char ***argv)
{
    setlocale(LC_ALL, "ru_RU.UTF-8");
    if (!setlocale(LC_ALL, "ru_RU.UTF-8") && !setlocale(LC_ALL, "C.UTF-8"))
        setlocale(LC_ALL, "");
    int i = 1;
    char **v = *argv;
    while (i < *argc) {
        if (!strcmp(v[i], "-xmd-name") && i + 1 < *argc) {
            setenv("XMD_APP_NAME", v[i + 1], 1);
            memmove(v + i, v + i + 2, (*argc - i - 2) * sizeof *v);
            *argc -= 2;
        } else i++;
    }
    return 0;
}
