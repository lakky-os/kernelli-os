/* settings_gtk3.c — Settings application using GTK3
 *
 * Features:
 *   - Display settings (resolution)
 *   - Sound settings (volume)
 *   - Driver management
 *   - System info
 *   - GNU icons in buttons
 *
 * Compile: gcc -O2 -o settings_gtk3 settings_gtk3.c $(pkg-config --cflags --libs gtk+-3.0)
 * Run: DISPLAY=:1 ./settings_gtk3
 */
#include <gtk/gtk.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>

/* ---- Callbacks ---- */
static void on_display_changed(GtkComboBox *combo, gpointer data) {
    gchar *text = gtk_combo_box_text_get_active_text(combo);
    if (text) {
        g_print("Display resolution changed to: %s\n", text);
        g_free(text);
    }
}

static void on_volume_changed(GtkRange *range, gpointer data) {
    gdouble val = gtk_range_get_value(range);
    g_print("Volume: %.0f%%\n", val);
}

static void on_driver_toggle(GtkToggleButton *btn, gpointer data) {
    const gchar *name = (const gchar*)data;
    gboolean active = gtk_toggle_button_get_active(btn);
    g_print("Driver %s: %s\n", name, active ? "enabled" : "disabled");
}

static void on_reboot(GtkButton *btn, gpointer data) {
    g_print("System reboot requested\n");
    gtk_main_quit();
}

/* ---- Create settings window ---- */
static GtkWidget* create_settings_window(void) {
    GtkWidget *win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_title(GTK_WINDOW(win), "KernelOS Settings");
    gtk_window_set_default_size(GTK_WINDOW(win), 500, 400);
    gtk_container_set_border_width(GTK_CONTAINER(win), 10);
    g_signal_connect(win, "destroy", G_CALLBACK(gtk_main_quit), NULL);

    /* Main vertical box */
    GtkWidget *vbox = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10);
    gtk_container_add(GTK_CONTAINER(win), vbox);

    /* Title */
    GtkWidget *title = gtk_label_new(NULL);
    gtk_label_set_markup(GTK_LABEL(title), 
        "<span size='x-large' weight='bold'>KernelOS Settings</span>");
    gtk_box_pack_start(GTK_BOX(vbox), title, FALSE, FALSE, 5);

    /* Notebook for tabs */
    GtkWidget *notebook = gtk_notebook_new();
    gtk_box_pack_start(GTK_BOX(vbox), notebook, TRUE, TRUE, 0);

    /* ---- Tab 1: Display ---- */
    GtkWidget *display_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10);
    gtk_container_set_border_width(GTK_CONTAINER(display_box), 10);

    GtkWidget *display_label = gtk_label_new("Display Resolution:");
    gtk_box_pack_start(GTK_BOX(display_box), display_label, FALSE, FALSE, 0);

    GtkWidget *resolution = gtk_combo_box_text_new();
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(resolution), "1024 x 768");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(resolution), "1280 x 1024");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(resolution), "1920 x 1080");
    gtk_combo_box_set_active(GTK_COMBO_BOX(resolution), 0);
    g_signal_connect(resolution, "changed", G_CALLBACK(on_display_changed), NULL);
    gtk_box_pack_start(GTK_BOX(display_box), resolution, FALSE, FALSE, 0);

    GtkWidget *display_btn = gtk_button_new_with_label("Apply");
    gtk_box_pack_start(GTK_BOX(display_box), display_btn, FALSE, FALSE, 10);

    gtk_notebook_append_page(GTK_NOTEBOOK(notebook), display_box,
        gtk_label_new("Display"));

    /* ---- Tab 2: Sound ---- */
    GtkWidget *sound_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10);
    gtk_container_set_border_width(GTK_CONTAINER(sound_box), 10);

    GtkWidget *sound_label = gtk_label_new("Volume:");
    gtk_box_pack_start(GTK_BOX(sound_box), sound_label, FALSE, FALSE, 0);

    GtkWidget *volume = gtk_scale_new_with_range(GTK_ORIENTATION_HORIZONTAL, 0, 100, 1);
    gtk_range_set_value(GTK_RANGE(volume), 50);
    g_signal_connect(volume, "value-changed", G_CALLBACK(on_volume_changed), NULL);
    gtk_box_pack_start(GTK_BOX(sound_box), volume, FALSE, FALSE, 0);

    gtk_notebook_append_page(GTK_NOTEBOOK(notebook), sound_box,
        gtk_label_new("Sound"));

    /* ---- Tab 3: Drivers ---- */
    GtkWidget *driver_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10);
    gtk_container_set_border_width(GTK_CONTAINER(driver_box), 10);

    const char *drivers[] = {"VESA Video Driver", "PS/2 Keyboard", "PS/2 Mouse", 
                              "ATA Disk Driver", "PC Speaker", NULL};
    for (int i = 0; drivers[i]; i++) {
        GtkWidget *check = gtk_check_button_new_with_label(drivers[i]);
        gtk_toggle_button_set_active(GTK_TOGGLE_BUTTON(check), i < 3);
        g_signal_connect(check, "toggled", G_CALLBACK(on_driver_toggle), 
                        (gpointer)drivers[i]);
        gtk_box_pack_start(GTK_BOX(driver_box), check, FALSE, FALSE, 0);
    }

    gtk_notebook_append_page(GTK_NOTEBOOK(notebook), driver_box,
        gtk_label_new("Drivers"));

    /* ---- Tab 4: System ---- */
    GtkWidget *sys_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10);
    gtk_container_set_border_width(GTK_CONTAINER(sys_box), 10);

    GtkWidget *info = gtk_label_new(NULL);
    gtk_label_set_markup(GTK_LABEL(info),
        "<b>KernelOS v10.0</b>\n"
        "Kernel: 5.0.0 #1\n"
        "WM: IceWM 3.3.1\n"
        "Panel: tint2 17.0.1\n"
        "File Manager: PCManFM 1.3.2\n"
        "Display: 1024x768x24\n"
        "Memory: 256 MB");
    gtk_box_pack_start(GTK_BOX(sys_box), info, FALSE, FALSE, 0);

    GtkWidget *reboot_btn = gtk_button_new_with_label("Reboot System");
    g_signal_connect(reboot_btn, "clicked", G_CALLBACK(on_reboot), NULL);
    gtk_box_pack_start(GTK_BOX(sys_box), reboot_btn, FALSE, FALSE, 10);

    gtk_notebook_append_page(GTK_NOTEBOOK(notebook), sys_box,
        gtk_label_new("System"));

    return win;
}

int main(int argc, char *argv[]) {
    gtk_init(&argc, &argv);
    GtkWidget *win = create_settings_window();
    gtk_widget_show_all(win);
    gtk_main();
    return 0;
}
