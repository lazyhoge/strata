# 変更履歴

利用者の flake を壊す変更と、挙動が変わる変更を書きます。新しいものが上です。
版は tag で付けます (`v0.1.0` から。0.x の間は、壊す変更でも 2 桁目を上げます)。固定するときは `github:lazyhoge/strata/v0.1.0` のように tag を指します。

## 未リリース

### 壊す変更 (Hyprland の設定を Lua にしました)

Hyprland 0.57 は hyprlang (`hyprland.conf`) を読まなくなり、NixOS 26.11 に上げられなくなるので、`wayland.windowManager.hyprland.configType = "lua"` にして、strata が出す設定を `~/.config/hypr/hyprland.lua` (Lua) にしました。0.55.4 (NixOS 26.05) と 0.57.2 のどちらの `--verify-config` も通ります。

- **上に重ねている `wayland.windowManager.hyprland.extraConfig` は Lua に書き直してください。** hyprlang の文 (`bind = …`・`windowrule = …`・`monitor = …`・`plugin:… = …`・`exec-once = …`) は通りません。対応: `bind = SUPER, Q, exec, x` は `hl.bind("SUPER + Q", hl.dsp.exec_cmd("x"))`、`windowrule = float true, match:class ^(a)$` は `hl.window_rule({ match = { class = "^(a)$" }, float = true })`、`monitor = …` と `monitorv2 {…}` は `hl.monitor({ output = …, mode = …, position = …, scale = … })`、`env = A,b` は `hl.env("A", "b")`。`mkOrder` の順 (900・1000・1100) と、末尾に足す `lib.mkAfter` は変わりません (`$mainMod` は Lua の変数 `mainMod`)
- **プラグインは `strata.hyprland.plugins` に足してください。** `wayland.windowManager.hyprland.plugins` に足すと assertion で止まります (理由は README の「上に重ねる書き方」)。プラグインの値 (`plugin:overview:… = …`) は `plugin_config("overview", { … })` で書きます
- **GUI の画面設定は `monitors.conf` から `monitors.lua` に変わります。** nwg-displays は `monitors.lua` も書き (0.4.3・0.5.0 で確かめた)、Lua の設定は `monitors.conf` を読めません。今ある `monitors.conf` の中身は自動では移りません (nwg-displays で書き直す)。`monitors.lua` が無いと設定がエラーになるので、home-manager の適用が空のファイルを置きます
- **`hyprctl dispatch` は式を取ります。** `hyprctl dispatch exit` は `hyprctl dispatch "hl.dsp.exit()"`、`hyprctl keyword` は 0.57 で無くなりました。自分のスクリプトで呼んでいるなら直してください
- Hyprspace の bind (`Super+Tab`) は Lua の関数 `hl.plugin.overview.toggle()` を呼びます。nixpkgs 26.05 の Hyprspace はこの関数も、Lua の設定で入れられる値 (`plugin_config` で書く `showEmptyWorkspace` など) も持たないので、strata が patch を当てます (26.11 の Hyprspace は新しい口で持っているので当たりません)
- `source = ~/.config/hypr/colors` (hyprlang の変数の置き場) は Hyprland のどの設定からも使われていなかったので外しました (ファイルは残ります)
- 足したもの: `strata.hyprland.plugins`、検査 `hyprland-config-desktop-hyprland`・`hyprland-config-tuned`・`hyprland-config-selftest` (生成した設定をその世代の `Hyprland --verify-config` に通す。壊れた設定が落ちることも見る)、`lib.hyprlandVerifyConfig`、`tests/session/verify.sh` の `BINDS=1` (キーを実際に送って bind・windowrule・Hyprspace を見る。VM の試験が付ける)、waybar の電源メニュー (Logout) を Lua の式に

## v0.1.0 (2026-12-21)

最初の版です。NixOS の実機 (画面のある機械とサーバ)・macOS の実機 (nix-darwin と単独の home-manager)・Ubuntu の VM (画面つき) で確かめました。

