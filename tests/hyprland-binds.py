# Hyprland (Lua の設定) の bind・windowrule・Hyprspace が、本物のキー入力で効くことを見る (VM の試験に差し込む Python)
# 呼ぶ側 (tests/nixos-session.nix・machines の tests/hyprland-session.nix) が、先に user・uid・as_user・shlex を用意しておく。
# キーは QEMU の仮想キーボード (machine.send_key) で送る。実機の入力と同じ経路で、compositor の bind に届く
# (wtype の仮想キーボードは、modifier つきの bind に届かなかった)。判定は hyprctl の出力を jq で読む。
with subtest("Hyprland の bind・windowrule・Hyprspace (キーを送って効きを見る)"):
    hl_env = (
        "env XDG_RUNTIME_DIR=/run/user/" + uid
        + " HYPRLAND_INSTANCE_SIGNATURE=$(ls -t /run/user/" + uid + "/hypr | head -1)"
        + " PATH=/home/" + user + "/.local/state/home-manager/gcroots/current-home/home-path/bin:$PATH"
    )

    def hl(cmd):
        # セッションの Hyprland に hyprctl で聞く (読むだけ。dispatch は掃除の窓を閉じる所だけ)
        return as_user(hl_env + " sh -c " + shlex.quote(cmd))

    def want(desc, cmd, expr, timeout=20):
        # hyprctl <cmd> -j の出力に jq の式が真になるまで待つ
        print("確かめる:", desc)
        try:
            machine.wait_until_succeeds(hl("hyprctl " + cmd + " -j | jq -e " + shlex.quote(expr)), timeout=timeout)
        except Exception:
            print(machine.execute(hl("hyprctl clients -j | jq -c '.[] | {class, floating, size, workspace: .workspace.id, fullscreen}'; hyprctl activeworkspace -j | jq -c .id; hyprctl monitors -j | jq -c '.[] | {name, reserved}'; hyprctl binds -j | jq length"))[1])
            raise AssertionError(desc)

    def clean():
        machine.execute(hl("for a in $(hyprctl clients -j | jq -r '.[].address'); do hyprctl dispatch \"hl.dsp.window.close({ window = 'address:$a' })\"; done; sleep 1"))

    failures = []
    clean()
    machine.execute(hl("hyprctl dispatch \"hl.dsp.focus({ workspace = '1' })\""))
    kitty = '[.[] | select(.class == "kitty")]'

    machine.send_key("meta_l-q")
    want("Super+Q で端末が開く", "clients", "(" + kitty + " | length) >= 1")
    want("windowrule: kitty は浮いて 600x500", "clients", kitty + " | all(.floating and .size == [600,500])")
    machine.send_key("meta_l-spc")
    want("Super+Space で浮きが戻る", "clients", kitty + " | all(.floating | not)")
    machine.send_key("meta_l-g")
    want("Super+G で全画面", "clients", kitty + " | all(.fullscreen > 0)")
    machine.send_key("meta_l-g")
    want("Super+G をもう一度で全画面が戻る", "clients", kitty + " | all(.fullscreen == 0)")
    machine.send_key("meta_l-shift-3")
    want("Super+Shift+3 で窓が 3 番へ移りついて行く", "clients", kitty + " | all(.workspace.id == 3)")
    want("  ついて行って 3 番が表示中", "activeworkspace", ".id == 3")
    machine.send_key("meta_l-2")
    want("Super+2 で 2 番へ", "activeworkspace", ".id == 2")
    machine.send_key("meta_l-3")
    want("Super+3 で 3 番へ", "activeworkspace", ".id == 3")

    # Hyprspace: hl.plugin.overview.toggle() が呼べる。overview は画面の上に領域を取る (reserved の和が増える)
    machine.succeed(hl("hyprctl monitors -j | jq '[.[0].reserved[]] | add' > /tmp/reserved-before"))
    machine.send_key("meta_l-tab")
    want("Hyprspace: Super+Tab で overview が開く (上の予約領域が増える)", "monitors", "([.[0].reserved[]] | add) > " + machine.succeed("cat /tmp/reserved-before").strip())
    machine.send_key("meta_l-tab")
    want("Hyprspace: もう一度 Super+Tab で閉じる", "monitors", "([.[0].reserved[]] | add) == " + machine.succeed("cat /tmp/reserved-before").strip())

    # overview を閉じたあとのフォーカスを見る (Hyprspace が窓のフォーカスを戻すか)。戻っていなければ印を出し、窓にフォーカスを当ててから確かめる
    active = machine.succeed(hl("hyprctl activewindow -j | jq -r .class")).strip()
    print("overview のあとの前面の窓の class:", repr(active))
    if active != "kitty":
        machine.succeed(hl("hyprctl dispatch \"hl.dsp.focus({ window = 'class:kitty' })\""))
    machine.send_key("meta_l-c")
    try:
        want("Super+C で窓が閉じる", "clients", kitty + " | length == 0", timeout=10)
    except AssertionError:
        # 診断: bind を経ずに同じ式を hyprctl から打つと閉じるか (bind が届かないのか、閉じる式が効かないのか)
        print("診断: dispatch の返事:", machine.execute(hl("hyprctl dispatch \"hl.dsp.window.close()\""))[1])
        print("診断: 窓が閉じたか:", machine.execute(hl("sleep 3; hyprctl clients -j | jq -c '[.[] | .class]'; hyprctl binds -j | jq -c '[.[] | select(.key == \"C\" or .key == \"c\") | {key, modmask, dispatcher, arg}]'"))[1])
        failures.append("Super+C で窓が閉じる")

    # 残りの windowrule (kitty の class を変えて開く)
    machine.execute(hl("hyprctl dispatch \"hl.dsp.exec_cmd('kitty --class nm-connection-editor')\""))
    want("windowrule: nm-connection-editor は浮いて 900x600", "clients", '[.[] | select(.class == "nm-connection-editor")] | length >= 1 and all(.floating and .size == [900,600])')
    machine.execute(hl("hyprctl dispatch \"hl.dsp.exec_cmd('kitty --class strata-sysmon')\""))
    want("windowrule: strata-sysmon は浮いて 1100x700", "clients", '[.[] | select(.class == "strata-sysmon")] | length >= 1 and all(.floating and .size == [1100,700])')
    clean()

    machine.send_key("meta_l-r")
    machine.wait_until_succeeds(as_user("pgrep -u " + user + " -x rofi"), timeout=20)
    machine.send_key("esc")
    print(machine.execute(hl("pgrep -a awww; hyprctl getoption plugin:overview:showEmptyWorkspace -j"))[1])
    assert not failures, "効かなかった: " + ", ".join(failures)
