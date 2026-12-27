{
  hostName,
  lib,
  pkgs,
  ...
}:
let
  amelia = hostName == "amelia";
  app = pkgs.proton-vpn.overrideAttrs (old: {
    # Match the Python distribution name used by the metadata check.
    pname = "proton-vpn-gtk-app";
    # The GTK app is single-instance and has no connect/disconnect command line.
    # Install the network policy at its normal signed-in startup hook instead.
    postInstall =
      old.postInstall
      + lib.optionalString amelia ''
        gtk=$out/${pkgs.python3.sitePackages}/proton/vpn/app/gtk
        cp ${./protonvpn_network.py} "$gtk/protonvpn_network.py"
        patch "$gtk/widgets/main/main_widget.py" < ${./protonvpn-network.patch}
      '';
  });
  python = pkgs.python3.withPackages (p: [ p.pygobject3 ]);
in
{
  home.packages = [ app ];

  systemd.user.services.protonvpn-network = lib.mkIf amelia {
    Unit = {
      Description = "Start Proton VPN away from trusted Wi-Fi";
      # Niri exports WAYLAND_DISPLAY before this target is reached.
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Install.WantedBy = [ "graphical-session.target" ];
    Service = {
      Environment = "GI_TYPELIB_PATH=${pkgs.networkmanager}/lib/girepository-1.0";
      ExecStart = "${python}/bin/python ${./protonvpn_network.py} ${app}/bin/protonvpn-app";
      Restart = "on-failure";
    };
  };
}
