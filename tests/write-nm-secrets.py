"""Run with the write-nm-secrets service's Python and GI_TYPELIB_PATH."""

import sys
from pathlib import Path
from tempfile import TemporaryDirectory

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "modules/services"))
from write_nm_secrets import GLib, NM, write_profiles

with TemporaryDirectory() as tmp:
    directory = Path(tmp)
    unrelated = directory / "manual.nmconnection"
    unrelated.write_text("unmanaged")
    ssid = "Café / 1;2;"
    password = r"  test\me;=123"
    networks = {ssid + ".psk": {"Passphrase": password}}
    write_profiles(networks, directory)
    profile, = directory.glob("cake-*.nmconnection")
    assert profile.stat().st_mode & 0o777 == 0o600

    def read():
        keyfile = GLib.KeyFile.new()
        keyfile.load_from_file(str(profile), 0)
        conn = NM.keyfile_read(keyfile, tmp, 0)
        assert conn.verify()
        assert conn.get_setting_connection().get_autoconnect()
        assert conn.get_setting_wireless().get_ssid().get_data() == ssid.encode()
        return conn.get_setting_wireless_security().get_psk()

    assert read() == password
    rotated = {ssid + ".psk": {"PreSharedKey": "ab" * 32}}
    for invalid in ({"Passphrase": "short"}, {"PreSharedKey": "ab" * 31}):
        try:
            write_profiles({**rotated, "bad.psk": invalid}, directory)
        except ValueError:
            pass
        else:
            raise AssertionError("Accepted invalid PSK")
    assert read() == password
    write_profiles(rotated, directory)
    assert read() == "ab" * 32
    similar = directory / "cake-wifi-personal-home-5ghz-wifi-access-point.nmconnection"
    similar.write_text("manual")
    write_profiles({}, directory)
    assert similar.read_text() == "manual"
    assert not profile.exists() and unrelated.read_text() == "unmanaged"
