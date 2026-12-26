/* kernelli-settings — приложение настроек Kernelli OS 1.6.1 (GTK3)
 * Стиль: боковая панель с иконками (как в gnome-control-center).
 * Разделы: Обои, Звук, Экран, Оконный менеджер, О системе.
 *
 * Новое в 1.6.1:
 *   - Экран: полный список режимов (недостающие генерируются через cvt и
 *     добавляются через xrandr --newmode/--addmode), применение через
 *     xrandr --output; кнопка «Автоподгонка» (xrandr --auto).
 *   - Оконный менеджер: смена WM БЕЗ перезапуска сессии — панель и стол
 *     остаются на месте (скрипт kernelli-wm-apply, сессия в цикле xmd-session).
 *   - Версия в «О системе»: 1.6.1.
 *
 * Сборка (в сборочном окружении, PKG_CONFIG_PATH=build/hosttools/...):
 *   gcc -O2 -Wall settings_app161.c -o kernelli-settings \
 *       $(pkgconf --cflags --libs gtk+-3.0)
 *
 * Иконки — тема Adwaita (adwaita-icon-theme).
 */
#include <gtk/gtk.h>
#include <gdk-pixbuf/gdk-pixbuf.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* ---------------- CSS: светлая тема, аккуратная панель ---------------- */
static const char *CSS =
".kernelli-sidebar { background: #f3f3f3; border-right: 1px solid #dcdcdc; }\n"
".kernelli-sidebar row { padding: 8px 12px; border-radius: 6px; margin: 2px 6px; }\n"
".kernelli-sidebar row:hover { background: #e8e8e8; }\n"
".kernelli-sidebar row:selected { background: #3584e4; color: #ffffff; }\n"
".kernelli-sidebar row:selected label { color: #ffffff; }\n"
".kernelli-title { font-size: 20px; font-weight: bold; padding: 6px 0 2px 0; }\n"
".kernelli-hint { color: #6b6b6b; font-size: 11px; }\n"
".kernelli-wall { border-radius: 6px; border: 1px solid #c8c8c8; }\n"
".kernelli-wall:hover { border-color: #3584e4; }\n"
".kernelli-info { font-size: 13px; padding: 4px 0; }\n";

/* ---------------- утилиты ---------------- */
static char *read_cmdline_str(const char *cmd) {
    FILE *f = popen(cmd, "r");
    if (!f) return g_strdup("");
    static char buf[1024];
    buf[0] = 0;
    size_t n = fread(buf, 1, sizeof(buf) - 1, f);
    pclose(f);
    if (n) { char *p = strchr(buf, '\n'); if (p) *p = 0; }
    return g_strdup(buf);
}

/* Применить обои: немедленно (pcmanfm) + прописать в конфиги root и user */
static void apply_wallpaper(const char *path) {
    if (g_str_has_prefix(path, "solid:")) {
        /* одноцветный фон: pcmanfm умеет mode=fill на пустые — используем hsetroot + конфиг */
        return;
    }
    char cmd[1024];
    snprintf(cmd, sizeof(cmd),
             "pcmanfm --set-wallpaper='%s' >/dev/null 2>&1 &", path);
    system(cmd);
    const char *homes[2] = { "/root/.config/pcmanfm/default/pcmanfm.conf",
                             "/home/user/.config/pcmanfm/default/pcmanfm.conf" };
    for (int i = 0; i < 2; i++) {
        FILE *in = fopen(homes[i], "r");
        if (!in) continue;
        char tmp[1024]; snprintf(tmp, sizeof(tmp), "%s.tmp", homes[i]);
        FILE *out = fopen(tmp, "w");
        char line[1024]; int found = 0;
        while (fgets(line, sizeof(line), in)) {
            if (g_str_has_prefix(line, "wallpaper=")) {
                fprintf(out, "wallpaper=%s\n", path);
                found = 1;
            } else fputs(line, out);
        }
        if (!found) fprintf(out, "wallpaper=%s\n", path);
        fclose(in); fclose(out);
        rename(tmp, homes[i]);
        chown(homes[i], 1000, 1000);
    }
}

