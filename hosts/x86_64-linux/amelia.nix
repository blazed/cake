{
  adminUser,
  config,
  lib,
  pkgs,
  self,
  ...
}:
let
  chargeLimit = pkgs.writeShellScript "charge-limit" ''
    set -eu
    threshold=/sys/class/power_supply/BAT1/charge_control_end_threshold
    online=/sys/class/power_supply/ACAD/online
    if [[ $1 == toggle && $(<"$threshold") != 100 && $(<"$online") == 1 ]]; then
      echo 100 > "$threshold"
      # An unplug event may have raced the write.
      if [[ $(<"$online") == 1 ]]; then exit 0; fi
    fi
    echo 80 > "$threshold"
  '';
  toggleCharge = pkgs.writeShellScript "toggle-full-charge" ''
    notify=${pkgs.libnotify}/bin/notify-send
    if ! /run/wrappers/bin/sudo -n ${chargeLimit} toggle; then
      "$notify" -u critical "Could not change battery charge limit"
    elif [[ $(</sys/class/power_supply/BAT1/charge_control_end_threshold) == 100 ]]; then
      "$notify" "Charging to 100% until unplugged or restarted"
    elif [[ $(</sys/class/power_supply/ACAD/online) == 0 ]]; then
      "$notify" "Charge limit: 80%" "Plug in before enabling a full charge."
    else
      "$notify" "Charge limit restored to 80%"
    fi
  '';
in
{
  publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHFFeGviKto0uzeSJBZglLrAQmpwGqIQie61A6MqmiOT";

  imports = [
    ../../profiles/admin-user/home-manager.nix
    ../../profiles/admin-user/user.nix
    ../../profiles/disk/btrfs-on-luks.nix
    ../../profiles/greeter.nix
    ../../profiles/hardware/usbcore.nix
    ../../profiles/hardware/framework-13-amd.nix
    ../../profiles/home-manager.nix
    ../../profiles/laptop.nix
    ../../profiles/restic-backup.nix
    ../../profiles/state.nix
    ../../profiles/tailscale.nix
    ../../profiles/zram.nix
  ];

  environment.systemPackages = [ self.packages.x86_64-linux.gnd ];

  networking.networkmanager.wifi.backend = lib.mkForce "wpa_supplicant";
  networking.wireless.iwd.enable = lib.mkForce false;
  services.write-iwd-secrets.enable = lib.mkForce false;
  services.write-nm-secrets.enable = true;

  # Miracast control and DHCP only on Wi-Fi Direct group interfaces.
  networking.firewall.interfaces."p2p-+" = {
    allowedTCPPorts = [ 7236 ];
    allowedUDPPorts = [ 67 ];
  };

  # Remove when pinned nixpkgs includes NixOS/nixpkgs#605052. Without this,
  # NetworkManager misses DeviceFound signals from the sandboxed supplicant.
  services.dbus.packages = [
    (pkgs.writeTextDir "share/dbus-1/system.d/nm-wpa_supplicant.conf" ''
      <!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-BUS Bus Configuration 1.0//EN"
       "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
      <busconfig>
        <policy group="wpa_supplicant">
          <allow send_destination="org.freedesktop.NetworkManager" send_type="signal"/>
        </policy>
      </busconfig>
    '')
  ];

  systemd.services.charge-limit = {
    description = "Restore the 80% battery charge limit";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${chargeLimit} reset";
    };
  };
  services.udev.extraRules = ''
    ACTION=="change", SUBSYSTEM=="power_supply", KERNEL=="ACAD", ENV{POWER_SUPPLY_ONLINE}=="0", RUN+="${chargeLimit} reset"
  '';
  security.sudo.extraRules = [
    {
      users = [ adminUser.name ];
      runAs = "root";
      commands = [
        {
          command = "${chargeLimit} toggle";
          options = [
            "NOPASSWD"
            "NOSETENV"
          ];
        }
      ];
    }
  ];

  greeter.defaultSession = "niri";

  boot.loader.systemd-boot.memtest86.enable = true;

  age.secrets = {
    id_ed25519 = {
      file = ../../secrets/id_ed25519.age;
      owner = "${toString adminUser.uid}";
      path = "/home/${adminUser.name}/.ssh/id_ed25519";
    };
    wifi-networks = {
      file = ../../secrets/wifi-networks.age;
    };
    copilot-apps-json = {
      file = ../../secrets/copilot-apps-json.age;
      owner = "${toString adminUser.uid}";
      path = "/home/${adminUser.name}/.config/github-copilot/apps.json";
    };
    anthropic-api-key = {
      file = ../../secrets/anthropic-api-key.age;
      owner = "${toString adminUser.uid}";
    };
    command-code-api-key = {
      file = ../../secrets/command-code-api-key.age;
      owner = "${toString adminUser.uid}";
    };
    exa-api-key = {
      file = ../../secrets/exa-api-key.age;
      owner = "${toString adminUser.uid}";
    };
  };

  home-manager = {
    users.${adminUser.name} = {
      imports = [
        ../../users/profiles/workstation.nix
      ];
      programs.dank-material-shell.settings.batteryChargeLimit = 80;
      xdg.desktopEntries.toggle-full-charge = {
        name = "Toggle Full Charge";
        comment = "Allow charging to 100% until unplugged, or restore the 80% limit";
        icon = "battery-full-charging";
        exec = "${toggleCharge}";
        categories = [ "Utility" ];
      };
      programs.git.settings.user.signingKey = config.age.secrets.id_ed25519.path;
      programs.jujutsu.settings.signing = {
        behavior = "own";
        backend = "ssh";
        key = config.age.secrets.id_ed25519.path;
      };
    };
  };
}
