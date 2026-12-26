#!/usr/bin/env bash
# ログインした Hyprland のセッションを、項目ごとに「合」「否」で出す (否が1つでもあれば終了コード 1)。
# VM の中で、ログインしたユーザとして打つ。NixOS の VM 試験 (tests/nixos-session.nix) と
# Ubuntu の VM の試験 (tests/ubuntu-vm/run.sh) が同じものを使う (項目を二重に持たない)。
#
# 環境変数 (どれも省略できる):
#   WTYPE   wtype の絶対パス      (省略時は PATH から探す)
#   ZENITY  zenity の絶対パス     (省略時は PATH から探す)
#   WAIT    unit・portal などが立つのを待つ秒数 (既定 60)
# uid・ユーザ名は決め打ちにしない (id から取る)。
set -u

uid="$(id -u)"
user="$(id -un)"
export XDG_RUNTIME_DIR="/run/user/$uid"
export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
H="$HOME/.local/state/home-manager/gcroots/current-home/home-path/bin"
# home の道具 (hyprctl・fcitx5-remote など) を先頭に。ssh-add などは OS 側のものでよい
export PATH="$H:$PATH:/run/current-system/sw/bin:/usr/bin:/bin"
WTYPE="${WTYPE:-$(command -v wtype || true)}"
ZENITY="${ZENITY:-$(command -v zenity || true)}"
WAIT="${WAIT:-60}"

sig="$(ls -t "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -1)"
export HYPRLAND_INSTANCE_SIGNATURE="$sig" WAYLAND_DISPLAY=wayland-1

fails=0
# ok <名前> <コマンド>: コマンドが成功すれば合。WAIT 秒まで1秒おきに繰り返す (立ち上がりを待つ)
ok() {
  local name="$1" cmd="$2" i=0
  while :; do
    if eval "$cmd" >/dev/null 2>&1; then echo "合  $name"; return 0; fi
    i=$((i + 1))
    [ "$i" -lt "$WAIT" ] || break
    sleep 1
  done
  echo "否  $name"
  fails=$((fails + 1))
}
# 待たない版 (待っても変わらない項目)
ok_now() { WAIT=1 ok "$@"; }

# Hyprland (Lua の設定) に、シェルのコマンドを走らせる。Lua のとき hyprctl dispatch は hl.dispatch(<式>) として評価される
# (hyprlang の時代の「hyprctl dispatch exec …」「hyprctl keyword …」は通らない。0.55・0.57 とも)
hl_exec() { hyprctl dispatch "hl.dsp.exec_cmd([==[$1]==])"; }

pid="$(pgrep -u "$user" -f '[H]yprland --watchdog' | head -1)"
envof() { tr '\0' '\n' < "/proc/$pid/environ" | grep "^$1=" | cut -d= -f2-; }

ok "Hyprland が動いている" '[ -n "$(pgrep -u "$user" -f "[H]yprland --watchdog")" ]'
pid="$(pgrep -u "$user" -f '[H]yprland --watchdog' | head -1)"
ok_now "セッションの種類が wayland" '[ "$(envof XDG_SESSION_TYPE)" = wayland ]'
ok_now "SSH_AUTH_SOCK が \$XDG_RUNTIME_DIR/gcr/ssh" '[ "$(envof SSH_AUTH_SOCK)" = "$XDG_RUNTIME_DIR/gcr/ssh" ]'
echo "    SSH_AUTH_SOCK=$(envof SSH_AUTH_SOCK)"
# 入力方式: OS の側 (GNOME の ibus) が ibus の環境変数を出していても、Hyprland のセッションの中は fcitx5 用 (strata-hyprland-session が付け替える)
ok_now "GTK_IM_MODULE が ibus でない" '[ "$(envof GTK_IM_MODULE)" != ibus ]'
ok_now "QT_IM_MODULE が ibus でない" '[ "$(envof QT_IM_MODULE)" != ibus ]'
ok_now "XMODIFIERS が @im=fcitx" '[ "$(envof XMODIFIERS)" = "@im=fcitx" ]'
echo "    GTK_IM_MODULE=[$(envof GTK_IM_MODULE)] QT_IM_MODULE=[$(envof QT_IM_MODULE)] XMODIFIERS=[$(envof XMODIFIERS)]"
ok "ssh-add が agent と話せる" 'SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/gcr/ssh" timeout 5 ssh-add -l; [ $? -le 1 ]'
ok "hyprland-session.target が active" 'systemctl --user is-active hyprland-session.target'
ok "waybar が active" 'systemctl --user is-active waybar.service'
ok "cliphist が active" 'systemctl --user is-active cliphist.service'
ok "hyprpolkitagent が active" 'systemctl --user is-active hyprpolkitagent.service'
ok "udiskie が active" 'systemctl --user is-active udiskie.service'
ok "portal: ScreenCast が答える (裏方が無いと 0 が返る)" 'out=$(busctl --user call org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop org.freedesktop.DBus.Properties Get ss org.freedesktop.portal.ScreenCast AvailableSourceTypes) && [ "$out" != "v u 0" ]'
ok "portal: hyprland の裏方が動いている" 'pgrep -u "$user" -f xdg-desktop-portal-hyprland'
ok "Hyprspace のプラグインが載っている" 'hyprctl plugin list | grep -q Hyprspace'
ok_now "hyprctl configerrors が空" '[ -z "$(hyprctl configerrors | tr -d "[:space:]")" ]'

