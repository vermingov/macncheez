# Use with the guest-only Wayland protocol trace of test-wayland-unlock.m
# in KEEP_CURSOR mode. The test stays on one surface for two drags.
/zwp_locked_pointer_v1[#@][0-9]+\.destroy\(/ {
    if (pending)
        failed = 1
    pending = 1
    unlocks++
    next
}
pending && (/wp_cursor_shape_device_v1[#@][0-9]+\.set_shape\(/ ||
            (/wl_pointer[#@][0-9]+\.set_cursor\(/ && /wl_surface[#@][0-9]+/)) {
    pending = 0
    restored++
}
pending && /wl_pointer[#@][0-9]+\.motion\(/ {
    failed = 1
}
END {
    printf "unlocks=%d restored=%d\n", unlocks, restored
    exit (failed || pending || unlocks != 2 || restored != 2)
}
