{
  config,
  lib,
  pkgs,
  ...
}:
let
  python = pkgs.python3.withPackages (p: [ p.pygobject3 ]);
  nm = config.networking.networkmanager;
  secret = config.age.secrets.wifi-networks;
  update = pkgs.writeShellScript "update-nm-profiles" ''
    set -eu
    ${python}/bin/python ${./write_nm_secrets.py} "$1" /run/NetworkManager/system-connections
    # A secret-only switch can leave NetworkManager running.
    if ${pkgs.systemd}/bin/systemctl is-active --quiet NetworkManager.service; then
      ${nm.package}/bin/nmcli connection reload
    fi
  '';
  load = "${update} ${lib.escapeShellArg secret.path}";
in
{
  options.services.write-nm-secrets.enable = lib.mkEnableOption "runtime NetworkManager Wi-Fi profiles";

  config = lib.mkIf config.services.write-nm-secrets.enable {
    assertions = [
      {
        assertion = nm.enable && !config.services.write-iwd-secrets.enable;
        message = "Use write-nm-secrets with NetworkManager instead of write-iwd-secrets.";
      }
    ];
    systemd.services.write-nm-secrets = {
      description = "Generate runtime NetworkManager Wi-Fi profiles";
      wantedBy = [ "NetworkManager.service" ];
      before = [ "NetworkManager.service" ];
      reloadTriggers = [ secret.file ];
      environment.GI_TYPELIB_PATH = "${nm.package}/lib/girepository-1.0";
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = load;
        ExecReload = load;
        ExecStop = "${update} --clear";
        UMask = "0077";
      };
    };
  };
}
