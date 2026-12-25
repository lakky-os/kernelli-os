/* xmd-panel — Xlib-приложение панели восстановления XMD (KernelOS/IceLive)
 * Минимум служб: только X11 + Openbox. Полноэкранное синее окно, стрелки+Enter.
 * Собрано против X11 (libX11), без тулкитов.
 */
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/keysym.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>

#include "xmd_panel_blocks.h"

typedef struct { const char *ru; const char *en; int action; } ITEM;
/* 0 shell(xterm), 1 fix, 2 язык, 3 инфо, 4 ребут, 5 выход(обычная загрузка) */
static ITEM items[] = {
  { "Shell (терминал)",              "Shell (terminal)",            0 },
  { "Устранение ошибок",             "Fix problems",                1 },
  { "Информация XMD ROOT",           "XMD ROOT information",        3 },
  { "Язык / Language",               "Language / Язык",             2 },
  { "Перезагрузка",                  "Reboot",                      4 },
  { "Выход: обычная загрузка",       "Exit: normal boot",           5 },
};
#define NITEMS (int)(sizeof(items)/sizeof(items[0]))

static int lang = 0; /* 0=ru 1=en */
static const char *lang_arg = "ru";

static int run_cmd(const char *cmd) {
  pid_t p = fork();
  if (p == 0) { execl("/bin/sh", "sh", "-c", cmd, (char*)NULL); _exit(127); }
  int st; waitpid(p, &st, 0);
  return WEXITSTATUS(st);
}

static void draw_logo(Display *d, Window w, GC gc, int x0, int y0, int cell) {
  for (int r = 0; r < KGRID; r++)
    for (int c = 0; c < KGRID; c++) {
      unsigned char idx = kgrid[r][c];
      XColor col = { 0, (unsigned short)(kpal[idx][0] * 257),
                        (unsigned short)(kpal[idx][1] * 257),
                        (unsigned short)(kpal[idx][2] * 257) };
      XAllocColor(d, DefaultColormap(d, DefaultScreen(d)), &col);
      XSetForeground(d, gc, col.pixel);
      XFillRectangle(d, w, gc, x0 + c*cell, y0 + r*cell, cell, cell);
    }
}

