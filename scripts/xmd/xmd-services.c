/* xmd-services.c — Службы системы (Kernelli OS/XMD)
 * Настоящая X11-программа: список служб systemd со статусом,
 * запуск/остановка/перезапуск. Xlib + Xft (DejaVu Sans, кириллица).
 * Сборка: gcc -O2 $(pkgconf --cflags x11 xft fontconfig) \
 *             xmd-services.c -o xmd-services $(pkgconf --libs x11 xft fontconfig)
 */
#include <X11/Xlib.h>
#include <X11/Xatom.h>
#include <X11/Xutil.h>
#include <X11/keysym.h>
#include <X11/Xft/Xft.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <ctype.h>
#include <dirent.h>
#include <unistd.h>
#include <errno.h>

#define ROW_H     26
#define TOP_H     64
#define BTN_H     32
#define MAX_UNITS 96

typedef struct {
    char name[128];   /* имя юнита без .service */
    char desc[192];   /* Description из файла юнита */
    char state[16];   /* active / inactive / failed / unknown */
} Unit;

static Unit units[MAX_UNITS];
static int  nunits = 0;
static int  sel = -1;
static int  win_w = 700, win_h = 480;
static int  btn_x[4], btn_y[4], btn_w[4], btn_h[4];
static char statusbar[256] = "";

static Display  *dpy;
static Window    win;
static Pixmap    pmap;
static GC        gc;
static XftDraw  *xdraw;
static XftFont  *f_title, *f_item, *f_btn, *f_small;
static XftColor  c_bg, c_fg, c_muted, c_selbg, c_border, c_ok, c_err, c_btn;

/* ---------- утилиты ---------- */
static void redraw(void);

static void set_status(const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(statusbar, sizeof statusbar, fmt, ap);
    va_end(ap);
}

/* число unicode-символов в UTF-8 строке (для центровки кнопок) */
static int utf8len(const char *s) {
    int n = 0;
    while (*s) {
        if ((*s & 0xC0) != 0x80) n++;
        s++;
    }
    return n;
}

/* Description= из файла юнита */
static void unit_desc(const char *unit, char *out, size_t n) {
    static const char *dirs[] = {
        "/etc/systemd/system/", "/usr/lib/systemd/system/",
        "/lib/systemd/system/", NULL
    };
    char path[512], line[512];
    out[0] = 0;
    for (int i = 0; dirs[i]; i++) {
        snprintf(path, sizeof path, "%s%s", dirs[i], unit);
        FILE *f = fopen(path, "r");
        if (!f) continue;
        while (fgets(line, sizeof line, f)) {
            if (!strncmp(line, "Description=", 12)) {
                char *p = line + 12;
                p[strcspn(p, "\r\n")] = 0;
                snprintf(out, n, "%s", p);
                fclose(f);
                return;
            }
        }
        fclose(f);
    }
    if (!out[0]) snprintf(out, n, "%s", "служебный юнит systemd");
}

/* systemctl is-active */
static void unit_state(const char *unit, char *out, size_t n) {
    char cmd[256];
    snprintf(cmd, sizeof cmd, "/bin/systemctl is-active %s.service 2>/dev/null", unit);
    FILE *p = popen(cmd, "r");
    if (!p) { snprintf(out, n, "unknown"); return; }
    char buf[64] = "";
    size_t got = fread(buf, 1, sizeof buf - 1, p);
    pclose(p);
    (void)got;
    buf[strcspn(buf, "\r\n")] = 0;
    if (buf[0]) snprintf(out, n, "%s", buf);
    else        snprintf(out, n, "unknown");
}

static int cmp_unit(const void *a, const void *b) {
    return strcmp(((const Unit *)a)->name, ((const Unit *)b)->name);
}

