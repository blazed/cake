"""Convert the shared agenix Wi-Fi JSON into volatile NetworkManager keyfiles."""

import json
import re
import sys
import uuid
from pathlib import Path
from tempfile import TemporaryDirectory

import gi

gi.require_version("NM", "1.0")
from gi.repository import GLib, NM


def profile(name, credentials):
    ssid = name.removesuffix(".psk")
    if not name.endswith(".psk") or not 1 <= len(ssid.encode()) <= 32 or "\0" in ssid:
        raise ValueError
    psk = credentials.get("Passphrase")
    if not psk:
        psk = credentials.get("PreSharedKey")
        if not isinstance(psk, str) or not re.fullmatch(r"[0-9a-fA-F]{64}", psk):
            raise ValueError
    if not isinstance(psk, str) or "\0" in psk or not NM.utils_wpa_psk_valid(psk):
        raise ValueError

    uid = str(uuid.uuid5(uuid.NAMESPACE_URL, "cake:wifi:" + ssid))
    conn = NM.SimpleConnection.new()
    conn.add_setting(NM.SettingConnection(id=ssid, uuid=uid, type="802-11-wireless"))
    conn.add_setting(NM.SettingWireless(ssid=GLib.Bytes.new(ssid.encode())))
    conn.add_setting(NM.SettingWirelessSecurity(key_mgmt="wpa-psk", psk=psk))
    conn.normalize()
    return f"cake-wifi-{uid}.nmconnection", NM.keyfile_write(conn, 0).to_data()[0]


def write_profiles(networks, directory):
    # Validate every entry before replacing any working profile.
    profiles = dict(profile(name, data) for name, data in networks.items())
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    with TemporaryDirectory(dir=directory) as staging:
        for name, content in profiles.items():
            tmp = Path(staging) / name
            tmp.touch(mode=0o600)
            tmp.write_text(content)
            tmp.replace(directory / name)
    for path in directory.glob("cake-wifi-*.nmconnection"):
        uid = path.stem.removeprefix("cake-wifi-")
        if path.name not in profiles and re.fullmatch(
            r"[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}", uid
        ):
            path.unlink()


if __name__ == "__main__":
    try:
        source, directory = sys.argv[1:]
        networks = {} if source == "--clear" else json.loads(Path(source).read_text())
        write_profiles(networks, Path(directory))
    except (ValueError, TypeError, AttributeError, GLib.Error):
        sys.exit("Invalid Wi-Fi secret; check SSIDs and WPA credentials")
