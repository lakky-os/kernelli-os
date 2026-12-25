/* xmd-fbpanic — «свой» kernel panic KernelOS, вид по образцу пользователя:
 *   красный фон #E62E25, серое окно с чёрной обводкой и тенью,
 *   заголовок в верхней рамке:  [!!!!] Kernel panic for service xmd
 *   центр: «Служба XMD увидела ошибки…», «Через N секунд перезапустится компьютер.»
 *   кнопка [ XMD Recovery ]: Enter/Пробел — флаг \boot\xmd.flag на ESP и ребут в recovery;
 *   Esc/Q — выход; по таймауту — обычная перезагрузка.
 *   --reason "текст"  --timeout N
 */
#include "xmd_fb.h"
#include <sys/reboot.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <linux/input.h>
#include <dirent.h>
#include <poll.h>

#define BG_R 230
#define BG_G 46
#define BG_B 37          /* #E62E25 — как в образце */

#define WIN_R 192
#define WIN_G 192
#define WIN_B 192        /* серое окно (ANSI 48;5;7) */

#define TITLE_R 255
#define TITLE_G 70
#define TITLE_B 60       /* красный заголовок в рамке */

static const char *PANIC_TITLE = "[!!!!] Kernel panic for service xmd";
static const char *DEFAULT_REASON = "Служба XMD увидела ошибки в операционной системе.";
static const char *BUTTON_TEXT = "[ XMD Recovery ]";

/* ---------- клавиатуры evdev ---------- */
static int evdev_open(int *fds, int max)
{
    int n = 0;
    DIR *d = opendir("/dev/input");
    if (!d) return 0;
    struct dirent *e;
    while ((e = readdir(d)) && n < max) {
        if (strncmp(e->d_name, "event", 5)) continue;
        char path[256];
        snprintf(path, sizeof path, "/dev/input/%s", e->d_name);
        int fd = open(path, O_RDONLY | O_NONBLOCK);
        if (fd < 0) continue;
        u8 keybits[KEY_MAX / 8 + 1];
        memset(keybits, 0, sizeof keybits);
        if (ioctl(fd, EVIOCGBIT(EV_KEY, sizeof keybits), keybits) < 0) { close(fd); continue; }
        if ((keybits[KEY_A / 8] & (1 << (KEY_A % 8))) &&
            (keybits[KEY_ENTER / 8] & (1 << (KEY_ENTER % 8)))) {
            fds[n++] = fd;
        } else close(fd);
    }
    closedir(d);
    return n;
}

static int evdev_wait_key(int *fds, int n, int *out_code, int ms)
{
    struct pollfd pf[16];
    for (int i = 0; i < n; i++) { pf[i].fd = fds[i]; pf[i].events = POLLIN; }
    int r = poll(pf, n, ms);
    if (r <= 0) return 1;
    for (int i = 0; i < n; i++) {
        if (!(pf[i].revents & POLLIN)) continue;
        struct input_event ev;
        while (read(pf[i].fd, &ev, sizeof ev) == sizeof ev) {
            if (ev.type == EV_KEY && ev.value == 1) { *out_code = ev.code; return 0; }
        }
    }
    return 1;
}

/* ---------- флаг XMD Recovery на ESP (vfat) ---------- */
static int esp_prefix_ok(const char *name)
{
    /* sdXN, vdXN, nvmeNnNpN, mmcblkNpN */
    if (!strncmp(name, "nvme", 4) || !strncmp(name, "mmcblk", 6)) {
        const char *p = strrchr(name, 'p');
        return p && p != name && p[1] >= '0' && p[1] <= '9';
    }
    size_t l = strlen(name);
    if (l < 4) return 0;
    if (name[0] != 's' || name[1] != 'd') {
        if (!(name[0] == 'v' && name[1] == 'd')) return 0;
    }
    return name[l - 1] >= '0' && name[l - 1] <= '9';
}

