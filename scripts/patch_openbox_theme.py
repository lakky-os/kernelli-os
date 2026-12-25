#!/usr/bin/env python3
"""Добавляет тему openbox KernelOS в install_xmd_config.sh (идемпотентно)."""
p = "/home/z/my-project/scripts/install_xmd_config.sh"
s = open(p).read()

if "KernelOS</name>" in s and "Тема KernelOS для Openbox" in s:
    print("уже применено")
    raise SystemExit

old = """  <theme>
    <name>Clearlooks</name>"""
new = """  <theme>
    <name>KernelOS</name>"""
assert old in s, "theme block"
s = s.replace(old, new)

themerc = """# Тема KernelOS для Openbox (тёмно-синяя, в стиле системы)
menu.title.bg: solid
menu.title.bg.color: #101830
menu.items.bg: solid
menu.items.bg.color: #101830
menu.items.text.color: #dfe8f8
menu.items.disabled.text.color: #8ca5d2
menu.items.active.bg: solid
menu.items.active.bg.color: #2e5b8f
menu.items.active.text.color: #ffd24a
menu.separator.color: #3b6ea5
menu.border.color: #3b6ea5
menu.border.width: 1
window.active.title.bg: solid
window.active.title.bg.color: #101830
window.active.label.text.color: #ffd24a
window.active.handle.bg.color: #101830
window.active.border.color: #2e5b8f
window.inactive.title.bg: solid
window.inactive.title.bg.color: #1a2440
window.inactive.label.text.color: #8ca5d2
window.inactive.handle.bg.color: #1a2440
window.inactive.border.color: #3b6ea5
window.button.unpressed.image.color: #dfe8f8
window.button.hover.image.color: #ffd24a
window.button.pressed.image.color: #ffd24a
border.width: 1
padding.width: 3
window.handle.width: 3
frame.border.width: 1
osd.bg: solid
osd.bg.color: #101830
osd.border.color: #3b6ea5
osd.label.text.color: #dfe8f8
"""

old2 = 'mkdir -p "$R/etc/xdg/openbox"\n'
new2 = ('mkdir -p "$R/etc/xdg/openbox" "$R/usr/share/themes/KernelOS/openbox-3"\n'
        'cat > "$R/usr/share/themes/KernelOS/openbox-3/themerc" <<\'OBEOF\'\n'
        + themerc + 'OBEOF\n')
assert old2 in s, "mkdir block"
s = s.replace(old2, new2, 1)
open(p, "w").write(s)
print("тема KernelOS добавлена")
