# 届き方の一覧

このファイルは評価から作ります (`den-tools/reach.nix`)。手では書きません。
変えるときは `nix run .#gen-den-reach` を打ちます。古いと、検査 `den-reach-up-to-date` が落ちます (`nix flake check`)。
版は載せません (名前の増減だけを見ます)。

見方: 機械の aspect が選んだものは OS の分 (nixos・darwin・os) が、ユーザ・home の aspect が選んだものは home の分 (homeManager) が届きます。
選んだのにその分が無いものは、検査 `den-reach` が落とします (置き場の間違い)。

### 機械 example-host-den (x86_64-linux)

選んだ aspect (includes をたどった全部。den.ful の namespace のもの。関数の includes は中身を見られず 0 個):

| aspect | OS の分 | home の分 | 備考 |
|---|---|---|---|
| `strata/audio` | ○ | - |  |
| `strata/cli-tools` | ○ | - |  |
| `strata/core` | ○ | ○ |  |
| `strata/desktop-gnome` | ○ | - |  |
| `strata/firefox` | ○ | - |  |
| `strata/fonts` | ○ | ○ |  |
| `strata/gnome` | ○ | - |  |
| `strata/hyprland` | ○ | ○ |  |
| `strata/locale-ja` | ○ | - |  |
| `strata/minimal` | - | - | 組 (たどった先で判定) |
| `strata/network-manager` | ○ | - |  |
| `strata/nix-defaults` | ○ | - |  |
| `strata/secure-boot-shim` | ○ | - |  |
| `strata/wireshark` | ○ | - |  |

実際に入ったパッケージ (`environment.systemPackages`。土台だけの機械・home との差。名前だけで、版は載せない):

- `X11-fonts`
- `accountsservice`
- `adwaita-icon-theme`
- `at-spi2-core`
- `autostart-ibus-daemon`
- `avahi`
- `baobab`
- `bluez`
- `bolt`
- `colord`
- `dconf`
- `decibels`
- `dleyna`
- `efibootmgr`
- `epiphany`
- `evolution-with-plugins`
- `firefox`
- `gdm`
- `geoclue`
- `git`
- `glib`
- `glycin-thumbnailer`
- `gnome-backgrounds`
- `gnome-bluetooth`
- `gnome-browser-connector`
- `gnome-calculator`
- `gnome-calendar`
- `gnome-characters`
- `gnome-clocks`
- `gnome-color-manager`
- `gnome-connections`
- `gnome-console`
- `gnome-contacts`
- `gnome-control-center`
- `gnome-disk-utility`
- `gnome-font-viewer`
- `gnome-initial-setup`
- `gnome-keyring`
- `gnome-logs`
- `gnome-maps`
- `gnome-menus`
- `gnome-music`
- `gnome-online-accounts`
- `gnome-remote-desktop`
- `gnome-session`
- `gnome-settings-daemon`
- `gnome-shell`
- `gnome-system-monitor`
- `gnome-text-editor`
- `gnome-tour`
- `gnome-user-docs`
- `gnome-user-share`
- `gnome-weather`
- `gst-thumbnailers`
- `gtk+3`
- `gtk3-immodule.cache`
- `gvfs`
- `ibus-with-plugins`
- `iceauth`
- `localsearch`
- `loupe`
- `modemmanager`
- `nautilus`
- `networkmanager`
- `nix-zsh-completions`
- `nixos-background-info`
- `nixos-icons`
- `orca`
- `papers`
- `pipewire`
- `polkit`
- `power-profiles-daemon`
- `rtkit`
- `rygel`
- `sbsigntool`
- `seahorse`
- `setxkbmap`
- `showtime`
- `simple-scan`
- `snapshot`
- `speech-dispatcher`
- `sushi`
- `tecla`
- `tinysparql`
- `udisks`
- `upower`
- `vim`
- `wireplumber`
- `wireshark-qt`
- `wpa_supplicant`
- `xauth`
- `xdg-desktop-portal`
- `xdg-desktop-portal-gnome`
- `xdg-desktop-portal-gtk`
- `xdg-user-dirs`
- `xdg-user-dirs-gtk`
- `xdg-utils`
- `xf86-input-evdev`
- `xf86-input-libinput`
- `xinput`
- `xlsclients`
- `xorg-server`
- `xprop`
- `xrandr`
- `xrdb`
- `xset`
- `xsetroot`
- `xterm`
- `xwayland`
- `yelp`
- `zsh`

### 機械 example-host-den-bare (x86_64-linux)

選んだ aspect (includes をたどった全部。den.ful の namespace のもの。関数の includes は中身を見られず 0 個):

