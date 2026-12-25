/* xmd-fbsplash — сплеш KernelOS: рисуется сразу после ядра, прячет весь вывод ядра.
 * Режимы:
 *   --oneshot       нарисовать статический кадр и выйти (initramfs)
 *   --daemon        кадр + анимация; выход при /run/xmd/splash.stop, SIGTERM или таймауте
 */
#include "xmd_fb.h"
#include <time.h>

#define BG_R 10
#define BG_G 14
#define BG_B 34

static volatile sig_atomic_t g_stop = 0;
static void on_term(int s) { (void)s; g_stop = 1; }

static void draw_frame(XmdFB *f, int frame)
{
    fb_fill(f, BG_R, BG_G, BG_B);
    fb_logo(f, f->w / 2, f->h / 2 - f->h / 12, f->h / 4);

    int sc = f->w >= 1024 ? 3 : 2;
    const char *title = "KernelOS";
    int tw = fb_text_w(title, sc + 1);
    fb_text(f, (f->w - tw) / 2, f->h / 2 + f->h / 8, title, 227, 207, 255, sc + 1, 1);

    const char *sub = "Запуск системы...";
    int sw = fb_text_w(sub, sc);
    fb_text(f, (f->w - sw) / 2, f->h / 2 + f->h / 8 + 40 * (sc / 2 + 1), sub, 130, 160, 220, sc, 0);

    /* индикатор: 6 точек, активная светится */
    int dots = 6, ds = 6 * (sc / 2 + 1);
    int dw = dots * ds * 3;
    int x0 = (f->w - dw) / 2;
    int dy = f->h / 2 + f->h / 8 + 80 * (sc / 2 + 1);
    for (int i = 0; i < dots; i++) {
        int lit = (frame % dots) == i;
        int v = lit ? 255 : 70;
        fb_rect(f, x0 + i * ds * 3, dy, ds, ds, v, v, v, 255);
    }
}

int main(int argc, char **argv)
{
    int daemon = 0;
    for (int i = 1; i < argc; i++)
        if (!strcmp(argv[i], "--daemon")) daemon = 1;

    XmdFB f;
    if (fb_open(&f) < 0) return 1;
    signal(SIGTERM, on_term);
    signal(SIGINT, on_term);

    int frame = 0;
    draw_frame(&f, 0);
    if (!daemon) { fb_close(&f); return 0; }

    /* цикл анимации: только полоска индикатора (2 fps, дёшево);
       выход по флагу/сигналу/таймауту */
    int sc = f.w >= 1024 ? 3 : 2;
    int dots = 6, ds = 6 * (sc / 2 + 1);
    int dw = dots * ds * 3;
    int x0 = (f.w - dw) / 2;
    int dy = f.h / 2 + f.h / 8 + 80 * (sc / 2 + 1);
    for (frame = 1; frame < 180 && !g_stop; frame++) {
        struct timespec ts = { 0, 500 * 1000 * 1000 };
        nanosleep(&ts, 0);
        fb_rect(&f, x0 - 2, dy - 2, dw + 4, ds + 4, BG_R, BG_G, BG_B, 255);
        for (int i = 0; i < dots; i++) {
            int lit = (frame % dots) == i;
            int v = lit ? 255 : 70;
            fb_rect(&f, x0 + i * ds * 3, dy, ds, ds, v, v, v, 255);
        }
        FILE *fp = fopen("/run/xmd/splash.stop", "rb");
        if (fp) { fclose(fp); break; }
    }
    fb_close(&f);
    return 0;
}
