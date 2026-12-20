# strata: den の機能を書く・足す人 (と AI) への指示

den の機能を書くときは、この文書の決まりと手順に従う。決まりは検査 (`nix flake check`) が守らせる。書く前に「den の文書」の節の文書を読む (記憶で書かない)。

## この repo

公開の機能の集まり。den の namespace `strata` に、機能 (aspect) と組 (機能を束ねる aspect) を置く。機械の名前・ユーザの名前・私的な値は置かない (公開の木)。
den 版は v0.20.0 に固定 (`flake.nix` の `den.url`)。動く tag を追わない。上げるのは別の作業。
機能は **並べるだけで有効になる** (`strata.<名前>.enable` の option は無い)。外すときは den の `excludes`。

## 置き場 (den/ は import-tree が読む)

| 置き場 | 中身 |
|---|---|
| `den/features/<名前>.nix` | 機能。1 ファイル 1 aspect (`strata.<名前>`)。中身 (`nixos`・`homeManager`) をここに直接書く |
| `den/features/_<名前>/` | 機能の付属 (スクリプト・css・rasi・分けた module・NixOS と home が読む値の正本 `shared.nix`・宣言だけの module `options.nix`)。`_` で始まるので import-tree が読まず、検査も見ない |
| `den/profiles/<名前>.nix` | 組。includes で機能を並べる aspect |
| `den/core.nix`・`den/_core/` | 仕組み (約束・ログインの項目・`strata.users`・`strata.hostOs`。`_core/nixos`・`_core/darwin`・`_core/home`) の aspect `strata.core` と、その module・約束の正本 (`contract.nix`)・項目を作る関数 (`session-entry.nix`) |
| `den/namespace.nix`・`den/example.nix` | namespace の宣言・評価の試験と見本のための例の機械と home |
| `den-module.nix` | 使う側と strata 自身が den の評価に足す module (flake の出力 `denModules.{default,base}`) |
| `tests/den-cases.nix` | 評価の試験と VM 試験のための試験用の機械・home (出力と `docs/den-reach.md` には混ぜない別の評価) |

置けば読まれる。一覧に手で足さない。ファイル名は小文字・数字・ハイフンだけ。ディレクトリ形は未対応 (付属は `_<名前>/`)。

## 書き方の決まり

| 決まり | 検査 |
|---|---|
| 機能は 1 ファイル 1 aspect。ファイルは `strata.<ファイル名の stem>` だけを定義する。namespace の aspect の名前の集合とファイルの集合が一致する | den-shape |
| 機能の aspect が持つのは `nixos`・`darwin`・`homeManager` と `includes` だけ。aspect を関数 (parametric) にしない | den-shape |
| 組の aspect は `includes` を持つ (必須)。今の組が持つ OS の種類の分 (cli の homeManager、desktop-gnome の nixos) は持ってよい | den-shape |
| **OS の分は機械の aspect が選び、home の分はユーザの aspect が選ぶ** (機械は nixos・darwin の分を持つものだけ、ユーザは homeManager の分を持つものだけを includes に並べる) | den-reach |
| 機械自身の aspect に homeManager を書かない。ユーザ・home 自身の aspect に OS の分を書かない | den-reach |
| 機械の名前・ユーザの名前で分岐しない (`hostName ==` など) | den-shape (文字列の検査) |
| `specialArgs`・`osConfig`・`user-aspects` を使わない | den-shape (文字列の検査) |
| 機械ごとの値 (ホスト名・ハード・秘密の置き場) は、その機械の aspect にだけ書く | 検査なし (公開の木の私的な値は gitleaks が見る) |
| ユーザは aspect を 1 つ持ち、機能はそこに 1 回だけ並べる。機械ごとの差は `<ユーザ>@<機械>` の aspect に足す | 検査なし |
| OS の種類の分け方: `strata.hostOs` は `nixos`・`genericLinux`・`darwin`。機能の中で OS の種類 (`pkgs.stdenv.hostPlatform.isLinux` など) による分岐はしてよい (機械・ユーザの名前での分岐は禁止)。darwin の home が選べるのは、darwin で評価できる機能 (core・shell・git・ssh・wezterm・vscode・fonts)。Linux だけの機能 (hyprland など) は選ばない | 検査 `eval-home-darwin` (例の home `example-mac-user@example-mac`) |
| 機能の中身は `nixos`・`homeManager` に **無条件で** 書く。`enable` の option と `mkIf cfg.enable` を作らない | 検査なし (書かないと、並べただけでは効かない) |
| 機能の値の option (`strata.git.signingKey` など、`enable` 以外) は、その機能の class の module の中で、ふつうの module の option として宣言する (den の settings の型は使わない) | 検査なし |
| 仕組みの口 (`strata.host.provides`・`requires`・`provisioners`・`sessionEntries`・`users`・`hostOs`) は `strata.core` が宣言する。機能が core のファイルを自分で `imports` しない | core-alone (仕組みは中身を知らない) |
| 機能の間の受け渡しは、次の 2 つの型だけ。①「既にある NixOS・home-manager の option の値で決める」(例: `strata.gnome` は `config.i18n.inputMethod.type` を見る)。②「宣言だけの module (`_<機能>/options.nix`) を、書く側と読む側の両方が `imports` する」(例: fcitx5 の `declaredDir`・`command`。書く側は fcitx5 の home の分、読む側は hyprland の home の分)。別の機能の `enable` や中身を読まない・機能の module を宣言のためだけに `imports` しない | 検査なし |
| 分けた module は、`homeManager = import ./_x/home;` のように **値として渡す** (`homeManager.imports = [ ./_x/home ];` と包まない)。包むと module が 1 段深くなり、`home.packages` の並びと生成物が変わる (「落とし穴」) | 例の機械・home の drvPath (基準と比べる) |

