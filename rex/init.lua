rex.bind("ctrl+t>ctrl+t", "pane.send_key", { key = "ctrl+t" })

rex.bind("ctrl+t>shift+\\", "pane.split", { direction = "right" })
rex.bind("ctrl+t>shift+[", "pane.split", { direction = "left" })
rex.bind("ctrl+t>shift+]", "pane.split", { direction = "right" })
rex.bind("ctrl+t>-", "pane.split", { direction = "down" })

rex.bind("ctrl+t>h", "pane.focus", { direction = "left" })
rex.bind("ctrl+t>j", "pane.focus", { direction = "down" })
rex.bind("ctrl+t>k", "pane.focus", { direction = "up" })
rex.bind("ctrl+t>l", "pane.focus", { direction = "right" })

rex.mode("repeat", { exclusive = true })
rex.bind("ctrl+t>ctrl+r", "client.mode.enter", { name = "repeat" })
rex.bind("repeat/enter", "client.mode.exit")
rex.bind("repeat/escape", "client.mode.exit")

rex.bind("ctrl+t>shift+h", "pane.resize", { amount = 5, direction = "left" })
rex.bind("repeat/shift+h", "pane.resize", { amount = 5, direction = "left" })
rex.bind("ctrl+t>shift+j", "pane.resize", { amount = 5, direction = "down" })
rex.bind("repeat/shift+j", "pane.resize", { amount = 5, direction = "down" })
rex.bind("ctrl+t>shift+k", "pane.resize", { amount = 5, direction = "up" })
rex.bind("repeat/shift+k", "pane.resize", { amount = 5, direction = "up" })
rex.bind("ctrl+t>shift+l", "pane.resize", { amount = 5, direction = "right" })
rex.bind("repeat/shift+l", "pane.resize", { amount = 5, direction = "right" })

rex.bind("ctrl+t>r", "client.config.reload")

rex.bind("ctrl+t>[", "pane.copy_mode.enter")

rex.bind("cmd+k", "client.palette.toggle")

rex.bind("ctrl+t>ctrl+j", "session.next")
rex.bind("ctrl+t>ctrl+k", "session.previous")
rex.bind("ctrl+t>w", "session.switch")

rex.bind("ctrl+tab", "pane.focus_next")
rex.bind("ctrl+shift+tab", "pane.focus_previous")
rex.bind("cmd+left", "pane.focus_previous")
rex.bind("cmd+right", "pane.focus_next")

rex.bind("shift+cmd+left", "client.tab.move", { direction = "backward" })
rex.bind("shift+cmd+right", "client.tab.move", { direction = "forward" })

rex.bind("shift+enter", "pane.send_key", { key = "ctrl+j" })
rex.bind("alt+h", "pane.send_key", { key = "alt+backspace" })