### 足したもの (macOS。docs/design.md の D3 の延長)

- `strata.hostOs` に `"darwin"` を足しました。darwin では `/etc/NIXOS` が無いことと `uname` が Darwin であることを適用の最初に見ます。Linux だけの部品 (D-Bus の読み直しの手順) は darwin の home には入りません。`nixos`・`genericLinux` の home の生成物は変わりません (確かめた)
- `strata.core` に nix-darwin の分 (`den/_core/darwin/`) を足しました。nix-darwin の機械も `strata.host.provides` を宣言でき、印 `/etc/strata/host.json` を置きます (nixpkgs の版は nix-darwin の `system.nixpkgsRelease`・`system.nixpkgsVersion`)。`strata.users`・ログイン画面の項目・flakes の有効化は NixOS だけです。`strata.host.provides` の宣言は `den/_core/provides-option.nix` に移し、NixOS と nix-darwin が同じものを読みます
- 機能 `strata.vscode` を足しました。VS Code の設定と拡張・Linux の Copilot の手当ては `strata.desktop-apps` から移り、`strata.desktop-apps` は includes で `strata.vscode` を持ちます (`strata.desktop-apps` を選んでいる flake は何も変えなくてよく、例の home の drvPath は変わりません)。macOS の home は `strata.vscode` だけを選べます (本体を Homebrew に任せるなら `strata.vscode.externalCode`)
- `strata.ssh` の zsh の SSH_AUTH_SOCK の受付 (gcr) は Linux のときだけ入ります
- `strata.vscode.externalCode` を足しました。home-manager の外 (Homebrew の cask など) で入れた VS Code の `code` コマンドの場所を書くと、その `code` を呼ぶ薄い包みを `programs.vscode.package` に渡します。home-manager が `code` で拡張の一覧 (extensions.json) を作り直すので、Nix で置いた拡張が VS Code に読まれます。`programs.vscode.package = null;` は assertion で止まります (拡張の一覧が作り直されず、Nix で置いた拡張を VS Code が読まないため)。Linux の home の生成物は変わりません (確かめた)。macOS の home は `strata.fonts` も選べます (`strata.wezterm` が名指しするフォントを入れます。無いと WezTerm が設定エラーの窓を出します)
- 例に macOS の home (`example-mac-user@example-mac`、aarch64-darwin) と、検査 `eval-home-darwin` を足しました

### 直したもの (VS Code の Copilot)

- `strata.desktop-apps` の VS Code で、Copilot が「OpenSSL 3 が要る」と言って動かないのを直しました。VS Code 本体に入っている Copilot の実行部品 (copilot-sdk の `runtime.node`) が `libssl.so.3` を名前で探すので、VS Code の探す場所 (RUNPATH) に OpenSSL を足しています (`programs.vscode.package` を `mkDefault` で差し替え。自分で `package` を決めている flake には効きません)。nix-ld では直りません。検査 `vscode-copilot-openssl` が、ビルドした VS Code で確かめます

### 壊す変更 (den の形だけにする。docs/design.md の D3・D9・D10)

今までの組み立ての形 (`lib.mkHost`・`lib.mkHome`・`nixosModules`・`homeModules`・`strata.<機能>.enable`) をやめ、den の形だけにしました。自分の flake は `den/` の aspect に書き直します (README の「使い方」・`templates/`)。

