/* test_app.c — simple Xlib app that looks like a GTK application */
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>

int main(int argc, char *argv[]){
    Display *dpy = XOpenDisplay(NULL);
    if(!dpy){ fprintf(stderr, "Cannot open display\n"); return 1; }
    
    Window root = DefaultRootWindow(dpy);
    int screen = DefaultScreen(dpy);
    
    /* Create application window */
    Window win = XCreateSimpleWindow(dpy, root, 100, 100, 400, 300, 0,
                                     0xC0C0C0, 0xFAFAFA);
    XStoreName(dpy, win, "GTK Application");
    XSelectInput(dpy, win, ExposureMask | ButtonPressMask | StructureNotifyMask);
    XMapWindow(dpy, win);
    
    GC gc = XCreateGC(dpy, win, 0, NULL);
    
    while(1){
        XEvent ev;
        XNextEvent(dpy, &ev);
        
        if(ev.type == Expose){
            /* Header bar (like GTK header bar) */
            XSetForeground(dpy, gc, 0x3584E4);
            XFillRectangle(dpy, win, gc, 0, 0, 400, 40);
            
            XSetForeground(dpy, gc, 0xFFFFFF);
            XDrawString(dpy, win, gc, 12, 25, "GTK Application", 15);
            
            /* Content area */
            XSetForeground(dpy, gc, 0xFAFAFA);
            XFillRectangle(dpy, win, gc, 0, 40, 400, 260);
            
            /* Label */
            XSetForeground(dpy, gc, 0x202020);
            XDrawString(dpy, win, gc, 20, 70, "Hello from X11!", 15);
            XDrawString(dpy, win, gc, 20, 90, "This is a real Xlib app", 23);
            XDrawString(dpy, win, gc, 20, 110, "running on Xvfb + KWM", 22);
            
            /* Button */
            XSetForeground(dpy, gc, 0x3584E4);
            XFillRectangle(dpy, win, gc, 20, 140, 100, 32);
            XSetForeground(dpy, gc, 0xFFFFFF);
            XDrawString(dpy, win, gc, 45, 160, "Click Me", 8);
            
            /* Entry field */
            XSetForeground(dpy, gc, 0xFFFFFF);
            XFillRectangle(dpy, win, gc, 20, 190, 200, 28);
            XSetForeground(dpy, gc, 0x808080);
            XDrawRectangle(dpy, win, gc, 20, 190, 200, 28);
            XSetForeground(dpy, gc, 0x202020);
            XDrawString(dpy, win, gc, 28, 208, "Type here...", 13);
            
            /* Checkbox */
            XSetForeground(dpy, gc, 0xFFFFFF);
            XFillRectangle(dpy, win, gc, 20, 240, 16, 16);
            XSetForeground(dpy, gc, 0x808080);
            XDrawRectangle(dpy, win, gc, 20, 240, 16, 16);
            XSetForeground(dpy, gc, 0x202020);
            XDrawString(dpy, win, gc, 42, 253, "Enable feature", 14);
            
            XFlush(dpy);
        }
        else if(ev.type == ButtonPress){
            /* Exit on button click */
            if(ev.xbutton.x >= 20 && ev.xbutton.x < 120 &&
               ev.xbutton.y >= 140 && ev.xbutton.y < 172){
                break;
            }
        }
    }
    
    XFreeGC(dpy, gc);
    XDestroyWindow(dpy, win);
    XCloseDisplay(dpy);
    return 0;
}
