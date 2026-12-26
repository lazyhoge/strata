# NixOS の VM 試験: 組 desktop-gnome + Hyprland の項目の機械で、ログイン画面から Hyprland に入れる。
# home を持たない bob は、既定のセッションを試験で上書きしない機械で、組の既定のまま GNOME に入り、日本語が打てる。
# 打ち方: nix build .#test-nixos-session -L   (重いので nix flake check では走らせない。結果のスクリーンショットは result/ に入る)
#
# 機械は tests/den-cases.nix の vm-session (den で組んだ機械。組 desktop-gnome + Hyprland の項目・ユーザ alice (admin)・bob) に、
# 試験用の追加 (GDM の自動ログイン・メモリ・画面の装置) を足したもの。
# home は tests/den-cases.nix の alice@vm-session (den で組んだ単独の home) を VM に入れ、試験の中で alice として activate してから
# ログインさせる (単独の home-manager なので NixOS の設定には入らない。VM の Nix DB には無いので additionalPaths で入れる)。
# 判定の項目は tests/session/verify.sh (Ubuntu の VM の試験と共有)。
{
  inputs,
  pkgs,
  denTest,
}:
let
  system = pkgs.stdenv.hostPlatform.system;

  user = "alice";
  # alice の home (NixOS の上。tests/den-cases.nix の alice@vm-session)
  home = denTest.flake.homeConfigurations."alice@vm-session".activationPackage;
  # alice の機械 (Hyprland) と bob の機械 (GNOME) の共通の組み立て。
  # bob は home-manager を何も当てないユーザ (OS の側だけで日本語が打てることを見る)。
  machineBase =
    { lib, pkgs, ... }:
    {
      # 機械は tests/den-cases.nix の vm-session (組 desktop-gnome + Hyprland の項目・ユーザ alice (admin)・bob)。
      # Secure Boot の shim は使わない (VM は ESP を持たない)
      imports = [ denTest.den.hosts.${system}.vm-session.mainModule ];

      # 試験用の追加
      # activate が要るユーザの systemd を、ログインの前から立てておく
      users.users.${user}.linger = true;

      virtualisation = {
        memorySize = 6144;
        cores = 4;
        diskSize = 8192;
        resolution = {
          x = 1280;
          y = 800;
        };
        additionalPaths = [ home ];
        qemu.options = [
          "-vga none"
          "-device virtio-vga"
        ];
      };
      boot.kernelModules = [ "virtio_gpu" ];

      environment.systemPackages = [
        pkgs.jq
        pkgs.zenity
      ];
    };

