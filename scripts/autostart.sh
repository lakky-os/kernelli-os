#!/bin/bash
# KernelOS autostart — runs on Xvfb display :1

export DISPLAY=:1
export LD_LIBRARY_PATH=/home/z/my-project/wm_cache/ob_flat

# 1. Start IceWM (window manager)
/home/z/my-project/wm_cache/debs/extracted/usr/bin/icewm &
ICWM_PID=$!
sleep 2

# 2. Start tint2 (bottom panel)
/home/z/my-project/wm_cache/debs/extracted/usr/bin/tint2 &
TINT2_PID=$!
sleep 1

# 3. Start settings app
/home/z/my-project/scripts/settings_app &
SETTINGS_PID=$!
sleep 1

# 4. Start terminal
/home/z/my-project/scripts/terminal &
TERM_PID=$!
sleep 2

echo "All apps started: icewm=$ICWM_PID tint2=$TINT2_PID settings=$SETTINGS_PID term=$TERM_PID"