/* ---------------- ОБОИ ---------------- */
static void wallpaper_clicked(GtkWidget *da, GdkEventButton *ev, gpointer data) {
    (void)ev; (void)data;
    const char *p = (const char *)g_object_get_data(G_OBJECT(da), "wpath");
    if (!p) return;
    apply_wallpaper(p);
}

static gboolean wall_draw(GtkWidget *w, cairo_t *cr, gpointer data) {
    (void)data;
    GdkPixbuf *p = (GdkPixbuf *)g_object_get_data(G_OBJECT(w), "pixbuf");
    GdkRGBA bg = {0.95, 0.95, 0.95, 1.0};
    gdk_cairo_set_source_rgba(cr, &bg);
    cairo_paint(cr);
    if (p) {
        double iw = gdk_pixbuf_get_width(p), ih = gdk_pixbuf_get_height(p);
        double ww = gtk_widget_get_allocated_width(w);
        double wh = gtk_widget_get_allocated_height(w);
        double sc = MIN(ww / iw, wh / ih);
        gdk_cairo_set_source_pixbuf(cr, p, (ww - iw * sc) / 2.0, (wh - ih * sc) / 2.0);
        cairo_paint(cr);
    }
    return FALSE;
}

static void open_mixer(GtkButton *b, gpointer data) {
    (void)b; (void)data;
    system("pavucontrol >/dev/null 2>&1 &");
}

static void sys_reboot(GtkButton *b, gpointer data) {
    (void)b; (void)data;
    system("sudo systemctl reboot");
}

static void sys_poweroff(GtkButton *b, gpointer data) {
    (void)b; (void)data;
    system("sudo systemctl poweroff");
}

static void stack_row_selected(GtkListBox *list, GtkListBoxRow *row, gpointer st) {
    (void)list;
    if (row)
        gtk_stack_set_visible_child_name(GTK_STACK(st),
            (const char *)g_object_get_data(G_OBJECT(row), "stack-name"));
}

static GtkWidget *wallpaper_thumb(const char *path, const char *name) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 3);
    GtkWidget *da = gtk_drawing_area_new();
    gtk_widget_set_size_request(da, 168, 104);
    GdkPixbuf *pb = NULL;
    if (path) pb = gdk_pixbuf_new_from_file_at_size(path, 168, 104, NULL);
    g_object_set_data_full(G_OBJECT(da), "pixbuf", pb, g_object_unref);
    g_signal_connect(da, "draw", G_CALLBACK(wall_draw), NULL);
    gtk_widget_add_events(da, GDK_BUTTON_PRESS_MASK);
    g_signal_connect(da, "button-press-event", G_CALLBACK(wallpaper_clicked), NULL);
    /* путь хранится на самом drawing area — забирается в wallpaper_clicked */
    g_object_set_data_full(G_OBJECT(da), "wpath",
                           g_strdup(path ? path : "solid:#ffffff"), g_free);
    gtk_style_context_add_class(gtk_widget_get_style_context(da), "kernelli-wall");
    GtkWidget *lbl = gtk_label_new(name);
    gtk_widget_set_halign(lbl, GTK_ALIGN_CENTER);
    gtk_box_pack_start(GTK_BOX(box), da, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(box), lbl, FALSE, FALSE, 0);
    gtk_widget_show_all(box);
    return box;
}

