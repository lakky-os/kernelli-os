/* ============================================================================
 *  kwm_xlib.c — KernelOS Window Manager (KWM) using real Xlib
 *
 *  Это настоящий KWM, скомпилированный с libX11 (xlib).
 *  Запускается на настоящем X11 сервере (Xvfb).
 *
 *  Возможности:
 *    - Taskbar сверху с кнопкой Start, списком окон и часами
 *    - Декорации окон: title bar + close + minimize
 *    - Drag окон за title bar
 *    - Click-to-focus, raise-on-click
 *    - Adwaita-style тёмная тема
 *
 *  Компиляция:
 *    gcc -O2 -o kwm_xlib kwm_xlib.c -lX11
 *
 *  Запуск:
 *    Xvfb :1 -screen 0 1024x768x24 &
 *    DISPLAY=:1 ./kwm_xlib
 * ==========================================================================*/

#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/Xatom.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

/* ---- Colors (Adwaita dark theme) ---- */
#define COL_DESKTOP    0x30353D
#define COL_TASKBAR    0x1A1A1A
#define COL_TASKBTN    0x353535
#define COL_TASKBTN_ACT 0x3584E4
#define COL_WHITE      0xFFFFFF
#define COL_TITLE      0x2D2D2D
#define COL_TITLE_ACT  0x154A9C
#define COL_WIN_BG     0xFAFAFA
#define COL_WIN_BORDER 0xC0C0C0
#define COL_CLOSE      0xE01B24
#define COL_MIN        0x5B5B5B

#define TASKBAR_H      32
#define TITLEBAR_H     28
#define MAX_WINS       32

/* ---- Tracked windows ---- */
typedef struct {
    Window xid;
    int mapped;
    int x, y, w, h;
    char title[64];
    int has_title;
} kwm_win_t;

static kwm_win_t wins[MAX_WINS];
static int num_wins = 0;
static int active_win = -1;

static Display *dpy;
static Window root;
static GC gc;
static Window taskbar;
static int screen_w = 1024;
static int screen_h = 768;

/* Atoms */
static Atom WM_PROTOCOLS;
static Atom WM_DELETE_WINDOW;
static Atom _NET_WM_NAME;
static Atom UTF8_STRING;
static Atom _NET_CLIENT_LIST;

/* Mouse state */
static int drag_win = -1;
static int drag_ox = 0, drag_oy = 0;

/* ---- Find window by XID ---- */
static int find_win(Window xid){
    for(int i = 0; i < num_wins; i++)
        if(wins[i].xid == xid) return i;
    return -1;
}

/* ---- Add window ---- */
static int add_win(Window xid, int x, int y, int w, int h){
    if(num_wins >= MAX_WINS) return -1;
    int idx = num_wins++;
    wins[idx].xid = xid;
    wins[idx].mapped = 1;
    wins[idx].x = x; wins[idx].y = y;
    wins[idx].w = w; wins[idx].h = h;
    wins[idx].title[0] = 0;
    wins[idx].has_title = 0;
    return idx;
}

/* ---- Get window title ---- */
static void fetch_title(int idx){
    XTextProperty prop;
    if(XGetTextProperty(dpy, wins[idx].xid, &prop, XA_WM_NAME) && prop.value){
        int n = prop.nitems;
        if(n > 63) n = 63;
        memcpy(wins[idx].title, prop.value, n);
        wins[idx].title[n] = 0;
        wins[idx].has_title = 1;
        XFree(prop.value);
    }
}

/* ---- Draw taskbar ---- */
static void draw_taskbar(void){
    XSetForeground(dpy, gc, COL_TASKBAR);
    XFillRectangle(dpy, taskbar, gc, 0, 0, screen_w, TASKBAR_H);

    /* Start button */
    XSetForeground(dpy, gc, COL_TASKBTN);
    XFillRectangle(dpy, taskbar, gc, 4, 4, 80, 24);
    XSetForeground(dpy, gc, COL_WHITE);
    XDrawString(dpy, taskbar, gc, 24, 20, "Start", 5);

    /* Window buttons */
    int bx = 92;
    for(int i = 0; i < num_wins; i++){
        if(!wins[i].mapped) continue;
        if(bx + 120 > screen_w - 80) break;
        XSetForeground(dpy, gc, (i == active_win) ? COL_TASKBTN_ACT : COL_TASKBTN);
        XFillRectangle(dpy, taskbar, gc, bx, 4, 120, 24);
        XSetForeground(dpy, gc, COL_WHITE);
        const char *t = wins[i].has_title ? wins[i].title : "(unnamed)";
        int tl = strlen(t);
        if(tl > 18) tl = 18;
        XDrawString(dpy, taskbar, gc, bx + 6, 20, t, tl);
        bx += 124;
    }

    /* Clock */
    time_t t = time(NULL);
    struct tm *tm = localtime(&t);
    char clk[8];
    snprintf(clk, sizeof(clk), "%02d:%02d", tm->tm_hour, tm->tm_min);
    XSetForeground(dpy, gc, COL_WHITE);
    XDrawString(dpy, taskbar, gc, screen_w - 50, 20, clk, 5);
}

