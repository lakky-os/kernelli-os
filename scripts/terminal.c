/* terminal.c — simple terminal emulator using Xlib
 * Simulates xterm: draws a terminal window with text.
 * The window decorations (title bar, buttons) are drawn by openbox.
 *
 * Compile: gcc -O2 -o terminal terminal.c -lX11
 */
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>

int main(void) {
    Display *dpy = XOpenDisplay(NULL);
    if(!dpy) { fprintf(stderr, "Cannot open display\n"); return 1; }

    int screen = DefaultScreen(dpy);
    Window root = RootWindow(dpy, screen);

    /* Create terminal window */
    Window win = XCreateSimpleWindow(dpy, root, 100, 100, 500, 350, 1,
                                     BlackPixel(dpy, screen),
                                     WhitePixel(dpy, screen));
    XStoreName(dpy, win, "terminal");
    XSelectInput(dpy, win, ExposureMask | KeyPressMask | StructureNotifyMask);
    XMapWindow(dpy, win);

    GC gc = XCreateGC(dpy, win, 0, NULL);
    XFontStruct *font = XLoadQueryFont(dpy, "fixed");
    if(font) XSetFont(dpy, gc, font->fid);

    XEvent ev;
    char buf[256];
    int bufpos = 0;
    buf[0] = 0;

    while(1) {
        XNextEvent(dpy, &ev);

        if(ev.type == Expose) {
            /* Clear window */
            XSetForeground(dpy, gc, WhitePixel(dpy, screen));
            XFillRectangle(dpy, win, gc, 0, 0, 500, 350);

            /* Draw terminal text (black text on white) */
            int y = 20;
            XSetForeground(dpy, gc, BlackPixel(dpy, screen));
            XDrawString(dpy, win, gc, 10, y, "$ ls", 4); y += 20;
            XDrawString(dpy, win, gc, 10, y, "hello.txt  readme.md  src/", 27); y += 20;
            XDrawString(dpy, win, gc, 10, y, "$ uname -a", 10); y += 20;
            XDrawString(dpy, win, gc, 10, y, "Linux kernelos 5.0.0 #1 i686 GNU/Linux", 38); y += 20;
            XDrawString(dpy, win, gc, 10, y, "$ echo Hello World", 18); y += 20;
            XDrawString(dpy, win, gc, 10, y, "Hello World", 11); y += 20;
            XDrawString(dpy, win, gc, 10, y, "$ pwd", 5); y += 20;
            XDrawString(dpy, win, gc, 10, y, "/home/user", 10); y += 20;
            XDrawString(dpy, win, gc, 10, y, "$ date", 6); y += 20;
            time_t t = time(NULL);
            struct tm *tm = localtime(&t);
            char datebuf[64];
            snprintf(datebuf, sizeof(datebuf), "%s", asctime(tm));
            datebuf[strlen(datebuf)-1] = 0; /* remove newline */
            XDrawString(dpy, win, gc, 10, y, datebuf, strlen(datebuf)); y += 20;
            XDrawString(dpy, win, gc, 10, y, "$ ", 2);
            XDrawString(dpy, win, gc, 22, y, buf, strlen(buf));

            /* Draw cursor */
            int cx = 22 + (bufpos * 7);
            XDrawLine(dpy, win, gc, cx, y - 12, cx, y);
        }

        if(ev.type == KeyPress) {
            char keybuf[8];
            KeySym keysym;
            int n = XLookupString(&ev.xkey, keybuf, sizeof(keybuf), &keysym, NULL);
            if(n > 0 && keysym == XK_Return) {
                buf[0] = 0; bufpos = 0;
                XClearWindow(dpy, win);
            } else if(n > 0 && bufpos < 250) {
                buf[bufpos++] = keybuf[0];
                buf[bufpos] = 0;
            }
            if(keysym == XK_Escape) break;
            /* Force redraw */
            XEvent expose;
            expose.type = Expose;
            expose.xexpose.window = win;
            XSendEvent(dpy, win, False, ExposureMask, &expose);
        }
    }

    XFreeGC(dpy, gc);
    XDestroyWindow(dpy, win);
    XCloseDisplay(dpy);
    return 0;
}