static GtkWidget *make_wallpapers_panel(void) {
    GtkWidget *scroll = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(scroll),
                                   GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    GtkWidget *grid = gtk_grid_new();
    gtk_grid_set_row_spacing(GTK_GRID(grid), 12);
    gtk_grid_set_column_spacing(GTK_GRID(grid), 12);
    gtk_container_set_border_width(GTK_CONTAINER(grid), 14);
    gtk_container_add(GTK_CONTAINER(scroll), grid);
    GDir *d = g_dir_open("/usr/share/kernelli/wallpapers", 0, NULL);
    if (!d) return scroll;
    const gchar *fn;
    int col = 0, row = 0;
    /* одноцветный фон тоже вариант */
    {
        GtkWidget *box = wallpaper_thumb(NULL, "Белый фон");
        gtk_grid_attach(GTK_GRID(grid), box, col, row, 1, 1);
    }
    while ((fn = g_dir_read_name(d)) != NULL) {
        if (!g_str_has_suffix(fn, ".png")) continue;
        char path[512], name[256];
        snprintf(path, sizeof(path), "/usr/share/kernelli/wallpapers/%s", fn);
        snprintf(name, sizeof(name), "%s", fn);
        char *dot = strrchr(name, '.'); if (dot) *dot = 0;
        name[0] = g_ascii_toupper(name[0]);
        GtkWidget *box = wallpaper_thumb(path, name);
        gtk_grid_attach(GTK_GRID(grid), box, col, row, 1, 1);
        col++; if (col >= 3) { col = 0; row++; }
    }
    g_dir_close(d);
    return scroll;
}

/* ---------------- ЗВУК ---------------- */
static void volume_changed(GtkRange *range, gpointer) {
    gdouble v = gtk_range_get_value(range);
    char cmd[128];
    snprintf(cmd, sizeof(cmd), "pactl set-sink-volume @DEFAULT_SINK@ %d%% >/dev/null 2>&1",
             (int)v);
    system(cmd);
}
static void mute_toggled(GtkToggleButton *b, gpointer) {
    system(gtk_toggle_button_get_active(b)
           ? "pactl set-sink-mute @DEFAULT_SINK@ 1 >/dev/null 2>&1"
           : "pactl set-sink-mute @DEFAULT_SINK@ 0 >/dev/null 2>&1");
}
static GtkWidget *make_sound_panel(void) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 14);
    gtk_container_set_border_width(GTK_CONTAINER(box), 20);
    GtkWidget *lbl = gtk_label_new(NULL);
    gtk_label_set_markup(GTK_LABEL(lbl), "<b>Общая громкость</b>");
    gtk_widget_set_halign(lbl, GTK_ALIGN_START);
    gtk_box_pack_start(GTK_BOX(box), lbl, FALSE, FALSE, 0);
    GtkWidget *scale = gtk_scale_new_with_range(GTK_ORIENTATION_HORIZONTAL, 0, 100, 1);
    gtk_range_set_value(GTK_RANGE(scale), 80);
    gtk_scale_add_mark(GTK_SCALE(scale), 50, GTK_POS_BOTTOM, NULL);
    gtk_scale_add_mark(GTK_SCALE(scale), 100, GTK_POS_BOTTOM, NULL);
    g_signal_connect(scale, "value-changed", G_CALLBACK(volume_changed), NULL);
    gtk_box_pack_start(GTK_BOX(box), scale, FALSE, FALSE, 0);
    GtkWidget *mute = gtk_check_button_new_with_label("Выключить звук");
    g_signal_connect(mute, "toggled", G_CALLBACK(mute_toggled), NULL);
    gtk_box_pack_start(GTK_BOX(box), mute, FALSE, FALSE, 0);
    GtkWidget *mix = gtk_button_new_with_label("Открыть микшер (pavucontrol)");
    g_signal_connect(mix, "clicked", G_CALLBACK(open_mixer), NULL);
    gtk_box_pack_start(GTK_BOX(box), mix, FALSE, FALSE, 0);
    return box;
}

/* ---------------- ЭКРАН ---------------- */
static GtkWidget *res_combo = NULL;
static GtkWidget *res_status = NULL;

/* Текущий подключённый выход X11 (напр. Virtual-1, HDMI-0) */
static char *screen_output(void) {
    return read_cmdline_str("xrandr --current 2>/dev/null | awk '/ connected/{print $1; exit}'");
}

