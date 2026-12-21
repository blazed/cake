{ inputs, ... }:
{
  perSystem =
    { pkgs, system, ... }:
    let
      piNode = import ../users/profiles/pi/node-package.nix { inherit pkgs inputs; };
    in
    {
      checks = pkgs.lib.optionalAttrs (system == "x86_64-linux") {
        agent-ws = pkgs.callPackage ../tests/agent-ws.nix { inherit inputs; };
        router = pkgs.callPackage ../tests/router.nix { inherit inputs; };
        btrfs-on-luks = pkgs.callPackage ../tests/btrfs-on-luks.nix { };
        jail-leak-audit = pkgs.callPackage ../tests/jail-leak-audit.nix { inherit inputs; };
        jail-jj-workspace = pkgs.callPackage ../tests/jail-jj-workspace.nix { inherit inputs; };
        pi-extensions = pkgs.callPackage ../users/profiles/pi/extension-check.nix { inherit piNode; };
      };
    };
}