| 今まで | den の形 |
| --- | --- |
| `inputs.strata.lib.mkHost { self; hostname; hardware; stateVersion; users; system; modules; }` | `den/host.nix`: `den.hosts.<system>.<ホスト名> = { };` と、同名の `den.aspects.<ホスト名>` (`includes` に `den.batteries.hostname`・組・機能、`nixos` に `imports = [ <hardware> ];`・`system.stateVersion`・`strata.users.<名前>.admin`・自分の NixOS の設定)。flake.nix は `denModules.default` を足す評価 |
| `inputs.strata.lib.mkHome { self; username; stateVersion; homeDirectory; system; modules; }` | `den/home.nix`: `den.homes.<system>."<ユーザ>@<ホスト名>" = { };` と、`den.aspects.<ユーザ>` (`includes` に `den.batteries.define-user`・組・機能、`homeManager` に `home.stateVersion`・自分の home-manager の設定)・`den.aspects."<ユーザ>@<ホスト名>".homeManager.strata.hostOs` |
| `modules = [ strata.nixosModules.desktop-gnome ]` | 機械の aspect の `includes = [ strata.desktop-gnome ]` |
| `modules = [ strata.homeModules.cli ]` | ユーザの aspect の `includes = [ strata.cli ]` |
| `strata.<機能>.enable = true;` | その機能の aspect を `includes` に並べる (`strata.audio.enable` → `strata.audio`。`cliTools` → `cli-tools`・`localeJa` → `locale-ja`・`networkManager` → `network-manager`・`nixDefaults` → `nix-defaults`・`secureBootShim` → `secure-boot-shim`・`desktopApps` → `desktop-apps`) |
| `strata.<機能>.enable = false;` (組から外す) | 機械・ユーザの aspect の `excludes = [ strata.<機能> ];` |
| `strata.secureBootShim.{loaderDirs,pkiBundle,configurationLimit}`・`strata.git.signingKey`・`strata.hyprland.{terminal,browser,fileManager}` | 同じ名前のまま。機械の aspect の `nixos`・ユーザの aspect の `homeManager` に書く |
| `homeConfigurations.{nixos,genericLinux}`・`nix run .#switch` が `/etc/NIXOS` で選ぶ | `homeConfigurations."<ユーザ>@<ホスト名>"`。`strata.hostOs` は home の aspect に書く。`nix run .#switch` が `$USER@$(hostname)` の出力を当てる (`STRATA_HOST_OS` は無くなった) |
| `nixosModules.default`・`homeModules.default` (全機能を読む) | 無くなった (並べた機能だけが読まれる) |
| `mkHost { hostname = "<名前>"; }` で、`networking.hostName` を出力名と別にしたい | `den.hosts.<system>.<出力名> = { hostName = "<ホスト名>"; };` (例は `den/example.nix`) |
| `mkHome { homeDirectory = "<場所>"; }` (既定の `/home/<ユーザ>` 以外) | ユーザの aspect の `homeManager` に `home.homeDirectory = lib.mkForce "<場所>";` (既定は `den.batteries.define-user` が決める) |
| `modules = [ inputs.private.nixosModules.default ]` (自分の input の module) | `den/` のファイルの引数に `inputs` を足し、aspect の `nixos`・`homeManager` の `imports = [ inputs.private.<…> ];` に書く (input の足し方は `flake.nix` のコメント) |