static int esp_write_flag(void)
{
    DIR *d = opendir("/dev");
    if (!d) return -1;
    struct dirent *e;
    int found = -1;
    while ((e = readdir(d))) {
        if (!esp_prefix_ok(e->d_name)) continue;
        char dev[256], mnt[256];
        snprintf(dev, sizeof dev, "/dev/%s", e->d_name);
        snprintf(mnt, sizeof mnt, "/tmp/xmdesp%d", getpid());
        mkdir(mnt, 0700);
        if (mount(dev, mnt, "vfat", 0, NULL) == 0 || mount(dev, mnt, "msdos", 0, NULL) == 0) {
            char probe[300], flag[300];
            snprintf(probe, sizeof probe, "%s/efi/boot/bootx64.efi", mnt);
            snprintf(flag, sizeof flag, "%s/boot/xmd.flag", mnt);
            struct stat st;
            int is_esp = (stat(probe, &st) == 0);
            if (!is_esp) { snprintf(probe, sizeof probe, "%s/boot/vmlinuz", mnt); is_esp = (stat(probe, &st) == 0); }
            if (is_esp) {
                int fd = open(flag, O_CREAT | O_WRONLY | O_TRUNC, 0644);
                if (fd >= 0) { write(fd, "recovery\n", 9); close(fd); found = 0; }
                umount2(mnt, MNT_DETACH);
                if (found == 0) break;
            } else umount2(mnt, MNT_DETACH);
        }
        rmdir(mnt);
    }
    closedir(d);
    return found;
}

/* ---------- экран ---------- */
/* жёсткий перенос строки на maxlen КОДОВЫХ ТОЧЕК (кириллица = 1 точка, 2 байта) */
static int wrap_line(const char *src, char *dst, int maxlen)
{
    int n = 0;
    const char *p = src;
    while (*p && n < 5) {
        /* считаем точки до maxlen */
        const char *q = p;
        int pts = 0;
        while (*q && pts < maxlen) {
            unsigned char c = (unsigned char)*q;
            q += (c < 0x80) ? 1 : (c < 0xE0) ? 2 : (c < 0xF0) ? 3 : 4;
            pts++;
        }
        if (!*q) { snprintf(dst + n * 96, 96, "%s", p); n++; break; }
        /* ищем пробел с конца куска */
        const char *cut = q;
        while (cut > p && *cut != ' ') cut--;
        if (cut == p) cut = q;
        snprintf(dst + n * 96, 96, "%.*s", (int)(cut - p), p);
        n++;
        p = (*cut == ' ') ? cut + 1 : cut;
    }
    return n;
}

