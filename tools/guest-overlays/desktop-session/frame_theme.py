# SPDX-License-Identifier: GPL-3.0-or-later
"""Server-side title bars for the nested desktop only."""


def command(dark: bool) -> str:
    # Sway client colors: border, title background, text, indicator, child border.
    if dark:
        focused = "#56565c #343437 #f5f5f7 #343437 #505055"
        inactive = "#45454a #2c2c2e #acacb3 #2c2c2e #414146"
    else:
        focused = "#d8d8dc #f6f6f8 #262630 #f6f6f8 #c8c8d0"
        inactive = "#d8d8dc #eeeeef #646470 #eeeeef #d0d0d5"
    return (
        f"client.focused {focused}; "
        f"client.focused_inactive {inactive}; "
        f"client.unfocused {inactive}"
    )


def needs_frame(view, previous):
    if view.get("hidden") or not view.get("visible"):
        return False
    if not previous or not previous.get("app_id"):
        return True
    return (
        not view.get("fullscreen_mode")
        and view.get("border") in ("csd", "none", "pixel")
        and previous.get("border") == "normal"
    )


def restore(vid, center=False):
    action = f"[con_id={int(vid)}] fullscreen disable, floating enable, border normal 1"
    if center:
        action += ", move position center"
    return action
