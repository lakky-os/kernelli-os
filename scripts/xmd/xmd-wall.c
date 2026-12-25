/* xmd-wall — рабочий стол KernelOS: окно типа _NET_WM_WINDOW_TYPE_DESKTOP с обоями
 * и иконками ~/Desktop (подписи шрифтом XYZKonpyuta).
 * - левый клик по иконке: папка -> pcmanfm, файл -> xterm -e nano
 * - правый клик перехватывает openbox (контекст Desktop -> root-menu)
 * - перерисовка при изменении ~/Desktop
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <dirent.h>
#include <time.h>
#include <sys/stat.h>
#include <X11/Xlib.h>
#include <X11/Xatom.h>
#include <gdk-pixbuf-2.0/gdk-pixbuf/gdk-pixbuf.h>
#include "xmd_font.h"

#define ICON 48
#define CELL 76
#define COLW 116

static Display *dpy;
static Window win;
static int SW, SH;
static GC gc;
static unsigned char *buf = NULL;
static XImage *xi = NULL;
static Pixmap pm = 0;

/* ---------- пиксели в буфер BGRX ---------- */
static void put_px(int x, int y, int r, int g, int b)
{
    if (x < 0 || y < 0 || x >= SW || y >= SH) return;
    unsigned char *p = buf + (y * SW + x) * 4;
    p[0] = b; p[1] = g; p[2] = r; p[3] = 0;
}

/* ---------- текст шрифтом XYZKonpyuta ---------- */
static int font_index(unsigned int cp)
{
    for (unsigned i = 0; i < sizeof(font_idx) / sizeof(font_idx[0]); i++)
        if (font_idx[i].code == cp) return font_idx[i].glyph;
    return -1;
}

static void draw_text(int x, int y, const char *s, int r, int g, int b, int scale)
{
    int cx = x;
    while (*s) {
        unsigned char c0 = (unsigned char)*s;
        unsigned int cp;
        const char *q = s;
        if (c0 < 0x80) { cp = c0; q = s + 1; }
        else if ((c0 & 0xE0) == 0xC0 && s[1]) { cp = ((c0 & 31) << 6) | (s[1] & 63); q = s + 2; }
        else if ((c0 & 0xF0) == 0xE0 && s[1] && s[2]) { cp = ((c0 & 15) << 12) | ((s[1] & 63) << 6) | (s[2] & 63); q = s + 3; }
        else if ((c0 & 0xF8) == 0xF0 && s[1] && s[2] && s[3]) { cp = ((c0 & 7) << 18) | ((s[1] & 63) << 12) | ((s[2] & 63) << 6) | (s[3] & 63); q = s + 4; }
        else { cp = '?'; q = s + 1; }
        s = q;
        int gi = font_index(cp);
        if (gi < 0) gi = font_index('?');
        if (gi < 0) { cx += FONT_W * scale; continue; }
        for (int ry = 0; ry < FONT_H; ry++)
            for (int rx = 0; rx < FONT_W; rx++)
                if (font_bits[gi][ry] & (0x80 >> rx))
                    for (int sy = 0; sy < scale; sy++)
                        for (int sx = 0; sx < scale; sx++)
                            put_px(cx + rx * scale + sx, y + ry * scale + sy, r, g, b);
        cx += (FONT_W + 1) * scale;
    }
}

static int text_w(const char *s, int scale)
{
    int pts = 0;
    while (*s) {
        unsigned char c0 = (unsigned char)*s;
        s += (c0 < 0x80) ? 1 : (c0 < 0xE0) ? 2 : (c0 < 0xF0) ? 3 : 4;
        pts++;
    }
    return pts * (FONT_W + 1) * scale;
}