int main(int argc, char **argv) {
  /* lang=ru|en из /proc/cmdline (передаётся BBTK) */
  FILE *f = fopen("/proc/cmdline", "r");
  if (f) {
    char buf[2048] = {0};
    fread(buf, 1, sizeof(buf)-1, f);
    fclose(f);
    char *p = strstr(buf, "lang=en");
    if (p) { lang = 1; lang_arg = "en"; }
  }
  if (argc > 1 && (!strcmp(argv[1], "en") || !strcmp(argv[1], "ru"))) {
    lang = argv[1][0] == 'e'; lang_arg = argv[1];
  }

  Display *d = XOpenDisplay(NULL);
  if (!d) { fprintf(stderr, "xmd-panel: нет DISPLAY\n"); return 1; }
  int scr = DefaultScreen(d);
  Window root = RootWindow(d, scr);
  int sw = DisplayWidth(d, scr), sh = DisplayHeight(d, scr);

  XColor bg, fg, sel_bg, sel_fg, hdr;
  Colormap cm = DefaultColormap(d, scr);
#define COL(name, var) XParseColor(d, cm, name, &var); XAllocColor(d, cm, &var)
  COL("#001038", bg);       /* тёмно-синий */
  COL("#e8e8f4", fg);       /* светлый текст */
  COL("#d8d8ec", sel_bg);
  COL("#101038", sel_fg);
  COL("#6cb2f0", hdr);
#undef COL

  Window win = XCreateSimpleWindow(d, root, 0, 0, sw, sh, 0,
                                   BlackPixel(d, scr), bg.pixel);
  XSelectInput(d, win, ExposureMask | KeyPressMask | StructureNotifyMask);
  XMapWindow(d, win);
  GC gc = XCreateGC(d, win, 0, NULL);

  Font big = XLoadFont(d, "-misc-dejavu sans mono-bold-r-normal--20-*-*-*-c-*-*-*");
  Font mid = XLoadFont(d, "-misc-dejavu sans mono-bold-r-normal--14-*-*-*-c-*-*-*");
  Font sml = XLoadFont(d, "-misc-dejavu sans mono-medium-r-normal--12-*-*-*-c-*-*-*");

  int sel = 0;
  char status[256] = "";
  int need_info = 1;

  for (;;) {
    XEvent ev;
    XNextEvent(d, &ev);
    if (ev.type == Expose || need_info) {
      need_info = 0;
      XSetForeground(d, gc, bg.pixel);
      XFillRectangle(d, win, gc, 0, 0, sw, sh);
      /* логотип K */
      draw_logo(d, win, gc, (sw - 256) / 2, 40, 16);
      /* заголовок */
      XSetFont(d, gc, big);
      XSetForeground(d, gc, hdr.pixel);
      const char *title = "XMD  -  Bridge To Bootloader To Kernel";
      XDrawString(d, win, gc, (sw - 620) / 2, 340, title, strlen(title));
      XSetFont(d, gc, sml);
      XSetForeground(d, gc, fg.pixel);
      const char *sub = lang ?
        "XMD ROOT: read-only recovery partition, spare bootloader and kernel" :
        "XMD ROOT: раздел восстановления (только чтение), запасной загрузчик и ядро";
      XDrawString(d, win, gc, (sw - 560) / 2, 365, sub, strlen(sub));

      /* панель пунктов */
      int px0 = (sw - 640) / 2, py0 = 400, ih = 34;
      for (int i = 0; i < NITEMS; i++) {
        int y = py0 + i * ih;
        if (i == sel) {
          XSetForeground(d, gc, sel_bg.pixel);
          XFillRectangle(d, win, gc, px0, y, 640, ih - 4);
          XSetFont(d, gc, mid);
          XSetForeground(d, gc, sel_fg.pixel);
        } else {
          XSetFont(d, gc, mid);
          XSetForeground(d, gc, fg.pixel);
        }
        const char *t = lang ? items[i].en : items[i].ru;
        XDrawString(d, win, gc, px0 + 12, y + ih - 14, t, strlen(t));
      }

      XSetFont(d, gc, sml);
      XSetForeground(d, gc, fg.pixel);
      const char *hint = lang ? "Arrows + Enter, Esc = quit    XMD recovery mode" :
                                "Стрелки + Enter, Esc = выход    режим восстановления XMD";
      XDrawString(d, win, gc, px0 + 12, py0 + NITEMS * ih + 18, hint, strlen(hint));
      if (status[0]) XDrawString(d, win, gc, px0 + 12, py0 + NITEMS * ih + 40, status, strlen(status));
      XFlush(d);
    }
    if (ev.type == KeyPress) {
      char buf[16] = {0};
      KeySym ks = NoSymbol;
      XLookupString(&ev.xkey, buf, sizeof(buf)-1, &ks, NULL);
      int act = -1;
      if (ks == XK_Up)   { sel = (sel + NITEMS - 1) % NITEMS; need_info = 1; }
      if (ks == XK_Down) { sel = (sel + 1) % NITEMS; need_info = 1; }
      if (ks == XK_Return || ks == XK_KP_Enter || ks == XK_space) act = items[sel].action;
      if (ks == XK_Escape) { XDestroyWindow(d, win); XCloseDisplay(d); return 0; }

      if (act == 0) { /* Shell */
        XUnmapWindow(d, win); XFlush(d);
        run_cmd("xterm +fade -bg '#001038' -fg '#e8e8f4' -T 'XMD Shell' -e /bin/bash -c "
                "'echo \"XMD Shell. Команды: xmd-fix (диагностика), xmd-info (о разделе), exit.\"; exec bash'");
        XMapWindow(d, win); need_info = 1;
      } else if (act == 1) { /* Устранение ошибок */
        XUnmapWindow(d, win); XFlush(d);
        run_cmd("xterm +fade -bg '#2b1a00' -fg '#ffd39b' -T 'XMD Fix' -e /usr/local/bin/xmd-fix; true");
        XMapWindow(d, win); need_info = 1;
      } else if (act == 2) { /* язык */
        lang ^= 1; lang_arg = lang ? "en" : "ru";
        snprintf(status, sizeof(status), "%s", lang ? "Language: English" : "Язык: Русский");
        need_info = 1;
      } else if (act == 3) { /* инфо */
        snprintf(status, sizeof(status),
          "XMD ROOT v1.0: squashfs (ro), spare vmlinuz+initrd+bootx64.efi, mode=%s, lang=%s",
          getenv("XMD_MODE") ? getenv("XMD_MODE") : "shell", lang_arg);
        need_info = 1;
      } else if (act == 4) { /* ребут */
        XCloseDisplay(d);
        run_cmd("systemctl --force reboot || reboot -f");
        return 0;
      } else if (act == 5) { /* выход в обычную загрузку */
        XCloseDisplay(d);
        run_cmd("systemctl --force reboot || reboot -f");
        return 0;
      }
    }
  }
}
