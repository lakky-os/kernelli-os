/* xmd_fb.h — общий слой framebuffer + шрифт + логотип для XMD (KernelOS) */
#ifndef XMD_FB_H
#define XMD_FB_H
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <linux/fb.h>
#include <signal.h>

typedef unsigned char  u8;
typedef unsigned short u16;
typedef unsigned int   u32;
/* совместимость с заголовками BBTK */
#ifndef UINT8
#define UINT8 u8
#endif
#ifndef UINT32
#define UINT32 u32
#endif
#include "xmd_font.h"   /* шрифт XYZKonpyuta ALT 12x16 (кириллица) */
#include "bbtk_logo.h"

typedef struct {
    int fd;
    unsigned char *fb;
    int w, h, bpp;          /* ширина, высота, бит на пиксель */
    long stride;            /* байт в строке */
} XmdFB;

static int fb_open(XmdFB *f)
{
    struct fb_var_screeninfo v;
    struct fb_fix_screeninfo s;
    /* тестовый режим: рендер в память (для проверки внешнего вида без железа) */
    const char *tst = getenv("XMD_FB_TEST");
    if (tst) {
        f->fd = -1;
        f->w = 1024; f->h = 768; f->bpp = 32;
        f->stride = f->w * 4;
        f->fb = calloc(1, (size_t)f->stride * f->h);
        if (!f->fb) return -1;
        return 0;
    }
    f->fd = open("/dev/fb0", O_RDWR);
    if (f->fd < 0) { perror("fb0"); return -1; }
    if (ioctl(f->fd, FBIOGET_VSCREENINFO, &v)) { perror("vsinfo"); return -1; }
    if (ioctl(f->fd, FBIOGET_FSCREENINFO, &s)) { perror("fsinfo"); return -1; }
    f->w = v.xres; f->h = v.yres; f->bpp = v.bits_per_pixel;
    f->stride = s.line_length;
    f->fb = mmap(0, s.smem_len, PROT_READ | PROT_WRITE, MAP_SHARED, f->fd, 0);
    if (f->fb == MAP_FAILED) { perror("mmap"); return -1; }
    return 0;
}

static void fb_close(XmdFB *f)
{
    const char *tst = getenv("XMD_FB_TEST");
    if (tst && f->fd == -1 && f->fb) {
        FILE *fp = fopen(tst, "wb");
        if (fp) { fwrite(f->fb, 1, (size_t)f->stride * f->h, fp); fclose(fp); }
        free(f->fb);
        f->fb = 0;
        return;
    }
    if (f->fb) munmap(f->fb, 0);
    if (f->fd >= 0) close(f->fd);
}