# 設定 (Lua) の値が効いている (読むだけ。実機でも打つ)。期待値は、Lua に移す前の hyprlang の設定と同じ
# (strata の土台の値。上に重ねた home の値は、重ねた側の試験が見る)
opt() { hyprctl getoption "$1" -j | jq -r '(if has("bool") then (if .bool then 1 else 0 end) else (.int // .float // .str // .custom // empty) end) | tostring'; }
ok_now "設定: general:border_size が 2" '[ "$(opt general:border_size)" = 2 ]'
ok_now "設定: general:layout が dwindle" '[ "$(opt general:layout)" = dwindle ]'
ok_now "設定: decoration:rounding が 10" '[ "$(opt decoration:rounding)" = 10 ]'
ok_now "設定: decoration:shadow:range が 4" '[ "$(opt decoration:shadow:range)" = 4 ]'
ok_now "設定: input:kb_layout が us" '[ "$(opt input:kb_layout)" = us ]'
ok_now "設定: input:follow_mouse が 1" '[ "$(opt input:follow_mouse)" = 1 ]'
ok_now "設定: dwindle:preserve_split が 1" '[ "$(opt dwindle:preserve_split)" = 1 ]'
ok_now "設定: master:new_status が master" '[ "$(opt master:new_status)" = master ]'
ok_now "設定: animations:enabled が 1" '[ "$(opt animations:enabled)" = 1 ]'
ok_now "設定: bind が 48 以上 (土台の分。主力機の上乗せは別)" '[ "$(hyprctl binds -j | jq length)" -ge 48 ]'
# Lua の bind は、mouse = true を付けても binds -j の mouse が true にならない (0.55.4 は mouse の指定を読まず、ドラッグの解放は dispatcher の側が受ける)。キーで数える
ok_now "設定: マウスの bind (Super+左・右ドラッグと Alt+左ドラッグ) が 3 つ" '[ "$(hyprctl binds -j | jq "[.[] | select(.key | startswith(\"mouse:\"))] | length")" = 3 ]'
# exec・exec-once・env の効き (Fix slow startup の import-environment が systemd に届く・env が子プロセスに渡る)
ok "設定: systemd のユーザの環境に WAYLAND_DISPLAY (Fix slow startup の exec)" 'systemctl --user show-environment | grep -q "^WAYLAND_DISPLAY="'
ok "設定: exec-once の awww-daemon が起動した" 'pgrep -u "$user" -f awww-daemon'

# 日本語が打てる: GTK の入力欄 (zenity --entry) を開き、fcitx5 を有効にして nihongo → 変換 → 確定を送る
if [ -z "$WTYPE" ] || [ -z "$ZENITY" ]; then
  echo "否  日本語が打てる (wtype か zenity が無い: WTYPE=$WTYPE ZENITY=$ZENITY)"
  fails=$((fails + 1))
else
  out="$XDG_RUNTIME_DIR/strata-ime-test.txt"
  : > "$out"
  hl_exec "sh -c '$ZENITY --entry --text=ime > $out'"
  ok "日本語: 入力欄が開いた" 'hyprctl activewindow | grep -qi zenity'
  sleep 2
  ok "日本語: fcitx5 に繋がる" 'fcitx5-remote >/dev/null 2>&1'
  fcitx5-remote -o
  sleep 1
  "$WTYPE" "nihongo"; sleep 1
  "$WTYPE" -k space; sleep 1
  "$WTYPE" -k Return; sleep 1
  "$WTYPE" -k Return; sleep 2
  ok_now "日本語が打てる (nihongo が 日本語 になる)" '[ "$(cat "$out")" = 日本語 ]'
  echo "    入った文字: [$(cat "$out")]"
  rm -f "$out"
fi

failed="$(systemctl --user --failed --no-legend | awk '{print $2}' | tr '\n' ' ')"
ok_now "失敗したユーザの unit が無い" '[ -z "$failed" ]'
[ -z "$failed" ] || echo "    失敗した unit: $failed"

echo "---"
if [ "$fails" -eq 0 ]; then echo "全項目 合"; else echo "否: $fails 項目"; fi
[ "$fails" -eq 0 ]