/* ---------- иконки png ---------- */
static void blit_icon(GdkPixbuf *pb, int x0, int y0)
{
    int w = gdk_pixbuf_get_width(pb), h = gdk_pixbuf_get_height(pb);
    int nch = gdk_pixbuf_get_n_channels(pb), rs = gdk_pixbuf_get_rowstride(pb);
    const guchar *px = gdk_pixbuf_get_pixels(pb);
    for (int y = 0; y < ICON; y++)
        for (int x = 0; x < ICON; x++) {
            int sx = x * w / ICON, sy = y * h / ICON;
            const guchar *p = px + sy * rs + sx * nch;
            if (nch == 4 && p[3] < 128) continue;
            put_px(x0 + x, y0 + y, p[0], p[1], p[2]);
        }
}

/* ---------- ~/Desktop ---------- */
typedef struct { char name[128]; int is_dir; } Entry;
static Entry entries[64];
static int nentries = 0;
static char deskdir[256];

static void scan_desktop(void)
{
    nentries = 0;
    DIR *d = opendir(deskdir);
    if (!d) return;
    struct dirent *e;
    while ((e = readdir(d)) && nentries < 64) {
        if (e->d_name[0] == '.') continue;
        Entry *en = &entries[nentries];
        snprintf(en->name, sizeof en->name, "%s", e->d_name);
        char full[512];
        snprintf(full, sizeof full, "%s/%s", deskdir, e->d_name);
        struct stat st;
        en->is_dir = (stat(full, &st) == 0 && S_ISDIR(st.st_mode));
        nentries++;
    }
    closedir(d);
}

static void open_entry(int i)
{
    if (i < 0 || i >= nentries) return;
    char full[512];
    snprintf(full, sizeof full, "%s/%s", deskdir, entries[i].name);
    pid_t pid = fork();
    if (pid == 0) {
        setsid();
        if (entries[i].is_dir) execl("/bin/sh", "sh", "-c", "pcmanfm \"$0\"", full, (char *)0);
        else execl("/bin/sh", "sh", "-c", "xterm -e nano \"$0\"", full, (char *)0);
        _exit(127);
    }
}

/* ---------- кадр ---------- */
static GdkPixbuf *wall_scaled = NULL;
static GdkPixbuf *ic_folder = NULL, *ic_file = NULL;

static void render(void)
{
    memset(buf, 0, (size_t)SW * 4 * SH);
    if (wall_scaled) {
        int w = gdk_pixbuf_get_width(wall_scaled), h = gdk_pixbuf_get_height(wall_scaled);
        int nch = gdk_pixbuf_get_n_channels(wall_scaled), rs = gdk_pixbuf_get_rowstride(wall_scaled);
        const guchar *px = gdk_pixbuf_get_pixels(wall_scaled);
        for (int y = 0; y < SH && y < h; y++)
            for (int x = 0; x < SW && x < w; x++) {
                const guchar *p = px + y * rs + x * nch;
                unsigned char *d = buf + (y * SW + x) * 4;
                d[0] = p[2]; d[1] = p[1]; d[2] = p[0]; d[3] = 0;
            }
    } else {
        /* нет обоев — тёмно-синий фон */
        for (int y = 0; y < SH; y++)
            for (int x = 0; x < SW; x++)
                put_px(x, y, 10, 14, 34);
    }
    /* диагностический маркер удалён */
    for (int i = 0; i < nentries; i++) {
        int x0 = 10, y0 = 10 + i * CELL;
        if (y0 + CELL > SH - 40) break;
        GdkPixbuf *ic = entries[i].is_dir ? ic_folder : ic_file;
        if (ic) blit_icon(ic, x0 + 12, y0);
        char label[40];
        snprintf(label, sizeof label, "%s", entries[i].name);
        int lw = text_w(label, 1);
        int tx = x0 + 12 + ICON / 2 - lw / 2;
        if (tx < 4) tx = 4;
        int ty = y0 + ICON + 4;
        for (int yy = ty - 1; yy < ty + FONT_H + 1; yy++)
            for (int xx = tx - 2; xx < tx + lw + 2 && xx < x0 + COLW; xx++)
                put_px(xx, yy, 10, 14, 34);
        draw_text(tx, ty, label, 223, 232, 248, 1);
    }
    /* прямой вывод в окно (без background-pixmap) */
    XPutImage(dpy, win, gc, xi, 0, 0, 0, 0, SW, SH);
    XFlush(dpy);
}

