{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Nix の値 (文字列) を Lua のリテラルにする (引用符・バックスラッシュのエスケープ)
  toLua = lib.generators.toLua { };
  # プラグインの .so の場所。home-manager の wayland.windowManager.hyprland.plugins と同じ規則 (<パッケージ>/lib/lib<pname>.so)
  pluginPath = p: "${p}/lib/lib${p.pname}.so";
in
{
  config = {
    # Hyprland 0.57 は hyprlang (.conf) を読めない (Lua の設定だけ)。0.55 は両方読めるので、26.05 のうちから Lua に移してある
    # (default.nix の configType)。下の extraConfig は Lua。利用者が重ねる分も Lua で書く (README の「上に重ねる書き方」)。
    #
    # プラグインは wayland.windowManager.hyprland.plugins に入れない。home-manager は Lua のとき、
    # それを起動後に `hyprctl plugin load` で読む。すると設定を最初に評価する時点では
    # プラグインの値 (plugin:overview:… など) がまだ無く、「unknown config key」のエラーが画面に残る (Lua は未知の値をエラーにする。
    # hyprlang は plugin: の値を黙って通した)。`hl.plugin.load` で設定の中から読ませると、本体が読んだあとで設定を評価し直し、値が通る。
    # 入れるものは strata.hyprland.plugins (下の assertion も見る)。
    strata.hyprland.plugins =
      # プラグインは Hyprland 本体と同じ版・同じビルドに対してコンパイルされた .so
      # でないと読み込めない (ずれると本体ごと落ちうる)。hyprpm ではなく
      # nixpkgs の hyprlandPlugins から取れば、本体と同じ pkgs.hyprland に対して
      # ビルドされ、nixpkgs を上げたときも一緒に追従する。
      # hyprspace: ワークスペース一覧 (overview) からウィンドウをドラッグで移す。
      #   nixpkgs 版は上流 c109256 (0.55 対応)。上流は 0.56 でビルドが通らない
      #   (KZDKM/Hyprspace#239) ので、nixpkgs の Hyprland が 0.56 に上がって
      #   broken になったら 0.56 対応の fork を検討する。
      #   0.55 の CRenderPass::simplify() は alpha 1.0 の要素の opaqueRegion を
      #   下の面から抜くため、一覧を開くとウィンドウが枠だけ残してくり抜かれる。
      #   上流 PR (KZDKM/Hyprspace#238, 777d73b) と同じく alpha を 0.999 にして
      #   避ける。nixpkgs 26.11 の版 (2026-10-30) には入っているので、それより古い版だけに当てる。
      #   外す条件: nixpkgs 26.05 で使わなくなったら、上書きごと消す。
      #   Lua の設定からは、プラグインの dispatcher (overview:toggle) を名前では呼べない (hyprlang の「bind = …, overview:toggle」にあたる口が無い)。
      #   プラグインが Lua の関数 hl.plugin.overview.toggle() を出す必要がある。26.11 の版 (2026-10-30) は出す。
      #   古い版は出さないので、上の postPatch と同じ条件で足す (nixpkgs 26.05 と 0.55 で確かめた)。外す条件は上と同じ。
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
                substituteInPlace src/main.cpp \
                  --replace-fail '#include "Globals.hpp"' '#include "Globals.hpp"
                #include <hyprland/src/config/ConfigManager.hpp>
                extern "C" {
                #include <lua.h>
                #include <lauxlib.h>
                }
                // Lua の設定から hl.plugin.overview.<名前>() で呼べるようにする (下流の追加。上流の 2026-10-30 の版の src/Lua.cpp と同じ形)
                template <SDispatchResult (*DispatcherFunc)(std::string)>
                static int luaDispatcherWrapper(lua_State* L) {
                    const std::string arg = luaL_optstring(L, 1, "");
                    SDispatchResult result = DispatcherFunc(arg);
                    lua_pushboolean(L, result.success);
                    if (!result.success) {
                        lua_pushstring(L, result.error.c_str());
                        return 2;
                    }
                    return 1;
                }' \
                  --replace-fail '    HyprlandAPI::addDispatcherV2(pHandle, "overview:close", ::dispatchCloseOverview);' \
                                 '    HyprlandAPI::addDispatcherV2(pHandle, "overview:close", ::dispatchCloseOverview);
                    if (Config::mgr() && Config::mgr()->type() == Config::CONFIG_LUA) {
                        HyprlandAPI::addLuaFunction(pHandle, "overview", "toggle", luaDispatcherWrapper<::dispatchToggleOverview>);
                        HyprlandAPI::addLuaFunction(pHandle, "overview", "open", luaDispatcherWrapper<::dispatchOpenOverview>);
                        HyprlandAPI::addLuaFunction(pHandle, "overview", "close", luaDispatcherWrapper<::dispatchCloseOverview>);
                    }'
                # 設定の値 (plugin:overview:…) も、Lua の設定では addConfigValue (旧い口) が false を返して登録されず、hl.config で入れられない。
                # 新しい口 addConfigValueV2 で、数の値 (INT・FLOAT。色と exitKey は除く) を Lua のときだけ登録し、読むときもそちらから読む。
                # 登録の行は、上流が addConfigValue で書いた既定値から、ここで生成する (上流が値を足したら一緒に増える)。
                sed -n 's/^ *HyprlandAPI::addConfigValue(pHandle, "\(plugin:overview:[A-Za-z]*\)", Hyprlang::INT{\([0-9-]*\)});.*/g_luaInts.emplace_back(makeShared<Config::Values::CIntValue>("\1", "", \2)); HyprlandAPI::addConfigValueV2(pHandle, g_luaInts.back());/p' src/main.cpp > src/LuaValues.inc
                sed -n 's/^ *HyprlandAPI::addConfigValue(pHandle, "\(plugin:overview:[A-Za-z]*\)", Hyprlang::FLOAT{\([0-9.-]*\)});.*/g_luaFloats.emplace_back(makeShared<Config::Values::CFloatValue>("\1", "", \2)); HyprlandAPI::addConfigValueV2(pHandle, g_luaFloats.back());/p' src/main.cpp >> src/LuaValues.inc
                test "$(wc -l < src/LuaValues.inc)" -ge 25
                substituteInPlace src/main.cpp \
                  --replace-fail 'template <typename T>
                T getConfigValueOr(const std::string& name, const T& fallback) {' 'static std::vector<SP<Config::Values::CIntValue>> g_luaInts;
                static std::vector<SP<Config::Values::CFloatValue>> g_luaFloats;
                template <typename T>
                T getConfigValueOr(const std::string& name, const T& fallback) {
                    if (Config::mgr() && Config::mgr()->type() == Config::CONFIG_LUA) {
                        if constexpr (std::is_same_v<T, Hyprlang::INT>) {
                            for (const auto& v : g_luaInts)
                                if (name == v->name()) return v->value();
                        } else if constexpr (std::is_same_v<T, Hyprlang::FLOAT>) {
                            for (const auto& v : g_luaFloats)
                                if (name == v->name()) return v->value();
                        }
                        return fallback;
                    }' \
                  --replace-fail '    g_pConfigReloadHook = Event::bus()' '    if (Config::mgr() && Config::mgr()->type() == Config::CONFIG_LUA) {
                #include "LuaValues.inc"
                    }
                    g_pConfigReloadHook = Event::bus()' \
                  --replace-fail '#include <hyprland/src/config/ConfigManager.hpp>' '#include <hyprland/src/config/ConfigManager.hpp>
                #include <hyprland/src/config/values/types/IntValue.hpp>
                #include <hyprland/src/config/values/types/FloatValue.hpp>'
              '';
            })
          else
            hyprspace
        )
      ];

    assertions = [
      {
        assertion = config.wayland.windowManager.hyprland.plugins == [ ];
        message = ''
          wayland.windowManager.hyprland.plugins は使わない。Lua の設定では、home-manager がプラグインを起動後に `hyprctl plugin load` で読むため、
          設定の plugin: の値 (plugin:overview:showEmptyWorkspace など) が、読む前の評価で「unknown config key」になる。
          strata.hyprland.plugins に入れる (設定の中から hl.plugin.load で読まれ、本体が読んだあとで設定が評価し直される)。
        '';
      }
    ];

    wayland.windowManager.hyprland = {
      # 設定は Lua。順 (lib.mkOrder): この上に重ねる側が、既定の順 (1000) で書いたものは、下の 2 つの塊の間に入る。
      # つまり「既定の monitor の後、GUI の monitors.lua を読む前」。末尾に足したいものは lib.mkAfter で書く。
      # (hyprlang の設定は旧い書き方。0.55.4 の `hyprctl dispatch` なども Lua のときは式を取る。README の「Hyprland の設定は Lua」を見る)
      extraConfig = lib.mkMerge [
        (lib.mkOrder 900 ''
          -- Monitor
          -- 出力名を直書きすると筐体や配線を変えたときに黙って効かなくなるため、
          -- 既定は EDID の推奨モードに任せる。個別に固定したくなったら
          -- `hyprctl monitors` の名前を見て下に足す。
          hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
        '')
        (lib.mkOrder 1100 ''
          -- nwg-displays (GUI) の書き出し先。上の宣言より後に読むので GUI の設定が勝つ。
          -- Nix の管理外で再起動後も残る。固定したい値は上に移してこのファイルを空にする。
          -- nwg-displays は monitors.conf (hyprlang) と並べて monitors.lua (hl.monitor の表) も書く (0.4.3・0.5.0 とも確かめた)。
          -- hyprlang の monitors.conf は Lua の設定から読めないので、読むのは monitors.lua だけ。
          -- require は設定の置き場の monitors.lua を探し、変わったら設定を自動で読み直す。
          require("monitors")

          -- exec-once 相当 (hyprlang の exec-once): 起動のときに 1 回だけ。設定を読み直しても再び走らせない
          local function exec_once(cmd)
            hl.on("hyprland.start", function()
              hl.exec_cmd(cmd)
            end)
          end

          -- exec 相当 (hyprlang の exec): 起動のときと、起動中に設定を読み直すたび。
          -- hl.exec_cmd を設定の評価の中で呼ぶと、起動の最初の評価でも、Wayland のソケットができる前に走ってしまう。
          -- hyprlang の exec は最初の評価では起動後に回していた。それに合わせ、起動は hyprland.start に回し、
          -- 読み直しは画面 (monitor) が既にあるとき (= 起動後) だけその場で走らせる。
          local function exec_every(cmd)
            hl.on("hyprland.start", function()
              hl.exec_cmd(cmd)
            end)
            if #hl.get_monitors() > 0 then
              hl.exec_cmd(cmd)
            end
          end

          -- プラグインの値 (hyprlang の plugin:<プラグイン>:<値>) を設定する。そのプラグインが読まれたあとの評価でだけ入れる。
          -- 本体は設定を最初に評価したあとでプラグイン (下の hl.plugin.load) を読み、設定を評価し直す。最初の評価ではプラグインの値がまだ無く、
          -- Lua は未知の値をエラーにするので (hyprlang は plugin: の値を黙って通した)、無い間は飛ばす。
          -- プラグインを読めない検査 (--verify-config はプラグインを読まない) も、これで通る。
          -- 引き換えに、値の名前の綴り違いはエラーにならず、黙って飛ばされる。入ったことは hyprctl getoption plugin:<プラグイン>:<値> で見る。
          -- 使い方: plugin_config("overview", { showEmptyWorkspace = 0 })
          local function plugin_config(plugin, values)
            local known = {}
            for name, value in pairs(values) do
              if hl.get_config("plugin." .. plugin .. "." .. name) ~= nil then
                known[name] = value
              end
            end
            if next(known) ~= nil then
              hl.config({ plugin = { [plugin] = known } })
            end
          end

          -- Fix slow startup
          exec_every("systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
          exec_every("dbus-update-activation-environment --systemd DISPLAY WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")

          -- Cursor
          -- カーソル画像はクライアントが自分で読む。waybar は GDM 経由で起動した
          -- Hyprland の exec 子プロセスで ~/.profile (home.sessionVariables) を
          -- 確実には辿らないため、Hyprland の env で直接渡す。テーマ本体の設定は
          -- cursor.nix (home.pointerCursor) 側。
          -- HYPRCURSOR_* はテーマのディレクトリ名で指定する。manifest.hl 内の
          -- name は "Nordzy-cursors" で XCursor 版と同名なので、ディレクトリ名の
          -- ほうが曖昧さが無い。XCURSOR_* は XWayland と hyprcursor 不在時の
          -- フォールバック用に残す。
          hl.env("XCURSOR_THEME", "Nordzy-cursors")
          hl.env("XCURSOR_SIZE", "${toString config.strata.hyprland.cursorSize}")
          hl.env("HYPRCURSOR_THEME", "Nordzy-hyprcursors")
          hl.env("HYPRCURSOR_SIZE", "${toString config.strata.hyprland.cursorSize}")

          -- Electron / Chromium 系を Wayland ネイティブで起動させる。
          -- nixpkgs のラッパはこの変数を見て
          -- --ozone-platform=wayland --enable-wayland-ime=true を付ける。
          -- 既定のまま XWayland に落ちると、fcitx5 への入力経路が GTK_IM_MODULE 頼みになる。
          -- 一方 fcitx5.nix の waylandFrontend = true は GTK_IM_MODULE / QT_IM_MODULE を
          -- 意図的に設定しない (Wayland ネイティブのアプリに text-input プロトコルを
          -- 使わせるため) ので、discord や slack で IME に切り替えられなくなる。
          -- home.sessionVariables ではなく Hyprland の env に置くのは、前者が全セッション
          -- (GNOME も) に効くため。GNOME の Electron アプリは GNOME 側の既定に任せる。
          -- ただし Hyprland から起動しない経路 (systemd ユーザユニットや D-Bus 起動のアプリ)
          -- には届かない。
          hl.env("NIXOS_OZONE_WL", "1")

          -- Autostart
          -- 通知デーモンは mako（mako.nix）。D-Bus で起動されるので exec-once は要らない
          -- fcitx5 は unit にせず exec-once で起動する。unit だと switch で再起動され
          -- うるが、fcitx5 が再起動すると wezterm の既存ウィンドウの IME が死ぬ
          -- (wezterm は text-input をウィンドウ生成時に一度しか作らない)。
          -- exec-once なら再起動は再ログインのときだけで、そのときはウィンドウも作り直される。
          -- NixOS が置く XDG autostart (org.fcitx.Fcitx5.desktop) は
          -- xdg-desktop-autostart.target を起こしていないので効いていない。
          -- 設定の正本は den/features/_fcitx5/shared.nix (置き場は NixOS 側か home-manager 側か、strata.fcitx5 を見る)。
          exec_once(${toLua config.strata.fcitx5.command})
          -- swww は 26.05 で awww に改名され、バイナリ名も変わっている。
          -- パッケージ名のほうは alias が残っているので、ここを直し忘れると
          -- ビルドは通るのに壁紙だけ黙って出なくなる。
          exec_once("awww-daemon")
          exec_once("sleep 1 && awww img ~/.config/hypr/wallpaper/sea.jpg")
          exec_once(${toLua "hyprctl setcursor Nordzy-cursors ${toString config.strata.hyprland.cursorSize}"})
          -- ~/.config/hypr/colors (壁紙の色のパレット) は rofi・waybar の配色の元の資料で、置くだけ。
          -- 以前は hyprlang の source で読んでいたが、定義する変数 ($color0 など) はこの設定のどこからも使われておらず、
          -- hyprlang の書き方のファイルは Lua の設定から読めない。なので読まない (振る舞いは変わらない)。
          -- waybar はここから起動しない。graphical-session.target に紐づく systemd
          -- ユーザユニットが持つ (→ waybar/default.nix の systemd.enable)。
          -- Hyprland の exec で起動すると、exec は設定リロードのたびに走るので
          -- (home-manager の activation も hyprctl reload を呼ぶ) waybar が二重起動する。
          -- exec-once でも、一度落ちたら再ログインまで戻らず stderr の行き先も無い。
          -- ユニットなら Restart=on-failure で復帰し、ログは journalctl に残る。

          -- プラグイン (strata.hyprland.plugins。理由は config.nix の頭の説明)
          ${lib.concatMapStringsSep "\n" (p: "hl.plugin.load(${toLua (pluginPath p)})") config.strata.hyprland.plugins}

          hl.config({
              -- Set en layout at startup
              -- Input config
              input = {
                  kb_layout = "us",
                  kb_variant = "",
                  kb_model = "",
                  kb_options = "",
                  kb_rules = "",

                  follow_mouse = 1,

                  touchpad = {
                      natural_scroll = false,
                  },

                  sensitivity = 0, -- -1.0 - 1.0, 0 means no modification.
              },

              general = {
                  gaps_in = 5,
                  gaps_out = 20,
                  border_size = 2,
                  col = {
                      active_border = { colors = { "rgba(33ccffee)", "rgba(00ff99ee)" }, angle = 45 },
                      inactive_border = "rgba(595959aa)",
                  },

                  layout = "dwindle",
              },

              decoration = {
                  rounding = 10,

                  shadow = {
                      enabled = true,
                      range = 4,
                      render_power = 3,
                      color = "rgba(1a1a1aee)",
                  },
              },

              animations = {
                  enabled = true,
              },

              dwindle = {
                  -- pseudotile は 0.55 時点で dwindle の設定項目から消えている。
                  -- 既定で疑似タイルにする手段が無くなっただけで、ウィンドウ単位に
                  -- 切り替える pseudo ディスパッチャ (mainMod + P) は健在。
                  preserve_split = true,
              },

              master = {
                  new_status = "master",
              },
          })

          hl.curve("ease", { type = "bezier", points = { { 0.4, 0.02 }, { 0.21, 1 } } })

          hl.animation({ leaf = "windows", enabled = true, speed = 3.5, bezier = "ease", style = "slide" })
          hl.animation({ leaf = "windowsOut", enabled = true, speed = 3.5, bezier = "ease", style = "slide" })
          hl.animation({ leaf = "border", enabled = true, speed = 6, bezier = "default" })
          hl.animation({ leaf = "fade", enabled = true, speed = 3, bezier = "ease" })
          hl.animation({ leaf = "workspaces", enabled = true, speed = 3.5, bezier = "ease" })

          -- gestures セクションは 0.55 で廃止され、`gesture = <指の本数>, <方向>, <動作>`
          -- という宣言型に置き換わった (Lua では hl.gesture)。ここは workspace_swipe を false にしていた
          -- だけ、つまり「ジェスチャを使わない」なので、gesture を 1 本も書かない
          -- のがそのままの移行先になる。

          -- 設定エラーは画面上部に赤枠で出っぱなしになり、その領域を占有するぶん
          -- waybar が下へ押し下げられる (以前 reserved が 121px 取られていた)。
          -- なので windowrule の構文はリリースを上げるたびに確認する。
          --   0.49: windowrulev2 が windowrule に統合され、v1 の `float,^(kitty)$` が失効
          --   0.55: ルールが `<効果> <値>`、マッチャが `match:<属性> <値>` の v3 へ
          --   0.55 の Lua: hl.window_rule({ match = { class = … }, <効果> = <値> })。0.57 は Lua だけ
          -- mpv / pavucontrol は未導入なのでルールごと落としてある。
          hl.window_rule({
              name = "kitty-float",
              match = { class = "^(kitty)$" },
              float = true,
              center = true,
              size = "600 500",
          })
          -- waybar から開く設定画面。タイルされると画面いっぱいに広がるので浮かせる。
          hl.window_rule({
              name = "nm-connection-editor-float",
              match = { class = "^(nm-connection-editor)$" },
              float = true,
              center = true,
              size = "900 600",
          })
          -- waybar の CPU・メモリから開く btop (→ waybar/default.nix の sysmon)。
          hl.window_rule({
              name = "strata-sysmon-float",
              match = { class = "^(strata-sysmon)$" },
              float = true,
              center = true,
              size = "1100 700",
          })

          local mainMod = "SUPER"

          hl.bind(mainMod .. " + G", hl.dsp.window.fullscreen())
          hl.bind(mainMod .. " + Q", hl.dsp.exec_cmd(${toLua config.strata.hyprland.terminal}))
          hl.bind(mainMod .. " + B", hl.dsp.exec_cmd(${toLua config.strata.hyprland.browser}))
          hl.bind(mainMod .. " + C", hl.dsp.window.close())
          -- killactive はクライアントに閉じてほしいと頼むだけ (Wayland は
          -- xdg_toplevel close、X11 は WM_DELETE_WINDOW) なので、
          -- 応答しなくなったアプリには届かない。
          -- forcekillactive はフォーカス中のウィンドウのプロセスを直接落とす (Lua では hl.dsp.window.kill。SIGKILL)。
          -- 誤爆すると未保存の状態ごと消えるので SHIFT 付きに分ける。
          hl.bind(mainMod .. " + SHIFT + C", hl.dsp.window.kill())
          -- mainMod + M の exit は置かない。確認なしにセッションごと落ちるので誤爆の
          -- 被害が大きい。ログアウトは waybar の電源メニュー (powermenu.sh) から行う。
          hl.bind(mainMod .. " + F", hl.dsp.exec_cmd(${toLua config.strata.hyprland.fileManager}))
          -- Super+V はクリップボードの履歴 (Windows と同じ)。
          -- -display-columns 2 で cliphist の行頭の ID を隠し、選んだ行を decode して貼り直す。
          -- dmenu では mode-switcher を外す (理由は waybar/powermenu.sh)。
          hl.bind(mainMod .. " + V", hl.dsp.exec_cmd([==[pkill rofi || cliphist list | rofi -dmenu -display-columns 2 -p Clipboard -theme-str 'panel { children: [ "inputbar", "message", "listview" ]; }' | cliphist decode | wl-copy]==]))
          -- togglefloating は Super+Shift+V に置いていたが、Shift 付きは押しにくいので
          -- 片手で押せる Super+Space へ移した。fcitx5 も Super+Space を入力グループの
          -- 切り替えに持っているが、グループは mozc だけで、bind が先にキーを取る。
          hl.bind(mainMod .. " + SPACE", hl.dsp.window.float({ action = "toggle" }))
          -- ランチャは rofi に一本化。wofi は未導入で、役割も mainMod + R と重複していた。
          hl.bind(mainMod .. " + R", hl.dsp.exec_cmd("rofi -show drun"))
          hl.bind(mainMod .. " + P", hl.dsp.window.pseudo()) -- dwindle
          -- togglesplit はトップレベルのディスパッチャではなくレイアウト宛の
          -- メッセージになった (0.55)。dwindle/master それぞれが解釈する。
          hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"))

          -- Switch Keyboard Layouts
          -- デバイス名が他所の設定のままで、この機体には存在しない。
          -- kb_layout も us 1 つなので切り替え先が無い。使うなら
          -- input.kb_layout を "us,jp" にした上で `hyprctl devices` の名前に直す
          -- (Lua のときは hl.device の kb_layout などでもできる)。
          -- mainMod + SPACE は float が使っているので、使うなら別のキーにする。
          -- 切り替えの bind は hl.dsp.exec_cmd("hyprctl switchxkblayout <device> next")。

          -- grim / slurp は未導入。両方を内包する grimblast が home.packages にある。
          hl.bind("Print", hl.dsp.exec_cmd("grimblast copy area"))
          hl.bind("SHIFT + Print", hl.dsp.exec_cmd("grimblast save area"))
          -- Print キーの無いキーボード向けに、Print と同じ範囲選択の
          -- クリップボード行きを Super+Shift+S (Windows の Win+Shift+S と同じ指) と
          -- Super+Shift+P にも置く。
          hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("grimblast copy area"))
          hl.bind(mainMod .. " + SHIFT + P", hl.dsp.exec_cmd("grimblast copy area"))

          -- Functional keybinds
          hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("pamixer --default-source -t"))
          -- 輝度キーは置かない。light は未導入で、そもそもこの機体は
          -- /sys/class/backlight が空のデスクトップなので brightnessctl でも操作先が無い。
          hl.bind("XF86AudioMute", hl.dsp.exec_cmd("pamixer -t"))
          hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("pamixer -d 10"))
          hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("pamixer -i 10"))
          hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"))
          hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"))

          -- Move focus with mainMod + arrow keys
          hl.bind(mainMod .. " + left", hl.dsp.focus({ direction = "left" }))
          hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
          hl.bind(mainMod .. " + up", hl.dsp.focus({ direction = "up" }))
          hl.bind(mainMod .. " + down", hl.dsp.focus({ direction = "down" }))

          -- Switch workspaces with mainMod + [0-9]
          -- Move active window to a workspace with mainMod + SHIFT + [0-9]
          for i = 1, 10 do
              local key = i % 10 -- 10 のワークスペースはキー 0
              hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }))
              hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
          end

          -- Workspace overview (hyprspace)
          -- 上部パネルにワークスペースのサムネイルが並ぶ。ウィンドウを移すときは、
          -- 画面本体の実ウィンドウを掴んでパネルのワークスペース枠へ落とす。
          -- サムネイルを押すのはワークスペースの切り替え (Input.cpp の buttonEvent)。
          -- 閉じるのは同じキーか Escape (plugin:overview:exitKey の既定)。
          -- キーは Windows のタスクビュー (Win+Tab) に揃える。
          -- Lua では、プラグインの dispatcher は hl.plugin.overview.toggle() という関数で呼ぶ (hyprlang の overview:toggle にあたる)。
          -- bind の中の関数にしてあるので、プラグインがまだ読まれていなくても設定は通り、押したときに引かれる。
          hl.bind(mainMod .. " + Tab", function()
              hl.plugin.overview.toggle()
          end)

          -- Scroll through existing workspaces with mainMod + scroll
          hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
          hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))

          -- Move/resize windows with mainMod + LMB/RMB and dragging
          hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
          hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
          hl.bind("ALT + mouse:272", hl.dsp.window.resize(), { mouse = true })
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

    # 壁紙の色のパレット (rofi・waybar の配色の元の資料)。Hyprland は読まない (理由は上の extraConfig のコメント)。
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
