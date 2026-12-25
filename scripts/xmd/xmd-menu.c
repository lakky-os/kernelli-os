/* xmd-menu — всплывающее меню приложений KernelOS для панели tint2 (Xft-рендер). */
#include "xmd.h"
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/keysym.h>
#include <stdarg.h>
#include <X11/Xft/Xft.h>
#include <fontconfig/fontconfig.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>

static FILE *g_log;
static void L(const char *fmt, ...)
{
    if (!g_log) g_log = fopen("/tmp/xmd-menu.log", "a");
    if (!g_log) return;
    va_list ap; va_start(ap, fmt);
    vfprintf(g_log, fmt, ap);
    va_end(ap);
    fputc('\n', g_log);
    fflush(g_log);
}

#define PANEL_H_DEFAULT 34
#define MENU_W 300
#define ITEM_H 42

typedef struct {
    Display *d;
    Window w;
    XftDraw *draw;
    XftColor c_bg, c_border, c_hi, c_text, c_hi_text;
    XftFont *font;
    Visual *vis;
    Colormap cm;
    XmdApp *apps;
    int n;
} MenuCtx;

static unsigned long cat_color(const char *cat)
{
    if (strstr(cat, "Utility")) return 0x4e9a4e;
    if (strstr(cat, "Terminal")) return 0x8f5902;
    if (strstr(cat, "System")) return 0x3b6ea5;
    return 0x3b6ea5;
}

static void draw_menu(MenuCtx *m, int hi, int w_, int h_)
{
    XftColor *bg = &m->c_bg, *br = &m->c_border, *hi_ = &m->c_hi,
             *tx = &m->c_text, *htx = &m->c_hi_text;
    XftColor border = *br;
    /* рамка */
    XftDrawRect(m->draw, bg, 0, 0, w_, h_);
    XftDrawRect(m->draw, &border, 0, 0, w_, 1);
    XftDrawRect(m->draw, &border, 0, h_ - 1, w_, 1);
    XftDrawRect(m->draw, &border, 0, 0, 1, h_);
    XftDrawRect(m->draw, &border, w_ - 1, 0, 1, h_);
    for (int i = 0; i < m->n; i++) {
        int y = i * ITEM_H;
        if (i == hi) XftDrawRect(m->draw, hi_, 2, y + 2, w_ - 4, ITEM_H - 4);
        /* квадрат-иконка */
        XRenderColor rc;
        unsigned long c = cat_color(m->apps[i].category);
        rc.red = ((c >> 16) & 255) * 257; rc.green = ((c >> 8) & 255) * 257;
        rc.blue = (c & 255) * 257; rc.alpha = 0xFFFF;
        XftColor ic;
        XftColorAllocValue(m->d, m->vis, m->cm, &rc, &ic);
        XftDrawRect(m->draw, &ic, 12, y + 9, 24, 24);
        XRenderColor rc2 = { 16 * 257, 24 * 257, 48 * 257, 0xFFFF };
        XftColor ic2;
        XftColorAllocValue(m->d, m->vis, m->cm, &rc2, &ic2);
        XftDrawRect(m->draw, &ic2, 20, y + 17, 8, 8);
        XftColorFree(m->d, m->vis, m->cm, &ic);
        XftColorFree(m->d, m->vis, m->cm, &ic2);
        /* имя (UTF-8 через Xft) */
        XftDrawStringUtf8(m->draw, i == hi ? htx : tx, m->font, 46, y + 27,
                          (FcChar8 *)m->apps[i].name, strlen(m->apps[i].name));
    }
}