例外が要るときだけ `den/_shape-allow.nix` に `{ file; rule; reason; }` を書く (理由が空・当たらなくなった行は検査が落とす)。

## 足し方

```
nix run .#new-feature -- <名前> [--nixos] [--darwin] [--home]   # den/features/<名前>.nix を作る (1 つ以上の指定が要る)
nix run .#new-profile -- <名前>                                   # den/profiles/<名前>.nix を作る
```

1. ひな形のコマンドでファイルを作る (既にあれば何もせず失敗する)
2. 「ここに書く」の所に中身を書く (`enable` の option・`mkIf` は書かない。中身をそのまま書く)
3. `git add <作ったファイル>` (flake は git に入っているファイルしか読まない)
4. 機械・ユーザの aspect の `includes` に並べる (例は `den/example.nix`)。組に入れるなら `den/profiles/` のファイルに足す
5. 検査: `nix flake check` (形 `den-shape`・届き方 `den-reach`・検査の試験 `den-selftest`・届き方の一覧 `den-reach-up-to-date`・機能 1 つだけの機械・home `feature-alone-*` など)。メモリの少ない機械では `bash tests/run-checks.sh` (検査を 1 つずつ別のプロセスで走らせる。`nix flake check` は全部を 1 つのプロセスで評価し、約 18GB 使う)。
   使う側の見本は `bash tests/den-consumer/check.sh`
6. 届き方の一覧 (土台だけの機械・home との差。版は載せない) が古いと言われたら `nix run .#gen-den-reach` で作り直し、差分 (`docs/den-reach.md`) を読む。意図しない機能の増減が無いかを見る

仕組み (`strata.core`) の口を使う機能は、組を通して core を得る。**組を使わず機能だけを並べるとき**は、機械・ユーザの aspect に `strata.core` も並べる。
同じ aspect が複数の道から並んでも (機械の aspect と組の両方など)、den が 1 つにまとめる (二重に宣言されない。手元で確かめた 2026-12-18)。

使う側 (別の flake) は `inputs.strata.lib.denTools { … }` で同じ検査とひな形を自分の `den/` に持てる。自分の den の評価に追加の引数 (例: `username`) を渡しているなら、`extraFileArgs = [ "username" ];` で機能のファイルが受け取ってよい名前に足す。使い方は `den-tools/default.nix` の冒頭と `tests/den-consumer/*/modules/checks.nix`。

使う側の私的な機能は、公開の機能を土台にした上乗せにできる: 機能のファイルの引数に `strata` を受け、`<自分の namespace>.<名前> = { includes = [ strata.<名前> ]; nixos = { … 自分だけの分 … }; };` と書く (機械・ユーザは自分の機能を並べるだけで、土台も入る)。上乗せは NixOS・home-manager の option の合成で足し、公開の機能の値を打ち消す `lib.mkForce` は要る所だけにする。den の評価にあるほかの namespace は、形の検査が引数として認める。
ひな形は `nix run strata#new-feature -- <名前> --home --ns <自分の namespace> --root <den/ のある所>` でも作れる。
使う側の flake の最小の形は `templates/` (home・host) と `tests/den-consumer/`。`inputs.strata.denModules.default` を足すだけで、namespace の取り込み・移行用の既定・単独の home の既定・`nix run .#switch` が入る。

## den の文書 (v0.20.0。書く前に読む)

tag v0.20.0 の clone (`git clone --branch v0.20.0 https://github.com/denful/den`) の `docs/src/content/docs/` 以下。Web は https://den.denful.dev/ (動く版なので、clone を正とする)。

