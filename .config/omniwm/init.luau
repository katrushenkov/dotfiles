local wm = omniwm

wm.keymap.set("Command+Return", wm.act.launch({
    "/Applications/kitty.app/Contents/MacOS/kitten",
    "quick-access-terminal",
    "--detach",
    "--instance-group=omni-quake",
    "--override=kitty_conf=quick-access-kitty.conf",
    "--override=background_opacity=1.0",
    "--override=kitty_override=allow_remote_control=no",
    "--override=kitty_override=listen_on=none",
}), { label = "Toggle Kitty Quick Access" })
