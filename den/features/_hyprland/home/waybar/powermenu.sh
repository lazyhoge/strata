# waybar の custom/powermenu から呼ばれる電源メニュー。
# 以前は ~/.config/rofi/powermenu/type-3/powermenu.sh を指していたが、
# そのファイルはこの構成には存在しなかった。導入済みの rofi だけで完結させる。
#
# Lock は項目に入れない。画面ロッカー (hyprlock 等) を home.packages に
# 入れていないため、選べても実行できるものが無い。
#
# 引数はそのまま rofi に渡す (waybar 側で表示位置を指定するため)。
# 項目にアイコンは無いので -no-show-icons で空のアイコン枠を消す。
#
# 高さは -l で項目数に合わせる (rofi/theme.rasi は fixed-height)。dmenu では
# mode-switcher を panel から外す。残すと最初の配置でその高さが listview から
# 引かれたまま戻らず、最後の 1 行が表示されない。

chosen=$(printf '%s\n' Logout Reboot Shutdown |
  rofi -dmenu -i -no-custom -no-show-icons -l 3 -p Power \
    -theme-str 'panel { children: [ "inputbar", "message", "listview" ]; }' "$@")

# Lua の設定の Hyprland では、hyprctl dispatch は hl.dispatch(<式>) として評価される (hyprlang の「dispatch exit」は通らない)。
# 適用の直後は、動いている Hyprland が前の (hyprlang の) 設定のままなので、そちらでは古い書き方にも戻す。
# 外す条件: hyprlang の設定の Hyprland が動くことが無くなったら (Hyprland 0.57 に上げたあと) 古い書き方の分を消す。
hypr_exit() {
  out=$(hyprctl dispatch 'hl.dsp.exit()' 2>&1)
  case "$out" in
  ok*) ;;
  *) hyprctl dispatch exit ;;
  esac
}

case "$chosen" in
Logout) hypr_exit ;;
Reboot) systemctl reboot ;;
Shutdown) systemctl poweroff ;;
esac
