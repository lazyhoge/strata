# 評価の試験と VM 試験のための、試験用の機械・home (den の module)。flake.nix が、本物の den の木 (den/) に足して評価する
# (出力の nixosConfigurations・homeConfigurations と届き方の一覧 docs/den-reach.md には混ぜない。別の評価に足す)。
# 名前・hardware・メールは試験用の仮の値。
#
# 機械 (system.build.toplevel を評価する。hardware は tests/fixtures)
#   t-minimal                  組 minimal
#   t-desktop-gnome            組 desktop-gnome
#   t-desktop-gnome-hyprland   組 desktop-gnome + Hyprland の項目
#   t-alice                    組 desktop-gnome + Hyprland の項目 + wireshark (ユーザ alice (admin)・bob)
#   t-no-firefox               組 desktop-gnome から firefox を excludes で外した機械
#   t-core-only                仕組み (strata.core) だけ
#   t-all                      OS の分を持つ機能を全部並べた機械
#   t-feature-<名前>           仕組みと、OS の分を持つ機能を 1 つだけ並べた機械 (機能ごと)
# home (genericLinux。activationPackage を評価する)
#   alice@home-cli・alice@home-desktop-hyprland  組
#   alice@home-hyprland-tuned  組 desktop-hyprland に、Hyprland の値の口 (カーソルの大きさ・waybar の CSS) と、上に重ねる書き方 (順・waybar のモジュール・rofi の端末) を足した home
#   alice@home-core-only       仕組みだけ
#   alice@home-all             home の分を持つ機能を全部並べた home
#   alice@home-feature-<名前>  仕組みと、home の分を持つ機能を 1 つだけ並べた home (機能ごと)
# VM 試験 (hardware なし。tests/nixos-*.nix が mainModule を読む)
#   vm-session                 組 desktop-gnome + Hyprland の項目 (ユーザ alice (admin)・bob)
#   alice@vm-session           vm-session に当てる home (NixOS の上。組 cli・desktop-hyprland・画面のアプリ)
#   vm-minimal                 組 minimal (ユーザ alice)
{
  config,
  den,
  lib,
  strata,
  ...
}:
let
  system = "x86_64-linux";
  features = lib.pipe (builtins.readDir ../den/features) [
    (lib.filterAttrs (n: t: t == "regular" && lib.hasSuffix ".nix" n))
    lib.attrNames
    (map (lib.removeSuffix ".nix"))
  ];
  ns = config.den.ful.strata;
  nixosFeatures = lib.filter (n: ns.${n} ? nixos) features;
  homeFeatures = lib.filter (n: ns.${n} ? homeManager) features;

  hostBase = {
    # hardware と、Secure Boot の shim を使わない機械の評価に要る最小のブートローダ
    nixos = {
      imports = [ ./fixtures/hardware-configuration.nix ];
      system.stateVersion = "26.05";
      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;
      strata.users = {
        alice.admin = true;
        bob = { };
      };
    };
  };

  # 機械の一覧 { 名前 = includes; }。hardware などの共通は t-host-base が持つ
  hosts = {
    t-minimal = [ strata.minimal ];
    t-desktop-gnome = [ strata.desktop-gnome ];
    t-desktop-gnome-hyprland = [
      strata.desktop-gnome
      strata.hyprland
    ];
    t-alice = [
      strata.desktop-gnome
      strata.hyprland
      strata.wireshark
    ];
    t-no-firefox = [ strata.desktop-gnome ];
    t-core-only = [ strata.core ];
    t-all = [ strata.core ] ++ map (n: strata.${n}) nixosFeatures;
  }
  // lib.genAttrs (map (n: "t-feature-${n}") nixosFeatures) (name: [
    strata.core
    strata.${lib.removePrefix "t-feature-" name}
  ]);
  homes = {
    home-cli = [ strata.cli ];
    home-desktop-hyprland = [ strata.desktop-hyprland ];
    home-hyprland-tuned = [ strata.desktop-hyprland ];
    home-core-only = [ strata.core ];
    home-all = [ strata.core ] ++ map (n: strata.${n}) homeFeatures;
  }
  // lib.genAttrs (map (n: "home-feature-${n}") homeFeatures) (name: [
    strata.core
    strata.${lib.removePrefix "home-feature-" name}
  ]);
in
{
  config.den = {
    hosts.${system} = lib.mapAttrs (_: _: { }) hosts // {
      vm-session = { };
      vm-minimal = { };
    };
    homes.${system} = lib.mapAttrs' (n: _: lib.nameValuePair "alice@${n}" { }) homes // {
      "alice@vm-session" = { };
    };

    aspects =
      lib.recursiveUpdate
        (
          lib.mapAttrs (_: includes: {
            includes = [ den.aspects.t-host-base ] ++ includes;
          }) hosts
          // lib.mapAttrs' (
            n: includes:
            lib.nameValuePair "alice@${n}" {
              inherit includes;
              homeManager.strata.hostOs = "genericLinux";
            }
          ) homes
          // {
            t-host-base = hostBase;

            # 試験の home に共通の値 (home の分は、ユーザの aspect と home 自身の aspect が持つ)
            alice.includes = [ den.batteries.define-user ];
            alice.homeManager = {
              home.stateVersion = "26.05";
              programs.git.settings.user = {
                name = "Alice";
                email = "alice@example.invalid";
              };
            };

            # 値の口と、上に重ねる書き方の試験 (Hyprland)。足したものが生成物に出ることを flake.nix の homeProfiles が見る。
            # 中身は試験用の仮の値 (私的な値は入れない)
            "alice@home-hyprland-tuned" = {
              includes = [ strata.desktop-hyprland ];
              homeManager =
              { lib, ... }:
              {
                strata.hostOs = "genericLinux";
                strata.hyprland = {
                  cursorSize = 48;
                  waybarExtraStyle = "#custom-tuned { color: red; }\n";
                };
                programs.rofi.terminal = "tuned-terminal";
                wayland.windowManager.hyprland.extraConfig = lib.mkMerge [
                  "-- tuned-monitor"
                  (lib.mkAfter "-- tuned-after")
                ];
                programs.waybar.settings.mainBar = {
                  modules-right = [ "custom/tuned" ];
                  "custom/tuned" = {
                    format = "tuned";
                  };
                };
              };
            };

            # VM 試験の機械 vm-session に当てる home (NixOS の上。alice が activate する)
            "alice@vm-session" = {
              includes = [
                strata.cli
                strata.desktop-hyprland
                strata.desktop-apps
              ];
              homeManager.strata.hostOs = "nixos";
            };

            # VM 試験の機械 (hardware なし。VM は自分の hardware を持つ)
            vm-session = {
              includes = [
                strata.desktop-gnome
                strata.hyprland
              ];
              nixos = {
                system.stateVersion = "26.05";
                strata.users.alice.admin = true;
                strata.users.bob = { };
              };
            };
            vm-minimal = {
              includes = [ strata.minimal ];
              nixos = {
                system.stateVersion = "26.05";
                strata.users.alice = { };
              };
            };
          }
        )
        {
          # 組 desktop-gnome から firefox を外す (den の excludes)
          t-no-firefox.excludes = [ strata.firefox ];
        };
  };
}