| aspect | OS の分 | home の分 | 備考 |
|---|---|---|---|
| `strata/audio` | ○ | - |  |
| `strata/cli-tools` | ○ | - |  |
| `strata/core` | ○ | ○ |  |
| `strata/desktop-gnome` | ○ | - |  |
| `strata/firefox` | ○ | - |  |
| `strata/fonts` | ○ | ○ |  |
| `strata/gnome` | ○ | - |  |
| `strata/locale-ja` | ○ | - |  |
| `strata/minimal` | - | - | 組 (たどった先で判定) |
| `strata/network-manager` | ○ | - |  |
| `strata/nix-defaults` | ○ | - |  |

実際に入ったパッケージ (`environment.systemPackages`。土台だけの機械・home との差。名前だけで、版は載せない):

- `X11-fonts`
- `accountsservice`
- `adwaita-icon-theme`
- `at-spi2-core`
- `autostart-ibus-daemon`
- `avahi`
- `baobab`
- `bluez`
- `bolt`
- `colord`
- `dconf`
- `decibels`
- `dleyna`
- `epiphany`
- `evolution-with-plugins`
- `firefox`
- `gdm`
- `geoclue`
- `git`
- `glib`
- `glycin-thumbnailer`
- `gnome-backgrounds`
- `gnome-bluetooth`
- `gnome-browser-connector`
- `gnome-calculator`
- `gnome-calendar`
- `gnome-characters`
- `gnome-clocks`
- `gnome-color-manager`
- `gnome-connections`
- `gnome-console`
- `gnome-contacts`
- `gnome-control-center`
- `gnome-disk-utility`
- `gnome-font-viewer`
- `gnome-initial-setup`
- `gnome-keyring`
- `gnome-logs`
- `gnome-maps`
- `gnome-menus`
- `gnome-music`
- `gnome-online-accounts`
- `gnome-remote-desktop`
- `gnome-session`
- `gnome-settings-daemon`
- `gnome-shell`
- `gnome-system-monitor`
- `gnome-text-editor`
- `gnome-tour`
- `gnome-user-docs`
- `gnome-user-share`
- `gnome-weather`
- `gst-thumbnailers`
- `gtk+3`
- `gtk3-immodule.cache`
- `gvfs`
- `ibus-with-plugins`
- `iceauth`
- `localsearch`
- `loupe`
- `modemmanager`
- `nautilus`
- `networkmanager`
- `nixos-background-info`
- `nixos-icons`
- `orca`
- `papers`
- `pipewire`
- `polkit`
- `power-profiles-daemon`
- `rtkit`
- `rygel`
- `seahorse`
- `setxkbmap`
- `showtime`
- `simple-scan`
- `snapshot`
- `speech-dispatcher`
- `sushi`
- `tecla`
- `tinysparql`
- `udisks`
- `upower`
- `vim`
- `wireplumber`
- `wpa_supplicant`
- `xauth`
- `xdg-desktop-portal`
- `xdg-desktop-portal-gnome`
- `xdg-desktop-portal-gtk`
- `xdg-user-dirs`
- `xdg-user-dirs-gtk`
- `xdg-utils`
- `xf86-input-evdev`
- `xf86-input-libinput`
- `xinput`
- `xlsclients`
- `xorg-server`
- `xprop`
- `xrandr`
- `xrdb`
- `xset`
- `xsetroot`
- `xterm`
- `yelp`

### home example-mac-user@example-mac (aarch64-darwin)

選んだ aspect (includes をたどった全部。den.ful の namespace のもの。関数の includes は中身を見られず 0 個):

| aspect | OS の分 | home の分 | 備考 |
|---|---|---|---|
| `strata/core` | ○ | ○ |  |
| `strata/fonts` | ○ | ○ |  |
| `strata/git` | - | ○ |  |
| `strata/shell` | - | ○ |  |
| `strata/ssh` | - | ○ |  |
| `strata/vscode` | - | ○ |  |
| `strata/wezterm` | - | ○ |  |

実際に入ったパッケージ (`home.packages`。土台だけの機械・home との差。名前だけで、版は載せない):

- `code`
- `dummy-fc-dir1`
- `dummy-fc-dir2`
- `eza`
- `fzf`
- `git`
- `nix-zsh-completions`
- `noto-fonts`
- `noto-fonts-cjk-sans`
- `noto-fonts-cjk-serif`
- `noto-fonts-color-emoji`
- `starship`
- `udev-gothic-nf`
- `wezterm`
- `zsh`

### home example-user@example-host-den (x86_64-linux)

選んだ aspect (includes をたどった全部。den.ful の namespace のもの。関数の includes は中身を見られず 0 個):