/* ---- Draw window decorations ---- */
static void draw_decorations(int idx){
    if(idx < 0 || idx >= num_wins || !wins[idx].mapped) return;
    kwm_win_t *w = &wins[idx];

    /* Background */
    XSetForeground(dpy, gc, COL_WIN_BG);
    XFillRectangle(dpy, w->xid, gc, 0, 0, w->w, w->h);

    /* Title bar */
    unsigned long tc = (idx == active_win) ? COL_TITLE_ACT : COL_TITLE;
    XSetForeground(dpy, gc, tc);
    XFillRectangle(dpy, w->xid, gc, 0, 0, w->w, TITLEBAR_H);

    /* Title text */
    XSetForeground(dpy, gc, COL_WHITE);
    const char *t = w->has_title ? w->title : "(unnamed)";
    int tl = strlen(t);
    if(tl > 40) tl = 40;
    XDrawString(dpy, w->xid, gc, 8, 18, t, tl);

    /* Close button */
    XSetForeground(dpy, gc, COL_CLOSE);
    XFillRectangle(dpy, w->xid, gc, w->w - 26, 4, 20, 20);
    XSetForeground(dpy, gc, COL_WHITE);
    XDrawLine(dpy, w->xid, gc, w->w - 22, 8, w->w - 10, 20);
    XDrawLine(dpy, w->xid, gc, w->w - 10, 8, w->w - 22, 20);

    /* Minimize button */
    XSetForeground(dpy, gc, COL_MIN);
    XFillRectangle(dpy, w->xid, gc, w->w - 50, 4, 20, 20);
    XSetForeground(dpy, gc, COL_WHITE);
    XDrawLine(dpy, w->xid, gc, w->w - 46, 18, w->w - 34, 18);

    /* Border */
    XSetForeground(dpy, gc, COL_WIN_BORDER);
    XDrawLine(dpy, w->xid, gc, 0, TITLEBAR_H, w->w, TITLEBAR_H);
}

/* ---- Redraw all ---- */
static void redraw_all(void){
    /* Desktop */
    XSetForeground(dpy, gc, COL_DESKTOP);
    XFillRectangle(dpy, root, gc, 0, 0, screen_w, screen_h);

    XSetForeground(dpy, gc, 0xCCCCCC);
    XDrawString(dpy, root, gc, 16, screen_h - 16,
                "KernelOS KWM (xlib) - Real X11 Window Manager", 48);

    draw_taskbar();
    for(int i = 0; i < num_wins; i++)
        draw_decorations(i);
    XFlush(dpy);
}

/* ---- Hit tests ---- */
static int hit_titlebar(int idx, int x, int y){
    return x >= 0 && x < wins[idx].w && y >= 0 && y < TITLEBAR_H;
}
static int hit_close(int idx, int x, int y){
    return x >= wins[idx].w - 26 && x < wins[idx].w - 6 && y >= 4 && y < 24;
}
static int hit_minimize(int idx, int x, int y){
    return x >= wins[idx].w - 50 && x < wins[idx].w - 30 && y >= 4 && y < 24;
}
static int hit_start(int x, int y){
    return x >= 4 && x < 84 && y >= 4 && y < 28;
}
static int hit_taskbar_btn(int mx, int my){
    if(my < 4 || my >= 28) return -1;
    int bx = 92;
    for(int i = 0; i < num_wins; i++){
        if(!wins[i].mapped) continue;
        if(bx + 120 > screen_w - 80) return -1;
        if(mx >= bx && mx < bx + 120) return i;
        bx += 124;
    }
    return -1;
}

