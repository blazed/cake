{
  perSystem =
    { pkgs, ... }:
    let
      inherit (pkgs)
        stdenv
        lib
        writeShellApplication
        buildEnv
        fire
        hostname
        pass
        ;

      launch = writeShellApplication {
        name = "launch";
        runtimeInputs = [ fire ];
        text = ''
          cmd=$*
          if [ -z "$cmd" ]; then
            read -r cmd
          fi
          echo "fire $cmd" | ${stdenv.shell}
        '';
      };

      update-wireguard-keys = writeShellApplication {
        name = "update-wireguard-keys";
        runtimeInputs = [
          hostname
          pass
        ];
        text = ''
          IFS=$'\n'
          HN="$(hostname)"
          for KEY in $(find "$PASSWORD_STORE_DIR"/vpn/wireguard/"$HN"/ -type f -print0 | xargs -0 -I{} basename {}); do
            KEYNAME=$(basename "$KEY" .gpg)
            echo "Ensure wireguard key \"$KEYNAME\" is available"
            pass show "vpn/wireguard/$HN/$KEYNAME" | sudo tee /var/lib/wireguard/"$KEYNAME" > /dev/null
            sudo chmod 0600 /var/lib/wireguard/"$KEYNAME"
          done
        '';
      };
    in
    {
      packages = {
        scripts = buildEnv {
          name = "scripts";
          paths = [
            launch
            update-wireguard-keys
          ];
          meta.platforms = lib.platforms.linux;
        };
      };
    };
}
