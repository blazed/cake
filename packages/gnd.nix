{ gnome-network-displays, writeShellApplication }:
let
  displays = gnome-network-displays.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      ../patches/gnome-network-displays-modes.patch
      ../patches/gnome-network-displays-va.patch
    ];
    postPatch = (old.postPatch or "") + ''
      $CC -Isrc/wfd ${../tests/gnd-modes.c} src/wfd/wfd-{video-codec,resolution}.c \
        $(pkg-config --cflags --libs gobject-2.0) -o check-modes
      ./check-modes
    '';
  });
in
writeShellApplication {
  name = "gnd";
  text = ''
    usage() {
      echo 'Usage: gnd [--quality | --smooth | --force-60]
    Default: prefer advertised 1080p60, then 1080p30, then 720p60.
    --quality   Prefer 1080p30
    --smooth    Prefer 720p60
    --force-60  Request 1080p60 at 10 Mbps even when not advertised
    Close GNOME Network Displays before changing modes.'
    }
    if (( $# > 1 )); then usage >&2; exit 2; fi
    case "''${1-}" in
      "") export GND_MODE=auto ;;
      --quality|--smooth|--force-60) export GND_MODE="''${1#--}" ;;
      -h|--help) usage; exit 0 ;;
      *) usage >&2; exit 2 ;;
    esac
    exec ${displays}/bin/gnome-network-displays
  '';
}