int main(void)
{
    const char *home = getenv("HOME");
    if (!home || !*home) home = "/root";
    snprintf(deskdir, sizeof deskdir, "%s/Desktop", home);

    dpy = XOpenDisplay(NULL);
    if (!dpy) { fprintf(stderr, "xmd-wall: нет DISPLAY\n"); return 1; }
    int scr = DefaultScreen(dpy);
    Window root = RootWindow(dpy, scr);
    SW = DisplayWidth(dpy, scr);
    SH = DisplayHeight(dpy, scr);

    GError *err = NULL;
    GdkPixbuf *wall = gdk_pixbuf_new_from_file("/usr/share/backgrounds/kernelios.png", &err);
    if (wall) {
        wall_scaled = gdk_pixbuf_scale_simple(wall, SW, SH, GDK_INTERP_NEAREST);
        g_object_unref(wall);
    } else if (err) {
        fprintf(stderr, "xmd-wall: %s\n", err->message);
        GSList *it = gdk_pixbuf_get_formats();
        for (; it; it = it->next)
            fprintf(stderr, "  формат: %s\n", gdk_pixbuf_format_get_name((GdkPixbufFormat *)it->data));
        if (!it) fprintf(stderr, "  (форматы gdk-pixbuf: НИ ОДНОГО)\n");
        fprintf(stderr, "  MODULE_FILE=%s\n", getenv("GDK_PIXBUF_MODULE_FILE") ? getenv("GDK_PIXBUF_MODULE_FILE") : "(unset)");
    }
    ic_folder = gdk_pixbuf_new_from_file_at_size("/usr/share/icons/xmd/folder.png", ICON, ICON, NULL);
    ic_file   = gdk_pixbuf_new_from_file_at_size("/usr/share/icons/xmd/text-editor.png", ICON, ICON, NULL);

    XSetWindowAttributes wa;
    wa.background_pixel = BlackPixel(dpy, scr);
    wa.event_mask = ButtonPressMask | ExposureMask;
    win = XCreateWindow(dpy, root, 0, 0, SW, SH, 0,
                        CopyFromParent, InputOutput, CopyFromParent,
                        CWBackPixel | CWEventMask, &wa);

    /* _NET_WM_WINDOW_TYPE_DESKTOP — openbox держит окно на слое рабочего стола */
    Atom t = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE", False);
    Atom d = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_DESKTOP", False);
    XChangeProperty(dpy, win, t, XA_ATOM, 32, PropModeReplace, (unsigned char *)&d, 1);

    buf = malloc((size_t)SW * 4 * SH);
    xi = XCreateImage(dpy, DefaultVisual(dpy, scr), 24, ZPixmap, 0,
                      (char *)buf, SW, SH, 32, 0);
    gc = XCreateGC(dpy, win, 0, NULL);

    XMapWindow(dpy, win);
    XFlush(dpy);

    long last_count = -1;
    for (;;) {
        scan_desktop();
        render();   /* перерисовка всегда (просто и надёжно) */
        (void)last_count;
        while (XPending(dpy)) {
            XEvent ev;
            XNextEvent(dpy, &ev);
            if (ev.type == ButtonPress && ev.xbutton.button == Button1) {
                int bx = ev.xbutton.x, by = ev.xbutton.y;
                if (bx >= 4 && bx < 4 + COLW) {
                    int idx = (by - 10) / CELL;
                    if (by >= 10 && idx < nentries && by < 10 + (idx + 1) * CELL - 8)
                        open_entry(idx);
                }
            }
        }
        usleep(250 * 1000);
        XFlush(dpy);
    }
    return 0;
}