static void refresh_units(void) {
    nunits = 0;
    static const char *wants[] = {
        "/etc/systemd/system/multi-user.target.wants",
        "/etc/systemd/system/graphical.target.wants",
        "/etc/systemd/system",           /* локальные юниты */
        NULL
    };
    for (int d = 0; wants[d] && nunits < MAX_UNITS; d++) {
        DIR *dir = opendir(wants[d]);
        if (!dir) continue;
        struct dirent *e;
        while ((e = readdir(dir)) && nunits < MAX_UNITS) {
            size_t len = strlen(e->d_name);
            if (len < 9 || strcmp(e->d_name + len - 8, ".service")) continue;
            char name[128];
            snprintf(name, sizeof name, "%.*s", (int)(len - 8), e->d_name);
            int dup = 0;
            for (int i = 0; i < nunits; i++)
                if (!strcmp(units[i].name, name)) { dup = 1; break; }
            if (dup) continue;
            /* юниты, замаскированные в /dev/null, в списке не показываем */
            char lp[512], lt[256] = "";
            snprintf(lp, sizeof lp, "%s/%s", wants[d], e->d_name);
            ssize_t rl = readlink(lp, lt, sizeof lt - 1);
            if (rl > 0) { lt[rl] = 0; if (strstr(lt, "/dev/null")) continue; }
            snprintf(units[nunits].name, 128, "%s", name);
            unit_desc(e->d_name, units[nunits].desc, 192);
            unit_state(name, units[nunits].state, 16);
            nunits++;
        }
        closedir(dir);
    }
    qsort(units, nunits, sizeof(Unit), cmp_unit);
    sel = (nunits > 0) ? 0 : -1;
}

static void do_action(const char *verb) {
    if (sel < 0 || sel >= nunits) { set_status("Служба не выбрана"); return; }
    char cmd[320];
    if (geteuid() == 0)
        snprintf(cmd, sizeof cmd, "/bin/systemctl %s %s.service >/dev/null 2>&1",
                 verb, units[sel].name);
    else
        snprintf(cmd, sizeof cmd, "sudo /bin/systemctl %s %s.service >/dev/null 2>&1",
                 verb, units[sel].name);
    set_status("%s: %s.service...", verb, units[sel].name);
    redraw();
    XFlush(dpy);
    int rc = system(cmd);
    (void)rc;
    unit_state(units[sel].name, units[sel].state, 16);
    set_status("%s %s.service: выполнено (текущее состояние: %s)",
               verb, units[sel].name, units[sel].state);
    redraw();
}

/* ---------- отрисовка ---------- */
static void draw_text(int x, int y, const char *s, XftFont *f, XftColor *c) {
    XftDrawStringUtf8(xdraw, c, f, x, y, (const FcChar8 *)s, strlen(s));
}