- 出力 `nixosModules`・`homeModules`・`lib.mkHost`・`lib.mkHome` と、`nixosConfigurations.parts-only`・`homeConfigurations.parts-only`・`apps.gen-provided` は無くなりました。`lib.mkSessionEntry`・`lib.denTools`・`lib.denBasePackages` は残り、`denModules.{default,base}` が増えました
- 置き場: `core/`・`features/`・`profiles/` は無くなり、`den/_core/`・`den/features/`・`den/profiles/` になりました。機能の `enable` の option は無く、並べるだけで有効です
- `strata.gnome` は NixOS の `i18n.inputMethod.type` (fcitx5 か ibus) で入力方式を決めます (`strata.fcitx5.enable` を読まない)。fcitx5 の `declaredDir`・`command` は `den/features/_fcitx5/options.nix` (宣言だけの module) に移りました
- `strata.core` (仕組み) は組 (`minimal`・`cli`・`desktop-hyprland`) が持ちます。組を使わず機能だけを並べるときは、機械・ユーザの aspect に `strata.core` も並べます
- ひな形 `templates.home`・`templates.host` は `flake.nix` と `den/` (`home.nix`・`host.nix`) になりました。`CHANGE-ME` が残っていると評価が止まるのは同じです (ホスト名・ユーザ名は仕組みの assertion、git の名前とメールは `strata.git` の assertion)
- 組が提供するものの一覧 `docs/provided.md` と検査 `provided-up-to-date` は、`docs/den-reach.md` に寄せて無くなりました
- den の形どうしでは、例の機械 (`example-host-den`・`example-host-den-bare`) と home (`example-user@example-host-den`・`example-user@example-ubuntu`) の生成物は、この切り替えの前後で変わりません (確かめた)
- **今までの形 (`mkHost`・`mkHome`) から書き直した flake では**: 機械 (OS) の生成物は、同じ中身を書けば同一になります (toplevel の drvPath が同じ。書き直しで落としたものが無いことの確かめに使えます)。home の生成物は同一になりません。変わるのは `home.packages` の並び (機能を読む順が、名前順から `includes` の順になる)・フォントの設定の並び・案内の文言 (`hyprland.conf` のコメント・`strata-hyprland-session`・`strata-fcitx5-config-drift`・`strata-host-os-check`・`strata-host-stamp-check`) で、パッケージの集合と、`home.file`・`xdg.configFile` の名前の集合は同じです

### 変えたもの (層の間の食い違いの検知。docs/design.md の D4・D5)

- 印 (`/etc/strata/host.json`) は版 2 になりました。NixOS の側の印に `nixpkgs = { release; version; }` が増えます (NixOS 以外の印は載せず、版 2 のままです)。適用の時点の検査は版 1 も版 2 も読みます。知らない版 (3 以上) は今までどおり「contract が合わない」です
- 印に `nixpkgs.release` があり、home の nixpkgs の release と違うと、適用の時点の検査が両方の版と直し方を出します (既定は警告だけ。`strata.strictHostCheck = true` なら止める)。見るのは release だけで、同じ release の中の離れは見ません
- ログイン画面の起動役 (`strata-<名前>-launch`) は、home に入口が無いとき、理由と直し方を標準エラーに出して 1 で終わります (以前は黙ってログイン画面に戻りました)。`core/contract.nix` の `stampText` は残り (nixpkgs なしの版 2 の印)、`mkStampText` (nixpkgs つき) と、`mkStampCheck` の `release` 引数が増えました
- 組が提供するものの一覧 `docs/provided.md` (評価から作る。`nix run .#gen-provided`) と、検査 `provided-up-to-date` を足しました

### 壊す変更 (中身の分け直し。docs/design.md の D2・D2a)

- `nixosModules.profile-workstation`・`homeModules.profile-workstation` は無くなりました (互換の名前は残していません)。用途の組に分かれました。
  - NixOS: `nixosModules.minimal` (nixDefaults・cliTools)・`nixosModules.desktop-gnome` (minimal + gnome・audio・fonts・localeJa・networkManager・firefox)
  - home: `homeModules.cli` (shell・git・ssh・devtools)・`homeModules.desktop-hyprland` (hyprland・fcitx5・fonts・wezterm・browser)
  - 置き換え方: 機械の flake は `desktop-gnome` に、足りないものを足し算で戻す (`strata.hyprland.enable = true;`・`strata.wireshark.enable = true;`)。ユーザの flake は `cli` と `desktop-hyprland` の2つにし、`strata.desktopApps.enable = true;` を足す
