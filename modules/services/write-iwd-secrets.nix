{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.services.write-iwd-secrets;
in
{
  options.services.write-iwd-secrets = {
    enable = mkEnableOption "write iwd network secrets";
  };

  config = mkIf cfg.enable {
    systemd.services.write-iwd-secrets = {
      description = "iwd secrets";
      enable = true;
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = "yes";
      };
      script = ''
        export PATH=${pkgs.jq}/bin''${PATH:+:}$PATH
        umask u=rw,g=,o=
        SECRETS=/run/agenix/wifi-networks
        mkdir -p /var/lib/iwd
        if [ ! -e "$SECRETS" ]; then
          echo "WARNING - no wifi network secrets at $SECRETS"
          exit 0
        fi
        OIFS="$IFS"
        IFS=$'\n'
        for file in $(jq -r ". | keys | .[]" "$SECRETS"); do
            SSID="$(basename "$file" .psk)"
            PreSharedKey="$(jq -r ".\"$file\".PreSharedKey" "$SECRETS")"
            Passphrase="$(jq -r ".\"$file\".Passphrase" "$SECRETS")"
            # iwd requires hex names for SSIDs outside [A-Za-z0-9 _-].
            if printf '%s' "$SSID" | LC_ALL=C grep -q '[^a-zA-Z0-9 _-]'; then
              file="=$(printf '%s' "$SSID" | od -A n -v -t x1 | tr -d ' \n').psk"
            fi
            echo Writing wifi network secrets to /var/lib/iwd/"$file"
            cat<<EOF>/var/lib/iwd/"$file"
        [Security]
        PreSharedKey=$PreSharedKey
        Passphrase=$Passphrase
        EOF
        done
      '';
      wantedBy = [ "network.target" ];
    };
  };
}