| aspect | OS の分 | home の分 | 備考 |
|---|---|---|---|
| `strata/browser` | - | ○ |  |
| `strata/cli` | - | ○ |  |
| `strata/core` | ○ | ○ |  |
| `strata/desktop-apps` | - | ○ |  |
| `strata/desktop-hyprland` | - | ○ |  |
| `strata/devtools` | - | ○ |  |
| `strata/fcitx5` | ○ | ○ |  |
| `strata/fonts` | ○ | ○ |  |
| `strata/git` | - | ○ |  |
| `strata/hyprland` | ○ | ○ |  |
| `strata/shell` | - | ○ |  |
| `strata/ssh` | - | ○ |  |
| `strata/vscode` | - | ○ |  |
| `strata/wezterm` | - | ○ |  |

実際に入ったパッケージ (`home.packages`。土台だけの機械・home との差。名前だけで、版は載せない):

- `adwaita-qt`
- `awww`
- `bat`
- `brightnessctl`
- `btop`
- `cliphist`
- `direnv`
- `drawio`
- `dummy-fc-dir1`
- `dummy-fc-dir2`
- `eza`
- `fcitx5-with-addons`
- `fd`
- `fzf`
- `gh`
- `git`
- `glab`
- `gnome-themes-extra`
- `grimblast`
- `gtk2-immodule.cache`
- `gtk3-immodule.cache`
- `home-manager`
- `hyprland`
- `hyprpicker`
- `index.theme`
- `jq`
- `kitty`
- `mako`
- `neovim`
- `network-manager-applet`
- `nix-zsh-completions`
- `nordzy-cursor-theme`
- `noto-fonts`
- `noto-fonts-cjk-sans`
- `noto-fonts-cjk-serif`
- `noto-fonts-color-emoji`
- `nwg-displays`
- `pamixer`
- `playerctl`
- `qadwaitadecorations`
- `remmina`
- `ripgrep`
- `rofi`
- `starship`
- `strata-hyprland-session`
- `udev-gothic-nf`
- `vivaldi`
- `vscode`
- `waybar`
- `wev`
- `wezterm`
- `wf-recorder`
- `wl-clipboard`
- `xdg-desktop-portal`
- `xdg-desktop-portal-gtk`
- `xdg-desktop-portal-hyprland`
- `xwayland`
- `zoxide`
- `zsh`

### home example-user@example-ubuntu (x86_64-linux)

選んだ aspect (includes をたどった全部。den.ful の namespace のもの。関数の includes は中身を見られず 0 個):

| aspect | OS の分 | home の分 | 備考 |
|---|---|---|---|
| `strata/browser` | - | ○ |  |
| `strata/cli` | - | ○ |  |
| `strata/core` | ○ | ○ |  |
| `strata/desktop-apps` | - | ○ |  |
| `strata/desktop-hyprland` | - | ○ |  |
| `strata/devtools` | - | ○ |  |
| `strata/fcitx5` | ○ | ○ |  |
| `strata/fonts` | ○ | ○ |  |
| `strata/git` | - | ○ |  |
| `strata/hyprland` | ○ | ○ |  |
| `strata/shell` | - | ○ |  |
| `strata/ssh` | - | ○ |  |
| `strata/vscode` | - | ○ |  |
| `strata/wezterm` | - | ○ |  |

実際に入ったパッケージ (`home.packages`。土台だけの機械・home との差。名前だけで、版は載せない):

- `adwaita-qt`
- `awww`
- `bat`
- `brightnessctl`
- `btop`
- `cliphist`
- `direnv`
- `drawio`
- `dummy-fc-dir1`
- `dummy-fc-dir2`
- `eza`
- `fcitx5-with-addons`
- `fd`
- `fzf`
- `gh`
- `git`
- `glab`
- `gnome-themes-extra`
- `grimblast`
- `gtk2-immodule.cache`
- `gtk3-immodule.cache`
- `home-manager`
- `hyprland`
- `hyprpicker`
- `index.theme`
- `jq`
- `kitty`
- `mako`
- `neovim`
- `network-manager-applet`
- `nix-zsh-completions`
- `non-nixos-gpu`
- `nordzy-cursor-theme`
- `noto-fonts`
- `noto-fonts-cjk-sans`
- `noto-fonts-cjk-serif`
- `noto-fonts-color-emoji`
- `nwg-displays`
- `pamixer`
- `playerctl`
- `qadwaitadecorations`
- `remmina`
- `ripgrep`
- `rofi`
- `starship`
- `strata-hyprland-session`
- `strata-setup-host`
- `udev-gothic-nf`
- `vivaldi`
- `vscode`
- `waybar`
- `wev`
- `wezterm`
- `wf-recorder`
- `wl-clipboard`
- `xdg-desktop-portal`
- `xdg-desktop-portal-gtk`
- `xdg-desktop-portal-hyprland`
- `xwayland`
- `zoxide`
- `zsh`