/* ---- Close window ---- */
static void close_win(int idx){
    if(idx < 0 || idx >= num_wins) return;
    XEvent ev;
    memset(&ev, 0, sizeof(ev));
    ev.type = ClientMessage;
    ev.xclient.window = wins[idx].xid;
    ev.xclient.message_type = WM_PROTOCOLS;
    ev.xclient.format = 32;
    ev.xclient.data.l[0] = WM_DELETE_WINDOW;
    ev.xclient.data.l[1] = CurrentTime;
    XSendEvent(dpy, wins[idx].xid, False, NoEventMask, &ev);
    XUnmapWindow(dpy, wins[idx].xid);
    wins[idx].mapped = 0;
    fprintf(stderr, "KWM: window %d closed\n", idx);
}

/* ---- Minimize window ---- */
static void min_win(int idx){
    if(idx < 0 || idx >= num_wins) return;
    XUnmapWindow(dpy, wins[idx].xid);
    wins[idx].mapped = 0;
    fprintf(stderr, "KWM: window %d minimized\n", idx);
}

/* ---- Activate window ---- */
static void activate_win(int idx){
    if(idx < 0 || idx >= num_wins) return;
    active_win = idx;
    XRaiseWindow(dpy, wins[idx].xid);
    XSetInputFocus(dpy, wins[idx].xid, RevertToParent, CurrentTime);
}

/* ---- Create demo window ---- */
static void create_demo(const char *title, int x, int y, int w, int h){
    Window win = XCreateSimpleWindow(dpy, root, x, y, w, h, 0,
                                     COL_WIN_BORDER, COL_WIN_BG);
    XStoreName(dpy, win, title);
    XSelectInput(dpy, win, ExposureMask | ButtonPressMask | ButtonReleaseMask |
                         PointerMotionMask | StructureNotifyMask);
    XMapWindow(dpy, win);
    int idx = add_win(win, x, y, w, h);
    if(idx >= 0){
        strcpy(wins[idx].title, title);
        wins[idx].has_title = 1;
        active_win = idx;
    }
    fprintf(stderr, "KWM: created window '%s' xid=0x%lx\n", title, win);
}

