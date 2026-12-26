{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = {
    wayland.windowManager.hyprland = {
      settings = {
      };
      # プラグインは Hyprland 本体と同じ版・同じビルドに対してコンパイルされた .so
      # でないと読み込めない (ずれると本体ごと落ちうる)。hyprpm ではなく
      # nixpkgs の hyprlandPlugins から取れば、本体と同じ pkgs.hyprland に対して
      # ビルドされ、nixpkgs を上げたときも一緒に追従する。
      # hyprspace: ワークスペース一覧 (overview:toggle) からウィンドウをドラッグで移す。
      #   nixpkgs 版は上流 c109256 (0.55 対応)。上流は 0.56 でビルドが通らない
      #   (KZDKM/Hyprspace#239) ので、nixpkgs の Hyprland が 0.56 に上がって
      #   broken になったら 0.56 対応の fork を検討する。
      #   0.55 の CRenderPass::simplify() は alpha 1.0 の要素の opaqueRegion を
      #   下の面から抜くため、一覧を開くとウィンドウが枠だけ残してくり抜かれる。
      #   上流 PR (KZDKM/Hyprspace#238, 777d73b) と同じく alpha を 0.999 にして
      #   避ける。nixpkgs 26.11 の版 (2026-10-30) には入っているので、それより古い版だけに当てる。
      #   外す条件: nixpkgs 26.05 で使わなくなったら、上書きごと消す。
      plugins =
        let
          inherit (pkgs.hyprlandPlugins) hyprspace;
        in
        [
          (
            if lib.versionOlder hyprspace.version "0-unstable-2026-10-30" then
              hyprspace.overrideAttrs (old: {
                postPatch = (old.postPatch or "") + ''
                  substituteInPlace src/Render.cpp \
                    --replace-fail 'renderdata.alpha                = 1.F;' \
                                   'renderdata.alpha                = 0.999F;' \
                    --replace-fail 'renderdata.alpha                            = 1.F;' \
                                   'renderdata.alpha                            = 0.999F;'
                '';
              })
            else
              hyprspace
          )
        ];
      # 順 (lib.mkOrder): この上に重ねる側が、既定の順 (1000) で書いたものは、下の 2 つの塊の間に入る。
      # つまり「既定の monitor= の後、GUI の monitors.conf を読む前」。末尾に足したいものは lib.mkAfter で書く。
      extraConfig = lib.mkMerge [
      (lib.mkOrder 900 ''

        # Monitor
        # 出力名を直書きすると筐体や配線を変えたときに黙って効かなくなるため、
        # 既定は EDID の推奨モードに任せる。個別に固定したくなったら
        # `hyprctl monitors` の名前を見て下に足す。
        monitor=,preferred,auto,1'')
      (lib.mkOrder 1100 ''
        # nwg-displays (GUI) の書き出し先。上の宣言より後に読むので GUI の設定が勝つ。
        # Nix の管理外で再起動後も残る。固定したい値は上に移してこのファイルを空にする。
        source = ~/.config/hypr/monitors.conf

        # Fix slow startup
        exec = systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP
        exec = dbus-update-activation-environment --systemd DISPLAY WAYLAND_DISPLAY XDG_CURRENT_DESKTOP

        # Cursor
        # カーソル画像はクライアントが自分で読む。waybar は GDM 経由で起動した
        # Hyprland の exec 子プロセスで ~/.profile (home.sessionVariables) を
        # 確実には辿らないため、Hyprland の env で直接渡す。テーマ本体の設定は
        # cursor.nix (home.pointerCursor) 側。
        # HYPRCURSOR_* はテーマのディレクトリ名で指定する。manifest.hl 内の
        # name は "Nordzy-cursors" で XCursor 版と同名なので、ディレクトリ名の
        # ほうが曖昧さが無い。XCURSOR_* は XWayland と hyprcursor 不在時の
        # フォールバック用に残す。
        env = XCURSOR_THEME,Nordzy-cursors
        env = XCURSOR_SIZE,${toString config.strata.hyprland.cursorSize}
        env = HYPRCURSOR_THEME,Nordzy-hyprcursors
        env = HYPRCURSOR_SIZE,${toString config.strata.hyprland.cursorSize}

        # Electron / Chromium 系を Wayland ネイティブで起動させる。
        # nixpkgs のラッパはこの変数を見て
        # --ozone-platform=wayland --enable-wayland-ime=true を付ける。
        # 既定のまま XWayland に落ちると、fcitx5 への入力経路が GTK_IM_MODULE 頼みになる。
        # 一方 fcitx5.nix の waylandFrontend = true は GTK_IM_MODULE / QT_IM_MODULE を
        # 意図的に設定しない (Wayland ネイティブのアプリに text-input プロトコルを
        # 使わせるため) ので、discord や slack で IME に切り替えられなくなる。
        # home.sessionVariables ではなく Hyprland の env に置くのは、前者が全セッション
        # (GNOME も) に効くため。GNOME の Electron アプリは GNOME 側の既定に任せる。
        # ただし Hyprland から起動しない経路 (systemd ユーザユニットや D-Bus 起動のアプリ)
        # には届かない。
        env = NIXOS_OZONE_WL,1

        # Autostart
        # 通知デーモンは mako（mako.nix）。D-Bus で起動されるので exec-once は要らない
        # fcitx5 は unit にせず exec-once で起動する。unit だと switch で再起動され
        # うるが、fcitx5 が再起動すると wezterm の既存ウィンドウの IME が死ぬ
        # (wezterm は text-input をウィンドウ生成時に一度しか作らない)。
        # exec-once なら再起動は再ログインのときだけで、そのときはウィンドウも作り直される。
        # NixOS が置く XDG autostart (org.fcitx.Fcitx5.desktop) は
        # xdg-desktop-autostart.target を起こしていないので効いていない。
        # 設定の正本は den/features/_fcitx5/shared.nix (置き場は NixOS 側か home-manager 側か、strata.fcitx5 を見る)。
        exec-once = ${config.strata.fcitx5.command}
        # swww は 26.05 で awww に改名され、バイナリ名も変わっている。
        # パッケージ名のほうは alias が残っているので、ここを直し忘れると
        # ビルドは通るのに壁紙だけ黙って出なくなる。
        exec-once = awww-daemon
        exec-once = sleep 1 && awww img ~/.config/hypr/wallpaper/sea.jpg
        exec-once = hyprctl setcursor Nordzy-cursors ${toString config.strata.hyprland.cursorSize}
        source = ${config.home.homeDirectory}/.config/hypr/colors
        # waybar はここから起動しない。graphical-session.target に紐づく systemd
        # ユーザユニットが持つ (→ waybar/default.nix の systemd.enable)。
        # Hyprland の exec で起動すると、exec は設定リロードのたびに走るので
        # (home-manager の activation も hyprctl reload を呼ぶ) waybar が二重起動する。
        # exec-once でも、一度落ちたら再ログインまで戻らず stderr の行き先も無い。
        # ユニットなら Restart=on-failure で復帰し、ログは journalctl に残る。

        # Set en layout at startup

        # Input config
        input {
            kb_layout = us
            kb_variant =
            kb_model =
            kb_options =
            kb_rules =

            follow_mouse = 1

            touchpad {
                natural_scroll = false
            }

            sensitivity = 0 # -1.0 - 1.0, 0 means no modification.
        }

        general {

            gaps_in = 5
            gaps_out = 20
            border_size = 2
            col.active_border = rgba(33ccffee) rgba(00ff99ee) 45deg
            col.inactive_border = rgba(595959aa)

            layout = dwindle
        }

        decoration {

            rounding = 10

            shadow {
                enabled = true
                range = 4
                render_power = 3
                color = rgba(1a1a1aee)
            }
        }

        animations {
            enabled = yes

            bezier = ease,0.4,0.02,0.21,1

            animation = windows, 1, 3.5, ease, slide
            animation = windowsOut, 1, 3.5, ease, slide
            animation = border, 1, 6, default
            animation = fade, 1, 3, ease
            animation = workspaces, 1, 3.5, ease
        }

        dwindle {
            # pseudotile は 0.55 時点で dwindle の設定項目から消えている。
            # 既定で疑似タイルにする手段が無くなっただけで、ウィンドウ単位に
            # 切り替える pseudo ディスパッチャ ($mainMod, P) は健在。
            preserve_split = yes
        }

        master {
            new_status = master
        }

        # gestures セクションは 0.55 で廃止され、`gesture = <指の本数>, <方向>, <動作>`
        # という宣言型に置き換わった。ここは workspace_swipe を false にしていた
        # だけ、つまり「ジェスチャを使わない」なので、gesture 行を 1 本も書かない
        # のがそのままの移行先になる。

        # 設定エラーは画面上部に赤枠で出っぱなしになり、その領域を占有するぶん
        # waybar が下へ押し下げられる (以前 reserved が 121px 取られていた)。
        # なので windowrule の構文はリリースを上げるたびに確認する。
        #   0.49: windowrulev2 が windowrule に統合され、v1 の `float,^(kitty)$` が失効
        #   0.55: ルールが `<効果> <値>`、マッチャが `match:<属性> <値>` の v3 へ
        # mpv / pavucontrol は未導入なのでルールごと落としてある。
        windowrule = float true, match:class ^(kitty)$
        windowrule = center true, match:class ^(kitty)$
        windowrule = size 600 500, match:class ^(kitty)$
        # waybar から開く設定画面。タイルされると画面いっぱいに広がるので浮かせる。
        windowrule = float true, match:class ^(nm-connection-editor)$
        windowrule = center true, match:class ^(nm-connection-editor)$
        windowrule = size 900 600, match:class ^(nm-connection-editor)$
        # waybar の CPU・メモリから開く btop (→ waybar/default.nix の sysmon)。
        windowrule = float true, match:class ^(strata-sysmon)$
        windowrule = center true, match:class ^(strata-sysmon)$
        windowrule = size 1100 700, match:class ^(strata-sysmon)$
        $mainMod = SUPER


        bind = $mainMod, G, fullscreen,
        bind = $mainMod, Q, exec, ${config.strata.hyprland.terminal}
        bind = $mainMod, B, exec, ${config.strata.hyprland.browser}
        bind = $mainMod, C, killactive,
        # killactive はクライアントに閉じてほしいと頼むだけ (Wayland は
        # xdg_toplevel close、X11 は WM_DELETE_WINDOW) なので、
        # 応答しなくなったアプリには届かない。
        # forcekillactive はフォーカス中のウィンドウのプロセスを直接落とす。
        # 誤爆すると未保存の状態ごと消えるので SHIFT 付きに分ける。
        bind = $mainMod SHIFT, C, forcekillactive,
        # $mainMod, M の exit は置かない。確認なしにセッションごと落ちるので誤爆の
        # 被害が大きい。ログアウトは waybar の電源メニュー (powermenu.sh) から行う。
        bind = $mainMod, F, exec, ${config.strata.hyprland.fileManager}
        # Super+V はクリップボードの履歴 (Windows と同じ)。
        # -display-columns 2 で cliphist の行頭の ID を隠し、選んだ行を decode して貼り直す。
        # dmenu では mode-switcher を外す (理由は waybar/powermenu.sh)。
        bind = $mainMod, V, exec, pkill rofi || cliphist list | rofi -dmenu -display-columns 2 -p Clipboard -theme-str 'panel { children: [ "inputbar", "message", "listview" ]; }' | cliphist decode | wl-copy
        # togglefloating は Super+Shift+V に置いていたが、Shift 付きは押しにくいので
        # 片手で押せる Super+Space へ移した。fcitx5 も Super+Space を入力グループの
        # 切り替えに持っているが、グループは mozc だけで、bind が先にキーを取る。
        bind = $mainMod, SPACE, togglefloating,
        # ランチャは rofi に一本化。wofi は未導入で、役割も $mainMod, R と重複していた。
        bind = $mainMod, R, exec, rofi -show drun
        bind = $mainMod, P, pseudo, # dwindle
        # togglesplit はトップレベルのディスパッチャではなくレイアウト宛の
        # メッセージになった (0.55)。dwindle/master それぞれが解釈する。
        bind = $mainMod, J, layoutmsg, togglesplit

        # Switch Keyboard Layouts
        # デバイス名が他所の設定のままで、この機体には存在しない。
        # kb_layout も us 1 つなので切り替え先が無い。使うなら
        # input:kb_layout を "us,jp" にした上で `hyprctl devices` の名前に直す。
        # $mainMod, SPACE は togglefloating が使っているので、使うなら別のキーにする。
        # bind = $mainMod, SPACE, exec, hyprctl switchxkblayout <device> next

        # grim / slurp は未導入。両方を内包する grimblast が home.packages にある。
        bind = , Print, exec, grimblast copy area
        bind = SHIFT, Print, exec, grimblast save area
        # Print キーの無いキーボード向けに、Print と同じ範囲選択の
        # クリップボード行きを Super+Shift+S (Windows の Win+Shift+S と同じ指) と
        # Super+Shift+P にも置く。
        bind = $mainMod SHIFT, S, exec, grimblast copy area
        bind = $mainMod SHIFT, P, exec, grimblast copy area

        # Functional keybinds
        bind =,XF86AudioMicMute,exec,pamixer --default-source -t
        # 輝度キーは置かない。light は未導入で、そもそもこの機体は
        # /sys/class/backlight が空のデスクトップなので brightnessctl でも操作先が無い。
        bind =,XF86AudioMute,exec,pamixer -t
        bind =,XF86AudioLowerVolume,exec,pamixer -d 10
        bind =,XF86AudioRaiseVolume,exec,pamixer -i 10
        bind =,XF86AudioPlay,exec,playerctl play-pause
        bind =,XF86AudioPause,exec,playerctl play-pause

        # Move focus with mainMod + arrow keys
        bind = $mainMod, left, movefocus, l
        bind = $mainMod, right, movefocus, r
        bind = $mainMod, up, movefocus, u
        bind = $mainMod, down, movefocus, d

        # Switch workspaces with mainMod + [0-9]
        bind = $mainMod, 1, workspace, 1
        bind = $mainMod, 2, workspace, 2
        bind = $mainMod, 3, workspace, 3
        bind = $mainMod, 4, workspace, 4
        bind = $mainMod, 5, workspace, 5
        bind = $mainMod, 6, workspace, 6
        bind = $mainMod, 7, workspace, 7
        bind = $mainMod, 8, workspace, 8
        bind = $mainMod, 9, workspace, 9
        bind = $mainMod, 0, workspace, 10

        # Move active window to a workspace with mainMod + SHIFT + [0-9]
        bind = $mainMod SHIFT, 1, movetoworkspace, 1
        bind = $mainMod SHIFT, 2, movetoworkspace, 2
        bind = $mainMod SHIFT, 3, movetoworkspace, 3
        bind = $mainMod SHIFT, 4, movetoworkspace, 4
        bind = $mainMod SHIFT, 5, movetoworkspace, 5
        bind = $mainMod SHIFT, 6, movetoworkspace, 6
        bind = $mainMod SHIFT, 7, movetoworkspace, 7
        bind = $mainMod SHIFT, 8, movetoworkspace, 8
        bind = $mainMod SHIFT, 9, movetoworkspace, 9
        bind = $mainMod SHIFT, 0, movetoworkspace, 10

        # Workspace overview (hyprspace)
        # 上部パネルにワークスペースのサムネイルが並ぶ。ウィンドウを移すときは、
        # 画面本体の実ウィンドウを掴んでパネルのワークスペース枠へ落とす。
        # サムネイルを押すのはワークスペースの切り替え (Input.cpp の buttonEvent)。
        # 閉じるのは同じキーか Escape (plugin:overview:exitKey の既定)。
        # キーは Windows のタスクビュー (Win+Tab) に揃える。
        bind = $mainMod, Tab, overview:toggle

        # Scroll through existing workspaces with mainMod + scroll
        bind = $mainMod, mouse_down, workspace, e+1
        bind = $mainMod, mouse_up, workspace, e-1

        # Move/resize windows with mainMod + LMB/RMB and dragging
        bindm = $mainMod, mouse:272, movewindow
        bindm = $mainMod, mouse:273, resizewindow
        bindm = ALT, mouse:272, resizewindow
      '')
      ];
    };

    home.file = {
      "sea.jpg" = {
        target = ".config/hypr/wallpaper/sea.jpg";
        source = pkgs.fetchurl {
          url = "https://i.redd.it/49mj5c88ndla1.jpg";
          sha256 = "sha256-idMl5YkMMrXfBW36eG0buuJZ1IjmZLG/5TwfVROmC2s=";
        };
      };
    };

    home.file.".config/hypr/colors".text = ''
      $background = rgba(1d192bee)
      $foreground = rgba(c3dde7ee)

      $color0 = rgba(1d192bee)
      $color1 = rgba(465EA7ee)
      $color2 = rgba(5A89B6ee)
      $color3 = rgba(6296CAee)
      $color4 = rgba(73B3D4ee)
      $color5 = rgba(7BC7DDee)
      $color6 = rgba(9CB4E3ee)
      $color7 = rgba(c3dde7ee)
      $color8 = rgba(889aa1ee)
      $color9 = rgba(465EA7ee)
      $color10 = rgba(5A89B6ee)
      $color11 = rgba(6296CAee)
      $color12 = rgba(73B3D4ee)
      $color13 = rgba(7BC7DDee)
      $color14 = rgba(9CB4E3ee)
      $color15 = rgba(c3dde7ee)
    '';
  };
}
