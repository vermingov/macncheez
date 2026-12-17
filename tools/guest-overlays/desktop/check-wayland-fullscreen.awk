# Use with the client trace from test-wayland-fullscreen.m in a private compositor.
# Require the protocol to be offered so a missing global cannot produce a pass.
/\.global\(.*"zwp_keyboard_shortcuts_inhibit_manager_v1"/ { offered = 1 }
/\.inhibit_shortcuts\(/ { inhibited++ }
/xdg_toplevel[#@][0-9]+\.set_fullscreen\(/ { enters++ }
/xdg_toplevel[#@][0-9]+\.unset_fullscreen\(/ { leaves++ }
/^TEST fullscreen cycle [12] complete/ { cycles++ }
END {
    printf "offered=%d entered=%d left=%d cycles=%d inhibited=%d\n", offered, enters, leaves, cycles, inhibited
    exit (!offered || enters != 2 || leaves != 2 || cycles != 2 || inhibited != 0)
}
