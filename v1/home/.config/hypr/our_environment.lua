hl.on("hyprland.start", function()
    hl.exec_cmd("pgrep -x hyprpaper >/dev/null || hyprpaper")
end)

hl.bind("Print", hl.dsp.exec_cmd("grim - | wl-copy --type image/png"))

hl.on("hyprland.start", function()
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
end)
hl.bind("SUPER + SHIFT + V", hl.dsp.exec_cmd("/home/devvaibhav37/.local/bin/aer-clip toggle"), { description = "AER Clipboard" })
hl.bind("SHIFT + Print", hl.dsp.exec_cmd([[region=$(slurp) && grim -g "$region" - | wl-copy --type image/png]]))
