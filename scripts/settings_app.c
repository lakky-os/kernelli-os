/* settings_app.c — Settings app using Xlib (looks like GTK3)
 * Tabs: Display, Sound, Drivers, System
 */
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <unistd.h>

static Display *dpy;
static Window win;
static GC gc;
static int screen;

/* Colors */
#define BG      0xF5F5F5
#define WHITE   0xFFFFFF
#define BLUE    0x3584E4
#define DARK    0x242424
#define GRAY    0xC0C0C0
#define LIGHT   0xE0E0E0

/* Tabs */
enum { TAB_DISPLAY, TAB_SOUND, TAB_DRIVERS, TAB_SYSTEM };
static int current_tab = TAB_DISPLAY;

static void draw_tab_bar() {
    /* Tab background */
    XSetForeground(dpy, gc, LIGHT);
    XFillRectangle(dpy, win, gc, 0, 0, 500, 35);
    
    const char *tabs[] = {"Display", "Sound", "Drivers", "System"};
    int x = 10;
    for (int i = 0; i < 4; i++) {
        int w = 80;
        if (i == current_tab) {
            XSetForeground(dpy, gc, WHITE);
            XFillRectangle(dpy, win, gc, x, 0, w, 35);
            XSetForeground(dpy, gc, BLUE);
        } else {
            XSetForeground(dpy, gc, DARK);
        }
        XDrawString(dpy, win, gc, x + 15, 22, tabs[i], strlen(tabs[i]));
        x += w;
    }
}

static void draw_content() {
    /* Content background */
    XSetForeground(dpy, gc, WHITE);
    XFillRectangle(dpy, win, gc, 0, 35, 500, 365);
    
    int y = 60;
    if (current_tab == TAB_DISPLAY) {
        XSetForeground(dpy, gc, DARK);
        XDrawString(dpy, win, gc, 20, y, "Display Resolution", 18); y += 30;
        
        const char *res[] = {"1024 x 768", "1280 x 1024", "1920 x 1080"};
        for (int i = 0; i < 3; i++) {
            XSetForeground(dpy, gc, i == 0 ? BLUE : GRAY);
            XFillRectangle(dpy, win, gc, 20, y - 12, 12, 12);
            XSetForeground(dpy, gc, DARK);
            XDrawString(dpy, win, gc, 40, y, res[i], strlen(res[i]));
            y += 25;
        }
        
        /* Apply button */
        y += 20;
        XSetForeground(dpy, gc, BLUE);
        XFillRectangle(dpy, win, gc, 20, y, 100, 32);
        XSetForeground(dpy, gc, WHITE);
        XDrawString(dpy, win, gc, 45, y + 20, "Apply", 5);
        
    } else if (current_tab == TAB_SOUND) {
        XSetForeground(dpy, gc, DARK);
        XDrawString(dpy, win, gc, 20, y, "Volume: 50%", 12); y += 30;
        
        /* Volume slider */
        XSetForeground(dpy, gc, GRAY);
        XFillRectangle(dpy, win, gc, 20, y, 400, 8);
        XSetForeground(dpy, gc, BLUE);
        XFillRectangle(dpy, win, gc, 20, y, 200, 8);
        XSetForeground(dpy, gc, DARK);
        XFillRectangle(dpy, win, gc, 215, y - 4, 16, 16);
        
    } else if (current_tab == TAB_DRIVERS) {
        XSetForeground(dpy, gc, DARK);
        XDrawString(dpy, win, gc, 20, y, "Drivers", 7); y += 30;
        
        const char *drivers[] = {"VESA Video Driver", "PS/2 Keyboard", 
                                  "PS/2 Mouse", "ATA Disk", "PC Speaker"};
        int enabled[] = {1, 1, 1, 0, 0};
        for (int i = 0; i < 5; i++) {
            XSetForeground(dpy, gc, enabled[i] ? BLUE : GRAY);
            XFillRectangle(dpy, win, gc, 20, y - 12, 12, 12);
            if (enabled[i]) {
                XSetForeground(dpy, gc, WHITE);
                XDrawString(dpy, win, gc, 22, y - 2, "x", 1);
            }
            XSetForeground(dpy, gc, DARK);
            XDrawString(dpy, win, gc, 40, y, drivers[i], strlen(drivers[i]));
            y += 25;
        }
        
    } else if (current_tab == TAB_SYSTEM) {
        XSetForeground(dpy, gc, DARK);
        XDrawString(dpy, win, gc, 20, y, "KernelOS v10.0", 15); y += 25;
        XDrawString(dpy, win, gc, 20, y, "Kernel: 5.0.0 #1", 16); y += 25;
        XDrawString(dpy, win, gc, 20, y, "WM: IceWM 3.3.1", 15); y += 25;
        XDrawString(dpy, win, gc, 20, y, "Panel: tint2 17.0.1", 19); y += 25;
        XDrawString(dpy, win, gc, 20, y, "FM: PCManFM 1.3.2", 17); y += 25;
        XDrawString(dpy, win, gc, 20, y, "Display: 1024x768x24", 20); y += 25;
        XDrawString(dpy, win, gc, 20, y, "Memory: 256 MB", 14); y += 35;
        
        /* Reboot button */
        XSetForeground(dpy, gc, 0xE01B24);
        XFillRectangle(dpy, win, gc, 20, y, 120, 32);
        XSetForeground(dpy, gc, WHITE);
        XDrawString(dpy, win, gc, 40, y + 20, "Reboot", 6);
    }
}

static void redraw() {
    XSetForeground(dpy, gc, BG);
    XFillRectangle(dpy, win, gc, 0, 0, 500, 400);
    draw_tab_bar();
    draw_content();
    XFlush(dpy);
}

int main(void) {
    dpy = XOpenDisplay(NULL);
    if (!dpy) { fprintf(stderr, "Cannot open display\n"); return 1; }
    screen = DefaultScreen(dpy);
    
    win = XCreateSimpleWindow(dpy, RootWindow(dpy, screen),
        200, 150, 500, 400, 1, GRAY, BG);
    XStoreName(dpy, win, "KernelOS Settings");
    XSelectInput(dpy, win, ExposureMask | ButtonPressMask | KeyPressMask);
    XMapWindow(dpy, win);
    
    gc = XCreateGC(dpy, win, 0, NULL);
    
    XEvent ev;
    while (1) {
        XNextEvent(dpy, &ev);
        if (ev.type == Expose) {
            redraw();
        }
        if (ev.type == ButtonPress) {
            int x = ev.xbutton.x;
            int y = ev.xbutton.y;
            /* Tab bar clicks */
            if (y < 35) {
                int tab = (x - 10) / 80;
                if (tab >= 0 && tab < 4) {
                    current_tab = tab;
                    redraw();
                }
            }
        }
        if (ev.type == KeyPress) {
            KeySym key = XLookupKeysym(&ev.xkey, 0);
            if (key == XK_Escape) break;
        }
    }
    
    XFreeGC(dpy, gc);
    XDestroyWindow(dpy, win);
    XCloseDisplay(dpy);
    return 0;
}
