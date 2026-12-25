/* uitest.c — простое Xlib приложение
 * Создаёт окно и рисует контент (прямоугольник + текст).
 * Декорации окна (title bar, кнопки) рисует WM (openbox/twm).
 *
 * Компиляция: gcc -O2 -o uitest uitest.c -lX11
 * Запуск: DISPLAY=:1 ./uitest
 */
#include <X11/Xlib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void) {
    Display *display;
    Window window;
    XEvent event;
    char *msg = "uitest: Xlib on Xvfb + Openbox";
    int screen;

    /* 1. Подключение к X-серверу */
    display = XOpenDisplay(NULL);
    if (display == NULL) {
        fprintf(stderr, "Cannot connect to X server\n");
        exit(1);
    }

    screen = DefaultScreen(display);

    /* 2. Создание простого окна */
    window = XCreateSimpleWindow(
        display,
        RootWindow(display, screen),
        10, 10,          /* позиция x, y */
        400, 300,        /* ширина, высота */
        1,               /* ширина рамки */
        BlackPixel(display, screen),
        WhitePixel(display, screen)
    );

    /* 3. Подписка на события */
    XSelectInput(display, window, ExposureMask | KeyPressMask);

    /* 4. Отображение окна */
    XMapWindow(display, window);

    /* 5. Цикл обработки событий */
    while (1) {
        XNextEvent(display, &event);

        if (event.type == Expose) {
            /* Перерисовка содержимого */
            XFillRectangle(display, window, DefaultGC(display, screen),
                           20, 20, 100, 60);
            XDrawString(display, window, DefaultGC(display, screen),
                        50, 120, msg, strlen(msg));
        }

        if (event.type == KeyPress) {
            break;
        }
    }

    /* 6. Закрытие */
    XCloseDisplay(display);
    return 0;
}
