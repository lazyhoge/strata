{
  config,
  lib,
  pkgs,
  ...
}:
let
  shared = import ../shared.nix;
  sessionEntry = import ../../../_core/session-entry.nix pkgs shared;
in
{
  imports = [
    ./rofi
    ./waybar
    ./cursor.nix
    ./hyprland-environment.nix
    ./polkit.nix
    ./portal.nix
    ./session.nix
    ./theme.nix
    ./udiskie.nix
    ./mako.nix
    ./cliphist.nix
    ../../_fcitx5/options.nix
    ./fcitx5.nix
    ./config.nix
  ];

  # Hyprland の設定の値の口。名指しするアプリ (入れる部品は別 (strata.browser など) で、ここは起動する名前だけを決める)・カーソルの大きさ・waybar の CSS に足す分。
  # 上に重ねる側は、これ以外は home-manager の option の合成で足す (README の「上に重ねる書き方」)
  options.strata.hyprland = {
    terminal = lib.mkOption {
      type = lib.types.str;
      default = "kitty";
      description = "Super+Q で開く端末のコマンド名と、環境変数 TERMINAL。";
    };
    browser = lib.mkOption {
      type = lib.types.str;
      default = "vivaldi";
      description = "Super+B で開くブラウザのコマンド名と、環境変数 BROWSER。";
    };
    fileManager = lib.mkOption {
      type = lib.types.str;
      default = "nautilus";
      description = "Super+F で開くファイラのコマンド名。";
    };
    cursorSize = lib.mkOption {
      type = lib.types.ints.positive;
      default = 24;
      description = "カーソルの大きさ。Hyprland の env (XCURSOR_SIZE・HYPRCURSOR_SIZE)・hyprctl setcursor・home.pointerCursor・GTK の設定に効く。";
    };
    waybarExtraStyle = lib.mkOption {
      type = lib.types.lines;
      default = "";
      description = "waybar の CSS (style.css) の末尾に足す CSS。programs.waybar.style は path か文字列のどちらか 1 つしか取れず、上に重ねる側が足せないための口。空なら style.css をそのまま使う。";
    };
    plugins = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = ''
        Hyprland のプラグイン (Hyprland 本体と同じビルドに対してコンパイルされたもの。pkgs.hyprlandPlugins から取る)。strata が入れる分 (hyprspace) に、利用者が足す。
        設定 (Lua) の中の hl.plugin.load で読ませる。wayland.windowManager.hyprland.plugins は使わない (assertion で止まる。理由は config.nix の頭の説明)。
      '';
    };
  };

  config = {
    # ログイン画面の項目 (strata-hyprland) は、root でしか置けない。OS の側が用意する
    # (NixOS: 機械の aspect が strata.hyprland を選ぶ。NixOS 以外: sudo strata-setup-host)。
    strata.host.requires = [ "hyprland" ];

    # NixOS 以外で、root が用意する手順 (strata-setup-host が流す。仕組みは名前を知らない)。
    # 起動役は中身を写す (store への symlink にしない。home の世代が消えても残るように)。
    # 項目の Exec は、置いた起動役の絶対パス
    strata.host.provisioners.hyprland = ''
      install -D -m 0755 ${sessionEntry.launcher}/libexec/${sessionEntry.launcherName} \
        "$libexec/${sessionEntry.launcherName}"
      install -d "$sessions"
      sed "s|@launcher@|$libexec/${sessionEntry.launcherName}|" ${sessionEntry.desktopTemplate} \
        > "$sessions/${sessionEntry.sessionName}.desktop"
      chmod 0644 "$sessions/${sessionEntry.sessionName}.desktop"
    '';

    # Hyprland 本体・portal (xdg-desktop-portal-hyprland) は home-manager が入れる。
    # ログイン画面の項目は版を持たず、home の現在の世代のこの Hyprland を起動する。上書きしても OS の側と食い違わないが、
    # portal・プラグインは同じ Hyprland の版に揃える (finalPackage・finalPortalPackage を使う)。
    # xdg.portal.enable もここで立つ (portal.nix は gtk を足すだけ)。
    wayland.windowManager.hyprland = {
      enable = true;
      systemd.enable = true;
      # 26.05 で既定が "lua" に変わった。home.stateVersion が 24.11 のうちは
      # 暗黙に "hyprlang" のままだが、その暗黙の分岐に設定の解釈を預けたくない。
      # config.nix の extraConfig は Lua で書いてあるので明示して固定する。
      # Hyprland 0.57 は hyprlang (.conf) を読めず、Lua だけ。0.55 は両方読める (26.05 のまま Lua に移した。2026-12-27)。
      configType = "lua";
    };

    home.packages = with pkgs; [
      brightnessctl # screen brightness
      grimblast # screenshot
      hyprpicker # color picker
      pamixer # pulseaudio mixer
      playerctl # media player control
      awww # wallpaper (26.05 で swww から改名。バイナリ名も awww / awww-daemon)
      wev # key event watcher
      wf-recorder # screen recorder
      wl-clipboard # clipboard manager
      kitty
      networkmanagerapplet # nm-connection-editor (waybar の network から開く)
      nwg-displays # 画面の解像度・リフレッシュレート・配置の GUI (書き出し先は下の monitors.lua)
    ];

    # nwg-displays は Hyprland では ~/.config/hypr/monitors.conf (hyprlang) と monitors.lua (hl.monitor の表。0.4.3・0.5.0 とも) を書き出すだけで、
    # 効かせるには Hyprland 側で読む必要がある (config.nix の require("monitors"))。読むのは monitors.lua だけ (Lua の設定は hyprlang を読めない)。
    # 読む先が無いと Hyprland が設定エラーを出すので、空のファイルを用意しておく。
    # Nix の管理外の可変ファイルとして残す (GUI の結果を固定したくなったら
    # config.nix の monitor 行に移して、このファイルは空に戻す)。
    # 旧い monitors.conf (hyprlang の時代の書き出し先) は触らない。
    home.activation.hyprMonitorsLua = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p "${config.xdg.configHome}/hypr"
      [ -e "${config.xdg.configHome}/hypr/monitors.lua" ] || run touch "${config.xdg.configHome}/hypr/monitors.lua"
    '';
  };
}
