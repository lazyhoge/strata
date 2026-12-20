# 機能 wezterm (aspect strata.wezterm): 端末 wezterm。home の分はユーザの aspect が選ぶ。
# 名指しするフォント (UDEV Gothic NF など) は strata.fonts が入れる。Linux の画面の profile は両方を持つ。
# macOS の home も strata.fonts を選ぶ (無いと WezTerm が起動のたびに設定エラーの窓を出す)。
{ lib, ... }:
{
  strata.wezterm.homeManager = {
    programs.wezterm = {
      enable = true;
      # settings に書く (home-manager が `local config = wezterm.config_builder()` を用意し、最後に return する)。
      # extraConfig だけだと config が定義されず、`config.font = …` が nil の index で落ちる。
      # font を省略すると CJK が fontconfig のフォールバックに落ち、繁体字のフェイスを掴むことがある。
      # 句読点が全角枠の中央に来るのを避けるため、日本語の字形を持つフォントを明示する。
      settings.font = lib.generators.mkLuaInline ''
        wezterm.font_with_fallback {
          'UDEV Gothic NF',
          'Noto Sans Mono CJK JP',
          'Noto Color Emoji',
        }
      '';
    };
  };
}