in
pkgs.testers.runNixOSTest {
  name = "strata-nixos-session";

  # 機械が nixpkgs の設定 (nixpkgs.config など) を足せるように、pkgs を読み取り専用にしない (組は allowUnfree を設定しない)
  node.pkgsReadOnly = false;

  # 描画は加速なし (ソフトウェア)。画面の装置は virtio-vga (Ubuntu の VM の試験と同じ)
  # alice が GDM から Hyprland に入る機械。alice を Hyprland に自動ログインさせるための既定のセッションの指定は、この試験の中だけで行う
  # (組の既定は gnome)
  nodes.machine =
    { lib, ... }:
    {
      imports = [ machineBase ];
      services.displayManager.autoLogin = {
        enable = true;
        inherit user;
      };
      services.displayManager.defaultSession = lib.mkForce "strata-hyprland";
    };
  # bob が GDM から GNOME に入る機械。alice の機械と同じ組み立てで、自動ログインのユーザだけ替える。
  # 既定のセッションは試験で上書きしない (組 desktop-gnome の既定の gnome のまま入ることを見る)
  nodes.gnome =
    { lib, ... }:
    {
      imports = [ machineBase ];
      services.displayManager.autoLogin = {
        enable = true;
        user = "bob";
      };
      users.users.alice.linger = lib.mkForce false;
    };

  testScript =
    { nodes, ... }:
    ''
      import shlex

      user = "${user}"
      home = "${home}"
      # 実機で打つのと同じ入口 (apps.verify-session。wtype と zenity を連れてくる)
      verify = "${inputs.self.apps.${pkgs.stdenv.hostPlatform.system}.verify-session.program}"

      def as_user(cmd):
          return "runuser -u " + user + " -- env -u DISPLAY HOME=/home/" + user + " " + cmd

      machine.start()
      machine.wait_for_unit("multi-user.target")
      uid = machine.succeed("id -u " + user).strip()
      machine.wait_for_unit("user@" + uid + ".service")

      with subtest("home を alice として activate する (印の警告が出ない)"):
          env = "XDG_RUNTIME_DIR=/run/user/" + uid + " DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/" + uid + "/bus"
          out = machine.succeed(as_user("env " + env + " " + home + "/activate 2>&1"))
          print(out)
          assert "OS の側の印が無い" not in out, "印の警告が出た"
          assert "OS の側の用意が足りない" not in out, "OS の側の用意が足りないと言われた"
          machine.succeed("test -e /home/" + user + "/.local/state/home-manager/gcroots/current-home/home-path/bin/strata-hyprland-session")

      with subtest("NixOS の側 (印・項目・常駐)"):
          machine.succeed("jq -e '.features | index(\"hyprland\")' /etc/strata/host.json")
          entry = "${nodes.machine.services.displayManager.sessionData.desktops}/share/wayland-sessions/strata-hyprland.desktop"
          exec_line = machine.succeed("sed -n 's/^Exec=//p' " + entry).strip()
          print("項目の Exec:", exec_line)
          assert exec_line.startswith("/nix/store/") and exec_line.endswith("/libexec/strata-hyprland-launch"), exec_line
          assert not any(c in exec_line for c in " \t\"'"), "Exec に空白か引用符がある"
          machine.succeed("test -x " + shlex.quote(exec_line))

      with subtest("ログイン画面を再起動して、自動ログインで Hyprland に入る"):
          # ユーザの systemd (linger) は止めない。home を初めて当てて、ユーザの systemd が動いたまま入る場合を通す
          # (den/_core/home/host-os.nix の D-Bus の読み直しが無いと、portal の裏方が見つからず判定が落ちる)
          machine.succeed("systemctl restart display-manager.service")
          machine.wait_until_succeeds("pgrep -u " + user + " -f '[H]yprland --watchdog'", timeout=300)
          machine.wait_for_file("/run/user/" + uid + "/wayland-1")
          machine.wait_until_succeeds(as_user("env XDG_RUNTIME_DIR=/run/user/" + uid + " systemctl --user is-active hyprland-session.target"), timeout=120)

      with subtest("NixOS の側の常駐 (udisks2・gcr-ssh-agent)"):
          machine.wait_until_succeeds("systemctl is-active udisks2.service", timeout=60)
          machine.wait_until_succeeds(as_user("env XDG_RUNTIME_DIR=/run/user/" + uid + " systemctl --user is-active gcr-ssh-agent.socket"), timeout=60)

      ${builtins.readFile ./hyprland-binds.py}

      with subtest("セッションの判定 (tests/session/verify.sh)"):
          code, out = machine.execute(as_user(verify + " 2>&1"))
          print(out)
          machine.screenshot("hyprland")
          assert code == 0, "verify.sh に否の項目がある"

      # ---- bob (home を持たない) が GDM から GNOME に入り、OS の側の ibus + mozc で日本語が打てる ----
      bob = "bob"
      gnome.start()
      gnome.wait_for_unit("multi-user.target")
      buid = gnome.succeed("id -u " + bob).strip()
      brt = "/run/user/" + buid

      def as_bob(cmd):
          env = "XDG_RUNTIME_DIR=" + brt + " DBUS_SESSION_BUS_ADDRESS=unix:path=" + brt + "/bus WAYLAND_DISPLAY=wayland-0 HOME=/home/" + bob
          return "runuser -u " + bob + " -- env -u DISPLAY " + env + " " + cmd

      with subtest("GNOME: bob が自動ログインで GNOME のセッションに入る"):
          gnome.wait_until_succeeds("pgrep -u " + bob + " -f [g]nome-shell", timeout=300)
          gnome.wait_for_file(brt + "/wayland-0")
          # home を持たない (alice の Hyprland の入口も無い)
          gnome.fail("test -e /home/" + bob + "/.local/state/home-manager")

      with subtest("GNOME: ibus が動き、mozc が使える・既定の入力ソースに入っている"):
          ibus = "${nodes.gnome.i18n.inputMethod.package}/bin/ibus"
          gnome.wait_until_succeeds("pgrep -u " + bob + " -f [i]bus-daemon", timeout=120)
          out = gnome.wait_until_succeeds(as_bob(ibus + " list-engine"), timeout=60)
          print(out)
          assert "mozc-jp" in out, "ibus list-engine に mozc が無い"
          srcs = gnome.succeed(as_bob("gsettings get org.gnome.desktop.input-sources sources")).strip()
          print("sources:", srcs)
          assert "mozc-jp" in srcs, "既定の入力ソースに mozc が入っていない"
          # fcitx5 は GNOME では起動しない
          gnome.fail("pgrep -u " + bob + " -f [f]citx5")

      with subtest("GNOME: 日本語を 1 語打って確定できる"):
          # 初回のツアーの窓と概観 (Overview) が入力を奪うので閉じる
          gnome.succeed(as_bob("gsettings set org.gnome.shell welcome-dialog-last-shown-version 999"))
          # セッションの立ち上がりを待つ。立ち上がりの途中で打つと、打鍵が入力欄に届かない
          # (GitHub の runner で、ログインから 45 秒の時点で打って空になった)
          gnome.wait_until_succeeds(as_bob("systemctl --user is-active gnome-session.target"), timeout=300)
          gnome.sleep(10)
          out = brt + "/strata-ime-test.txt"

          def type_nihongo(n):
              gnome.send_key("esc")
              gnome.sleep(1)
              gnome.send_key("esc")
              gnome.sleep(1)
              gnome.succeed(as_bob("sh -c ': > " + out + "'"))
              gnome.succeed(as_bob("sh -c 'zenity --entry --text=ime > " + out + " 2>/dev/null &'"))
              gnome.wait_until_succeeds("pgrep -u " + bob + " -f [z]enity", timeout=60)
              gnome.sleep(3)
              gnome.screenshot("gnome-before-" + str(n))
              # mozc-jp は直接入力で始まる。mozc の「あ」(ひらがな) の入口 mozc-on に切り替えて、日本語を打てる状態にする
              # (半角/全角キーは、この VM の配列では qemu の打鍵から届かなかった。ibus engine は動いても終了コード 1 を返すので、成否は下の入力結果で見る)
              gnome.execute(as_bob(ibus + " engine mozc-on"))
              gnome.sleep(3)
              gnome.send_chars("nihongo")
              gnome.sleep(1)
              gnome.send_key("spc")
              gnome.sleep(1)
              gnome.screenshot("gnome-converting-" + str(n))
              gnome.send_key("ret")
              gnome.sleep(1)
              gnome.send_key("ret")
              gnome.sleep(2)
              got = gnome.succeed("cat " + out).strip()
              print("入った文字 (" + str(n) + " 回目):", got)
              gnome.screenshot("gnome-after-" + str(n))
              # 入力欄が残っていれば閉じる (次の回が新しい入力欄から始まるように)
              gnome.execute("pkill -u " + bob + " -f [z]enity")
              return got

          # 打つ操作は 3 回まで試す (窓が前面に来る前に打ってしまう、試験の間合いの揺れを吸う)。
          # 判定 (入った文字が「日本語」) は緩めない
          got = ""
          for n in range(1, 4):
              got = type_nihongo(n)
              if got == "日本語":
                  break
              gnome.sleep(5)
          assert got == "日本語", "日本語が打てていない: " + got
    '';
}