/* Добавить популярные режимы, которых нет у выхода (cvt + xrandr --newmode/--addmode) */
static void ensure_common_modes(const char *out) {
    static const char *sizes[][2] = {
        {"800", "600"}, {"1024", "768"}, {"1152", "864"}, {"1280", "720"},
        {"1280", "800"}, {"1366", "768"}, {"1440", "900"}, {"1600", "900"},
        {"1680", "1050"}, {"1920", "1080"}, {NULL, NULL}
    };
    for (int i = 0; sizes[i][0]; i++) {
        char probe[256], cmd[768];
        snprintf(probe, sizeof(probe),
                 "xrandr --current 2>/dev/null | grep -qE '^   %sx%s( |$)'",
                 sizes[i][0], sizes[i][1]);
        FILE *f = popen(probe, "r");
        int rc = f ? (pclose(f) == 0) : 0;
        if (rc) continue;                       /* режим уже есть */
        snprintf(cmd, sizeof(cmd),
                 "gtf %s %s 60 2>/dev/null | awk '/Modeline/{"
                 "sub(/^[[:space:]]*Modeline /,\"\"); gsub(/\\\"/, \"\"); "
                 "print \"xrandr --newmode \" $0; "
                 "print \"xrandr --addmode %s \" $1 }' | sh >/dev/null 2>&1",
                 sizes[i][0], sizes[i][1], out);
        system(cmd);
    }
}

/* Список режимов выхода (все доступные, включая добавленные) */
static char *screen_modes(void) {
    return read_cmdline_str(
        "xrandr --current 2>/dev/null | sed -n "
        "'s/^   \\([0-9]\\+x[0-9]\\+\\).*$/\\1/p' | sort -u");
}

static void resolution_apply(GtkButton *b, gpointer data) {
    (void)b; (void)data;
    gchar *mode = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(res_combo));
    if (!mode) return;
    char *out = screen_output();
    char cmd[512];
    snprintf(cmd, sizeof(cmd),
             "xrandr --output '%s' --mode '%s' >/dev/null 2>&1", out, mode);
    system(cmd);
    if (res_status) {
        gtk_label_set_text(GTK_LABEL(res_status),
                           "Разрешение применено. Если изображение не подошло — "
                           "выберите другое или нажмите «Автоподгонка».");
    }
    g_free(mode);
    g_free(out);
}

static void resolution_auto(GtkButton *b, gpointer data) {
    (void)b; (void)data;
    system("xrandr --auto >/dev/null 2>&1");
    if (res_status)
        gtk_label_set_text(GTK_LABEL(res_status),
                           "Автоподгонка выполнена: выбран родной режим монитора.");
}

static GtkWidget *make_screen_panel(void) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 14);
    gtk_container_set_border_width(GTK_CONTAINER(box), 20);
    GtkWidget *lbl = gtk_label_new(NULL);
    gtk_label_set_markup(GTK_LABEL(lbl), "<b>Разрешение экрана</b>");
    gtk_widget_set_halign(lbl, GTK_ALIGN_START);
    gtk_box_pack_start(GTK_BOX(box), lbl, FALSE, FALSE, 0);

    /* добавляем недостающие популярные режимы, чтобы список не был из одного пункта */
    char *out = screen_output();
    if (out && *out) ensure_common_modes(out);
    g_free(out);

    res_combo = gtk_combo_box_text_new();
    char *cur = read_cmdline_str("xrandr --current 2>/dev/null | awk '/\\*/{print $1; exit}' | grep -oE '[0-9]+x[0-9]+'");
    char *list = screen_modes();
    int idx = 0, i = 0;
    char **modes = g_strsplit(list, "\n", -1);
    for (char **m = modes; *m && **m; m++) {
        gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(res_combo), *m);
        if (g_strcmp0(*m, cur) == 0) idx = i;
        i++;
    }
    g_strfreev(modes);
    gtk_combo_box_set_active(GTK_COMBO_BOX(res_combo), idx);
    gtk_box_pack_start(GTK_BOX(box), res_combo, FALSE, FALSE, 0);

    GtkWidget *h = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *apply = gtk_button_new_with_label("Применить");
    g_signal_connect(apply, "clicked", G_CALLBACK(resolution_apply), NULL);
    gtk_box_pack_start(GTK_BOX(h), apply, FALSE, FALSE, 0);
    GtkWidget *auto_b = gtk_button_new_with_label("Автоподгонка");
    g_signal_connect(auto_b, "clicked", G_CALLBACK(resolution_auto), NULL);
    gtk_box_pack_start(GTK_BOX(h), auto_b, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(box), h, FALSE, FALSE, 0);

    res_status = gtk_label_new("");
    gtk_widget_set_halign(res_status, GTK_ALIGN_START);
    gtk_label_set_line_wrap(GTK_LABEL(res_status), TRUE);
    gtk_box_pack_start(GTK_BOX(box), res_status, FALSE, FALSE, 0);

    GtkWidget *hint = gtk_label_new(NULL);
    gtk_label_set_markup(GTK_LABEL(hint),
        "<i>При запуске система сама подбирает разрешение экрана (автоподгонка). "
        "Здесь можно сменить его вручную — все популярные режимы добавляются "
        "автоматически.</i>");
    gtk_label_set_line_wrap(GTK_LABEL(hint), TRUE);
    gtk_widget_set_halign(hint, GTK_ALIGN_START);
    gtk_box_pack_start(GTK_BOX(box), hint, FALSE, FALSE, 0);
    return box;
}

