/* xmd.h — библиотека XMD-приложений KernelOS (.xapp реестр + запуск) */
#ifndef XMD_H
#define XMD_H

#define XMD_APPS_DIR   "/usr/share/xmd/apps"
#define XMD_SPLASH_STOP "/run/xmd/splash.stop"

typedef struct {
    char name[64];      /* человекочитаемое имя */
    char exec[256];     /* команда запуска */
    char icon[256];     /* путь к иконке */
    char comment[192];
    char category[128];
} XmdApp;

/* инициализация приложения: локаль ru_RU.UTF-8, принимает -xmd-name NAME */
int xmd_app_init(int *argc, char ***argv);

/* список приложений из /usr/share/xmd/apps/*.xapp; count=NULL допустим */
XmdApp *xmd_app_list(int *count);

/* запуск по указателю */
int xmd_app_run(const XmdApp *app);

/* запуск по имени файла (без .xapp) */
int xmd_app_run_named(const char *name);

#endif