- `nixosModules.base` は無くなり、部品に割れました: `nix-defaults` (`strata.nixDefaults`)・`cli-tools` (`strata.cliTools`。git と vim が増えました)・`locale-ja` (`strata.localeJa`)・`network-manager` (`strata.networkManager`)・`firefox` (`strata.firefox`)。どれも既定は無効で、組が有効にします
- 全ユーザのログインシェルを zsh にする設定 (と `programs.zsh.enable`) は無くなりました。機械の flake が NixOS の書き方で決めます: `({ pkgs, ... }: { programs.zsh.enable = true; users.users.<名前>.shell = pkgs.zsh; })`
- NetworkManager・タイムゾーン・日本語のロケールは `minimal` に入りません (`desktop-gnome` には入ります)。`minimal` で要るなら `strata.networkManager.enable`・`strata.localeJa.enable` を足します
- 組が git の署名鍵 (`~/.ssh/id_ed25519.pub`) を決めなくなりました。`strata.git.signingKey` の既定は null (署名しない) です。署名するなら自分の flake に書きます
- `nixpkgs.config.allowUnfree` を OS の側から外しました。OS の側で unfree が要るなら、機械の flake で許可します (home の側は `mkHome` が許可したままです)
- 既定のセッション (`services.displayManager.defaultSession`) は `gnome` になりました (以前は Hyprland の項目があれば `strata-hyprland`)。Hyprland に既定で入れるなら、機械の flake で上書きします。GDM が覚えている最後のセッションは変わりません
- ひな形 `templates.host` の既定は `desktop-gnome`、`templates.home` の既定は `cli` だけになりました (Hyprland は足し算)
- `core/lib.nix` の `mkHome` が、core の home を先頭で読むようになりました。`home.packages` の並びが変わる (パッケージの中身は同じ) ので、生成物のパスが変わります

### 足したもの (中身の分け直し)

- `strata.hyprland.terminal`・`strata.hyprland.browser`・`strata.hyprland.fileManager` (home。Hyprland のキーバインドと環境変数が名指しするアプリ。既定は `kitty`・`vivaldi`・`nautilus` で、生成される設定は変わりません)
- OS の側に git と vim (`strata.cliTools`) と Firefox (`strata.firefox`)
- 組ごとの検査 (`profile-nixos-*`・`profile-home-*`)・VM 試験 `nix build .#test-nixos-minimal`

### 壊す変更 (仕組みと中身の分離。docs/design.md の D9)

- `lib/` は `core/` になりました。`lib/default.nix` は `core/lib.nix`、`lib/host-contract.nix` は `core/contract.nix` です。`flake.nix` の `lib` の出力 (`mkHome`・`mkHost`) は同じで、`lib.mkSessionEntry` が増えました
- `lib.mkHost` の `profile` 引数と、`lib.mkHome` の `profile`・`git` 引数は無くなりました (渡すと、直し方の文で評価が止まる)。中身は `modules` に渡します: `modules = [ strata.nixosModules.profile-workstation { … } ]`・`modules = [ strata.homeModules.profile-workstation { programs.git.settings.user = { name = "…"; email = "…"; }; } ]`。何も渡さない `mkHome` は、strata の部品のパッケージが1つも無い home になります。git の名前とメールの CHANGE-ME の検査は `features/git/home.nix` の assertion (`strata.git.enable` のとき) に移りました。ひな形 `templates.home`・`templates.host` はこの形に直してあります
- `strata.hostRequirements` は `strata.host.requires` (`listOf str`) に改名しました。機能の名前の固定の一覧 (`contract.features`) は無くなり、中身が自分で名乗ります: NixOS の側は `strata.host.provides.<名前> = true;`、NixOS 以外の手順は `strata.host.provisioners.<名前>`。`genericLinux` で `requires` にあるのに `provisioners` に無い名前があると、評価が止まります。印 (`/etc/strata/host.json`) の形と版 (1) は変わりません
- `homeModules.host-os` は `homeModules.core` になりました。`nixosModules.core` は、仕組みの分 (flakes の有効化・`strata.users`・印・`strata.sessionEntries`) だけになり、ロケール・タイムゾーン・NetworkManager・nix の gc など・全ユーザの zsh と `networkmanager` グループは `nixosModules.base` (`nixosModules.default` が読む) に移りました。`nixosModules.core` だけを読んでいた構成は、`base` も読んでください
- ログイン画面の項目は `strata.sessionEntries.<名前>` で宣言します (core が作る)。`features/hyprland/session-entry.nix` は `core/session-entry.nix` (名前を引数にした関数) になりました。できる項目と起動役の中身は変わりません