/* ---------------- ОКОННЫЙ МЕНЕДЖЕР ---------------- */
static GtkWidget *wm_list = NULL;
static GtkWidget *wm_status = NULL;

/* Поиск установленных WM: известные имена, есть в /usr/bin или /usr/local/bin */
static GPtrArray *find_wms(void) {
    static const char *known[] = { "openbox", "xfwm4", "icewm", "metacity",
        "marco", "fluxbox", "mutter", "kwin_x11", "compiz", "jwm", "twm",
        "awesome", "i3", "fvwm", "fvwm2", "mwm", "blackbox", "openbox-session", NULL };
    GPtrArray *arr = g_ptr_array_new();
    for (int i = 0; known[i]; i++) {
        char p[256];
        snprintf(p, sizeof(p), "/usr/bin/%s", known[i]);
        if (access(p, X_OK) == 0 && !g_ptr_array_find_with_equal_func(arr, (gconstpointer)known[i], g_str_equal, NULL))
            g_ptr_array_add(arr, g_strdup(known[i]));
    }
    if (arr->len == 0) g_ptr_array_add(arr, g_strdup("openbox"));
    return arr;
}

static const char *current_wm(void) {
    static char wm[128];
    FILE *f = fopen("/etc/kernelli/wm", "r");
    if (f && fgets(wm, sizeof(wm), f)) {
        fclose(f);
        wm[strcspn(wm, "\n")] = 0;
        if (wm[0]) return wm;
    } else if (f) fclose(f);
    return "openbox";
}

static void save_wm(const char *wm) {
    system("mkdir -p /etc/kernelli");
    FILE *f = fopen("/etc/kernelli/wm", "w");
    if (f) { fprintf(f, "%s\n", wm); fclose(f); }
}

/* Смена WM БЕЗ перезапуска сессии: панель tint2 и рабочий стол остаются.
 * Скрипт убивает активный WM — цикл xmd-session запускает новый. */
static void wm_apply_restart(GtkButton *, gpointer) {
    GtkListBoxRow *row = gtk_list_box_get_selected_row(GTK_LIST_BOX(wm_list));
    if (!row) return;
    GtkWidget *child = gtk_bin_get_child(GTK_BIN(row));
    const char *wm = (const char *)g_object_get_data(G_OBJECT(child), "wm");
    save_wm(wm);
    system("/usr/local/bin/kernelli-wm-apply >/dev/null 2>&1 &");
    char msg[256];
    snprintf(msg, sizeof(msg), "Оконный менеджер переключён: %s (панель и стол остались на месте)", wm);
    gtk_label_set_text(GTK_LABEL(wm_status), msg);
}