static void draw_screen(XmdFB *f, const char *reason, int secs_left, int pressed)
{
    fb_fill(f, BG_R, BG_G, BG_B);

    int s = f->w >= 1024 ? 2 : 1;              /* масштаб шрифта */
    int cw = (FONT_W + 1) * s;                  /* ширина клетки */
    int ch = FONT_H * s;                        /* высота клетки */
    int wrap = f->w >= 1024 ? 30 : 24;          /* клеток в строке текста */

    /* строки центрального текста: причина + отсчёт + совет (все с переносом) */
    char body[12][96];
    int nlines = 0;
    char tmp[256];
    snprintf(tmp, sizeof tmp, "%s", reason && *reason ? reason : DEFAULT_REASON);
    nlines = wrap_line(tmp, body[0], wrap);
    char cnt[80];
    snprintf(cnt, sizeof cnt, "Через %d секунд перезапустится компьютер.", secs_left);
    snprintf(body[nlines++], 96, "");
    nlines += wrap_line(cnt, body[nlines], wrap);
    snprintf(body[nlines++], 96, "");
    nlines += wrap_line("Если это окно появляется очень много раз —", body[nlines], wrap);
    nlines += wrap_line("нажмите кнопку XMD Recovery.", body[nlines], wrap);
    if (nlines > 12) nlines = 12;

    /* размер окна в клетках */
    int bw_cells = (int)strlen(PANIC_TITLE) + 8;
    for (int i = 0; i < nlines; i++) {
        int l = (int)strlen(body[i]);
        if (l > bw_cells) bw_cells = l;
    }
    int btn_cells = (int)strlen(BUTTON_TEXT);
    if (btn_cells + 4 > bw_cells) bw_cells = btn_cells + 4;
    if (bw_cells > (f->w - 8 * s) / cw) bw_cells = (f->w - 8 * s) / cw;

    int bh_cells = nlines + 5;
    int win_w = bw_cells * cw + 2 * s;
    int win_h = bh_cells * ch + 4 * s;
    int wx = (f->w - win_w) / 2, wy = (f->h - win_h) / 2;
    if (wx < s) wx = s;
    if (wy < s) wy = s;

    /* тень: чёрная, со смещением в одну клетку (как в образце) */
    fb_rect(f, wx + cw, wy + ch, win_w, win_h, 0, 0, 0, 170);
    /* окно */
    fb_rect(f, wx, wy, win_w, win_h, WIN_R, WIN_G, WIN_B, 255);

    /* обводка: чёрная рамка толщиной 2*s */
    int bth = 2 * s;
    fb_rect(f, wx, wy, win_w, bth, 0, 0, 0, 255);
    fb_rect(f, wx, wy + win_h - bth, win_w, bth, 0, 0, 0, 255);
    fb_rect(f, wx, wy, bth, win_h, 0, 0, 0, 255);
    fb_rect(f, wx + win_w - bth, wy, bth, win_h, 0, 0, 0, 255);

    /* заголовок в верхней рамке: разрываем рамку под текст (как в образце),
       текст по вертикали отцентрирован на линии рамки */
    int tl = (int)strlen(PANIC_TITLE);
    int tgap = tl * cw;
    int tx0 = wx + (win_w - tgap) / 2;
    fb_rect(f, tx0 - cw / 2, wy, tgap + cw, bth, WIN_R, WIN_G, WIN_B, 255);
    fb_text(f, tx0, wy + bth / 2 - (FONT_H * s) / 2 + s / 2, PANIC_TITLE, TITLE_R, TITLE_G, TITLE_B, s, 0);

    /* центральный текст: чёрный, по центру окна; отступ сверху на высоту заголовка */
    int y = wy + bth + (FONT_H * s) / 2 + ch / 2;
    for (int i = 0; i < nlines; i++) {
        int tw = fb_text_w(body[i], s);
        fb_text(f, wx + (win_w - tw) / 2, y, body[i], 0, 0, 0, s, 0);
        y += ch;
    }

    /* кнопка [ XMD Recovery ] */
    int btn_w = (btn_cells + 4) * cw;
    int btn_h = ch + 2 * s;
    int bx = wx + (win_w - btn_w) / 2;
    int by = wy + win_h - bth - ch - 2 * ch / 2 - s;
    if (pressed) {
        fb_rect(f, bx, by, btn_w, btn_h, 128, 0, 0, 255);          /* нажата: тёмно-красная */
        int tw = fb_text_w(BUTTON_TEXT, s);
        fb_text(f, wx + (win_w - tw) / 2, by + s, BUTTON_TEXT, 255, 255, 255, s, 1);
    } else {
        fb_rect(f, bx, by, btn_w, btn_h, WIN_R, WIN_G, WIN_B, 255);
        /* рамка кнопки */
        fb_rect(f, bx, by, btn_w, s, 0, 0, 0, 255);
        fb_rect(f, bx, by + btn_h - s, btn_w, s, 0, 0, 0, 255);
        fb_rect(f, bx, by, s, btn_h, 0, 0, 0, 255);
        fb_rect(f, bx + btn_w - s, by, s, btn_h, 0, 0, 0, 255);
        int tw = fb_text_w(BUTTON_TEXT, s);
        fb_text(f, wx + (win_w - tw) / 2, by + s, BUTTON_TEXT, 0, 0, 0, s, 1);
    }
}

int main(int argc, char **argv)
{
    const char *reason = "";
    int timeout = 60;
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--reason") && i + 1 < argc) reason = argv[++i];
        else if (!strcmp(argv[i], "--timeout") && i + 1 < argc) timeout = atoi(argv[++i]);
    }
    if (timeout < 1) timeout = 1;

    XmdFB f;
    if (fb_open(&f) < 0) { sync(); reboot(RB_AUTOBOOT); return 1; }
    signal(SIGTERM, SIG_IGN);

    draw_screen(&f, reason, timeout, 0);
    fb_close(&f);
    /* тестовый режим: один кадр в файл и выход */
    if (getenv("XMD_FB_TEST")) return 0;

    int kfds[16];
    int nk = evdev_open(kfds, 16);

    int left = timeout;
    while (left > 0) {
        int key = -1;
        if (nk > 0 && evdev_wait_key(kfds, nk, &key, 1000) == 0) {
            if (key == KEY_ENTER || key == KEY_SPACE || key == KEY_KPENTER) {
                /* нажатие кнопки: подсветка 1 с, затем XMD Recovery (флаг + ребут) */
                if (fb_open(&f) == 0) { draw_screen(&f, reason, left, 1); fb_close(&f); }
                sleep(1);
                esp_write_flag();
                sync();
                reboot(RB_AUTOBOOT);
                return 0;
            }
            if (key == KEY_ESC || key == KEY_Q) {
                if (fb_open(&f) == 0) { fb_fill(&f, BG_R, BG_G, BG_B); fb_close(&f); }
                return 0;
            }
            continue;
        }
        if (nk <= 0) sleep(1);
        left--;
        if (left > 0 && fb_open(&f) == 0) { draw_screen(&f, reason, left, 0); fb_close(&f); }
    }
    sync();
    reboot(RB_AUTOBOOT);
    return 0;
}
