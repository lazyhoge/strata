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
            print(machine.execute(hl("hyprctl clients -j | jq -c '.[] | {class, floating, size, at, workspace: .workspace.id, fullscreen, fullscreenClient, pinned, tags}'; hyprctl activeworkspace -j | jq -c .id; hyprctl monitors -j | jq -c '.[] | {name, reserved}'; hyprctl binds -j | jq length"))[1])
            raise AssertionError(desc)

    def clean():
        machine.execute(hl("for a in $(hyprctl clients -j | jq -r '.[].address'); do hyprctl dispatch \"hl.dsp.window.close({ window = 'address:$a' })\"; done; sleep 1"))

    clean()
    machine.execute(hl("hyprctl dispatch \"hl.dsp.focus({ workspace = '1' })\""))
    kitty = '[.[] | select(.class == "kitty")]'

    machine.send_key("meta_l-q")
    want("Super+Q で端末が開く", "clients", "(" + kitty + " | length) >= 1")
    want("windowrule: kitty は浮いて 600x500", "clients", kitty + " | all(.floating and .size == [600,500])")

    # 残りの windowrule (kitty の class を変えて開く)。
    # 2 つ目以降の kitty が、窓の大きさの規則より先に最大化の状態で出て落ちた (原因は未確認)。
    # 最大化にならないよう remember_window_size=no と --start-as=normal を付ける
    for cls, size in [("nm-connection-editor", "[900,600]"), ("strata-sysmon", "[1100,700]")]:
        machine.succeed(hl("hyprctl dispatch \"hl.dsp.exec_cmd('kitty -o confirm_os_window_close=0 -o remember_window_size=no --start-as=normal --class " + cls + "')\""))
        want("windowrule: " + cls + " は浮いて " + size, "clients", '[.[] | select(.class == "' + cls + '")] | length >= 1 and all(.floating and .size == ' + size + ")")
        machine.succeed(hl("hyprctl dispatch \"hl.dsp.window.close({ window = 'class:" + cls + "' })\""))
        want("  " + cls + " の窓が閉じた", "clients", '[.[] | select(.class == "' + cls + '")] | length == 0')
    machine.succeed(hl("hyprctl dispatch \"hl.dsp.focus({ window = 'class:kitty' })\""))
    # マウスのドラッグ (bindm 相当): QEMU の usb-tablet に、修飾キーを押したまま、ボタンを押す・動かす・離すを送る。
    # 見ること: 動かしている間に at (移動) か size (大きさ) が変わり、離したあとにポインタを動かしても変わらない (離す処理が効いている)
    import json, time
    mon = json.loads(machine.succeed(hl("hyprctl monitors -j | jq -c '.[0] | {width, height}'")))

    def qmp(events):
        client = machine.qmp_client
        assert client is not None
        client.send("input-send-event", {"events": events})

    def k(qcode, down):
        return {"type": "key", "data": {"down": down, "key": {"type": "qcode", "data": qcode}}}

    def b(button, down):
        return {"type": "btn", "data": {"down": down, "button": button}}

    def pointer(px, py):
        qmp([
            {"type": "abs", "data": {"axis": "x", "value": int(px * 32767 / mon["width"])}},
            {"type": "abs", "data": {"axis": "y", "value": int(py * 32767 / mon["height"])}},
        ])

    def geom():
        return json.loads(machine.succeed(hl("hyprctl clients -j | jq -c '[.[] | select(.class == \"kitty\")][0] | {at, size}'")))

    def drag(desc, mod, button, dx, dy, field):
        g0 = geom()
        cx = g0["at"][0] + g0["size"][0] // 2
        cy = g0["at"][1] + g0["size"][1] // 2
        print("ドラッグ:", desc, g0)
        pointer(cx, cy)
        time.sleep(1)
        qmp([k(mod, True)])
        qmp([b(button, True)])
        time.sleep(0.3)
        for i in range(1, 11):
            pointer(cx + dx * i // 10, cy + dy * i // 10)
            time.sleep(0.1)
        time.sleep(0.5)
        g1 = geom()
        qmp([b(button, False)])
        qmp([k(mod, False)])
        time.sleep(0.5)
        g2 = geom()
        # 離したあとにポインタを動かす
        for (x, y) in [(cx + dx + 80, cy + dy + 60), (cx - 50, cy), (cx, cy + 90)]:
            pointer(min(max(x, 5), mon["width"] - 5), min(max(y, 5), mon["height"] - 5))
            time.sleep(0.2)
        time.sleep(0.5)
        g3 = geom()
        print("  動かしている間:", g1, " 離した直後:", g2, " 離した後に動かした:", g3)
        assert g1[field] != g0[field], desc + ": " + field + " が変わらなかった: " + str((g0, g1))
        assert g3 == g2, desc + ": 離したあとにポインタを動かすと変わった (離す処理が効いていない): " + str((g2, g3))

    drag("Super+左ドラッグで窓が動く", "meta_l", "left", 120, 60, "at")
    drag("Super+右ドラッグで大きさが変わる", "meta_l", "right", 100, 80, "size")
    drag("Alt+左ドラッグで大きさが変わる", "alt", "left", -90, -70, "size")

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

    # Super+C (閉じる要求) と Super+Shift+C (SIGKILL)。kitty は閉じる要求を、確認の設定が無いと無視することがあるので、
    # 閉じる側は確認を切った kitty (別の class) で見る。Super+Q の kitty は Super+Shift+C で落とす
    machine.succeed(hl("hyprctl dispatch \"hl.dsp.exec_cmd('kitty -o confirm_os_window_close=0 -o remember_window_size=no --start-as=normal --class strata-close')\""))
    want("閉じる試験用の窓が開いて前面になる", "activewindow", '.class == "strata-close"')
    machine.send_key("meta_l-c")
    want("Super+C で窓が閉じる", "clients", '[.[] | select(.class == "strata-close")] | length == 0')
    machine.succeed(hl("hyprctl dispatch \"hl.dsp.focus({ window = 'class:kitty' })\""))
    machine.send_key("meta_l-shift-c")
    want("Super+Shift+C で窓が落ちる (SIGKILL)", "clients", kitty + " | length == 0")

    machine.send_key("meta_l-r")
    machine.wait_until_succeeds(as_user("pgrep -u " + user + " -x rofi"), timeout=20)
    machine.send_key("esc")
    # 後の判定 (日本語の入力欄) の邪魔にならないよう、rofi を落とし、窓を片づけ、1 番へ戻す
    machine.execute(as_user("pkill -x rofi"))
    clean()
    machine.succeed(hl("hyprctl dispatch \"hl.dsp.focus({ workspace = '1' })\""))
    print(machine.execute(hl("pgrep -a awww; hyprctl getoption plugin:overview:showEmptyWorkspace -j"))[1])