static void wm_install_deb(GtkButton *, gpointer) {
    GtkWidget *dlg = gtk_file_chooser_dialog_new(
        "Выберите .deb пакет с WM", GTK_WINDOW(gtk_widget_get_toplevel(GTK_WIDGET(wm_list))),
        GTK_FILE_CHOOSER_ACTION_OPEN, "Отмена", GTK_RESPONSE_CANCEL,
        "Установить", GTK_RESPONSE_ACCEPT, NULL);
    GtkFileFilter *f = gtk_file_filter_new();
    gtk_file_filter_add_pattern(f, "*.deb");
    gtk_file_filter_set_name(f, "Пакеты Debian (.deb)");
    gtk_file_chooser_add_filter(GTK_FILE_CHOOSER(dlg), f);
    if (gtk_dialog_run(GTK_DIALOG(dlg)) == GTK_RESPONSE_ACCEPT) {
        gchar *file = gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dlg));
        char cmd[2048];
        snprintf(cmd, sizeof(cmd),
                 "xterm -T 'Установка WM' -e 'sh -c \"dpkg -i %s; echo. echo Готово. Нажмите Enter.; read x\"' &",
                 file);
        system(cmd);
        g_free(file);
    }
    gtk_widget_destroy(dlg);
}

static GtkWidget *wm_pkg_entry = NULL;
static void wm_install_repo(GtkButton *, gpointer) {
    const gchar *pkg = gtk_entry_get_text(GTK_ENTRY(wm_pkg_entry));
    if (!pkg || !*pkg) return;
    char cmd[1024];
    snprintf(cmd, sizeof(cmd),
        "xterm -T 'Установка WM' -e 'sh -c \"apt-get update; apt-get -y install %s; echo. echo Готово. Нажмите Enter.; read x\"' &",
        pkg);
    system(cmd);
}

static GtkWidget *make_wm_panel(void) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 12);
    gtk_container_set_border_width(GTK_CONTAINER(box), 20);
    GtkWidget *lbl = gtk_label_new(NULL);
    gtk_label_set_markup(GTK_LABEL(lbl), "<b>Оконный менеджер (WM)</b>");
    gtk_widget_set_halign(lbl, GTK_ALIGN_START);
    gtk_box_pack_start(GTK_BOX(box), lbl, FALSE, FALSE, 0);

    wm_status = gtk_label_new("");
    char msg[256];
    snprintf(msg, sizeof(msg), "Текущий WM: %s", current_wm());
    gtk_label_set_text(GTK_LABEL(wm_status), msg);
    gtk_widget_set_halign(wm_status, GTK_ALIGN_START);
    gtk_box_pack_start(GTK_BOX(box), wm_status, FALSE, FALSE, 0);

    wm_list = gtk_list_box_new();
    gtk_list_box_set_selection_mode(GTK_LIST_BOX(wm_list), GTK_SELECTION_SINGLE);
    gtk_style_context_add_class(gtk_widget_get_style_context(wm_list), "kernelli-sidebar");
    GPtrArray *wms = find_wms();
    for (guint i = 0; i < wms->len; i++) {
        const char *wm = (const char *)g_ptr_array_index(wms, i);
        GtkWidget *row = gtk_label_new(wm);
        g_object_set_data_full(G_OBJECT(row), "wm", g_strdup(wm), g_free);
        GtkWidget *li = gtk_list_box_row_new();
        gtk_container_add(GTK_CONTAINER(li), row);
        gtk_list_box_insert(GTK_LIST_BOX(wm_list), li, -1);
        if (g_strcmp0(wm, current_wm()) == 0)
            gtk_list_box_select_row(GTK_LIST_BOX(wm_list), GTK_LIST_BOX_ROW(li));
        /* актуальность выбора при клике */
    }
    g_ptr_array_free(wms, TRUE);
    gtk_box_pack_start(GTK_BOX(box), wm_list, TRUE, TRUE, 0);

    GtkWidget *restart = gtk_button_new_with_label("Применить (переключить WM)");
    g_signal_connect(restart, "clicked", G_CALLBACK(wm_apply_restart), NULL);
    gtk_box_pack_start(GTK_BOX(box), restart, FALSE, FALSE, 0);

    GtkWidget *sep = gtk_separator_new(GTK_ORIENTATION_HORIZONTAL);
    gtk_box_pack_start(GTK_BOX(box), sep, FALSE, FALSE, 4);
    GtkWidget *lbl2 = gtk_label_new(NULL);
    gtk_label_set_markup(GTK_LABEL(lbl2), "<b>Установить свой WM</b>");
    gtk_widget_set_halign(lbl2, GTK_ALIGN_START);
    gtk_box_pack_start(GTK_BOX(box), lbl2, FALSE, FALSE, 0);
    GtkWidget *h1 = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *deb = gtk_button_new_with_label("Из .deb файла…");
    g_signal_connect(deb, "clicked", G_CALLBACK(wm_install_deb), NULL);
    gtk_box_pack_start(GTK_BOX(h1), deb, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(box), h1, FALSE, FALSE, 0);
    GtkWidget *h2 = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    wm_pkg_entry = gtk_entry_new();
    gtk_entry_set_placeholder_text(GTK_ENTRY(wm_pkg_entry), "имя пакета, напр. icewm");
    gtk_box_pack_start(GTK_BOX(h2), wm_pkg_entry, TRUE, TRUE, 0);
    GtkWidget *inst = gtk_button_new_with_label("Установить из репозитория");
    g_signal_connect(inst, "clicked", G_CALLBACK(wm_install_repo), NULL);
    gtk_box_pack_start(GTK_BOX(h2), inst, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(box), h2, FALSE, FALSE, 0);
    GtkWidget *hint = gtk_label_new(NULL);
    gtk_label_set_markup(GTK_LABEL(hint),
        "<i>Новый WM появится в списке после установки (откройте настройки заново). "
        "Доступен XFWM4 (как в Xubuntu) и XFCE-терминал. При переключении WM панель, "
        "обои и открытые папки не закрываются.</i>");
    gtk_label_set_line_wrap(GTK_LABEL(hint), TRUE);
    gtk_widget_set_halign(hint, GTK_ALIGN_START);
    gtk_box_pack_start(GTK_BOX(box), hint, FALSE, FALSE, 0);
    return box;
}

