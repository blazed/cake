"""Amelia's Proton VPN policy, shared by the session launcher and GTK app."""

import sys

import gi

gi.require_version("NM", "1.0")
from gi.repository import Gio, GLib, NM


def network(client):
    trusted = False
    for device in client.get_devices():
        if device.get_state() != NM.DeviceState.ACTIVATED:
            continue
        if isinstance(device, NM.DeviceWifi):
            ap = device.get_active_access_point()
            if ap and ap.get_ssid() and ap.get_ssid().get_data() == b"Toaletthund":
                trusted = True
                continue
        elif device.get_device_type() not in (NM.DeviceType.ETHERNET, NM.DeviceType.MODEM):
            continue  # Ignore the VPN itself, Tailscale and virtual bridges.
        return "away"  # An untrusted uplink wins when both are active.
    return "home" if trusted else "offline"


def watch(on_change):
    client = NM.Client.new(None)
    previous = None

    def check():
        nonlocal previous
        current = network(client)
        if current != previous:
            on_change(current)
            previous = current
        return GLib.SOURCE_CONTINUE

    check()
    return GLib.timeout_add_seconds(2, check)


def watch_vpn(controller):
    was_away = False

    def update(current):
        nonlocal was_away
        if not controller.user_logged_in:
            return
        # Keep the last online location through sleep or a brief Wi-Fi drop.
        # Error is not Disconnected: Proton may be retrying the chosen server.
        if current == "home":
            if was_away and not controller.connection_disconnected:
                controller.disconnect()
            was_away = False
        elif current == "away":
            was_away = True
            if controller.connection_disconnected:
                controller.connect_to_fastest_server()

    # The VPN widget is recreated when signing back in.
    if timer := getattr(controller, "network_policy_timer", None):
        GLib.source_remove(timer)
    controller.network_policy_timer = watch(update)


def launch(current):
    if current != "away":
        return
    # A second invocation would surface the existing window.
    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    (running,) = bus.call_sync(
        "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
        "NameHasOwner", GLib.Variant("(s)", ("proton.vpn.app.gtk",)),
        None, Gio.DBusCallFlags.NONE, -1, None,
    ).unpack()
    if not running:
        Gio.Subprocess.new([sys.argv[1], "--start-minimized"], Gio.SubprocessFlags.NONE)


if __name__ == "__main__":
    watch(launch)
    GLib.MainLoop().run()