static inline void fb_px(XmdFB *f, int x, int y, int r, int g, int b)
{
    if (x < 0 || y < 0 || x >= f->w || y >= f->h) return;
    unsigned char *p = f->fb + y * f->stride + x * (f->bpp / 8);
    if (f->bpp == 32) {
        *(u32 *)p = ((r & 255) << 16) | ((g & 255) << 8) | (b & 255);
    } else if (f->bpp == 24) {
        p[0] = b; p[1] = g; p[2] = r;
    } else { /* 16 bpp 565 */
        u16 v = ((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3);
        *(u16 *)p = v;
    }
}

static inline void fb_get(XmdFB *f, int x, int y, int *r, int *g, int *b)
{
    if (x < 0 || y < 0 || x >= f->w || y >= f->h) { *r = *g = *b = 0; return; }
    unsigned char *p = f->fb + y * f->stride + x * (f->bpp / 8);
    if (f->bpp == 32) {
        u32 v = *(u32 *)p; *r = (v >> 16) & 255; *g = (v >> 8) & 255; *b = v & 255;
    } else if (f->bpp == 24) {
        *b = p[0]; *g = p[1]; *r = p[2];
    } else {
        u16 v = *(u16 *)p;
        *r = ((v >> 11) & 31) << 3; *g = ((v >> 5) & 63) << 2; *b = (v & 31) << 3;
    }
}

/* заливка прямоугольника; blend 0..255 — доля нового цвета поверх старого (для теней) */
static void fb_rect(XmdFB *f, int x, int y, int w, int h, int r, int g, int b, int blend)
{
    for (int yy = y; yy < y + h; yy++)
        for (int xx = x; xx < x + w; xx++) {
            if (blend >= 255) { fb_px(f, xx, yy, r, g, b); continue; }
            int or_, og, ob; fb_get(f, xx, yy, &or_, &og, &ob);
            int nr = (or_ * (255 - blend) + r * blend) / 255;
            int ng = (og * (255 - blend) + g * blend) / 255;
            int nb = (ob * (255 - blend) + b * blend) / 255;
            fb_px(f, xx, yy, nr, ng, nb);
        }
}

static void fb_fill(XmdFB *f, int r, int g, int b) { fb_rect(f, 0, 0, f->w, f->h, r, g, b, 255); }

/* кодовая точка -> индекс глифа */
static int font_lookup(u32 code)
{
    for (unsigned i = 0; i < sizeof(font_idx) / sizeof(font_idx[0]); i++)
        if (font_idx[i].code == code) return font_idx[i].glyph;
    return -1;
}

/* UTF-8 -> кодовая точка; возвращает число прочитанных байт */
static int utf8_next(const char **s, u32 *cp)
{
    const unsigned char *p = (const unsigned char *)*s;
    if (!*p) return 0;
    if (*p < 0x80) { *cp = *p++; *s = (const char *)p; return 1; }
    if ((*p & 0xE0) == 0xC0 && p[1]) { *cp = ((*p & 31) << 6) | (p[1] & 63); p += 2; }
    else if ((*p & 0xF0) == 0xE0 && p[1] && p[2]) {
        *cp = ((*p & 15) << 12) | ((p[1] & 63) << 6) | (p[2] & 63); p += 3;
    } else if ((*p & 0xF8) == 0xF0 && p[1] && p[2] && p[3]) {
        *cp = ((*p & 7) << 18) | ((p[1] & 63) << 12) | ((p[2] & 63) << 6) | (p[3] & 63); p += 4;
    } else { *cp = '?'; p++; }
    *s = (const char *)p;
    return 1;
}

/* текст с масштабом; bold — двойная прорисовка; клетка 12x16 (XYZKonpyuta) */
static int fb_text(XmdFB *f, int x, int y, const char *s, int r, int g, int b, int scale, int bold)
{
    int cx = x;
    while (*s) {
        u32 cp; int n = utf8_next(&s, &cp);
        if (!n) break;
        int gi = font_lookup(cp);
        if (gi < 0) gi = font_lookup('?');
        if (gi < 0) { cx += FONT_W * scale; continue; }
        for (int ry = 0; ry < FONT_H; ry++)
            for (int rx = 0; rx < FONT_W; rx++)
                if (font_bits[gi][ry] & (0x80 >> rx))
                    for (int sy = 0; sy < scale; sy++)
                        for (int sx = 0; sx < scale; sx++) {
                            fb_px(f, cx + rx * scale + sx, y + ry * scale + sy, r, g, b);
                            if (bold) fb_px(f, cx + rx * scale + sx + 1, y + ry * scale + sy, r, g, b);
                        }
        cx += (FONT_W + 1) * scale;
    }
    return cx - x;
}

static int fb_text_w(const char *s, int scale)
{
    int w = 0;
    while (*s) { u32 cp; if (!utf8_next(&s, &cp)) break; w += (FONT_W + 1) * scale; }
    return w;
}

/* логотип K по центру области (масштаб по высоте) */
static void fb_logo(XmdFB *f, int cx, int cy, int target_h)
{
    int sc = target_h / LOGO_H; if (sc < 1) sc = 1;
    int lw = LOGO_W * sc, lh = LOGO_H * sc;
    int x0 = cx - lw / 2, y0 = cy - lh / 2;
    for (int y = 0; y < LOGO_H; y++)
        for (int x = 0; x < LOGO_W; x++) {
            const u8 *p = k_logo_rgb + (y * LOGO_W + x) * 3;
            for (int sy = 0; sy < sc; sy++)
                for (int sx = 0; sx < sc; sx++)
                    fb_px(f, x0 + x * sc + sx, y0 + y * sc + sy, p[0], p[1], p[2]);
        }
}

/* скрыть текстовый курсор fbcon (глушим мигание через KDGKBMODE не нужен; прячем через пустой vt-курсор) */
static void fb_hide_cursor(XmdFB *f) { (void)f; }

#endif
