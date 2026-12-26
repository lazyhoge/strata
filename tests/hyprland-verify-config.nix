# 生成した Hyprland の設定 (Lua) を、その世代の Hyprland の `--verify-config` にかける検査。
# 設定が読めないまま適用されるのを防ぐ (Hyprland 0.57 は hyprlang を読めず、Lua の書き間違いは起動のときの赤枠か、bind が無い状態になる)。
# 使う側 (dotfile など) も、自分の home の設定に同じ検査をかけられる (flake の lib.hyprlandVerifyConfig)。
#
# 検査の中身
#   - 本体の `--verify-config` に、生成した hyprland.lua をそのまま通す。構文・hl.* の引数・未知の設定の名前・require の読み込みを見る
#   - `--verify-config` はプラグインを読まない。なので、プラグインが足す物 (plugin: の値・hl.plugin.overview.toggle などの Lua の関数) は検査の中では無い:
#       * プラグインの値は、設定の plugin_config (den/features/_hyprland/home/config.nix) が「その値がある評価のときだけ」入れるので、無くても通る
#       * プラグインの関数は bind の中の関数にしてあり、押したときに初めて引くので、設定の評価では引かれない
#     プラグインが読まれた後の姿 (値が入ったか・関数が呼べるか) は、検査 (これ) ではなく VM の試験 (tests/session/verify.sh) が見る
#   - GUI (nwg-displays) が書く ~/.config/hypr/monitors.lua は Nix の管理外。空のファイルを置いて通す
#   - サンドボックスの中で走る (画面・ネットワーク・実機の設定には触れない)。XDG_RUNTIME_DIR・HOME は検査の中の空のディレクトリ
{ pkgs }:
let
  # 使い方: strata-verify-hyprland-config <Hyprland のパッケージ> <設定 (Lua) のファイル>。通れば 0、落ちれば 1 (理由は標準出力)
  script = pkgs.writeShellApplication {
    name = "strata-verify-hyprland-config";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
    ];
    text = ''
      hyprland="$1"
      config="$2"
      work="$(mktemp -d)"
      trap 'rm -rf "$work"' EXIT
      mkdir -p "$work/cfg" "$work/xdg" "$work/home"
      chmod 700 "$work/xdg"
      cp "$config" "$work/cfg/hyprland.lua"
      # nwg-displays の書き出し先 (Nix の管理外。hyprland.lua が require する)
      : > "$work/cfg/monitors.lua"
      # LD_LIBRARY_PATH を付けたままだと、古い部品を拾って本体が起動しないことがある (実機の環境で確かめた)
      set +e
      env -u LD_LIBRARY_PATH -u HYPRLAND_INSTANCE_SIGNATURE \
        XDG_RUNTIME_DIR="$work/xdg" HOME="$work/home" \
        "$hyprland/bin/Hyprland" --verify-config -c "$work/cfg/hyprland.lua" > "$work/log" 2>&1
      code=$?
      set -e
      # 結果の節だけを出す (本体のログは長い)
      sed -n '/Config parsing result/,$p' "$work/log"
      if [ "$code" -ne 0 ] || ! grep -q '^config ok$' "$work/log"; then
        echo "Hyprland の --verify-config が通らない (終了コード $code)" >&2
        exit 1
      fi
    '';
  };
in
{
  inherit script;

  # home (homeConfiguration の評価結果。.config を持つ) の Hyprland の設定を、その home の Hyprland で検査する derivation
  verify =
    name: home:
    let
      hc = home.config.wayland.windowManager.hyprland;
    in
    assert
      hc.configType == "lua" || throw "${name}: wayland.windowManager.hyprland.configType が lua でない (この検査は Lua の設定を見る)";
    pkgs.runCommand "hyprland-verify-config-${name}" { } ''
      ${pkgs.lib.getExe script} ${hc.finalPackage} ${pkgs.writeText "hyprland.lua" home.config.xdg.configFile."hypr/hyprland.lua".text}
      touch $out
    '';

  # 検査そのものの試験: 壊した設定 (未知の設定の名前・構文の誤り・require 先が無い) を、検査が落とすこと。正しい設定は通ること
  selftest =
    hyprland:
    pkgs.runCommand "hyprland-verify-config-selftest" { } ''
      v=${pkgs.lib.getExe script}
      good=${pkgs.writeText "good.lua" ''hl.config({ general = { gaps_in = 5 } })''}
      $v ${hyprland} "$good"
      for bad in \
        ${pkgs.writeText "bad-key.lua" ''hl.config({ general = { no_such_key = 1 } })''} \
        ${pkgs.writeText "bad-syntax.lua" "hl.config({ general = "} \
        ${pkgs.writeText "bad-bind.lua" ''hl.bind("SUPER + Q", hl.dsp.no_such_dispatcher())''} \
        ${pkgs.writeText "bad-require.lua" ''require("no_such_module")''}; do
        if $v ${hyprland} "$bad" > out 2>&1; then
          echo "壊した設定が通った: $bad" >&2
          cat out >&2
          exit 1
        fi
        echo "落ちた (想定どおり): $bad"
      done
      touch $out
    '';
}