static void redraw(void) {
    XGCValues gv = { .foreground = WhitePixel(dpy, DefaultScreen(dpy)) };
    XSetForeground(dpy, gc, gv.foreground);
    XFillRectangle(dpy, pmap, gc, 0, 0, win_w, win_h);

    /* фон и рамка */
    XSetForeground(dpy, gc, c_bg.pixel);
    XFillRectangle(dpy, pmap, gc, 0, 0, win_w, win_h);
    XSetForeground(dpy, gc, c_border.pixel);
    XDrawLine(dpy, pmap, gc, 0, TOP_H - 6, win_w, TOP_H - 6);
    XDrawLine(dpy, pmap, gc, 0, win_h - BTN_H - 14, win_w, win_h - BTN_H - 14);

    /* заголовок */
    draw_text(16, 30, "Службы системы — XMD", f_title, &c_fg);
    draw_text(16, 50, "Kernelli OS: службы systemd этого компьютера", f_small, &c_muted);

    /* список */
    int list_h = win_h - TOP_H - BTN_H - 18;
    int rows = list_h / ROW_H;
    XRectangle clip = { 0, TOP_H, (unsigned short)win_w,
                         (unsigned short)(win_h - TOP_H - BTN_H - 14) };
    XSetClipRectangles(dpy, gc, 0, 0, &clip, 1, YXBanded);
    for (int i = 0; i < nunits; i++) {
        if (i >= rows) break;
        int ry = TOP_H + i * ROW_H;
        if (i == sel) {
            XSetForeground(dpy, gc, c_selbg.pixel);
            XFillRectangle(dpy, pmap, gc, 8, ry, win_w - 16, ROW_H - 2);
        }
        char buf[256];
        snprintf(buf, sizeof buf, "%.32s.service", units[i].name);
        draw_text(16, ry + 18, buf, f_item, &c_fg);
        if (units[i].desc[0]) {
            snprintf(buf, sizeof buf, "%.52s", units[i].desc);
            draw_text(250, ry + 18, buf, f_small, &c_muted);
        }
        int active = !strcmp(units[i].state, "active");
        snprintf(buf, sizeof buf, "%s", units[i].state);
        draw_text(win_w - 110, ry + 18, buf, f_small, active ? &c_ok : &c_err);
    }
    XSetClipMask(dpy, gc, None);

    /* кнопки */
    const char *labels[] = { "Запустить", "Остановить", "Перезапустить", "Обновить" };
    int bw = (win_w - 16 * 5) / 4;
    int by = win_h - BTN_H - 6;
    for (int i = 0; i < 4; i++) {
        int bx = 16 + i * (bw + 16);
        XSetForeground(dpy, gc, c_btn.pixel);
        XFillRectangle(dpy, pmap, gc, bx, by, bw, BTN_H);
        XSetForeground(dpy, gc, c_border.pixel);
        XDrawRectangle(dpy, pmap, gc, bx, by, bw, BTN_H);
        int tw = utf8len(labels[i]) * (f_btn->max_advance_width - 4);
        if (tw > bw - 10) tw = bw - 10;
        draw_text(bx + (bw - tw) / 2, by + BTN_H / 2 + 5, labels[i], f_btn, &c_fg);
        btn_x[i] = bx; btn_y[i] = by; btn_w[i] = bw; btn_h[i] = BTN_H;
    }

    /* статусбар */
    draw_text(16, win_h - 2, statusbar[0] ? statusbar : "Выберите службу и действие", f_small, &c_muted);

    XCopyArea(dpy, pmap, win, gc, 0, 0, win_w, win_h, 0, 0);
}

