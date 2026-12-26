# strata

[den](https://github.com/denful/den) の機能 (aspect) と組 (機能を束ねる aspect) を出す、公開の repo (strata) です。
NixOS と home-manager の機能 (Secure Boot を有効のまま shim と MOK で lanzaboote を起動する機能を含む) を、den の namespace `strata` として使えます。
自分の flake は、この repo を input で読み、`den/` の中で機械 (OS) とユーザの home に、機能と組を **includes で並べて** 使います (「使い方」)。
並べるだけで、機械と home が組めます。仕組み (`strata.core`。OS と home を分けて組み、層の間の食い違いを検知する) は機能の名前を知りません。
なぜこの形なのか (層の分け方・層の間の約束・捨てた案) は [docs/design.md](docs/design.md)、壊す変更は [CHANGELOG.md](CHANGELOG.md)、機能・組を足す人 (と AI) への決まりは [AGENTS.md](AGENTS.md)、
選んだものが実際に何を入れるか (aspect の届き方とパッケージの差) は [docs/den-reach.md](docs/den-reach.md) にあります。

**Secure Boot を有効にしたまま**、
Ubuntu の shim と MOK (Machine Owner Key) を経由して [lanzaboote](https://github.com/nix-community/lanzaboote) を起動します。
firmware の鍵を触れない機械 (BIOS の管理者パスワードが分からない業務機など) を想定しています。

## 使い方

この repo (strata) は公開の機能集です。自分の値 (名前・git・hardware など) は、strata を input で読む小さな flake (公開しない) に書きます。
strata を更新しても、自分の flake を書き換え直す必要はありません。

```
strata (この repo)         denModules.default / denful.strata (機能・組) / templates.{home,host} / apps (switch・ひな形の道具)
  ^ input
自分の flake (公開しない)    ユーザの flake (templates.home) / 機械の flake (templates.host)。どちらも den/ に自分の値と選ぶ機能を書く
```

自分の flake の `flake.nix` は、den の評価に strata を 1 行足すだけです (ひな形が書いてあります。ふつうは触りません)。

```nix
outputs =
  inputs:
  (inputs.nixpkgs.lib.evalModules {
    modules = [
      inputs.den.flakeModule
      inputs.strata.denModules.default   # namespace strata の取り込み・単独の home の既定・nix run .#switch
      (inputs.import-tree ./den)         # den/ に置いた module は、一覧に足さなくても読まれる
    ];
    specialArgs = { inherit inputs; };
  }).config.flake;
```

`denModules.default` が足すもの (どれも自分の `den/` で上書きできます):

- namespace `strata` の取り込み (`den/` の module の引数 `strata` で、`strata.cli` のように機能・組を読めます)
- `den.migrations.user-host-content.acknowledged = true` (ユーザの aspect の OS の分を機械へ届けない。OS の分は機械の aspect が選びます)
- 単独の home の既定 (OS の設定 `osConfig` を渡さない・unfree を許す pkgs)
- `apps.<system>.switch` (`nix run .#switch`。「入口の選び方」)

次の 2 つの場面を、同じ機能で組めます。

| 場面 | 持つ flake |
| --- | --- |
| A. Ubuntu などで home だけ使う | ユーザの flake (home) |
| B. NixOS の機械 (自分専用の機械も、ユーザが 1 人の B) | 管理者が機械の flake (host。`/etc/nixos`)、各ユーザが自分のユーザの flake (home。`~/.dotfile`) |

flakes がまだ有効でなければ、以降の `nix` に `NIX_CONFIG="experimental-features = nix-command flakes"` を付けます。

### A. Ubuntu などで home だけ使う

```sh
# 1. ひな形からユーザの flake を作る
mkdir ~/.dotfile && cd ~/.dotfile
nix flake init -t github:lazyhoge/strata#home

# 2. den/home.nix の値 (username・hostName と、homeManager の中の git の name・email) を自分のものに書き換える。
#    username は `echo "$USER"`、hostName は `hostname` の出力。home の出力名は <username>@<hostName> で、switch がそれを選ぶ。
#    CHANGE-ME が残っていると、評価が「書き換えてから当てる」という文言で止まる

# 3. home-manager を当てる
nix run .#switch
```

ひな形の既定は組 `strata.cli` (端末だけ) です。Hyprland のデスクトップを使うなら、`den/home.nix` の includes に `strata.desktop-hyprland` を足し (ひな形のコメントを外す)、
Ubuntu では `sudo strata-setup-host` を 1 回打ちます (GPU の初回設定とログイン画面の項目。「[層の間の約束](#層の間の約束-os-の側が用意するもの)」)。
`den/home.nix` の `strata.hostOs` は、この home を当てる OS が NixOS なら `nixos`、Ubuntu など NixOS 以外なら `genericLinux` です (ひな形の既定は `genericLinux`)。
macOS (nix-darwin を使う Mac も、home-manager だけの Mac も) の home は `darwin` です。Mac では `strata.core`・`strata.shell`・`strata.git`・`strata.ssh`・`strata.wezterm`・`strata.vscode`・`strata.fonts` が評価でき (見本: `den/example.nix` の `example-mac-user@example-mac`)、Hyprland など Linux だけの機能は選びません。nix-darwin の機械も機械の aspect に `strata.core` を並べると、`strata.host.provides` を宣言でき、印 `/etc/strata/host.json` を置きます (ログイン画面の項目・`strata.users` は NixOS だけ)。VS Code 本体を Homebrew に任せるなら、home の側で `strata.vscode.externalCode` に `code` コマンドの場所を書きます (`programs.vscode.package = null;` では、Nix で置いた拡張を VS Code が読まないので、assertion で止まります)

Nix を入れるところから、GPU・zsh・ログイン画面の設定までは「[NixOS 以外 (Ubuntu) で使う](#nixos-以外-ubuntu-で使う)」を見てください。

### B. NixOS の機械

機械の flake は `/etc/nixos` に置き (`sudo nixos-rebuild switch` が引数なしで拾います。`hardware-configuration.nix` は `nixos-generate-config` が元からそこに置きます。
root だけが書けるので、OS を変えられるのは管理者だけです)、管理者が機械を組みます。各ユーザは、自分のユーザの flake (A と同じ。`~/.dotfile`) で home を持ちます。
自分専用の機械も、ユーザが 1 人の B です。機械の flake と、ユーザの flake は別で、lock も別に持ちます。

```sh
# 管理者: 1. /etc/nixos にひな形から機械の flake を作る (今の configuration.nix は退ける)
cd /etc/nixos
sudo mv configuration.nix configuration.nix.orig
sudo nix flake init -t github:lazyhoge/strata#host
#    hardware-configuration.nix は既にあるので、init は「refusing to overwrite existing file」と言って
#    本物を残す (それでよい。init はこの 1 件の衝突で失敗を返すが、flake.nix と den/ は書けている)

# 2. den/host.nix の hostName と username (CHANGE-ME) を書き換える。
#    アカウントを作る全員を strata.users に並べる (admin = true で wheel)。
#    置き換え前の OS のループマウント (snap など) が fileSystems に入っていたら消す。
#    CHANGE-ME が残っていると、評価が止まる

# 3. NixOS を当てる (flake の中のホスト名を、今のホスト名から自動で選ぶ。
#    ホスト名を今のホスト名から変えたときは、初回だけ --flake /etc/nixos#<ホスト名> を付ける)
sudo nixos-rebuild switch

# ユーザ: 自分のユーザの flake を A の 1・2 で作り、ログインして当てる
nix run .#switch
```

新しいユーザにはパスワードを付けてください (`sudo passwd <username>`。付けるまで GDM からログインできません)。
機械の flake はユーザの home を持ちません (機械の aspect に書いた `homeManager` の分は、den が黙って捨てます。ユーザの home は、ユーザの flake が別に作ります)。

### 更新

更新は 2 か所です。機械の flake (`/etc/nixos`) とユーザの flake (`~/.dotfile`) は、lock が別なので別々に進めます。

```sh
# 管理者 (NixOS の機械だけ)
cd /etc/nixos
sudo nix flake update strata                 # strata と、strata が lock した nixpkgs・den などを進める
sudo nixos-rebuild switch

# ユーザ (home)
cd ~/.dotfile
nix flake update strata
nix run .#switch
```

### 追加の設定 (この機械だけ・非公開のもの)

`den/` に、自分の aspect を足します (置けば読まれます)。機械の aspect の `nixos`・ユーザの aspect の `homeManager` は、ふつうの NixOS・home-manager の module です。
非公開の機能を別の repo に置くなら、その repo を自分の flake の input に足し、自分の namespace (例: `mine`) で取り込んで `includes` に並べます
(`tests/den-consumer/` が見本。形の検査・届き方の検査・ひな形は `inputs.strata.lib.denTools` で自分の `den/` にも使えます)。

### 新しいソフトを足す

| 足したいもの | 書く場所 |
| --- | --- |
| 自分だけが使うソフト・設定 | ユーザの aspect の `homeManager` に `home.packages = [ pkgs.<名前> ];` (`homeManager = { pkgs, ... }: { home.packages = [ pkgs.hello ]; };`) |
| 権限・サービス・グループが要るもの (setcap・systemd のサービス・デバイスなど) | 機械の aspect の `nixos` (NixOS の設定) |
| ちょっと試すだけ | `nix shell nixpkgs#<名前>` (何も書かない。閉じれば消える) |

### git の扱い

- 自分の flake は、**git に入れなくても動きます** (path の flake)。作ったディレクトリのまま `nix run .#switch` できます
- git に入れるなら、新しいファイル (`den/` の module・`hardware-configuration.nix` など) は `git add` しないと flake から見えません (import-tree も同じです)
- 名前や hardware が入るので、**公開の場所へ push しないでください**。非公開の remote だけにします

### 入口の選び方 (`nix run .#switch`)

`nix run .#switch` は、この flake が lock した home-manager で `home-manager switch --flake <この flake>#"$USER@$(hostname)"` を打ちます。
追加の引数はそのまま渡します (例: `nix run .#switch -- -b backup`)。`nix run ~/.dotfile#switch` でも動きます。

- `den.homes` に `<ユーザ名>@<ホスト名>` の出力が無いときは、ある出力名の一覧を出して止まります (ひな形の `den/home.nix` の `username`・`hostName` を、`echo "$USER"`・`hostname` の出力に揃えます)
- `STRATA_FLAKE=<path>` で当てる flake を手元のディレクトリに替えられます
- NixOS・NixOS 以外・macOS か (`strata.hostOs`。`nixos`・`genericLinux`・`darwin`) は、home の aspect (`<ユーザ>@<ホスト名>`) に書いた値で決まります。実際の OS と食い違うと (`/etc/NIXOS` の有無で見ます。`darwin` は加えて `uname` が Darwin かも見ます)、適用の最初に「違う」と分かる文言で止めます

## 機能と組

den の aspect が、機能 (`den/features/<名前>.nix`) と組 (`den/profiles/<名前>.nix`) です。名前は `strata.<名前>` で読めます。
機能は、並べるだけで有効になります (`enable` の option はありません)。OS の分 (`nixos`) は機械の aspect が、home の分 (`homeManager`) はユーザの aspect が並べて選びます
(機械の aspect に書いた `homeManager` の分は、den が黙って捨てます。機能が OS の分と home の分の両方を持つとき、両方を並べます)。

### 機能

| aspect | 層 | 中身 |
| --- | --- | --- |
| `strata.core` | OS・home | 仕組み。flakes の有効化・`strata.users` (アカウントを作る・admin なら wheel)・`strata.host.provides` と印・`strata.sessionEntries` (ログイン画面の項目)・`strata.hostOs` (`nixos`・`genericLinux`・`darwin`)。OS の分は NixOS と nix-darwin の両方に持つ (nix-darwin は印と `strata.host.provides` だけ)・適用の時点の検査・`strata.host.requires`・`strata.host.provisioners`・`strata-setup-host`。機能の名前は知らない。組が持つので、組を並べれば入る |
| `strata.nix-defaults` | OS | nix の gc・auto-optimise-store・trusted-users |
| `strata.cli-tools` | OS | git (`programs.git`) と vim。全員が使う最小の道具 |
| `strata.locale-ja` | OS | タイムゾーン Asia/Tokyo と ja_JP のロケール |
| `strata.network-manager` | OS | NetworkManager と、`strata.users` のユーザの `networkmanager` グループ |
| `strata.firefox` | OS | Firefox (`programs.firefox`) |
| `strata.audio` | OS | PipeWire |
| `strata.gnome` | OS | GNOME + GDM。日本語は OS の側の ibus + mozc |
| `strata.fcitx5` | OS・home | fcitx5 + mozc。OS の分は全セッションを fcitx5 にそろえ (GNOME の ibus は使われなくなる)、home の分は Hyprland のセッション用 |
| `strata.fonts` | OS・home | フォント (Noto CJK + UDEV Gothic) と既定のフォント。一覧は OS と home で共通 (`den/features/_fonts/shared.nix`) |
| `strata.hyprland` | OS・home | OS の分: ログイン画面に Hyprland の項目を載せる。home の分: Hyprland のデスクトップ一式 (waybar・rofi・mako・cliphist・udiskie・カーソル・テーマ・portal・fcitx5 の宣言との照合)。「Hyprland」 |
| `strata.wireshark` | OS | Wireshark (GUI) と、パケットを取る権限 (dumpcap の setcap ラッパと wireshark グループ)。`strata.users` の全員を wireshark グループに入れる (`strata.users` を使わない機械は、使うユーザを `users.users.<name>.extraGroups = [ "wireshark" ]` に入れる) |
| `strata.secure-boot-shim` | OS | Secure Boot を有効のまま shim と MOK で起動する (lanzaboote も一緒に入る)。「secure-boot-shim の前提」 |
| `strata.shell` | home | zsh (補完・色付け・履歴検索)・fzf・eza・starship |
| `strata.git` | home | `programs.git` の共通の設定。**名前とメールは含まない** (利用者が `programs.git.settings.user` で設定。空か `CHANGE-ME` のままだと評価が止まる) |
| `strata.ssh` | home | `programs.ssh` の共通の設定 (`AddKeysToAgent`・github.com のみ)。agent は GNOME の gcr-ssh-agent を使い、`SSH_AUTH_SOCK` を zsh にも届ける |
| `strata.devtools` | home | direnv (nix-direnv)・glab・端末の道具 (ripgrep・fd・bat・jq・btop・gh・zoxide)・neovim (`EDITOR`・`vi`・`vim`)。デスクトップには依存しない |
| `strata.desktop-apps` | home | 画面のアプリ。drawio・remmina。VS Code は `strata.vscode` を includes で持つ。wireshark は OS の側 (`strata.wireshark`) |
| `strata.vscode` | home | VS Code の設定と拡張 (direnv を含む)。macOS の home も選べる (本体を Homebrew に任せるなら `strata.vscode.externalCode` に `code` の場所を書く)。Linux では Copilot が OpenSSL 3 を見つけられる手当てが入る |
| `strata.wezterm` | home | WezTerm (日本語フォント) |
| `strata.browser` | home | Vivaldi (Wayland ネイティブ・fcitx5 で日本語入力。unfree) |

値の option (`enable` ではなく、機能が持つ設定の口) は、その層の module の option のままです (`strata.secureBootShim.*` は機械の aspect の `nixos`、`strata.git.signingKey`・`strata.hyprland.*` はユーザの aspect の `homeManager` に書きます)。

| option | 層 | 既定 | 意味 |
| --- | --- | --- | --- |
| `strata.secureBootShim.loaderDirs` | OS | `[ "nixos-shim" ]` | shim を写した `EFI/` 直下のディレクトリ。`"ubuntu"` などは利用者が足す |
| `strata.secureBootShim.pkiBundle` | OS | `"/var/lib/sbctl"` | lanzaboote の鍵の置き場 |
| `strata.secureBootShim.configurationLimit` | OS | `5` | ESP に残す世代数 |
| `strata.git.signingKey` | home | `null` | git の SSH 署名に使う公開鍵のパス。null なら署名しない |
| `strata.hyprland.{terminal,browser,fileManager}` | home | `kitty`・`vivaldi`・`nautilus` | Hyprland が名指しするアプリ。キーバインド (Super+Q・B・F) と環境変数 `TERMINAL`・`BROWSER` に効く |
| `strata.hyprland.cursorSize` | home | `24` | カーソルの大きさ。Hyprland の `env` (`XCURSOR_SIZE`・`HYPRCURSOR_SIZE`)・`hyprctl setcursor`・`home.pointerCursor`・GTK の設定に効く |
| `strata.hyprland.waybarExtraStyle` | home | `""` | waybar の CSS (`style.css`) の末尾に足す CSS。空なら `style.css` のまま (`programs.waybar.style` は 1 つしか取れず、上に重ねる側が足せないための口) |
| `strata.hyprland.plugins` | home | `[ ]` | Hyprland に読ませるプラグイン (`hl.plugin.load` で設定の先頭近くで読む)。strata が Hyprspace を足す。`wayland.windowManager.hyprland.plugins` は使えない (assertion で止まる。下の「Hyprland の設定は Lua」) |

ESP の場所は `boot.loader.efi.efiSysMountPoint` で決めます (機械の aspect の `nixos` に書く)。
nix の gc などの値は `trusted-users` (リスト型で、利用者の値に足し合わさる) を除いて `lib.mkDefault` です。利用者の設定で上書きできます。flakes の有効化は `strata.core` が持ち、押しつけます。

### 組

組は、機能を `includes` で並べるだけの aspect です (仕組み `strata.core` も並べています)。

| aspect | 層 | 入るもの |
| --- | --- | --- |
| `strata.minimal` | OS | `core`・`nix-defaults` (nix の gc など)・`cli-tools` (git・vim)。GUI・NetworkManager・日本語のロケール・zsh は入れない (CLI だけの機械) |
| `strata.desktop-gnome` | OS | `minimal` + `gnome` (GNOME・GDM・ibus + mozc)・`audio`・`fonts`・`locale-ja` (Asia/Tokyo・ja_JP)・`network-manager`・`firefox`。既定のセッションは `gnome` |
| `strata.cli` | home | `core`・`shell`・`git`・`ssh`・`devtools`。`programs.home-manager.enable`・ユーザの `nix.gc`。GUI の依存を持たない |
| `strata.desktop-hyprland` | home | `core`・`hyprland`・`fcitx5`・`fonts`・`wezterm`・`browser`。`programs.home-manager.enable` |

標準は GNOME です。home-manager を持たない人が、ログインした直後に「ウェブを見る・日本語を打つ・端末を開く・git で取ってくる・テキストを編集する」ができます (`desktop-gnome`)。
**全ユーザ共通の設定は OS の側だけに置きます。** home に入るものは、ユーザの flake に名前で見えます (OS の側から全ユーザの home に黙って配ることはしません)。

## 中身の選び方

用途の組を並べ、その上に機能を足し引きして決めます。

| 層 | 並べる場所 | 例 |
| --- | --- | --- |
| OS | 機械の aspect の `includes` | `strata.desktop-gnome` (標準)・`strata.minimal` (CLI だけ) |
| home | ユーザの aspect の `includes` | `strata.cli`・`strata.desktop-hyprland` |

組に入れず、利用者が足し算で選ぶもの:

| 層 | 足すもの | 意味 |
| --- | --- | --- |
| OS | `includes` に `strata.hyprland` | ログイン画面に Hyprland の項目を足す (既定のセッションは `gnome` のまま。変えるなら `services.displayManager.defaultSession`) |
| OS | `includes` に `strata.wireshark` | Wireshark とパケットを取る権限 |
| OS | `includes` に `strata.secure-boot-shim` | Secure Boot を有効のまま shim と MOK で起動する (「前提」) |
| OS | `includes` に `strata.fcitx5` | 全セッションを fcitx5 にそろえる (GNOME の ibus は使われなくなる) |
| OS | ログインシェル | 機械の aspect の `nixos` に NixOS の書き方で書く: `programs.zsh.enable = true; users.users.<名前>.shell = pkgs.zsh;` (strata は固定しない) |
| home | `includes` に `strata.desktop-apps` | 画面のアプリ (VS Code・drawio・remmina。VS Code は unfree) |
| home | `strata.git.signingKey = "…";` | git の SSH 署名。既定は null (署名しない)。組は鍵のパスを決めない |
| home | `strata.hyprland.{terminal,browser,fileManager}` | Hyprland が名指しするアプリ (既定は `kitty`・`vivaldi`・`nautilus`) |
| home | `strata.hyprland.{cursorSize,waybarExtraStyle}` | カーソルの大きさ (既定 24)・waybar の CSS に足す分 (既定は空) |
| home | `strata.hyprland.plugins` | 読ませるプラグイン (既定は空。strata が Hyprspace を足す) |

```nix
# 機械の aspect: 標準のデスクトップ (GNOME) に、Hyprland の項目と zsh を足す
den.aspects.my-host = {
  includes = [
    den.batteries.hostname
    strata.desktop-gnome
    strata.hyprland
  ];
  nixos =
    { pkgs, ... }:
    {
      strata.users.alice.admin = true;
      programs.zsh.enable = true;
      users.users.alice.shell = pkgs.zsh;
    };
};

# ユーザの aspect: cli に、Hyprland と画面のアプリを足す
den.aspects.alice = {
  includes = [
    den.batteries.define-user
    strata.cli
    strata.desktop-hyprland
    strata.desktop-apps
  ];
  homeManager.programs.git.settings.user = {
    name = "…";
    email = "…";
  };
};
```

CLI だけの機械は、機械の aspect を `strata.minimal` に、ユーザの aspect を `strata.cli` にします。

**組から機能を 1 つ外す**には、その aspect の `excludes` に書きます (den の仕組み。機械の aspect の `excludes` は、機械の中身全体に効きます)。

```nix
den.aspects.my-host.excludes = [ strata.firefox ];   # desktop-gnome の中の firefox だけが入らない
```

OS の分は機械の aspect が、home の分はユーザの aspect が選ぶのは、den の決まりです (どの class の中身がどこへ届くかは、den の文書 `explanation/where-config-lands`)。
選んだのに何も届かない置き場の間違いは、形の検査・届き方の検査 (`nix flake check` の `den-shape`・`den-reach`) が落とします。

組・機能を足すときは `nix run .#new-feature -- <名前> --nixos` などのひな形の道具を使います ([AGENTS.md](AGENTS.md))。

仕組みは中身の名前を知らないので、strata の組・機能でなくても載せられます。別の repo (会社・自宅・個人) の機能を、自分の flake の input に足し、自分の namespace の aspect として `includes` に並べます。
層の間の約束は、外の中身も同じ書き方で名乗ります (名前は自由。仕組みは名前を知りません)。

- OS の側の中身: `strata.host.provides.<名前> = true;` で「用意した」と名乗る (印 `/etc/strata/host.json` に載る)。ログイン画面の項目が要るなら `strata.sessionEntries.<名前> = { displayName; desktopNames; };`
- home の側の中身: `strata.host.requires = [ "<名前>" ];` で「OS の側の用意が要る」と名乗る。適用の時点で印と突き合わせ、足りなければ名前と直し方を出す
- NixOS 以外 (Ubuntu) の home の中身: `strata.host.provisioners.<名前> = ''…'';` で、root が用意する手順を持つ (`sudo strata-setup-host` が流す)。要るのに手順が無ければ評価が止まる

これらの口は `strata.core` が宣言します。組を並べれば `strata.core` も入ります。組を使わず機能だけを並べるときは、機械・ユーザの aspect に `strata.core` も並べます。

### secure-boot-shim の前提

この機能は次を行いません。先に済ませてください (手順は下の「前提」)。

1. 配布元 (Ubuntu など) の `shimx64.efi` を ESP の `EFI/<loaderDirs の各名前>/` に写す
2. lanzaboote の db 鍵を作り、MOK に登録する (`mokutil --import`)

## Hyprland

機械の aspect に `strata.hyprland` (OS の分)、ユーザの aspect に `strata.hyprland` (home の分。組 `strata.desktop-hyprland` が持つ) を並べると入ります。

- **OS の分は「この機械で Hyprland にログインできる」ことだけ**を持ちます (ログイン画面の項目 `strata-hyprland` を `services.displayManager.sessionPackages` に出す。GNOME が無くても要る `hardware.graphics`・polkit・XWayland・dconf と、`udisks2`・`gcr-ssh-agent` の常駐)。`programs.hyprland` は使いません
- **デスクトップの中身は home の分**が持ちます。Hyprland 本体の設定・portal・polkit の確認ダイアログ (`hyprpolkitagent`)・waybar などです。portal の窓口と裏方は `systemd.user.packages` で `~/.local/share/systemd/user` に置くので、NixOS でも Ubuntu でも Nix のものが動きます
- **ログイン画面の項目は版を持ちません。** `Exec` は起動役 (`strata-hyprland-launch`) の絶対パス 1 つだけで、起動役はユーザの home-manager の現在の世代の `strata-hyprland-session` (`~/.local/state/home-manager/gcroots/current-home/home-path/bin/`) を起動するだけです。`Exec` に引用符や空白を入れないのは、GDM がそれで黙って既定のセッションに落ちるためです。Hyprland の版は home が決め、OS の側は home の更新に追従しません。`strata-hyprland-session` は、Nix と home-manager の環境を読み、`SSH_AUTH_SOCK` が空か配布元の gpg-agent の既定の受付なら gcr の受付に付け替えて、`start-hyprland` を起動します
- `NIXOS_OZONE_WL=1` は Hyprland の `env` で渡します (GNOME のセッションには効かせないため)

**上に重ねる書き方** (機械ごとの分は、`strata.hyprland` を `includes` に持つ自分の機能に書く):

- 値の口は上の表の `strata.hyprland.*` だけです。それ以外は home-manager の option の合成で足します (`wayland.windowManager.hyprland.extraConfig`・`programs.waybar.settings.mainBar`・`home.packages`・`home.sessionVariables` など)
- Hyprland の設定は **Lua** (`~/.config/hypr/hyprland.lua`) です。`extraConfig` には Lua を書きます (`hl.bind(…)`・`hl.window_rule({…})`・`hl.monitor({…})` など。書き方は Hyprland の wiki の Lua の節)。hyprlang (`hyprland.conf`) の文は通りません
- `extraConfig` の順は `lib.mkOrder` で決まります。strata の分は 2 つの塊 (900: 既定の `hl.monitor` まで、1100: GUI の `monitors.lua` を読む行から後) で、**既定の順 (1000) で書いた分は 2 つの間に入ります** (モニタの定義を、既定の `hl.monitor` の後・`monitors.lua` の前に置くため)。キーバインドなど Lua の変数 `mainMod` を使う分は `lib.mkAfter` で末尾に足します (`mainMod` は strata の塊で定義されます)
- プラグインは `strata.hyprland.plugins` に足します。`wayland.windowManager.hyprland.plugins` は使えません (home-manager の Lua の設定は、プラグインを起動後に `hyprctl plugin load` で読むため、設定を最初に評価する時点ではプラグインの値が「知らない値」の誤りになります)。プラグインの値は、strata の補助 `plugin_config("<プラグイン>", { 値の名前 = 値 })` で書きます (読み込み前・`--verify-config` では黙って飛ばします。入ったことは `hyprctl getoption plugin:<プラグイン>:<値の名前>` で見ます)。プラグインの関数を bind に使うときは `function() hl.plugin.<名前空間>.<関数>() end` の形です (Hyprspace は `hl.plugin.overview.toggle`)
- `hyprctl dispatch` は、Lua の設定の Hyprland では式を取ります (`hyprctl dispatch "hl.dsp.exec_cmd('firefox')"`)。hyprlang の `dispatch exec firefox` や `hyprctl keyword` は使えません
- waybar は `settings.mainBar` の属性の形です (リストの形で足すと別のバーが増えます)。`modules-right` は strata の分が `lib.mkBefore` (`network` まで)・`lib.mkAfter` (`custom/powermenu`・`tray`) なので、既定の順で足したモジュールは `network` と `custom/powermenu` の間に入ります。CSS は `strata.hyprland.waybarExtraStyle` に書きます
- rofi の端末は `programs.rofi.terminal` に書けば上書きできます (strata の値は `lib.mkDefault`)

GNOME は残るので、ログイン画面 (GDM) の歯車でセッションを `Hyprland (strata)` に切り替えてください。歯車は、ユーザを選んでパスワードを打つ画面になってから右下に出ます (ユーザの一覧の画面には出ません)。

主なキー (`$mainMod` は Super):

| キー | 動作 |
| --- | --- |
| `Super+R` | ランチャ (rofi) |
| `Super+Q` | 端末 (kitty) |
| `Super+B` | Vivaldi |
| `Super+C` / `Super+Shift+C` | ウィンドウを閉じる / 強制終了 |
| `Super+V` | クリップボードの履歴 |
| `Super+Tab` | ワークスペース一覧 (hyprspace) |
| `Super+1`..`0` | ワークスペースの切り替え (`Shift` 付きで窓を移す) |
| `Print` / `Super+Shift+S` | 範囲を選んでスクリーンショット |

画面の解像度や配置は `nwg-displays` で設定します (`~/.config/hypr/monitors.lua` に書き出され、Nix の管理外で残ります。`monitors.conf` も並べて書かれますが、Lua の設定は読みません)。

## 層の間の約束 (OS の側が用意するもの)

home が自分で持てるものは home が持ちます (portal・polkit の agent・セッションの入口・ssh の agent の付け替え)。
root でしか用意できないものだけが、OS の側と home の間の約束として残ります。今は **Hyprland のログイン画面の項目** (と、NixOS 以外では GPU の初回設定) だけです。

| | NixOS | NixOS 以外 (Ubuntu など) |
| --- | --- | --- |
| 用意するもの | 機械の aspect に `strata.hyprland` を並べる | `sudo strata-setup-host` を 1 回 (home が `strata.hostOs = "genericLinux"` のとき入る) |
| 項目と起動役の置き場 | `services.displayManager.sessionPackages` (起動役は store) | `/usr/local/share/wayland-sessions/strata-hyprland.desktop` と `/usr/local/libexec/strata-hyprland-launch` |
| 印 | `/etc/strata/host.json` を NixOS が置く (並べた機能から作る) | `strata-setup-host` が置く |

- **印** `/etc/strata/host.json` は `{ "contract": 2, "features": [ "hyprland" ], "nixpkgs": { "release": "26.05", "version": "26.05.20261211.d80303f" } }` で、OS の側が用意した機能の名前 (名前の順) と、NixOS の側だけは OS の nixpkgs の版を並べます (NixOS 以外の印は `nixpkgs` を持たず、版は 2 のままです)。読む側は版 1 の印も読めます。約束の正本は `den/_core/contract.nix` です
- **名乗る側 (OS)**: 中身が `strata.host.provides.<名前> = true;` と自分で名乗ります (Hyprland は `den/features/hyprland.nix` の OS の分が名乗る)。仕組み (core) は機能の名前を持ちません
- **使う側の宣言 (home)**: home の機能は、OS の側の用意が要るとき `strata.host.requires` (内部の option。`listOf str`) に自分の名前を足します (今は hyprland だけ)
- **適用の時点の検査**: home-manager の適用 (`nix run .#switch`) の最初に、印を読んで `strata.host.requires` が全部在るかを見ます。足りなければ、何が足りないかと直し方を出します。
  既定は警告だけで適用は続けます (共有の機械で、root を持たないユーザが自分の home を当てられなくなるのを避けるため)。`strata.strictHostCheck = true` で失敗にします。
  印の場所は環境変数 `STRATA_HOST_STAMP` で差し替えられます (試験用)
- **nixpkgs の版の検査**: 印に `nixpkgs.release` があり、home の nixpkgs の release と違うと、両方の版と直し方 (機械の flake とユーザの flake の strata をそれぞれ `nix flake update strata` で揃える) を出します。既定は警告だけで、`strata.strictHostCheck = true` なら止めます。見るのは release だけで、同じ release の中の離れは見ません
- **機能を足すとき**: 中身が、OS の側 (`strata.host.provides.<名前> = true;`) と home の側 (`strata.host.requires = [ "<名前>" ];` と、NixOS 以外のための `strata.host.provisioners.<名前>` = root で用意する手順のシェルの断片。`$sessions`・`$libexec` が使える) に自分の名前を書きます。`strata.hostOs = "genericLinux"` で、`requires` にあるのに `provisioners` に無い名前があると、評価が止まります (assertion)。`strata-setup-host` は `requires` の名前の順に `provisioners` を流します
- **ログイン画面の項目**: 中身が NixOS の側で `strata.sessionEntries.<名前> = { displayName; desktopNames; };` と宣言すると、core が `den/_core/session-entry.nix` で項目 (`strata-<名前>.desktop`) と起動役 (`strata-<名前>-launch`) を作ります。外の中身は `lib.mkSessionEntry` で、NixOS 以外の手順に同じ項目を作れます。項目を選んだのに、そのユーザの home に入口が無いときは、起動役が理由と直し方をユーザの journal (標準エラー) に出して終わります (黙ってログイン画面に戻りません)

## ssh と git の署名

`strata.ssh` は github.com だけを書いた ssh の設定で、私的なホストは含みません。
agent は NixOS の `services.gnome.gcr-ssh-agent` (GNOME と一緒に有効になる。無い構成では自分で有効にする) を使い、
`programs.ssh.startAgent` は有効にしません (同時には有効にできません)。

`strata.git.signingKey` に公開鍵のパスを入れると、コミットに SSH 署名を付けます (ユーザの aspect の `homeManager` に `strata.git.signingKey = "${config.home.homeDirectory}/.ssh/id_ed25519.pub";` と書く。組は鍵のパスを決めない)。
鍵はリポジトリに置かず、**機械で最初に作ります**。

```sh
ssh-keygen -t ed25519 -C <この機械の名前>
# 公開鍵 (~/.ssh/id_ed25519.pub) を GitHub / GitLab に登録する
# (認証用の鍵と、署名用の鍵 (Signing Key) の両方に登録する)
nix run ~/.dotfile#switch   # (自分の flake) allowed_signers が鍵から作られる
```

- 鍵が無いうちは、`strata.git.signingKey` を入れていると **commit が署名で落ちます** (`No such file` など)。
  署名鍵は組が決めず、既定は null (署名しない) です。入れた場合の回避は、鍵を作るまで `git -c commit.gpgsign=false commit ...` で打つか、`strata.git.signingKey = lib.mkForce null;` を足す (署名しない) ことです
- `allowed_signers` (`~/.config/git/allowed_signers`) は home-manager の適用時に公開鍵から作ります。鍵を作る前に適用した場合は、作ったあとにもう一度適用してください

## direnv・glab・端末の道具

`strata.devtools` は direnv (nix-direnv 付き。zsh への組み込みは home-manager の既定) と glab (GitLab の CLI) を入れます。
`.envrc` に `use flake` と書いて `direnv allow` します。
`strata.desktop-apps` の VS Code には direnv の拡張 (`mkhl.direnv`) も入ります。端末の道具として ripgrep・fd・bat・jq・btop・gh・zoxide (zsh に組み込み)・neovim (`EDITOR`、`vi`・`vim` の別名) も入ります。drawio と remmina も入り、Wireshark は OS の `strata.wireshark` で入れます。

## 日本語入力 (セッションごとに分ける) とフォントの置き場

- 日本語入力は、セッションごとに持つ場所が違います。**GNOME のセッションは OS の側の ibus + mozc** (`strata.gnome`。
  `i18n.inputMethod` の ibus と `ibus-engines.mozc`、全ユーザの既定の入力ソースに mozc)。home-manager を何も当てていないユーザでも、
  ログインした直後から打てます。**Hyprland のセッションは home の fcitx5 + mozc** (`strata.fcitx5` の home の分) です。
  OS の側は ibus の環境変数 (`GTK_IM_MODULE=ibus`・`QT_IM_MODULE=ibus`・`XMODIFIERS=@im=ibus`) を全セッションに出しますが、
  Hyprland の入口 (`strata-hyprland-session`) が、そのセッションの中だけ `GTK_IM_MODULE`・`QT_IM_MODULE` を外し、`XMODIFIERS=@im=fcitx` にします
  (`home.sessionVariables` には置きません。GNOME のセッションにも効いてしまうため)。両方を同じ機械で使えます
- GNOME のセッションでは fcitx5 を起動しません (`autostart` は `NotShowIn=GNOME`)。fcitx5 は Hyprland の `exec-once` だけで起動します
- フォントは OS (`strata.fonts` の OS の分。GDM など、ユーザの外で描くものに要る) と home (home の分) の両方に入れます。
  一覧は `den/features/_fonts/shared.nix` の 1 か所で、同じ package なので store では重なりません
- home の fcitx5: `profile` の宣言はプロファイルの `etc/xdg/fcitx5` に置き、
  起動のとき `XDG_CONFIG_DIRS` で渡します (NixOS の `/etc/xdg/fcitx5` と同じ形)。home-manager の `i18n.inputMethod.fcitx5.settings` は使いません。
  `~/.config/fcitx5` ごと読み取り専用の symlink になり、fcitx5 が毎回書き戻す `profile` が全部失敗するためです
- 起動は Hyprland の `exec-once` (`strata-fcitx5` が `XDG_CONFIG_DIRS` を足して fcitx5 を起動)。home-manager の `fcitx5-daemon` ユニットは自動起動しません
- switch のたびに、宣言と `~/.config/fcitx5` の中身を照合し、ずれていたら警告します

**全セッションを fcitx5 にそろえる (fcitx5 を OS の側へ置く)**: 機械の aspect に `strata.fcitx5` を並べると、OS の `i18n.inputMethod` が fcitx5 になり、GNOME の ibus は使われません (全セッションで fcitx5)。
`strata.gnome` は `i18n.inputMethod.type` を `mkDefault` で ibus にし、既定の入力ソース (dconf) は入力方式が ibus のときだけ置くので、`strata.fcitx5` を並べるだけで切り替わります。

## 両方の層にまたがる要求

「VM を建てたい」のように、OS の設定も home の設定も要る要求は、1 つの機能 (`den/features/<機能>.nix`) に書き、`nixos` と `homeManager` に「root が要る分」と「好みの分」に割ります。

1. **root が要る分は OS の分 (`nixos`) に書き、それだけで使える形にします。** 常駐・グループ・カーネルの機能・全員が使う道具と、その既定の設定 (システムの dconf の既定など)。home を持たない人も使えます
2. **home の分 (`homeManager`) は、好みを足すだけにします。** 無くても動きます。OS の分に頼るなら `strata.host.requires` で名乗ります
3. **食い違いは約束で検知します。** OS の分が `strata.host.provides.<名前>` を名乗り、home を当てるときに印と突き合わせます。足りなければ、足りない機能の名前と直し方 (機械の aspect に並べる 1 行。共有の機械なら管理者に頼む) を出します
4. **NixOS 以外 (Ubuntu) では OS の分がありません。** home の分が root で用意する手順 (`strata.host.provisioners.<名前>`) を持ち、`sudo strata-setup-host` が流します。手順を持たない機能は、Ubuntu では評価で止まります

費用は、並べる場所が機械の aspect とユーザの aspect の 2 か所になりうることです。逆向き (OS は用意したが home の分が無い) は、既定の設定で動くので破れではありません。評価の時点で OS の状態に合わせて home を変えることはしません (別々に当てるので、home の評価は OS を読めません。適用の時点の検査だけです)。

## 鎖

lanzaboote 本体は、firmware に自分の鍵を登録できることを前提にしています。
それができない機械では、Microsoft の鍵で署名済みの shim (配布元のもの) を入口にして、
MOK に登録した自前の鍵で署名したものを次段に渡します。

```
firmware (Secure Boot 有効。Microsoft の鍵を信頼)
  |
  v
shim            ESP の EFI/nixos-shim/shimx64.efi, EFI/ubuntu/shimx64.efi (配布元の shim の写し)
  |             MOK に登録した鍵で次段を検証する
  v
systemd-boot    shim の既定の次段 grubx64.efi の位置に置く
  |             (lanzaboote が MOK 鍵で署名したもの)
  v
lanzaboote stub 世代ごとのカーネル・initrd を db 鍵で検証して起動
  |
  v
カーネル
```

MOK に登録する鍵は、lanzaboote の `pkiBundle` の db 鍵 (`/var/lib/sbctl/keys/db/db.{key,pem}`) と同じものです。
`sync-shim-loader` (systemd サービス) は、毎起動、ESP の mount 後に走り、lanzaboote が書いた
`EFI/systemd/systemd-bootx64.efi` を db 鍵で `sbverify` してから、各 `loaderDirs` の `grubx64.efi` に写します。

- `sbverify` に失敗したら、写さずに失敗で終わります (壊れたローダーで上書きしない)
- 写し先に `shimx64.efi` が無ければ、そのディレクトリは飛ばして警告します

## 構造

```
flake.nix                                  denModules・denful (機能・組)・templates・nixosConfigurations・homeConfigurations (例の機械と home)・apps・checks
den-module.nix                             使う側と strata 自身が den の評価に足す module (denModules.{default,base}。switch・単独の home の既定)
den/core.nix・den/_core/                   仕組みの aspect strata.core。_core/nixos・_core/darwin・_core/home (約束・strata.users・印・hostOs・setup-host)・contract.nix (約束の正本)・session-entry.nix
den/features/<機能>.nix                    機能の aspect (1 ファイル 1 aspect)。付属 (スクリプト・値の正本・分けた module) は _<機能>/
den/profiles/<組>.nix                      組の aspect (minimal・desktop-gnome・cli・desktop-hyprland)。機能を includes で並べるだけ
den/namespace.nix・den/example.nix         namespace strata の宣言・評価の試験と見本のための例の機械と home
den-tools/                                 形の検査 (shape)・届き方の検査 (reach)・ひな形 (scaffold)・検査の試験 (selftest)。使う側も lib.denTools で使える
templates/home/・templates/host/           ユーザの flake・機械の flake のひな形 (flake.nix と den/)
docs/design.md                             設計 (決定と理由・捨てた案・名前の規則・試験の層)
docs/den-reach.md                          選んだ aspect が何を届け、何を入れるかの一覧 (評価から作る。nix run .#gen-den-reach で書き出す。検査 den-reach-up-to-date が古さを見る)
AGENTS.md                                  機能・組を書く・足す人 (と AI) への決まり・落とし穴
CHANGELOG.md                               変更履歴 (壊す変更)
tests/den-cases.nix                        評価の試験と VM 試験のための試験用の機械・home (出力には混ぜない)
tests/den-consumer/                        使う側の見本 (別の flake が strata を読む形。check.sh)
tests/fixtures/hardware-configuration.nix  評価用の機械が使う仮の hardware
tests/hyprland-verify-config.nix            生成した Hyprland の設定 (Lua) をその世代の `Hyprland --verify-config` に通す検査 (checks.hyprland-config-*。lib.hyprlandVerifyConfig で使う側も使える)
tests/session/verify.sh                    ログインした Hyprland のセッションを項目ごとに判定する (apps.verify-session。2 つの VM の試験と実機が共有)
tests/nixos-session.nix                    NixOS の VM 試験 (packages.test-nixos-session)
tests/nixos-minimal.nix                    NixOS の VM 試験 (packages.test-nixos-minimal。組 minimal)
tests/ubuntu-vm/run.sh                     Ubuntu の VM の試験 (apps.test-ubuntu-vm)
.github/workflows/check.yml                CI (flake の checks を 1 つずつ (tests/run-checks.sh)・gitleaks・Ubuntu の上に ひな形 home を実際に当てる試験 (印が無い警告を含む)・ひな形 host から作った flake の評価・NixOS の VM 試験)
```

## 前提

次は、この設定が行いません。先に済ませてください。

1. **shim を ESP に写す。** 配布元 (Ubuntu) の `shimx64.efi` を `EFI/nixos-shim/shimx64.efi` に置き、
   firmware の起動項目 (`efibootmgr`) を作る。`EFI/ubuntu/` のものも使うので `loaderDirs` に入れてある
2. **db 鍵を作り、MOK に登録する。** 要約:

   ```sh
   sudo install -d -m 700 /var/lib/sbctl/keys/db
   sudo openssl req -new -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
     -subj "/CN=NixOS Secure Boot db/" \
     -keyout /var/lib/sbctl/keys/db/db.key -out /var/lib/sbctl/keys/db/db.pem
   # DER にして MOK に登録する (再起動後の MokManager で承認する)
   sudo openssl x509 -in /var/lib/sbctl/keys/db/db.pem -outform DER -out /tmp/db.der
   sudo mokutil --import /tmp/db.der
   ```

## NixOS 以外 (Ubuntu) で使う

home-manager の設定は同じものを使え、`strata.hostOs = "genericLinux"` (home の aspect に書く) で Ubuntu 向けになります。

1. **Nix を入れる** (公式のインストーラ、multi-user):

   ```sh
   sh <(curl -L https://nixos.org/nix/install) --daemon
   ```

2. **flakes を有効にする** (`~/.config/nix/nix.conf`):

   ```
   experimental-features = nix-command flakes
   ```

3. **ユーザの flake を作る。** 「使い方」の「A. Ubuntu などで home だけ使う」の 1・2 と同じ (`username`・`hostName` と git の値を書く)
4. **当てる:**

   ```sh
   cd ~/.dotfile && nix run .#switch
   ```

   既存の `~/.config` のファイルと衝突したら `nix run .#switch -- -b backup` で退避します
5. **OS の側の用意** (sudo で 1 回): `sudo strata-setup-host`。GPU の初回設定 (`non-nixos-gpu-setup`)・ログイン画面の項目 (`/usr/local/share/wayland-sessions/strata-hyprland.desktop`) とその起動役 (`/usr/local/libexec/strata-hyprland-launch`)・印 (`/etc/strata/host.json`) を置きます。何度打っても同じ結果です。
   sudo が `strata-setup-host` を見つけないときは、switch が出す警告の絶対パスで打ちます。GPU の driver が変わったときも、同じコマンドを打ち直します。
   打つ前に switch すると、「OS の側の印が無い」という警告が出ます (適用は続きます。`strata.strictHostCheck = true` で失敗にできます)
6. **zsh をログインシェルにする:**

   ```sh
   command -v zsh   # home-manager の zsh のパス (~/.nix-profile/bin/zsh か ~/.local/state/nix/profiles/profile/bin/zsh)
   echo "<そのパス>" | sudo tee -a /etc/shells
   chsh -s <そのパス>
   ```

7. **Ubuntu の ibus と fcitx5 が両方動かないようにする。** `im-config -n fcitx5` を打つ (または「言語サポート」の
   キーボード入力メソッドを `fcitx5` か `none` にする)。`~/.xinputrc` の `run_im` が ibus のままだと、`GTK_IM_MODULE` などが ibus を指す。
   GNOME のセッションでは gnome-shell が ibus を使うので、Hyprland のセッションだけ fcitx5 にしたいなら、GNOME 側は触らない。
   Hyprland の入口 (`strata-hyprland-session`) が、そのセッションの中だけ ibus の環境変数を外して `XMODIFIERS=@im=fcitx` にする。
   fcitx5 の起動は Hyprland の `exec-once` (`strata-fcitx5`)

### 持っていけないもの

- **Secure Boot (shim・MOK・lanzaboote):** NixOS の boot の仕組みなので、Ubuntu では要らない (Ubuntu 自身の shim を使う)
- **ログイン画面 (GDM の設定):** Ubuntu のログイン画面に任せる。Hyprland の項目は `strata-setup-host` が足す
- **wireshark の権限:** OS の `strata.wireshark` (setcap ラッパと wireshark グループ) は持っていけない。Ubuntu では `apt install wireshark` で
  `dumpcap` の権限を付けるか、`sudo dpkg-reconfigure wireshark-common` で一般ユーザに許可する

## 注意

- **lanzaboote (`lzbt`) は、`\EFI\nixos` の中の知らないファイルを消します。** 手でファイルを置かないでください。
- **lzbt は `\EFI\BOOT\BOOTX64.EFI` を上書きします。** 既存の起動の道 (フォールバックの起動項目) を使っているなら、
  切り替える前に確かめてください。
- 新しい systemd-boot が `switch` で書かれた直後は、次の起動まで shim の次段が古いままのことがあります。
  すぐ追従させるなら `sudo systemctl restart sync-shim-loader` を実行します。
- db 鍵 (`db.key`) が漏れると、その機械の Secure Boot の信頼が崩れます。`pkiBundle` の権限を絞ってください。
- 配布元が shim を更新して、MOK の扱いが変わると、鎖が切れることがあります。初回と shim の更新の後は、すぐ再起動できる状態で試してください。
- ESP が小さいと世代が溜まって溢れます。`configurationLimit` を絞ってあります。
- 不具合があったときに戻る手段 (別の起動媒体など) を用意してから使ってください。

## 試験

試験は 3 つの層があります。上ほど軽く、下ほど実機に近いです。

| 層 | 確かめる範囲 | 打ち方 | かかる時間 |
| --- | --- | --- | --- |
| 評価の `checks` | 機械・home の評価、機能 1 つだけの機械・home、組の中身、CHANGE-ME の停止、項目・印・`strata-setup-host` の中身、den の形の検査・届き方の検査 (VM は使わない) | `nix flake check` | 数分 |
| CI の Ubuntu への適用 | ひな形 home・ひな形 host から作った flake を、runner の Ubuntu に実際に当てる (印が無い警告を含む) | push で `.github/workflows/check.yml` が走る | 十数分 |
| VM の試験 (画面つき) | ログイン画面から Hyprland に入れるか、日本語が打てるか、ssh の agent、portal、Hyprland の常駐の unit (下の判定の項目) | 下の 2 つ | 下を見る |

VM の試験は、どちらも同じ判定 (`tests/session/verify.sh`) を使います。判定の項目は、Hyprland が動く・セッションの種類が wayland・
`SSH_AUTH_SOCK` が `$XDG_RUNTIME_DIR/gcr/ssh`・`ssh-add` が agent と話せる・`hyprland-session.target`・waybar・cliphist・hyprpolkitagent・udiskie が active・
portal の ScreenCast が答える (裏方が無いと 0 が返るので、0 でないことまで見る)・Hyprland の portal の裏方が動く・Hyprspace が載っている・`hyprctl configerrors` が空・設定 (Lua) の値が効いている (`BINDS=1` のとき、Super+Q・Space・G・Shift+3・Tab・C のキーを実際に送って窓・ワークスペース・overview の予約領域が動くことと、windowrule の大きさも見る。VM の試験が付ける)。VM の試験は、マウスのドラッグ (Super+左で移動・Super+右と Alt+左で大きさ) も、仮想のタブレットに送って、離したあとに変わらないことまで見る・失敗したユーザの unit が無い・
日本語が打てる (GTK の入力欄で `nihongo` → 変換 → 確定が「日本語」になる) です。否が 1 つでもあれば失敗します。

**実機でも同じ判定を打てます。** Hyprland にログインした後、端末で次を打ちます (NixOS でも Ubuntu でも同じ。2 つの VM の試験も、この入口を通しています)。
入力欄が 1 つ開いて、`nihongo` と自動で打たれます (数秒。その間はキーボードに触らないでください)。

```sh
nix run github:lazyhoge/strata#verify-session
```

- **NixOS の VM 試験** (`tests/nixos-session.nix`): `nix build .#test-nixos-session -L`。組 desktop-gnome + Hyprland の項目の機械 (ユーザに alice・bob。`tests/den-cases.nix` の `vm-session`) を
  `testers.runNixOSTest` で起こし、alice の home (`alice@vm-session`) を alice として当てて (印の警告が出ないこと)、
  GDM の自動ログインで Hyprland に入ります。判定のあと、NixOS の側 (`/etc/strata/host.json` に hyprland・項目の Exec が起動役の絶対パス・udisks2 と gcr-ssh-agent が動く) も確かめます。
  描画は加速なし (ソフトウェア)。スクリーンショットは `./result/hyprland.png` に入ります。home を持たない bob は、既定のセッションを試験で上書きしない機械で、組の既定のまま GNOME に入り、OS の側の ibus + mozc で日本語が打てることも見ます。KVM が要ります。CI では別の job (`vm-test-nixos-session`) で走ります。`nix flake check` では走りません。
- **NixOS の最小の機械の VM 試験** (`tests/nixos-minimal.nix`): `nix build .#test-nixos-minimal -L`。組 `minimal` の機械 (`vm-minimal`) が起動し、ユーザが `git`・`vim`・`nix` (flakes が有効) を打てること、display-manager の unit・NetworkManager・zsh が無く、ロケールが ja_JP でないことを見ます。CI では別の job (`vm-test-nixos-minimal`) で走ります。
- **Ubuntu の VM の試験** (`tests/ubuntu-vm/run.sh`): `nix run .#test-ubuntu-vm -- [--rebuild-base] [--virgl] [--keep]`。Ubuntu 24.04 の VM で、
  この README の「NixOS 以外 (Ubuntu) で使う」の手順をなぞります。手元の作業ツリーの strata (push していない変更を含む) を VM に渡し、
  ひな形 home から flake を作って switch (印が無い警告が出る) → `sudo strata-setup-host` → もう一度 switch (警告が出ない) →
  GDM の自動ログインを `strata-hyprland` にして**再起動** → 判定 → スクリーンショット、の順です。
  - 土台の image (cloud image + デスクトップ版 + Nix) は `${XDG_CACHE_HOME:-~/.cache}/strata-test/base.qcow2` に残して使い回します (`--rebuild-base` で作り直す)。
    試験ごとの変更は、その上の使い捨ての差分 (qcow2 の backing file) に書き、終わったら消します
  - ssh の鍵は毎回作る使い捨てで、転送は 127.0.0.1 の空きポートだけです。窓は出しません (`-display none`)
  - `--virgl` はホストの GPU を使います (`virtio-vga-gl`・`egl-headless`。`screendump` が使えないので VM の中の `grim` で撮ります)
  - 結果 (判定のログ・スクリーンショット・switch のログ) は `${XDG_CACHE_HOME:-~/.cache}/strata-test/last/` に残ります
  - 土台が無い初回は 約 17 分 、土台がある 2 回目からは 約 7〜8 分 かかります。CI には入れません (時間と容量が大きい)

試験の道具は、NixOS の側は nixpkgs の `testers.runNixOSTest`、Ubuntu の側は qemu と cloud-init です。
Debian・Fedora なども試す、CI に載せるといった広がりが要るときは、[nix-vm-test](https://github.com/numtide/nix-vm-test) (NixOS の VM 試験の仕組みで他の配布元の image を試す) が候補です。
今回は、デスクトップ版を入れた重い土台の使い回しと、手元の作業ツリーを渡す形が要るので、qemu を直接使っています。

## 検査

```sh
nix flake check                          # 機械・home の評価、den の形の検査・届き方の検査、gitleaks など
bash tests/run-checks.sh                 # 同じ検査を 1 つずつ別のプロセスで (nix flake check は約 18GB 使う。メモリの少ない機械と CI はこちら)
bash tests/den-consumer/check.sh         # 使う側の見本 (別の flake が denModules.default を使う形) が strata の例と同じ生成物になるか
nix run .#gen-den-reach                  # docs/den-reach.md を評価から作り直す (機能・組の中身を変えたとき)
```

## ライセンス

MIT (`LICENSE`)。
