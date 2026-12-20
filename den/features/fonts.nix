# 機能 fonts (aspect strata.fonts): フォント (Noto CJK + UDEV Gothic)。
# OS の分は機械の aspect が、home の分はユーザの aspect が選ぶ。一覧と既定の正本は _fonts/shared.nix。
# macOS の home も選べる (home-manager が home.packages の share/fonts を ~/Library/Fonts/HomeManager へ写す)。
let
  shared = import ./_fonts/shared.nix;
in
{
  strata.fonts = {
    # GDM など、ユーザの外で描くものに要る。ユーザの中は home の分も同じ一覧を入れる。
    nixos =
      { pkgs, ... }:
      let
        s = shared pkgs;
      in
      {
        fonts = {
          inherit (s) packages;
          fontDir.enable = true;
          fontconfig.defaultFonts = s.defaultFonts;
        };
      };

    homeManager =
      { pkgs, ... }:
      let
        s = shared pkgs;
      in
      {
        fonts.fontconfig = {
          enable = true;
          inherit (s) defaultFonts;
        };
        home.packages = s.packages;
      };
  };
}
