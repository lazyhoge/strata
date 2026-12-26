{
  description = "strata: den の機能 (aspect) の集まり。NixOS・home-manager の機能と組を、den の namespace strata として出す (Secure Boot を有効のまま shim と MOK で lanzaboote を起動する機能を含む)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # den (機能を aspect として束ね、機械と home に付ける枠組み)。動く tag (latest・main) は追わず、リリースの tag を書く
    den.url = "github:denful/den/v0.20.0";
    # den/ の module を「置けば読まれる」にする (den の文書は github:denful/import-tree、den の template は github:vic/import-tree と書く。同じ repo)
    import-tree.url = "github:denful/import-tree";
  };

  outputs =
    inputs:
    let
      system = "x86_64-linux";
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      homeLib = inputs.nixpkgs.lib;

      # 使う側と共通の糊 (den-module.nix)。使う側は denModules.default を足す
      denModules = import ./den-module.nix inputs;

      # den の評価。flake-parts は入れず、evalModules で評価して、要る出力だけを下で並べる。
      # den/ の module は import-tree が読む (置けば読まれる)。extra は評価に足す module
      evalDen =
        extra:
        (inputs.nixpkgs.lib.evalModules {
          modules = [
            inputs.den.flakeModule
            denModules.base
            (inputs.import-tree ./den)
          ]
          ++ extra;
          specialArgs = { inherit inputs; };
        }).config;

      # 出力に出す評価 (例の機械と home。den/example.nix)
      denEval = evalDen [ ];
      # 試験用の機械・home を足した評価 (tests/den-cases.nix。出力と届き方の一覧には混ぜない)
      denTest = evalDen [ ./tests/den-cases.nix ];

      exNixos = denEval.flake.nixosConfigurations;
      exHomes = denEval.flake.homeConfigurations;
      nixosT = denTest.flake.nixosConfigurations;
      homesT = denTest.flake.homeConfigurations;

      drvOf = x: builtins.unsafeDiscardStringContext x.drvPath;
      hostContract = import ./den/_core/contract.nix;
      evalCheck =
        name: value:
        pkgs.runCommand name { } ''
          echo ${homeLib.escapeShellArg (builtins.toJSON value)} > $out
        '';
      failedNames = expect: homeLib.attrNames (homeLib.filterAttrs (_: ok: !ok) expect);
      packageNames = ps: map (p: p.name or (p.pname or "?")) ps;

      # 機能の名前の一覧。den/features/<名前>.nix から作る (手で二重に持たない)
      featureNames = homeLib.pipe (builtins.readDir ./den/features) [
        (homeLib.filterAttrs (n: t: t == "regular" && homeLib.hasSuffix ".nix" n))
        homeLib.attrNames
        (map (homeLib.removeSuffix ".nix"))
      ];
      nixosFeatures = homeLib.filter (n: denTest.den.ful.strata.${n} ? nixos) featureNames;
      homeFeatures = homeLib.filter (n: denTest.den.ful.strata.${n} ? homeManager) featureNames;

      # 機能を 1 つだけ並べた機械・home が、機能ごとに評価できる (仕組みと機能 1 つだけ。評価だけ)。
      # 機能ごとに別の検査にする。1 つの検査にまとめると、全部の機械・home を 1 つのプロセスで評価することになり、
      # メモリが足りなくなる (まとめた形では nix flake check が約 18GB 使い、16GB の CI の実行機が落ちた)
      featureAloneChecks = homeLib.listToAttrs (
        map (
          n:
          homeLib.nameValuePair "feature-alone-nixos-${n}" (
            evalCheck "feature-alone-nixos-${n}" (drvOf nixosT."t-feature-${n}".config.system.build.toplevel)
          )
        ) nixosFeatures
        ++ map (
          n:
          homeLib.nameValuePair "feature-alone-home-${n}" (
            evalCheck "feature-alone-home-${n}" (drvOf homesT."alice@home-feature-${n}".activationPackage)
          )
        ) homeFeatures
      );

      # 機能のパッケージ (名前の先頭)。選んでいない機能のものが home.packages に入っていないことを見る。
      featurePackagePrefixes = [
        "hyprland-"
        "vivaldi-"
        "wezterm-"
        "vscode-"
      ];
      hasFeaturePackage =
        names: homeLib.filter (n: homeLib.any (pre: homeLib.hasPrefix pre n) featurePackagePrefixes) names;

      # 組ごとの検査 (評価だけ)。組を足すときは、下の表に行を足す。
      #   nixos: { host = tests/den-cases.nix の機械; expect = 設定 c から { 項目の説明 = 真偽; } }
      #   home : { home = tests/den-cases.nix の home; expect = home h から { 項目の説明 = 真偽; } }
      stampFeatures = c: (builtins.fromJSON c.environment.etc."strata/host.json".text).features;
      hasPkg = c: name: homeLib.any (p: homeLib.getName p == name) c.environment.systemPackages;
      hasIbusMozc =
        c: homeLib.any (e: homeLib.hasInfix "mozc" (e.name or "")) c.i18n.inputMethod.ibus.engines;
      nixosProfiles = {
        minimal = {
          host = "t-minimal";
          expect = c: {
            "GDM が無効" = !c.services.displayManager.gdm.enable;
            "GNOME が無効" = !c.services.desktopManager.gnome.enable;
            "NetworkManager が無効" = !c.networking.networkmanager.enable;
            "PipeWire が無効" = !c.services.pipewire.enable;
            "zsh が無効" = !c.programs.zsh.enable;
            "ロケールが ja_JP でない" = c.i18n.defaultLocale != "ja_JP.UTF-8";
            "git がある" = c.programs.git.enable && hasPkg c "git";
            "vim がある" = c.programs.vim.enable && hasPkg c "vim";
            "印の features が空" = stampFeatures c == [ ];
          };
        };
        desktop-gnome = {
          host = "t-desktop-gnome";
          expect = c: {
            "GDM が有効" = c.services.displayManager.gdm.enable;
            "GNOME が有効" = c.services.desktopManager.gnome.enable;
            "NetworkManager が有効" = c.networking.networkmanager.enable;
            "PipeWire が有効" = c.services.pipewire.enable;
            "Firefox が有効" = c.programs.firefox.enable;
            "ibus のエンジンに mozc" = hasIbusMozc c;
            "ロケールが ja_JP" = c.i18n.defaultLocale == "ja_JP.UTF-8";
            "既定のセッションが gnome" = c.services.displayManager.defaultSession == "gnome";
            "git がある" = c.programs.git.enable && hasPkg c "git";
            "Hyprland の項目が無い (印の features が空)" = stampFeatures c == [ ];
          };
        };
        desktop-gnome-hyprland = {
          host = "t-desktop-gnome-hyprland";
          expect = c: {
            "印の features が hyprland だけ" = stampFeatures c == [ "hyprland" ];
            "既定のセッションは gnome のまま" = c.services.displayManager.defaultSession == "gnome";
          };
        };
        # den の excludes で、組 desktop-gnome から firefox だけを外せる
        desktop-gnome-without-firefox = {
          host = "t-no-firefox";
          expect = c: {
            "Firefox が無い" = !c.programs.firefox.enable;
            "GNOME は有効のまま" = c.services.desktopManager.gnome.enable;
            "NetworkManager は有効のまま" = c.networking.networkmanager.enable;
          };
        };
      };
      homeProfiles = {
        cli = {
          home = "alice@home-cli";
          expect =
            h:
            let
              names = packageNames h.config.home.packages;
              guiPrefixes = featurePackagePrefixes ++ [
                "kitty-"
                "waybar-"
                "rofi-"
                "mako-"
              ];
            in
            {
              "GUI の部品のパッケージが無い" =
                !(homeLib.any (n: homeLib.any (pre: homeLib.hasPrefix pre n) guiPrefixes) names);
              "strata.host.requires が空" = h.config.strata.host.requires == [ ];
            };
        };
        desktop-hyprland = {
          home = "alice@home-desktop-hyprland";
          expect = h: {
            "Hyprland のパッケージがある" = homeLib.any (n: homeLib.hasPrefix "hyprland-" n) (
              packageNames h.config.home.packages
            );
            "strata.host.requires が hyprland だけ" = h.config.strata.host.requires == [ "hyprland" ];
            "端末の既定が kitty" = h.config.home.sessionVariables.TERMINAL == "kitty";
            "Hyprland の設定は Lua で、hyprspace が hl.plugin.load で読まれる" =
              h.config.wayland.windowManager.hyprland.configType == "lua"
              && homeLib.hasInfix "/lib/libhyprspace.so\")\n" h.config.wayland.windowManager.hyprland.extraConfig;
          };
        };
        # 値の口 (カーソルの大きさ・waybar の CSS) が生成物に出ること。上に重ねる書き方 (extraConfig の順・waybar のモジュールの位置・rofi の端末の上書き) が効くこと
        hyprland-tuned = {
          home = "alice@home-hyprland-tuned";
          expect =
            h:
            let
              hc = h.config;
              conf = hc.wayland.windowManager.hyprland.extraConfig;
            in
            {
              "カーソルの大きさが env・hyprctl・pointerCursor・dconf に出る" =
                homeLib.hasInfix "hl.env(\"XCURSOR_SIZE\", \"48\")\n" conf
                && homeLib.hasInfix "hl.env(\"HYPRCURSOR_SIZE\", \"48\")\n" conf
                && homeLib.hasInfix "exec_once(\"hyprctl setcursor Nordzy-cursors 48\")\n" conf
                && hc.home.pointerCursor.size == 48
                && hc.dconf.settings."org/gnome/desktop/interface".cursor-size == 48;
              "waybar の CSS の末尾に足される" =
                homeLib.hasSuffix "#custom-tuned { color: red; }\n" hc.programs.waybar.style;
              "waybar のモジュールが network と powermenu の間に入る" =
                hc.programs.waybar.settings.mainBar.modules-right == [
                  "pulseaudio"
                  "memory"
                  "cpu"
                  "temperature"
                  "network"
                  "custom/tuned"
                  "custom/powermenu"
                  "tray"
                ];
              "既定の順の塊は既定の monitor の後・monitors.lua を読む前に入る" =
                homeLib.hasInfix "position = \"auto\", scale = 1 })\n\n-- tuned-monitor\n-- nwg-displays" conf;
              "mkAfter の塊は末尾に入る" = homeLib.hasSuffix "hl.dsp.window.resize(), { mouse = true })\n\n-- tuned-after" conf;
              "rofi の端末を上書きできる" = hc.programs.rofi.terminal == "tuned-terminal";
            };
        };
      };
      profileChecks =
        homeLib.mapAttrs' (
          name: p:
          let
            c = nixosT.${p.host}.config;
            failed = failedNames (p.expect c);
          in
          homeLib.nameValuePair "profile-nixos-${name}" (
            if failed == [ ] then
              evalCheck "profile-nixos-${name}" (drvOf c.system.build.toplevel)
            else
              throw "NixOS の組 ${name} の検査が落ちた: ${homeLib.concatStringsSep ", " failed}"
          )
        ) nixosProfiles
        // homeLib.mapAttrs' (
          name: p:
          let
            h = homesT.${p.home};
            failed = failedNames (p.expect h);
          in
          homeLib.nameValuePair "profile-home-${name}" (
            if failed == [ ] then
              evalCheck "profile-home-${name}" (drvOf h.activationPackage)
            else
              throw "home の組 ${name} の検査が落ちた: ${homeLib.concatStringsSep ", " failed}"
          )
        ) homeProfiles;

      # 土台だけの機械・home のパッケージ名 (届き方の一覧 docs/den-reach.md から、この分を除く)。使う側にも出す (lib.denBasePackages)
      denBasePackages =
        let
          names =
            ps:
            homeLib.unique (
              homeLib.sort homeLib.lessThan (map homeLib.getName (homeLib.filter homeLib.isDerivation ps))
            );
        in
        {
          nixos = names nixosT.t-core-only.config.environment.systemPackages;
          # NixOS の機械に載せる home を見せる (genericLinux は strata-setup-host が増える)
          home =
            names
              (homesT."alice@home-core-only".extendModules {
                modules = [ { strata.hostOs = homeLib.mkForce "nixos"; } ];
              }).config.home.packages;
        };

      # 生成した Hyprland の設定を --verify-config にかける検査 (tests/hyprland-verify-config.nix)
      hyprlandVerify = import ./tests/hyprland-verify-config.nix { inherit pkgs; };

      # den の作法の道具 (形の検査・届き方の検査・ひな形。den-tools/)。strata 自身も、使う側と同じものを使う
      denTools = import ./den-tools inputs {
        inherit pkgs;
        den = denEval.den;
        namespace = "strata";
        root = ./den;
        allow = import ./den/_shape-allow.nix;
        nixos = inputs.self.nixosConfigurations;
        homes = inputs.self.homeConfigurations;
        reachDoc = ./docs/den-reach.md;
        basePackages = denBasePackages;
      };
    in
    {
      lib = {
        # 外の中身が、自分のログイン画面の項目を作る関数 (den/_core/session-entry.nix)
        mkSessionEntry = import ./den/_core/session-entry.nix;
        # den の作法を守らせる道具 (形の検査・届き方の検査・ひな形)。使う側も自分の den/ に使える (den-tools/default.nix)
        denTools = import ./den-tools inputs;
        inherit denBasePackages;
        # 生成した Hyprland の設定 (Lua) を、その世代の Hyprland の --verify-config にかける検査 (tests/hyprland-verify-config.nix)。
        # 使う側も自分の home に使える: (inputs.strata.lib.hyprlandVerifyConfig { inherit pkgs; }).verify "名前" 評価した home
        hyprlandVerifyConfig = import ./tests/hyprland-verify-config.nix;
        # VM の試験に差し込む Python (キーを実際に送って bind・windowrule・Hyprspace を見る。使う側の VM の試験も使える)
        hyprlandBindsTestScript = builtins.readFile ./tests/hyprland-binds.py;
      };

      # 使う側の flake が、den の評価に足す module (den-module.nix)。default は 1 行で足りる形 (README の「使い方」)
      inherit denModules;

      templates = {
        home = {
          path = ./templates/home;
          description = "ユーザの flake (home-manager だけ。Ubuntu などでも NixOS でも同じ。名前と追加の中身だけを持つ)";
        };
        host = {
          path = ./templates/host;
          description = "機械の flake (NixOS。ホスト名・hardware・ユーザ・選ぶ中身を持つ)";
        };
        default = inputs.self.templates.home;
      };

      # 見本の機械・home (den/example.nix。評価の試験と見本のための仮の値)
      inherit (denEval.flake) nixosConfigurations homeConfigurations;

      # den の namespace strata (機能・組・仕組みの aspect)。使う側は denModules.default で取り込む
      inherit (denEval.flake) denful;

      apps = denEval.flake.apps // {
        ${system} = denEval.flake.apps.${system} // {
          # den の作法のひな形・届き方の一覧の作り直し (den-tools/)
          inherit (denTools.apps) new-feature new-profile gen-den-reach;
          # ログインした Hyprland のセッションを項目ごとに判定する (tests/session/verify.sh)。実機でも、ログインした後に
          # nix run github:lazyhoge/strata#verify-session で打てる。2つの VM の試験も、この入口を通す
          verify-session = {
            type = "app";
            program = pkgs.lib.getExe (
              pkgs.writeShellApplication {
                name = "strata-verify-session";
                runtimeInputs = with pkgs; [
                  wtype
                  zenity
                  jq
                ];
                text = ''exec bash ${./tests/session/verify.sh} "$@"'';
              }
            );
          };
          # Ubuntu の VM で README の手順をなぞる試験 (手元で打つ。CI には入れない。tests/ubuntu-vm/run.sh)
          test-ubuntu-vm = {
            type = "app";
            program = pkgs.lib.getExe (
              pkgs.writeShellApplication {
                name = "strata-test-ubuntu-vm";
                runtimeInputs = with pkgs; [
                  qemu_kvm
                  cloud-utils
                  cdrkit
                  openssh
                  imagemagick
                  socat
                  curl
                  git
                  gnutar
                  coreutils
                  findutils
                  gnugrep
                  gnused
                  procps
                ];
                text = ''exec bash ${./tests/ubuntu-vm/run.sh} "$@"'';
              }
            );
          };
        };
      };

      # VM の試験 (重いので nix flake check では走らせない。打ち方は README の「試験」)
      packages.${system} = {
        test-nixos-session = import ./tests/nixos-session.nix { inherit inputs pkgs denTest; };
        test-nixos-minimal = import ./tests/nixos-minimal.nix { inherit inputs pkgs denTest; };
      };

      checks.${system} =
        profileChecks
        // featureAloneChecks
        // denTools.checks
        // {
          # 形の検査・届き方の検査・ひな形の試験 (わざと外した例が検知されること)
          den-selftest =
            if denTools.selftest.problems == [ ] then
              pkgs.runCommand "den-selftest" { } ''
                echo ${homeLib.escapeShellArg (builtins.toJSON denTools.selftest.summary)} > $out
              ''
            else
              throw "den の検査そのものの試験が落ちた:\n${homeLib.concatStringsSep "\n" denTools.selftest.problems}";
        }
        // {
          # 生成した Hyprland の設定 (Lua) が、その世代の Hyprland の --verify-config を通る (読めない設定のまま適用されるのを防ぐ。
          # 理由と、プラグインの扱い・サンドボックスでの走らせ方は tests/hyprland-verify-config.nix)。
          # 組 desktop-hyprland・値の口と上に重ねる書き方を入れた home (hyprland-tuned) の 2 つ
          hyprland-config-desktop-hyprland = hyprlandVerify.verify "desktop-hyprland" homesT."alice@home-desktop-hyprland";
          hyprland-config-tuned = hyprlandVerify.verify "tuned" homesT."alice@home-hyprland-tuned";
          # 検査そのものの試験 (壊した設定を落とす・正しい設定は通す)
          hyprland-config-selftest = hyprlandVerify.selftest homesT."alice@home-desktop-hyprland".config.wayland.windowManager.hyprland.finalPackage;
        }
        // {
          # VS Code 本体に入っている Copilot の実行部品 (copilot-sdk の runtime.node) が、OpenSSL 3 を見つけられる。
          # 見つけられないと、Copilot が「OpenSSL 3 が要る」と言って動かない (den/features/desktop-apps.nix の手当て)。
          # VS Code をビルドして、中身を見る (評価だけでは分からない)。nixpkgs が自分で libssl を足すようになっても通る。
          # runtime.node が無いときも落とす (置き場所か作りが変わったので、手当てを見直す合図)。
          vscode-copilot-openssl =
            let
              vscode = homesT."alice@vm-session".config.programs.vscode.package;
            in
            pkgs.runCommand "vscode-copilot-openssl" { nativeBuildInputs = [ pkgs.patchelf ]; } ''
              found=0
              while IFS= read -r f; do
                found=1
                if patchelf --print-needed "$f" | grep -q '^libssl\.so\.3$\|/libssl\.so\.3$'; then
                  echo "合: $f (libssl.so.3 を直接読む)"
                  continue
                fi
                ok=0
                IFS=: read -r -a dirs <<< "$(patchelf --print-rpath "$f")"
                for d in "''${dirs[@]}"; do
                  if [ -e "$d/libssl.so.3" ] && [ -e "$d/libcrypto.so.3" ]; then ok=1; fi
                done
                if [ "$ok" != 1 ]; then
                  echo "否: $f の探す場所に libssl.so.3・libcrypto.so.3 が無い ($(patchelf --print-rpath "$f"))" >&2
                  exit 1
                fi
                echo "合: $f (探す場所に OpenSSL 3 がある)"
              done < <(find ${vscode}/lib/vscode/resources/app/node_modules -path '*copilot-sdk*' -name runtime.node)
              if [ "$found" != 1 ]; then
                echo "否: copilot-sdk の runtime.node が ${vscode} に無い。置き場所か作りが変わった。手当てを見直す" >&2
                exit 1
              fi
              touch $out
            '';

          # 例の機械・home (den/example.nix) の評価だけを確かめる (ビルドはしない)。
          # drvPath の文字列から依存の記録を外し、評価した結果だけを強制する。
          eval-host =
            let
              drvPath = builtins.unsafeDiscardStringContext exNixos.example-host-den.config.system.build.toplevel.drvPath;
            in
            pkgs.runCommand "eval-host" { } ''
              echo ${drvPath} > $out
            '';

          eval-host-bare =
            let
              drvPath = builtins.unsafeDiscardStringContext exNixos.example-host-den-bare.config.system.build.toplevel.drvPath;
            in
            pkgs.runCommand "eval-host-bare" { } ''
              echo ${drvPath} > $out
            '';

          eval-home-nixos =
            let
              drvPath =
                builtins.unsafeDiscardStringContext
                  exHomes."example-user@example-host-den".activationPackage.drvPath;
            in
            pkgs.runCommand "eval-home-nixos" { } ''
              echo ${drvPath} > $out
            '';

          eval-home-generic-linux =
            let
              drvPath =
                builtins.unsafeDiscardStringContext
                  exHomes."example-user@example-ubuntu".activationPackage.drvPath;
            in
            pkgs.runCommand "eval-home-generic-linux" { } ''
              echo ${drvPath} > $out
            '';

          # macOS (aarch64-darwin) の home (den/example.nix の example-mac-user@example-mac) が評価できる (Linux の drvPath まで。ビルドはしない)。
          # darwin では Linux だけの部品 (systemd の D-Bus の読み直し・gcr の SSH_AUTH_SOCK) が入らず、home の場所が /Users になり、VS Code 本体を home-manager が入れない (外の code を呼ぶ包みを渡し、拡張の一覧を作り直させる)。WezTerm のフォントは home に入る
          eval-home-darwin =
            let
              h = exHomes."example-mac-user@example-mac";
              c = h.config;
              failed = failedNames {
                "strata.hostOs が darwin" = c.strata.hostOs == "darwin";
                "home の場所が /Users" = c.home.homeDirectory == "/Users/example-mac-user";
                "D-Bus の読み直しの手順が無い" = !(c.home.activation ? strataReloadUserDbus);
                "VS Code の拡張の一覧を作り直す仕組みがある" = homeLib.any (
                  n: homeLib.hasSuffix ".vscode/extensions/.extensions-immutable.json" n
                ) (homeLib.attrNames c.home.file);
                "VS Code 本体 (nixpkgs の vscode) は入れない" =
                  !(homeLib.any (p: homeLib.getName p == "vscode") c.home.packages);
                "WezTerm のフォント (UDEV Gothic NF) が home にある" = homeLib.any (
                  p: homeLib.getName p == "udev-gothic-nf"
                ) c.home.packages;
                "zsh に gcr の SSH_AUTH_SOCK の受付が無い" = !(homeLib.hasInfix "gcr" c.programs.zsh.envExtra);
                "strata-setup-host が入らない" = !(homeLib.any (p: homeLib.getName p == "strata-setup-host") c.home.packages);
                "system が darwin" = h.pkgs.stdenv.hostPlatform.isDarwin;
              };
            in
            if failed == [ ] then
              evalCheck "eval-home-darwin" (drvOf h.activationPackage)
            else
              throw "macOS の home の検査が落ちた: ${homeLib.concatStringsSep ", " failed}";

          # OS の分を持つ機能を全部並べた機械と、home の分を持つ機能を全部並べた home が評価できる (機能同士が衝突しない)。
          eval-all-features = evalCheck "eval-all-features" [
            (drvOf nixosT.t-all.config.system.build.toplevel)
            (drvOf homesT."alice@home-all".activationPackage)
          ];

          # 仕組みだけの home に、機能のパッケージが入っていない (選んでいない機能は入らない)。
          feature-none-selected =
            let
              names = packageNames homesT."alice@home-core-only".config.home.packages;
              leaked = hasFeaturePackage names;
            in
            if leaked == [ ] then
              evalCheck "feature-none-selected" names
            else
              throw "機能を選んでいないのに入っているパッケージ: ${homeLib.concatStringsSep ", " leaked}";

          # 機械の users に 2 人 (admin 1 人) を宣言すると、admin だけが wheel に居る。wireshark を選んだ機械なら 2 人とも wireshark に居る。
          eval-users =
            let
              u = nixosT.t-alice.config.users.users;
              has = user: g: homeLib.elem g user.extraGroups;
              ok =
                has u.alice "wheel"
                && !(has u.bob "wheel")
                && has u.alice "networkmanager"
                && has u.bob "networkmanager"
                && has u.alice "wireshark"
                && has u.bob "wireshark"
                && u.alice.isNormalUser
                && u.bob.isNormalUser;
              # wireshark を選んでいない機械では、誰も wireshark に居ない
              off = nixosT.t-desktop-gnome-hyprland.config.users.users;
            in
            if ok && !(has off.alice "wireshark") && !(has off.bob "wireshark") then
              evalCheck "eval-users" (homeLib.attrNames u)
            else
              throw "機械の users から作ったユーザのグループが合わない";

          # CHANGE-ME の残った機械・home は評価が止まる (値を埋めれば通る。ひな形の値の残りを評価の時点で見つける)。
          eval-change-me =
            let
              ok = x: (builtins.tryEval (builtins.unsafeDiscardStringContext x)).success;
              host =
                mod:
                ok (nixosT.t-minimal.extendModules { modules = [ mod ]; }).config.system.build.toplevel.drvPath;
              home =
                mod: ok (homesT."alice@home-cli".extendModules { modules = [ mod ]; }).activationPackage.drvPath;
            in
            if
              host { }
              && home { }
              && !(host { networking.hostName = homeLib.mkForce "CHANGE-ME"; })
              && !(host { strata.users.CHANGE-ME = { }; })
              && !(home { home.username = homeLib.mkForce "CHANGE-ME"; })
              && !(home { programs.git.settings.user.name = homeLib.mkForce "CHANGE-ME"; })
              && !(home { programs.git.settings.user.email = homeLib.mkForce "CHANGE-ME"; })
            then
              evalCheck "eval-change-me" [ ]
            else
              throw "CHANGE-ME が残っていても機械・home の評価が止まらない (または値を埋めても止まる)";

          # ログイン画面の項目 (NixOS の sessionPackages) が strata-hyprland を提供し、版を持たない。既定のセッションは gnome のまま。
          # 項目の Exec は起動役の絶対パス1つだけ (引用符・空白があると GDM が黙って既定のセッションに落ちる)。
          # 起動役は home の現在の世代の strata-hyprland-session を起動するだけで、中身に store のパスを含まない
          # (含むと、home の更新に OS の側が追従する必要が出る)。core/session-entry.nix
          hyprland-session-entry =
            let
              cfg = exNixos.example-host-den.config;
              pkgsWith = homeLib.filter (
                p: homeLib.elem "strata-hyprland" (p.providedSessions or [ ])
              ) cfg.services.displayManager.sessionPackages;
            in
            if pkgsWith == [ ] then
              throw "example-host-den の displayManager.sessionPackages に strata-hyprland が無い"
            else if cfg.services.displayManager.defaultSession != "gnome" then
              throw "example-host-den の defaultSession が gnome でない (組 desktop-gnome の既定。Hyprland の項目を足しても変わらない)"
            else
              pkgs.runCommand "hyprland-session-entry" { } ''
                f=${homeLib.head pkgsWith}/share/wayland-sessions/strata-hyprland.desktop
                launcher=$(sed -n 's/^Exec=//p' "$f")
                case "$launcher" in
                  /*) ;;
                  *) echo "項目の Exec が絶対パスでない: $launcher" >&2; exit 1 ;;
                esac
                case "$launcher" in
                  *[[:space:]\"\']*) echo "項目の Exec に空白か引用符がある: $launcher" >&2; exit 1 ;;
                esac
                test -x "$launcher"
                if grep -q /nix/store "$launcher"; then
                  echo "起動役が store のパスを含む (版を持つ)" >&2
                  exit 1
                fi
                grep -q 'current-home/home-path/bin/strata-hyprland-session' "$launcher"
                grep -q '^DesktopNames=Hyprland$' "$f"
                # 起動役を偽の HOME で走らせる。(a) 入口が無いとき: 理由と直し方を標準エラーに出し、0 でない値で終わる。(b) 入口が在るとき: それを exec する
                fakehome=$TMPDIR/fakehome
                mkdir -p "$fakehome"
                if HOME="$fakehome" "$launcher" 2> entry.err; then
                  echo "入口が無いのに起動役が 0 で終わった" >&2; exit 1
                fi
                grep -q 'strata: このユーザの home に Hyprland (strata) の入口が無い' entry.err
                grep -q "$fakehome/.local/state/home-manager/gcroots/current-home/home-path/bin/strata-hyprland-session" entry.err
                grep -q 'nix run .#switch' entry.err
                bindir=$fakehome/.local/state/home-manager/gcroots/current-home/home-path/bin
                mkdir -p "$bindir"
                printf '#!%s\necho entry-ran "$@"\n' ${pkgs.runtimeShell} > "$bindir/strata-hyprland-session"
                # 実行権が無い入口は、無いのと同じ扱い
                if HOME="$fakehome" "$launcher" 2>/dev/null; then echo "実行権の無い入口で 0 になった" >&2; exit 1; fi
                chmod +x "$bindir/strata-hyprland-session"
                test "$(HOME="$fakehome" "$launcher")" = "entry-ran"
                cp "$f" $out
              '';

          # strata-setup-host (NixOS 以外の OS の側の用意) を、置き先を一時ディレクトリに差し替えて走らせる。
          # 項目と印ができ、2回走らせても結果が同じ。
          setup-host =
            pkgs.runCommand "setup-host"
              {
                nativeBuildInputs = [ pkgs.jq ];
                script = homeLib.getExe exHomes."example-user@example-ubuntu".config.strata.setupHost;
              }
              ''
                export STRATA_SETUP_UNPRIVILEGED=1
                export STRATA_SESSIONS_DIR=$TMPDIR/usr-local/share/wayland-sessions
                export STRATA_LIBEXEC_DIR=$TMPDIR/usr-local/libexec
                export STRATA_HOST_STAMP=$TMPDIR/etc/strata/host.json
                "$script"
                entry=$STRATA_SESSIONS_DIR/strata-hyprland.desktop
                launcher=$STRATA_LIBEXEC_DIR/strata-hyprland-launch
                test -f "$entry"
                test -x "$launcher"
                grep -q '^DesktopNames=Hyprland$' "$entry"
                # 項目の Exec は、置いた起動役の絶対パスそのもの (引用符・空白なし)
                test "$(sed -n 's/^Exec=//p' "$entry")" = "$launcher"
                if grep -q /nix/store "$entry" "$launcher"; then echo "項目か起動役が store のパスを含む" >&2; exit 1; fi
                test "$(jq -r '.contract' "$STRATA_HOST_STAMP")" = 2
                # NixOS 以外は OS の nixpkgs が無いので、印に nixpkgs を載せない
                test "$(jq -r 'has("nixpkgs")' "$STRATA_HOST_STAMP")" = false
                test "$(jq -r '.features | join(",")' "$STRATA_HOST_STAMP")" = hyprland
                sha256sum "$entry" "$launcher" "$STRATA_HOST_STAMP" > first.sum
                "$script"
                sha256sum "$entry" "$launcher" "$STRATA_HOST_STAMP" > second.sum
                diff first.sum second.sum
                # root でないときは、root の確認で止まる
                if env -u STRATA_SETUP_UNPRIVILEGED "$script" 2> err.log; then
                  echo "root でないのに通った" >&2; exit 1
                fi
                grep -q sudo err.log
                touch $out
              '';

          # NixOS の構成が置く印 (environment.etc."strata/host.json") に、有効な機能 (hyprland) が入っている。
          # Hyprland を選んでいない構成 (組 desktop-gnome だけ) では入っていない。
          nixos-host-stamp =
            let
              features = host: (builtins.fromJSON host.config.environment.etc."strata/host.json".text);
              on = features nixosT.t-alice;
              off = features nixosT.t-desktop-gnome;
              nixosConfig = nixosT.t-alice.config;
            in
            if
              on.contract == hostContract.version
              && hostContract.version == 2
              # 版 2: OS の nixpkgs の版が載る (release は lib.trivial.release と同じ)
              && on.nixpkgs.release == nixosConfig.system.nixos.release
              && on.nixpkgs.release == homeLib.trivial.release
              && on.nixpkgs.version == nixosConfig.system.nixos.version
              && homeLib.elem "hyprland" on.features
              && !(homeLib.elem "hyprland" off.features)
            then
              evalCheck "nixos-host-stamp" [
                on
                off
              ]
            else
              throw "NixOS の印 (/etc/strata/host.json) の features が、有効な機能と合わない";

          # 適用の時点の印の検査 (den/_core/home/host-os.nix の activation と同じ mkStampCheck) を、実際に走らせる。
          # 足りる印では何も言わず 0。足りない印・印が無い・contract が違うときは警告を出して 0。strict では非 0。
          host-stamp-check =
            let
              requirements = [ "hyprland" ];
              run =
                strict:
                hostContract.mkStampCheck {
                  inherit pkgs strict requirements;
                  fix = "直し方 $f";
                  release = pkgs.lib.trivial.release;
                };
              enough = pkgs.writeText "enough.json" (hostContract.stampText [ "hyprland" ]);
              lacking = pkgs.writeText "lacking.json" (hostContract.stampText [ ]);
              # 版 1 の印 (古い OS の印を新しい home が読む場面)
              v1Stamp = pkgs.writeText "v1.json" (
                builtins.toJSON {
                  contract = 1;
                  features = [ "hyprland" ];
                }
              );
              nixpkgsStamp =
                release:
                pkgs.writeText "nixpkgs-${release}.json" (
                  hostContract.mkStampText {
                    features = [ "hyprland" ];
                    nixpkgs = {
                      inherit release;
                      version = "${release}.20000101.0000000";
                    };
                  }
                );
              otherVersion = pkgs.writeText "other.json" (
                builtins.toJSON {
                  contract = hostContract.version + 1;
                  features = [ "hyprland" ];
                }
              );
              # NixOS の構成が実際に置く印 (Hyprland を選んだ構成と、選んでいない構成)
              nixosStamp =
                host: pkgs.writeText "nixos-stamp.json" host.config.environment.etc."strata/host.json".text;
            in
            pkgs.runCommand "host-stamp-check" { } ''
              # 何も言わず 0
              ok() {
                msg="$(STRATA_HOST_STAMP="$2" "$1" 2>&1)"
                [ -z "$msg" ] || { echo "足りる印なのに出力がある: $msg" >&2; exit 1; }
              }
              # 警告を出して 0
              warn() {
                msg="$(STRATA_HOST_STAMP="$2" "$1" 2>&1)" || { echo "警告だけのはずが非 0 ($2)" >&2; exit 1; }
                case "$msg" in *"用意が足りない"*"直し方 hyprland"*) ;; *) echo "警告が出ていない ($2): $msg" >&2; exit 1 ;; esac
              }
              # 非 0
              fail() {
                if STRATA_HOST_STAMP="$2" "$1" 2>/dev/null; then echo "strict なのに 0 ($2)" >&2; exit 1; fi
              }
              ok ${homeLib.getExe (run false)} ${enough}
              ok ${homeLib.getExe (run true)} ${enough}
              ok ${homeLib.getExe (run false)} ${nixosStamp nixosT.t-alice}
              # (a) 版 1 の印を読める (nixpkgs の情報なしとして扱う)
              ok ${homeLib.getExe (run false)} ${v1Stamp}
              ok ${homeLib.getExe (run true)} ${v1Stamp}
              # (d) release が同じなら何も出ない。(e) nixpkgs の無い版 2 の印 (NixOS 以外。enough) も何も出ない (上)
              ok ${homeLib.getExe (run false)} ${nixpkgsStamp pkgs.lib.trivial.release}
              ok ${homeLib.getExe (run true)} ${nixpkgsStamp pkgs.lib.trivial.release}
              # (b) release が違うと、両方の版と直し方を出して 0。(c) strict なら 1
              warn_nixpkgs() {
                msg="$(STRATA_HOST_STAMP="$2" "$1" 2>&1)" || { echo "警告だけのはずが非 0 ($2)" >&2; exit 1; }
                case "$msg" in *"nixpkgs の版が離れている"*"OS = 00.01"*"この home = ${pkgs.lib.trivial.release}"*"nix flake update strata"*) ;; *) echo "nixpkgs の警告が出ていない ($2): $msg" >&2; exit 1 ;; esac
                case "$msg" in *"直し方 hyprland"*) echo "機能は足りているのに機能の警告が出た: $msg" >&2; exit 1 ;; esac
              }
              warn_nixpkgs ${homeLib.getExe (run false)} ${nixpkgsStamp "00.01"}
              fail ${homeLib.getExe (run true)} ${nixpkgsStamp "00.01"}
              warn ${homeLib.getExe (run false)} ${lacking}
              warn ${homeLib.getExe (run false)} /nonexistent/host.json
              warn ${homeLib.getExe (run false)} ${otherVersion}
              warn ${homeLib.getExe (run false)} ${nixosStamp nixosT.t-desktop-gnome}
              fail ${homeLib.getExe (run true)} ${lacking}
              fail ${homeLib.getExe (run true)} /nonexistent/host.json
              fail ${homeLib.getExe (run true)} ${otherVersion}
              # 要求が無い home は、印が無くても何も言わない
              msg="$(STRATA_HOST_STAMP=/nonexistent ${
                homeLib.getExe (
                  hostContract.mkStampCheck {
                    inherit pkgs;
                    strict = true;
                    requirements = [ ];
                    fix = "";
                  }
                )
              } 2>&1)"
              [ -z "$msg" ]
              touch $out
            '';

          # 仕組み (den/_core/) は中身の名前を知らない: den/_core/ だけを store に写した木から module を読み、機械・home が評価できる。
          # features/ を import していれば、写した木に無いので評価が落ちる。
          # 仕組みだけの home に機能のパッケージが無く、仕組みが持つ option の名前 (options.strata) が決めた一覧と一致する
          # (一覧に無い名前が増えたら、増えた名前を出して落とす。仕組みに中身が混ざり込んだ印)。
          core-alone =
            let
              coreSrc = builtins.path {
                path = ./den/_core;
                name = "strata-core";
              };
              host = inputs.nixpkgs.lib.nixosSystem {
                inherit system;
                modules = [
                  (coreSrc + "/nixos")
                  ./tests/fixtures/hardware-configuration.nix
                  {
                    networking.hostName = "core-only-host";
                    system.stateVersion = "26.05";
                    strata.users.alice.admin = true;
                    boot.loader.systemd-boot.enable = true;
                    boot.loader.efi.canTouchEfiVariables = true;
                  }
                ];
              };
              mkCoreHome =
                hostOs:
                inputs.home-manager.lib.homeManagerConfiguration {
                  pkgs = import inputs.nixpkgs { inherit system; };
                  modules = [
                    (coreSrc + "/home")
                    {
                      strata.hostOs = hostOs;
                      home = {
                        username = "alice";
                        homeDirectory = "/home/alice";
                        stateVersion = "26.05";
                      };
                    }
                  ];
                };
              home = mkCoreHome "nixos";
              homeGeneric = mkCoreHome "genericLinux";
              # 決めた一覧 (名前の順)。足すときは、仕組みに置くべきものか (中身ではないか) を確かめてから足す
              expectedNixos = [
                "host"
                "sessionEntries"
                "users"
              ];
              expectedHome = [
                "host"
                "hostOs"
                "setupHost"
                "strictHostCheck"
              ];
              nixosNames = homeLib.attrNames host.options.strata;
              homeNames = homeLib.attrNames home.options.strata;
              diff =
                expected: actual:
                homeLib.subtractLists expected actual
                ++ map (n: "(無い) " + n) (homeLib.subtractLists actual expected);
              names = packageNames home.config.home.packages;
              leaked = hasFeaturePackage names;
            in
            if diff expectedNixos nixosNames != [ ] then
              throw "core の NixOS の option strata.* が決めた一覧と違う: ${homeLib.concatStringsSep ", " (diff expectedNixos nixosNames)}"
            else if diff expectedHome homeNames != [ ] then
              throw "core の home の option strata.* が決めた一覧と違う: ${homeLib.concatStringsSep ", " (diff expectedHome homeNames)}"
            else if leaked != [ ] then
              throw "core だけの home に部品のパッケージが入っている: ${homeLib.concatStringsSep ", " leaked}"
            else
              evalCheck "core-alone" [
                (drvOf host.config.system.build.toplevel)
                (drvOf home.activationPackage)
                (drvOf homeGeneric.activationPackage)
                names
              ];

          # 約束は外の中身にも開いている: 中身 (ここでは試験用の小さなモジュール) が自分で名乗ると、仕組みに載る。
          #   NixOS の側: provides.example = true → 印の features に example が載る (名前の順)。項目 (sessionEntries) も作られる
          #   home の側 : requires = [ "example" ] で印に無いと、適用の時点の検査が知らせる (host-stamp-check と同じ形)
          #   NixOS 以外: provisioners.example が無いと評価が止まる (builtins.tryEval。eval-change-me と同じ作り)
          contract-open =
            let
              externalNixos = {
                strata.host.provides.example = true;
                strata.sessionEntries.example = {
                  displayName = "Example";
                  desktopNames = [ "Example" ];
                };
              };
              cfgOf = extra: (nixosT.t-alice.extendModules { modules = [ extra ]; }).config;
              stampOf = extra: builtins.fromJSON (cfgOf extra).environment.etc."strata/host.json".text;
              on = stampOf externalNixos;
              off = stampOf { };
              offFalse = stampOf {
                strata.host.provides.example = true;
                strata.host.provides.hyprland = homeLib.mkForce false;
              };
              entryOk = homeLib.any (
                p: homeLib.elem "strata-example" (p.providedSessions or [ ])
              ) (cfgOf externalNixos).services.displayManager.sessionPackages;

              requirements = [ "example" ];
              run =
                strict:
                hostContract.mkStampCheck {
                  inherit pkgs strict requirements;
                  fix = "直し方 $f";
                };
              stampWith = pkgs.writeText "with-example.json" (
                (cfgOf externalNixos).environment.etc."strata/host.json".text
              );
              stampWithout = pkgs.writeText "without-example.json" (
                (cfgOf { }).environment.etc."strata/host.json".text
              );

              # NixOS 以外の home。requires に example を足し、provisioners を足すか足さないか
              genericOk =
                extra:
                (builtins.tryEval (
                  builtins.unsafeDiscardStringContext
                    (homesT."alice@home-core-only".extendModules { modules = [ extra ]; }).activationPackage.drvPath
                )).success;
              requiresExample = {
                strata.host.requires = [ "example" ];
              };
            in
            if
              !(on.contract == hostContract.version)
              ||
                on.features != [
                  "example"
                  "hyprland"
                ]
              || off.features != [ "hyprland" ]
              || offFalse.features != [ "example" ]
              || !entryOk
            then
              throw "外の中身が名乗った機能が、印の features・ログインの項目に載らない (または載りすぎる): ${
                builtins.toJSON {
                  inherit
                    on
                    off
                    offFalse
                    entryOk
                    ;
                }
              }"
            else if
              !(genericOk { })
              || !(genericOk {
                imports = [
                  requiresExample
                  { strata.hostOs = homeLib.mkForce "nixos"; }
                ];
              })
            then
              throw "genericLinux でない home が、requires だけで止まる (止まるのは genericLinux だけ)"
            else if genericOk requiresExample then
              throw "genericLinux で requires にあるのに provisioners に無い名前があるのに、評価が止まらない"
            else if
              !(genericOk {
                imports = [ requiresExample ];
                strata.host.provisioners.example = "true";
              })
            then
              throw "genericLinux で provisioners を足しても、評価が止まる"
            else
              pkgs.runCommand "contract-open" { } ''
                ok() {
                  msg="$(STRATA_HOST_STAMP="$2" "$1" 2>&1)"
                  [ -z "$msg" ] || { echo "足りる印なのに出力がある: $msg" >&2; exit 1; }
                }
                warn() {
                  msg="$(STRATA_HOST_STAMP="$2" "$1" 2>&1)" || { echo "警告だけのはずが非 0 ($2)" >&2; exit 1; }
                  case "$msg" in *"用意が足りない"*"直し方 example"*) ;; *) echo "警告が出ていない ($2): $msg" >&2; exit 1 ;; esac
                }
                fail() {
                  if STRATA_HOST_STAMP="$2" "$1" 2>/dev/null; then echo "strict なのに 0 ($2)" >&2; exit 1; fi
                }
                ok ${homeLib.getExe (run false)} ${stampWith}
                ok ${homeLib.getExe (run true)} ${stampWith}
                warn ${homeLib.getExe (run false)} ${stampWithout}
                fail ${homeLib.getExe (run true)} ${stampWithout}
                echo ${homeLib.escapeShellArg (builtins.toJSON { inherit on off; })} > $out
              '';

          # home が置く wezterm の設定を Lua で実行し、エラーにならず表 (config) を返すことを確かめる
          # (extraConfig だけで config.font に書くと、config が未定義で起動のたびに落ちた。2026-12-17 の実機)。
          # wezterm 本体はサンドボックスでエラーを出さないので使わず、`require 'wezterm'` を空の代役にする
          # (代役の関数はどれも表を返す。設定の値そのものではなく、Lua として成り立つかを見る)。
          wezterm-config =
            let
              lua = exHomes."example-user@example-host-den".config.xdg.configFile."wezterm/wezterm.lua".source;
              stub = pkgs.writeText "wezterm-stub.lua" ''
                local any
                any = setmetatable({}, { __index = function() return any end, __call = function() return any end })
                package.preload.wezterm = function() return any end
                local ok, res = pcall(dofile, ${builtins.toJSON "${lua}"})
                if not ok then io.stderr:write("wezterm の設定が Lua のエラーになる: ", tostring(res), "\n"); os.exit(1) end
                if type(res) ~= "table" then io.stderr:write("wezterm の設定が表を返さない\n"); os.exit(1) end
              '';
            in
            pkgs.runCommand "wezterm-config" { nativeBuildInputs = [ pkgs.lua5_4 ]; } ''
              lua ${stub}
              cp ${lua} $out
            '';

          # repo の中身を走査して、秘密情報らしい文字列が無いことを確かめる。
          gitleaks = pkgs.runCommand "gitleaks" { nativeBuildInputs = [ pkgs.gitleaks ]; } ''
            export HOME=$TMPDIR
            gitleaks dir --no-banner --redact --verbose ${inputs.self}
            touch $out
          '';
        };

      formatter.${system} = pkgs.nixfmt;
    };
}