/* ---- Main ---- */
int main(int argc, char *argv[]){
    fprintf(stderr, "=== KWM (xlib) starting ===\n");

    dpy = XOpenDisplay(NULL);
    if(!dpy){
        fprintf(stderr, "KWM: cannot open display\n");
        return 1;
    }
    fprintf(stderr, "KWM: display opened (proto %d.%d)\n",
            ProtocolVersion(dpy), ProtocolRevision(dpy));

    root = DefaultRootWindow(dpy);
    screen_w = DisplayWidth(dpy, DefaultScreen(dpy));
    screen_h = DisplayHeight(dpy, DefaultScreen(dpy));
    fprintf(stderr, "KWM: screen %dx%d\n", screen_w, screen_h);

    /* Create GC */
    gc = XCreateGC(dpy, root, 0, NULL);
    XSetForeground(dpy, gc, COL_WHITE);
    XSetBackground(dpy, gc, COL_DESKTOP);

    /* Intern atoms */
    WM_PROTOCOLS = XInternAtom(dpy, "WM_PROTOCOLS", False);
    WM_DELETE_WINDOW = XInternAtom(dpy, "WM_DELETE_WINDOW", False);
    _NET_WM_NAME = XInternAtom(dpy, "_NET_WM_NAME", False);
    UTF8_STRING = XInternAtom(dpy, "UTF8_STRING", False);
    _NET_CLIENT_LIST = XInternAtom(dpy, "_NET_CLIENT_LIST", False);
    fprintf(stderr, "KWM: atoms initialized\n");

    /* Select for SubstructureRedirectMask to intercept MapRequest */
    XSelectInput(dpy, root, SubstructureRedirectMask | SubstructureNotifyMask |
                            ExposureMask | ButtonPressMask);

    /* Create taskbar */
    taskbar = XCreateSimpleWindow(dpy, root, 0, 0, screen_w, TASKBAR_H, 0,
                                  COL_TASKBAR, COL_TASKBAR);
    XStoreName(dpy, taskbar, "KWM Taskbar");
    XSelectInput(dpy, taskbar, ExposureMask | ButtonPressMask | ButtonReleaseMask);
    XMapWindow(dpy, taskbar);

    /* Create demo windows */
    create_demo("Welcome to KernelOS KWM", 200, 100, 480, 320);
    create_demo("About KWM", 320, 180, 360, 240);

    /* Initial redraw */
    redraw_all();
    fprintf(stderr, "KWM: entering main loop\n");

    /* Main event loop */
    while(1){
        XEvent ev;
        XNextEvent(dpy, &ev);

        switch(ev.type){
        case Expose:
            if(ev.xexpose.window == taskbar)
                draw_taskbar();
            else if(ev.xexpose.window == root)
                redraw_all();
            else {
                int idx = find_win(ev.xexpose.window);
                if(idx >= 0) draw_decorations(idx);
            }
            break;

        case MapRequest:
            {
                /* New window wants to map — track it */
                Window w = ev.xmaprequest.window;
                int idx = find_win(w);
                if(idx < 0){
                    XWindowAttributes attr;
                    XGetWindowAttributes(dpy, w, &attr);
                    idx = add_win(w, attr.x, attr.y, attr.width, attr.height);
                    if(idx >= 0){
                        fetch_title(idx);
                        XSelectInput(dpy, w, ExposureMask | ButtonPressMask |
                                     ButtonReleaseMask | PointerMotionMask |
                                     StructureNotifyMask);
                    }
                }
                if(idx >= 0){
                    wins[idx].mapped = 1;
                    active_win = idx;
                }
                XMapWindow(dpy, w);
                fprintf(stderr, "KWM: MapRequest xid=0x%lx\n", w);
            }
            break;

        case MapNotify:
            {
                int idx = find_win(ev.xmap.window);
                if(idx >= 0){
                    wins[idx].mapped = 1;
                    fetch_title(idx);
                }
            }
            break;

        case UnmapNotify:
            {
                int idx = find_win(ev.xunmap.window);
                if(idx >= 0) wins[idx].mapped = 0;
            }
            break;

        case ConfigureNotify:
            {
                int idx = find_win(ev.xconfigure.window);
                if(idx >= 0){
                    wins[idx].x = ev.xconfigure.x;
                    wins[idx].y = ev.xconfigure.y;
                    wins[idx].w = ev.xconfigure.width;
                    wins[idx].h = ev.xconfigure.height;
                }
            }
            break;

        case ButtonPress:
            {
                int rx = ev.xbutton.x_root;
                int ry = ev.xbutton.y_root;

                if(ev.xbutton.window == taskbar || ry < TASKBAR_H){
                    if(hit_start(rx, ry)){
                        fprintf(stderr, "KWM: Start clicked\n");
                        break;
                    }
                    int btn = hit_taskbar_btn(rx, ry);
                    if(btn >= 0){
                        activate_win(btn);
                        break;
                    }
                    break;
                }

                /* Check windows (topmost first) */
                for(int i = num_wins - 1; i >= 0; i--){
                    if(!wins[i].mapped) continue;
                    if(rx < wins[i].x || rx >= wins[i].x + wins[i].w) continue;
                    if(ry < wins[i].y || ry >= wins[i].y + wins[i].h) continue;

                    int lx = rx - wins[i].x;
                    int ly = ry - wins[i].y;

                    if(hit_close(i, lx, ly)){
                        close_win(i);
                        break;
                    }
                    if(hit_minimize(i, lx, ly)){
                        min_win(i);
                        break;
                    }
                    if(hit_titlebar(i, lx, ly)){
                        activate_win(i);
                        drag_win = i;
                        drag_ox = lx;
                        drag_oy = ly;
                        break;
                    }
                    activate_win(i);
                    break;
                }
                redraw_all();
            }
            break;

        case ButtonRelease:
            drag_win = -1;
            break;

        case MotionNotify:
            if(drag_win >= 0 && drag_win < num_wins){
                int nx = ev.xmotion.x_root - drag_ox;
                int ny = ev.xmotion.y_root - drag_oy;
                if(nx < 0) nx = 0;
                if(ny < TASKBAR_H) ny = TASKBAR_H;
                if(nx + wins[drag_win].w > screen_w) nx = screen_w - wins[drag_win].w;
                if(ny + wins[drag_win].h > screen_h) ny = screen_h - wins[drag_win].h;
                wins[drag_win].x = nx;
                wins[drag_win].y = ny;
                XMoveWindow(dpy, wins[drag_win].xid, nx, ny);
                redraw_all();
            }
            break;

        case ClientMessage:
            {
                int idx = find_win(ev.xclient.window);
                if(idx >= 0 && ev.xclient.message_type == WM_PROTOCOLS &&
                   ev.xclient.data.l[0] == WM_DELETE_WINDOW){
                    wins[idx].mapped = 0;
                }
            }
            break;
        }
    }

    XCloseDisplay(dpy);
    return 0;
}