int main(void)
{
    int argc_dummy = 0; char **argv_dummy = NULL;
    xmd_app_init(&argc_dummy, &argv_dummy);

    int n;
    XmdApp *apps = xmd_app_list(&n);
    if (!apps || !n) return 1;

    Display *d = XOpenDisplay(NULL);
    if (!d) return 1;
    int scr = DefaultScreen(d);
    int sw = DisplayWidth(d, scr), sh = DisplayHeight(d, scr);
    int menu_h = n * ITEM_H + 4;
    int x = 8, y = sh - PANEL_H_DEFAULT - menu_h - 8;

    Window root = RootWindow(d, scr);
    XSetWindowAttributes wa;
    wa.override_redirect = True;
    wa.save_under = True;
    wa.background_pixel = 0x101830;
    Window w = XCreateWindow(d, root, x, y, MENU_W, menu_h, 1,
                             CopyFromParent, InputOutput, CopyFromParent,
                             CWOverrideRedirect | CWSaveUnder | CWBackPixel, &wa);
    XStoreName(d, w, "xmd-menu");

    Visual *vis = DefaultVisual(d, scr);
    Colormap cm = DefaultColormap(d, scr);
    XftDraw *draw = XftDrawCreate(d, w, vis, cm);

    XftColor c_bg, c_border, c_hi, c_text, c_hi_text;
    XRenderColor rc;
    rc.red = 16 * 257; rc.green = 24 * 257; rc.blue = 48 * 257; rc.alpha = 0xFFFF;
    XftColorAllocValue(d, vis, cm, &rc, &c_bg);
    rc.red = 59 * 257; rc.green = 110 * 257; rc.blue = 165 * 257;
    XftColorAllocValue(d, vis, cm, &rc, &c_border);
    rc.red = 29 * 257; rc.green = 91 * 257; rc.blue = 143 * 257;
    XftColorAllocValue(d, vis, cm, &rc, &c_hi);
    rc.red = 223 * 257; rc.green = 232 * 257; rc.blue = 248 * 257; rc.alpha = 0xFFFF;
    XftColorAllocValue(d, vis, cm, &rc, &c_text);
    rc.red = 255 * 257; rc.green = 210 * 257; rc.blue = 74 * 257;
    XftColorAllocValue(d, vis, cm, &rc, &c_hi_text);

    XftFont *font = XftFontOpenName(d, scr, "DejaVu Sans-12:lang=ru");
    if (!font) font = XftFontOpenName(d, scr, "DejaVu Sans-12");
    if (!font) return 1;

    MenuCtx m = { d, w, draw, c_bg, c_border, c_hi, c_text, c_hi_text, font,
                  vis, cm, apps, n };

    long evmask = ExposureMask | ButtonPressMask | ButtonReleaseMask |
                  PointerMotionMask | KeyPressMask | LeaveWindowMask;
    XSelectInput(d, w, evmask);
    XGrabPointer(d, w, False, ButtonPressMask | ButtonReleaseMask | PointerMotionMask,
                 GrabModeAsync, GrabModeAsync, None, None, CurrentTime);
    XGrabKeyboard(d, w, False, GrabModeAsync, GrabModeAsync, CurrentTime);
    XMapRaised(d, w);
    XFlush(d);
    L("open: %dx%d at (%d,%d), items=%d", MENU_W, menu_h, x, y, n);

    int hi = -1, run_idx = -1, done = 0;
    while (!done) {
        XEvent e;
        XNextEvent(d, &e);
        switch (e.type) {
        case Expose:
            if (e.xexpose.count == 0) draw_menu(&m, hi, MENU_W, menu_h);
            break;
        case MotionNotify: {
            int my = e.xmotion.y;
            L("motion y=%d", my);
            int nh = (my >= 0 && my < menu_h) ? my / ITEM_H : -1;
            if (nh != hi) {
                hi = nh;
                draw_menu(&m, hi, MENU_W, menu_h);
            }
            break;
        }
        case ButtonPress: {
            L("press win=0x%lx (w=0x%lx) y=%d", e.xbutton.window, w, e.xbutton.y);
            break;
        }
        case ButtonRelease: {
            L("release win=0x%lx (w=0x%lx) y=%d", e.xbutton.window, w, e.xbutton.y);
            if (e.xbutton.window != w) { done = 1; break; }
            int my = e.xbutton.y;
            if (my >= 0 && my < menu_h) {
                int idx = my / ITEM_H;
                if (idx >= 0 && idx < n) run_idx = idx;
            }
            done = 1;
            break;
        }
        case KeyPress: {
            KeySym k = XLookupKeysym(&e.xkey, 0);
            if (k == XK_Escape) done = 1;
            else if (k == XK_Down || k == XK_KP_Down) {
                hi = (hi + 1) % n;
                draw_menu(&m, hi, MENU_W, menu_h);
            }
            else if (k == XK_Up || k == XK_KP_Up) {
                hi = (hi + n - 1) % n;
                draw_menu(&m, hi, MENU_W, menu_h);
            }
            else if (k == XK_Return || k == XK_KP_Enter || k == XK_space) {
                if (hi < 0) hi = 0;
                run_idx = hi;
                done = 1;
            }
            break;
        }
        }
    }
    if (run_idx >= 0) {
        L("run item %d: %s", run_idx, apps[run_idx].exec);
        XUngrabPointer(d, CurrentTime);
        XUngrabKeyboard(d, CurrentTime);
        XDestroyWindow(d, w);
        XCloseDisplay(d);
        xmd_app_run(&apps[run_idx]);
        return 0;
    }
    return 0;
}