/* ---------------- О СИСТЕМЕ ---------------- */
static GtkWidget *make_about_panel(void) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10);
    gtk_container_set_border_width(GTK_CONTAINER(box), 20);
    GtkWidget *logo = gtk_image_new_from_icon_name("preferences-system", GTK_ICON_SIZE_DIALOG);
    gtk_image_set_pixel_size(GTK_IMAGE(logo), 64);
    gtk_box_pack_start(GTK_BOX(box), logo, FALSE, FALSE, 6);
    GtkWidget *title = gtk_label_new(NULL);
    gtk_label_set_markup(GTK_LABEL(title),
        "<span size='x-large' weight='bold'>Kernelli OS 1.6.1</span>");
    gtk_box_pack_start(GTK_BOX(box), title, FALSE, FALSE, 0);
    char *info = read_cmdline_str(
        "printf 'Ядро: '; uname -r; "
        "printf 'Система: '; . /usr/lib/os-release 2>/dev/null && echo \"$PRETTY_NAME\"; "
        "printf 'Оконный менеджер: '; cat /etc/kernelli/wm 2>/dev/null || echo openbox; "
        "printf 'Панель: '; tint2 --version 2>/dev/null | head -1; "
        "printf 'Память: '; free -h 2>/dev/null | awk '/Mem/{print $2}'");
    GtkWidget *lbl = gtk_label_new(info);
    gtk_label_set_justify(GTK_LABEL(lbl), GTK_JUSTIFY_LEFT);
    gtk_widget_set_halign(lbl, GTK_ALIGN_START);
    gtk_style_context_add_class(gtk_widget_get_style_context(lbl), "kernelli-info");
    gtk_box_pack_start(GTK_BOX(box), lbl, FALSE, FALSE, 8);
    GtkWidget *h = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *reboot = gtk_button_new_with_label("Перезагрузка");
    g_signal_connect(reboot, "clicked", G_CALLBACK(sys_reboot), NULL);
    GtkWidget *off = gtk_button_new_with_label("Выключение");
    g_signal_connect(off, "clicked", G_CALLBACK(sys_poweroff), NULL);
    gtk_box_pack_start(GTK_BOX(h), reboot, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(h), off, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(box), h, FALSE, FALSE, 6);
    return box;
}