### 足したもの (仕組みと中身の分離)

- 検査 `core-alone` (`core/` だけを写した木で mkHost・mkHome が評価でき、core の option が決めた一覧と一致する)・`contract-open` (外の中身が約束を名乗れる)・`eval-rejects-removed-args` (消した引数が止まる)

### 壊す変更 (dotfile-wks からの移行)

- repo の名前が `dotfile-wks` から `strata` に変わりました。input は `github:lazyhoge/strata` です
- option の名前空間が `lh.*` から `strata.*` に変わりました。機能の名前は NixOS と home で同じです (`lh.desktop.hyprland.enable` → `strata.hyprland.enable` など)。旧い名前の互換はありません
- `lib.mkMachine` と `templates.machine` は無くなりました。ユーザの単位の `lib.mkHome` (`templates.home`) と、機械の単位の `lib.mkHost` (`templates.host`) に分かれました
- `homeConfigurations.generic` は `homeConfigurations.genericLinux` に、`lh.base` は `strata.hostOs` (`nixos`・`genericLinux`) に変わりました
- 役割 (`profiles/workstation`) は、Secure Boot の shim・ESP の場所・ブートローダを持たなくなりました。機械の flake の `modules` に書きます (ひな形 `host` に例があります)
- NixOS の側は Hyprland の本体を持たなくなりました。ログイン画面の項目 (`strata-hyprland`) は、利用者の home の現在の世代の Hyprland を起動します。home を当てていない利用者は、この項目から入れません
- `homeModules.develop` は `devtools` (CLI) と `desktop-apps` (GUI) に分かれました
- `lib.mkHost` は `home` を受け取らなくなりました (渡すと評価が止まる)。自分専用の NixOS 機 (場面 C) は無くなり、NixOS の機械は B (機械の flake を `/etc/nixos` に、ユーザの flake を `~/.dotfile` に) に揃いました。評価の時点の検査 (home が頼る機能が OS の側で無効・fcitx5 が両方で有効) は無くなり、前者は適用の時点の印の検査が残ります。更新は機械の flake とユーザの flake の2か所です

- 日本語入力の持ち方が変わりました。GNOME のセッションは OS の側の ibus + mozc (`strata.gnome` が有効にし、全ユーザの入力ソースに mozc を入れる)、Hyprland のセッションは home の側の fcitx5 + mozc です。「OS の側と home の側のどちらか一方だけ」の約束は要りません。home の fcitx5 は GNOME のセッションで起動しなくなりました (`NotShowIn=GNOME`)。Hyprland の入口 (`strata-hyprland-session`) は、そのセッションの中だけ `GTK_IM_MODULE`・`QT_IM_MODULE` を外し `XMODIFIERS=@im=fcitx` にします

### 足したもの

- 層の間の約束の検査: OS の側の印 (`/etc/strata/host.json`) と、適用の時点の検査
- NixOS 以外の OS の側の用意を1コマンドで置く `strata-setup-host` (GPU の初回設定・ログイン画面の項目・印)。Ubuntu でも Hyprland にログイン画面から入れます
- home の機能がすべて `strata.<機能>.enable` で切れます
- 画面つきの試験: `nix build .#test-nixos-session` (NixOS の VM)・`nix run .#test-ubuntu-vm` (Ubuntu の VM)・`nix run .#verify-session` (実機)
- 権限の確認の常駐 (hyprpolkitagent) と portal の窓口・裏方を、home の側が持ちます

### 直したもの

- ログイン画面の項目の `Exec` に引用符があると、GDM が Hyprland を起動せずに既定のセッションへ落ちる
- ユーザの systemd が動いたまま home を初めて当てて Hyprland に入ると、portal の裏方が見つからない (home を当てるたびに、ユーザの D-Bus に登録を読み直させます)
- 機械のひな形で、名前に `.` を含むユーザ名が書けない