- `explanation/where-config-lands.mdx`: どの class の中身がどこへ届くか (最初に読む)
- `explanation/structural-introspection.mdx`: `hasAspect`・`aspects`・`meta.handleWith` (読める場所と、`includes` に使えない場所)
- `reference/aspects.mdx`: aspect の鍵・予約語・`includes`・`excludes`・`meta`
- `reference/diag.mdx`・`guides/debug.md`: 木のたどり方・REPL での調べ方
- `tutorials/ci.mdx`: den 自身の試験 (`denTest`・nix-unit。den を上げるときの挙動の変化を見る道具で、この repo の検査には使っていない)

## 黙って通る落とし穴 (出どころつき)

| 落とし穴 | 出どころ・検査 |
|---|---|
| 機械の aspect (とその includes) に書いた `homeManager` の分は、警告なしに捨てられる | where-config-lands.mdx の「The rule」。検査: den-reach |
| 機械の flake に `den.migrations.user-host-content.acknowledged = true` を立てないと、ユーザの aspect の OS の分が移行用の既定で機械へ届き、機械の生成物が変わる (2027-01-01 まで) | where-config-lands.mdx の caution (#694)。手元で確かめた (2026-12-18)。`denModules.base` が `mkDefault` で立てる。検査: den-reach (`host-migration-ack`。機械を宣言する flake だけ。鍵が den に無いと `migration-key-missing` で落とす) |
| 単独の home (`den.homes`) は、`user@host` で host が `den.hosts` にあると既定で `osConfig` を受け取る。今の形に揃えるには `instantiate` を差し替える | den のソース (`nix/lib/entities/home.nix`) と手元で確かめた (2026-12-18)。`denModules.base` の `den.schema.home` が差し替える |
| **module の深さ (`imports` の入れ子) が `home.packages` の並び (PATH の順) を決める**。den が並べた module は、深いものが先に並ぶ (`nix eval` で確かめた 2026-12-18)。機能を `homeManager.imports = [ ./x ]` と包むと 1 段深くなり、並びが変わって drvPath が変わる。`includes` の順も並びに効く | 手元で確かめた (2026-12-18)。分けた module は `homeManager = import ./_x/home;` と値で渡す。例の機械・home の drvPath を基準と比べる |
| 機械の `den.hosts.<system>.<機械>.users.<名前>` は、この作法 (OS の分は機械が選ぶ・home は単独の home-manager で別に当てる) では要らない。書いても生成物は変わらない。アカウントは機械の aspect の `strata.users` が正本 (二重に書かない) | 手元で確かめた (2026-12-18。例の機械の drvPath が `users` の有無で同じ) |
| 同じ動的なキー (`a.${n}`) を 1 つの attrset に 2 回書くと、その値を読んだときに評価が落ちる | Nix の仕様 (nix 2.34.9 で確かめた。評価の遅延のため、使うまで落ちない) |
| flake は git に入っている (`git add` した) ファイルしか読まない。import-tree も同じ。作っただけのファイルは無いのと同じ | 手元で確かめた (未追跡の機能は `denful` に出ない) |
| `den.aspects.<機械>.<ユーザ名>` (機械の子で、ユーザ名と同じ名前) は全ユーザに届く | where-config-lands.mdx の caution |
| `hasAspect` を `includes` の決定に使うと無限再帰になる | structural-introspection.mdx の caution |
| aspect を関数にすると、中身を検査できない (形・届き方の検査は静的にたどる) | den-tools/reach.nix の説明。関数の `includes` は数だけ数える |
| `i18n.inputMethod` のように、自分が定義する値の条件にその値自身を読むと無限再帰になる (`mkIf (config.i18n.inputMethod.type == …)` で `i18n.inputMethod` を定義するなど)。値は `mkDefault` で置き、別の値 (dconf など) だけを条件にする | 手元で確かめた (`den/features/gnome.nix`) |
| den の移行用の機能 (`user-aspects` など) が 2027-01-01 に変わる。版を上げる前に文書の変更点を読む | where-config-lands.mdx |

## 検査できないこと (検査に頼らず、書くときに守る)

- `let` で別名を付けた名前での分岐・文字列を組み立てた `specialArgs`・`/* */` のコメントの中の語 (den-shape は行ごとの文字列の検査)
- 機械ごとの値を機能に書いてしまうこと (値の意味は見られない)
- OS の分と home の分の両方を持つ機能 (fonts など) を機械が選んだとき、ユーザが選び忘れること (機械側の home の分は捨てられるのが正しい。落ちるのは約束 `strata.host.requires` に載ったものだけ)
- 機械の `includes` の中の関数 (parametric) の中身 (数だけ数える)
- 機械とユーザが同じ機能を選ぶ食い違い (約束の検査 `strata.host.requires` が適用の時点で知らせる)
- 文字列 (スクリプト・メッセージ) の中の言い方を変えると生成物が変わる。コメントだけの直しなら変わらない