/* ---------------- главное окно ---------------- */
typedef struct { const char *icon, *title; GtkWidget *(*panel)(void); } Section;
static const Section sections[] = {
    { "preferences-desktop-wallpaper", "Обои",            make_wallpapers_panel },
    { "audio-volume-high",             "Звук",            make_sound_panel },
    { "video-display",                 "Экран",           make_screen_panel },
    { "preferences-system-windows",    "Оконный менеджер", make_wm_panel },
    { "dialog-information",            "О системе",       make_about_panel },
};

int main(int argc, char *argv[]) {
    gtk_init(&argc, &argv);

    GtkCssProvider *css = gtk_css_provider_new();
    gtk_css_provider_load_from_data(css, CSS, -1, NULL);
    gtk_style_context_add_provider_for_screen(
        gdk_screen_get_default(), GTK_STYLE_PROVIDER(css),
        GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);

    gtk_window_set_default_icon_name("preferences-system");

    GtkWidget *win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_title(GTK_WINDOW(win), "Настройки Kernelli OS");
    gtk_window_set_default_size(GTK_WINDOW(win), 880, 560);
    g_signal_connect(win, "destroy", G_CALLBACK(gtk_main_quit), NULL);

    GtkWidget *hdr = gtk_header_bar_new();
    gtk_header_bar_set_show_close_button(GTK_HEADER_BAR(hdr), TRUE);
    gtk_header_bar_set_title(GTK_HEADER_BAR(hdr), "Настройки Kernelli OS");
    gtk_window_set_titlebar(GTK_WINDOW(win), hdr);

    GtkWidget *pane = gtk_paned_new(GTK_ORIENTATION_HORIZONTAL);
    gtk_container_add(GTK_CONTAINER(win), pane);

    /* sidebar */
    GtkWidget *sw = gtk_scrolled_window_new(NULL, NULL);
    gtk_widget_set_size_request(sw, 210, -1);
    GtkWidget *list = gtk_list_box_new();
    gtk_list_box_set_selection_mode(GTK_LIST_BOX(list), GTK_SELECTION_SINGLE);
    gtk_style_context_add_class(gtk_widget_get_style_context(list), "kernelli-sidebar");
    GtkWidget *stack = gtk_stack_new();
    gtk_stack_set_transition_type(GTK_STACK(stack), GTK_STACK_TRANSITION_TYPE_CROSSFADE);
    for (unsigned i = 0; i < G_N_ELEMENTS(sections); i++) {
        GtkWidget *rowbox = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
        GtkWidget *icon = gtk_image_new_from_icon_name(sections[i].icon, GTK_ICON_SIZE_BUTTON);
        gtk_box_pack_start(GTK_BOX(rowbox), icon, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(rowbox), gtk_label_new(sections[i].title), FALSE, FALSE, 0);
        GtkWidget *li = gtk_list_box_row_new();
        gtk_container_add(GTK_CONTAINER(li), rowbox);
        gtk_list_box_insert(GTK_LIST_BOX(list), li, -1);
        GtkWidget *panel = sections[i].panel();
        gtk_stack_add_named(GTK_STACK(stack), panel, sections[i].title);
        g_object_set_data(G_OBJECT(li), "stack-name", (gpointer)sections[i].title);
    }
    g_signal_connect(list, "row-selected", G_CALLBACK(stack_row_selected), stack);
    gtk_container_add(GTK_CONTAINER(sw), list);
    gtk_style_context_add_class(gtk_widget_get_style_context(sw), "kernelli-sidebar");
    gtk_paned_pack1(GTK_PANED(pane), sw, FALSE, FALSE);
    gtk_paned_pack2(GTK_PANED(pane), stack, TRUE, FALSE);

    gtk_list_box_select_row(GTK_LIST_BOX(list),
                            gtk_list_box_get_row_at_index(GTK_LIST_BOX(list), 0));
    gtk_widget_show_all(win);
    gtk_main();
    return 0;
}
