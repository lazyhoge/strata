# 機能 vscode (aspect strata.vscode): エディタ VS Code の設定と拡張。home の分はユーザの aspect が選ぶ。
# Linux の画面のアプリ (strata.desktop-apps) も includes で持つ。darwin (macOS) の home は、これだけを選べる。
# 本体を Homebrew の cask など home-manager の外で入れるなら、home の側で `strata.vscode.externalCode` に code コマンドの場所を書く。
# `programs.vscode.package = null;` では、home-manager が拡張の一覧 (extensions.json) を作り直さないので、Nix で置いた拡張を VS Code が読まない
# (拡張の symlink は置かれるが一覧に載らず、VS Code が「どの profile にも無い拡張」として消す)。assertion で止める。
{
  strata.vscode = {
    homeManager =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.strata.vscode;
      in
      {
        options.strata.vscode.externalCode = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code";
          description = ''
            home-manager の外 (Homebrew の cask など) で入れた VS Code 本体の `code` コマンドの絶対パス。
            値があると、本体は入れず、この `code` を呼ぶだけの薄い包みを `programs.vscode.package` に渡す。
            home-manager はこの `code` を使って拡張の一覧 (extensions.json) を作り直すので、Nix で置いた拡張が VS Code に読まれる。
          '';
        };

        config = {
          assertions = [
            {
              assertion = config.programs.vscode.package != null;
              message = "strata.vscode: programs.vscode.package = null では、Nix で置いた拡張を VS Code が読まない (home-manager が extensions.json を作り直さない)。本体を home-manager の外で入れるなら strata.vscode.externalCode に code コマンドの場所を書く";
            }
          ];

          # エディタ (VS Code)
          programs.vscode = {
            enable = true;
            # VS Code 本体に入っている Copilot の実行部品 (copilot-sdk の runtime.node) は、OS の OpenSSL 3 を名前
            # (libssl.so.3・libcrypto.so.3) で探す。NixOS には標準の置き場所が無いので見つからず、Copilot が
            # 「OpenSSL 3 が要る」と言って動かない。nix-ld も効かない (読む側が Nix の loader で動くので、nix-ld を通らない)。
            # VS Code の中の実行ファイルとライブラリの探す場所 (RUNPATH) に、OpenSSL を足す。Linux のときだけ効く (darwin は素の pkgs.vscode)。
            # 外す条件: nixpkgs の vscode が runtime.node に libssl を足すようになったら外す (master には入っている。
            # 26.05 には 2026-12-19 の時点でまだ無い)。検査 vscode-copilot-openssl は、外した後もそのまま通る。
            package = lib.mkDefault (
              if cfg.externalCode != null then
                pkgs.writeShellScriptBin "code" ''exec ${lib.escapeShellArg cfg.externalCode} "$@"''
              else if pkgs.stdenv.hostPlatform.isLinux then
                pkgs.vscode.overrideAttrs (old: {
                  appendRunpaths = (old.appendRunpaths or [ ]) ++ [ "${lib.getLib pkgs.openssl}/lib" ];
                })
              else
                pkgs.vscode
            );
            profiles.default = {
              extensions = with pkgs.vscode-extensions; [
                bbenoist.nix
                ms-vscode-remote.remote-ssh
                mhutchie.git-graph
                streetsidesoftware.code-spell-checker
                mkhl.direnv
              ];
              userSettings = {
                editor.minimap.enabled = false;
                editor.renderControlCharacters = true;
                editor.suggestSelection = "first";
                breadcrumbs.enabled = true;
                files.insertFinalNewline = true;
                editor.fontLigatures = true;
                editor.fontSize = 14;
                editor.renderLineHighlight = "all";
                editor.cursorBlinking = "smooth";
                editor.cursorSmoothCaretAnimation = "on";
                editor.cursorStyle = "block";
                files.autoGuessEncoding = true;
                window.zoomLevel = 0;
                editor.bracketPairColorization.enabled = true;
              };
              keybindings = [
                {
                  key = "ctrl+n";
                  command = "-workbench.action.files.newUntitledFile";
                }
                {
                  key = "cmd+n";
                  command = "explorer.newFile";
                }
              ];
            };
          };
        };
      };
  };
}
