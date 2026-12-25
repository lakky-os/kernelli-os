/* xmd-run — запуск XMD-приложения по имени из .xapp-реестра
 *   xmd-run services   -> /usr/share/xmd/apps/services.xapp
 *   xmd-run list       -> показать все приложения
 */
#include "xmd.h"
#include <stdio.h>
#include <string.h>

int main(int argc, char **argv)
{
    xmd_app_init(&argc, &argv);
    if (argc < 2 || !strcmp(argv[1], "list")) {
        int n;
        XmdApp *l = xmd_app_list(&n);
        if (!l) { fprintf(stderr, "нет .xapp в %s\n", XMD_APPS_DIR); return 1; }
        for (int i = 0; i < n; i++)
            printf("%-12s %-24s %s\n", l[i].name, l[i].exec, l[i].comment);
        return 0;
    }
    if (xmd_app_run_named(argv[1])) {
        fprintf(stderr, "xmd-run: приложение не найдено: %s\n", argv[1]);
        return 1;
    }
    return 0;
}