/* ---------- главное ---------- */
int main(int argc, char **argv) {
    (void)argc; (void)argv;
    dpy = XOpenDisplay(NULL);
    if (!dpy) { fprintf(stderr, "xmd-services: нет соединения с X-сервером\n"); return 1; }

    int scr = DefaultScreen(dpy);
    win_w = DisplayWidth(dpy, scr) / 2;
    win_h = DisplayHeight(dpy, scr) * 3 / 4;
    if (win_w > 760) win_w = 760;
    if (win_h > 520) win_h = 520;

    win = XCreateSimpleWindow(dpy, RootWindow(dpy, scr), 60, 60,
                              win_w, win_h, 1,
                              BlackPixel(dpy, scr), WhitePixel(dpy, scr));
    XSelectInput(dpy, win, ExposureMask | ButtonPressMask | KeyPressMask | StructureNotifyMask);

    /* UTF-8 имя окна */
    Atom netname = XInternAtom(dpy, "_NET_WM_NAME", False);
    Atom utf8 = XInternAtom(dpy, "UTF8_STRING", False);
    const char *title = "Службы системы — XMD (Kernelli OS)";
    XChangeProperty(dpy, win, netname, utf8, 8, PropModeReplace,
                    (const unsigned char *)title, strlen(title));
    XStoreName(dpy, win, title);
    Atom del = XInternAtom(dpy, "WM_DELETE_WINDOW", False);
    XSetWMProtocols(dpy, win, &del, 1);

    pmap = XCreatePixmap(dpy, win, win_w, win_h,
                         DefaultDepth(dpy, scr));
    gc = XCreateGC(dpy, win, 0, NULL);
    xdraw = XftDrawCreate(dpy, pmap, DefaultVisual(dpy, scr), DefaultColormap(dpy, scr));

    f_title = XftFontOpenName(dpy, scr, "DejaVu Sans-12:weight=bold");
    f_item  = XftFontOpenName(dpy, scr, "DejaVu Sans-11");
    f_btn   = XftFontOpenName(dpy, scr, "DejaVu Sans-11");
    f_small = XftFontOpenName(dpy, scr, "DejaVu Sans-10");
    if (!f_title || !f_item || !f_btn || !f_small) {
        f_title = f_item = f_btn = f_small = XftFontOpenName(dpy, scr, "DejaVu Sans-10");
    }

    XRenderColor rc;
    struct { XftColor *c; const char *hex; } cols[] = {
        { &c_bg,     "#ffffff" }, { &c_fg,     "#000000" },
        { &c_muted,  "#8a8a8a" }, { &c_selbg,  "#e8e8e8" },
        { &c_border, "#b4b4b4" }, { &c_ok,     "#1a7a1a" },
        { &c_err,    "#a03030" }, { &c_btn,    "#f2f2f2" },
    };
    for (unsigned long i = 0; i < sizeof cols / sizeof cols[0]; i++) {
        unsigned r, g, b;
        sscanf(cols[i].hex + 1, "%02x%02x%02x", &r, &g, &b);
        rc.red = (r << 8) | r; rc.green = (g << 8) | g; rc.blue = (b << 8) | b;
        rc.alpha = 0xffff;
        XftColorAllocValue(dpy, DefaultVisual(dpy, scr), DefaultColormap(dpy, scr),
                           &rc, cols[i].c);
    }

    refresh_units();
    set_status("Служб найдено: %d", nunits);
    redraw();
    XMapWindow(dpy, win);

    XEvent ev;
    int running = 1;
    while (running) {
        XNextEvent(dpy, &ev);
        switch (ev.type) {
        case Expose:
            if (ev.xexpose.count == 0) redraw();
            break;
        case ConfigureNotify:
            if (ev.xconfigure.width != win_w || ev.xconfigure.height != win_h) {
                win_w = ev.xconfigure.width;
                win_h = ev.xconfigure.height;
                XFreePixmap(dpy, pmap);
                pmap = XCreatePixmap(dpy, win, win_w, win_h, DefaultDepth(dpy, scr));
                XftDrawChange(xdraw, pmap);
                redraw();
            }
            break;
        case ButtonPress: {
            int x = ev.xbutton.x, y = ev.xbutton.y;
            int handled = 0;
            for (int i = 0; i < 4; i++) {
                if (x >= btn_x[i] && x <= btn_x[i] + btn_w[i] &&
                    y >= btn_y[i] && y <= btn_y[i] + btn_h[i]) {
                    switch (i) {
                    case 0: do_action("start");    break;
                    case 1: do_action("stop");     break;
                    case 2: do_action("restart");  break;
                    case 3: refresh_units();
                            set_status("Обновлено: служб %d", nunits);
                            redraw();
                            break;
                    }
                    handled = 1;
                    break;
                }
            }
            if (!handled) {
                int row = (y - TOP_H) / ROW_H;
                if (row >= 0 && row < nunits) { sel = row; redraw(); }
            }
            break;
        }
        case KeyPress: {
            KeySym k = XLookupKeysym(&ev.xkey, 0);
            if (k == XK_Escape || k == XK_q || k == XK_Q) running = 0;
            else if (k == XK_r || k == XK_R) { refresh_units(); set_status("Обновлено: служб %d", nunits); redraw(); }
            else if (k == XK_Down && sel < nunits - 1) { sel++; redraw(); }
            else if (k == XK_Up && sel > 0) { sel--; redraw(); }
            break;
        }
        case ClientMessage:
            if ((Atom)ev.xclient.data.l[0] == del) running = 0;
            break;
        }
    }

    XftDrawDestroy(xdraw);
    XFreePixmap(dpy, pmap);
    XFreeGC(dpy, gc);
    XCloseDisplay(dpy);
    return 0;
}
