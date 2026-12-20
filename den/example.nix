# 例 (この repo の flake の中で、den で組む)。評価の試験と見本のための仮の値。使う側の見本は tests/den-consumer/。
#   機械 (OS)  : aspect example-host-den が、OS の分を選ぶ。アカウントは機械の aspect の strata.users が作る。
#   home       : 単独の home-manager (den.homes)。macOS 用 (aarch64-darwin の example-mac-user@example-mac) もある。ユーザの aspect example-user が、home の分を選ぶ。OS とは別に当てる。
# 全体の設定 (ユーザの aspect の OS の分を機械へ届けない・単独の home の既定・nix run .#switch) は、
# 使う側と同じ denModules.base (den-module.nix) が足す。
# 機械の hostName は、評価の試験と見本で同じにして、生成物の比較ができるようにする (名前は生成物に入る)。
{
  den,
  lib,
  strata,
  ...
}:
let
  system = "x86_64-linux";
  username = "example-user";
  macUsername = "example-mac-user";
in
{
  # --- 機械 ----------------------------------------------------------------
  den.hosts.${system} = {
    example-host-den = {
      hostName = "example-host";
    };
    # Hyprland の項目を選んでいない機械 (約束の検査の試験用。home が頼る hyprland が無い機械に向けたときの挙動を見る)
    example-host-den-bare = {
      hostName = "example-host-bare";
    };
  };

  den.aspects.example-host-den = {
    includes = [
      den.batteries.hostname
      strata.core
      strata.desktop-gnome
      strata.hyprland # ログイン画面の項目 (Hyprland)。home が要る (strata.host.requires) 用意を OS の側が名乗る
      strata.wireshark
      strata.secure-boot-shim
    ];
    nixos =
      { pkgs, ... }:
      {
        imports = [ ../tests/fixtures/hardware-configuration.nix ];
        system.stateVersion = "26.05";
        # この機械にアカウントを作るユーザ (admin は wheel)
        strata.users.${username}.admin = true;
        # ログインシェルの zsh と、この機械の値 (Secure Boot の shim と ESP の位置)
        programs.zsh.enable = true;
        users.users.${username}.shell = pkgs.zsh;
        strata.secureBootShim.loaderDirs = [
          "nixos-shim"
          "ubuntu"
        ];
        boot.loader.efi.efiSysMountPoint = "/boot/efi";
      };
  };

  # Hyprland の項目を選んでいない機械 (上の example-host-den-bare)
  den.aspects.example-host-den-bare = {
    includes = [
      den.batteries.hostname
      strata.core
      strata.desktop-gnome
    ];
    nixos = {
      imports = [ ../tests/fixtures/hardware-configuration.nix ];
      system.stateVersion = "26.05";
      strata.users.${username}.admin = true;
      # Secure Boot の shim を使わない機械の評価に要る最小のブートローダ
      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;
    };
  };

  # --- home ----------------------------------------------------------------
  # NixOS の上 (機械 example-host-den に向ける) と、NixOS 以外 (Ubuntu など)。違いは strata.hostOs だけ
  den.homes.${system} = {
    "${username}@example-host-den" = { };
    "${username}@example-ubuntu" = { };
  };
  den.aspects."${username}@example-host-den".homeManager.strata.hostOs = "nixos";
  den.aspects."${username}@example-ubuntu".homeManager.strata.hostOs = "genericLinux";

  # ユーザの aspect。機能はここに 1 回だけ並べる
  den.aspects.${username} = {
    includes = [
      den.batteries.define-user
      strata.core
      strata.cli
      strata.desktop-hyprland
      strata.desktop-apps
    ];
    homeManager =
      { config, ... }:
      {
        home.stateVersion = "26.05";
        # git の署名鍵 (この機械で `ssh-keygen -t ed25519` して作る。README の「ssh と git の署名」)。鍵が無い間はコミットが署名で落ちる
        strata.git.signingKey = "${config.home.homeDirectory}/.ssh/id_ed25519.pub";
        # git の名前とメール (利用者が決める)
        programs.git.settings.user = {
          name = "Example User";
          email = "user@example.invalid";
        };
      };
  };

  # --- home (macOS) ---------------------------------------------------------
  # macOS (aarch64-darwin) の単独の home。Linux 用の機能 (Hyprland など) を持つユーザの aspect とは別のユーザにする (ユーザの aspect は名前で決まるので、
  # 同じユーザ名だと全部の home に届く)。選ぶのは darwin でも評価できる機能だけ (core・shell・git・ssh・wezterm・vscode・fonts)。
  # OS の側 (nix-darwin の機械) は無い単独の home なので、strata.hostOs = "darwin" だけを home の aspect に書く。
  den.homes.aarch64-darwin."${macUsername}@example-mac" = { };
  den.aspects."${macUsername}@example-mac".homeManager.strata.hostOs = "darwin";
  den.aspects.${macUsername} = {
    includes = [
      den.batteries.define-user
      strata.core
      strata.shell
      strata.git
      strata.ssh
      strata.wezterm
      strata.vscode
      strata.fonts
    ];
    homeManager =
      { config, ... }:
      {
        home.stateVersion = "26.05";
        strata.git.signingKey = "${config.home.homeDirectory}/.ssh/id_ed25519.pub";
        programs.git.settings.user = {
          name = "Example Mac User";
          email = "mac-user@example.invalid";
        };
        # VS Code 本体は Homebrew に任せる (設定と拡張だけ home-manager。home-manager はこの code で拡張の一覧を作り直す)
        strata.vscode.externalCode = "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code";
      };
  };
}
