#!/usr/bin/env bash
# Prints active keyboard layout (en/ar) with Caps Lock indicator,
# or cycles layout when called with `next`.

if [ "$1" = "next" ]; then
  if [ -n "$SWAYSOCK" ]; then
    swaymsg input type:keyboard xkb_switch_layout next >/dev/null
  elif [ -n "$HYPRLAND_INSTANCE_SIGNATURE" ]; then
    hyprctl switchxkblayout all next >/dev/null
  fi
  pkill -RTMIN+9 -x waybar
  exit 0
fi

layout=""
if [ -n "$SWAYSOCK" ]; then
  layout=$(swaymsg -t get_inputs | jq -r '[.[] | select(.type == "keyboard" and (.xkb_active_layout_name // "") != "") | .xkb_active_layout_name][0] // empty')
elif [ -n "$HYPRLAND_INSTANCE_SIGNATURE" ]; then
  layout=$(hyprctl devices -j | jq -r '[.keyboards[] | select(.main == true) | .active_keymap][0] // empty')
fi

[ -n "$layout" ] || {
  echo '{"text":""}'
  exit 0
}

case "$layout" in
*Arabic*) short="ar" ;;
*English*) short="en" ;;
*) short="${layout:0:2}" ;;
esac

caps=0
for led in /sys/class/leds/*capslock/brightness; do
  [ -e "$led" ] || continue
  if [ "$(cat "$led" 2>/dev/null)" = "1" ]; then
    caps=1
    break
  fi
done

if [ "$caps" = "1" ]; then
  printf '{"text":"%s","tooltip":"%s · Caps Lock on","class":"caps"}\n' "${short^^}" "$layout"
else
  printf '{"text":"%s","tooltip":"%s","class":"normal"}\n' "$short" "$layout"
fi
