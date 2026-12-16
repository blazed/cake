{
  config,
  lib,
  pkgs,
  adminUser,
  ...
}:
{
  publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIK+8agqRVuV1n98C5FMuzJEBl+EHQo63q+swioLs2pbE";

  imports = [
    ../../profiles/admin-user/user.nix
    ../../profiles/hardware/framework-desktop.nix
    ../../profiles/disk/btrfs-on-luks.nix
    ../../profiles/ai.nix
    ../../profiles/frigate.nix
    ../../profiles/k3s-agent.nix
    ../../profiles/server.nix
    ../../profiles/state.nix
    ../../profiles/tailscale.nix
    ../../profiles/uuid_disk_crypt.nix
  ];

  age.secrets = {
    frigate-camera-env = {
      file = ../../secrets/margot/frigate-camera-env.age;
    };
    huggingface-env = {
      file = ../../secrets/margot/huggingface-env.age;
    };
    k3s-token = {
      file = ../../secrets/k3s/token.age;
    };
    k3s-node-lifecycle = {
      file = ../../secrets/k3s/node-lifecycle-kubeconfig.age;
    };
    ts = {
      file = ../../secrets/ts.age;
      owner = "1447";
    };
  };

  systemd.services.llama-swap.serviceConfig.EnvironmentFile = [
    config.age.secrets.huggingface-env.path
  ];

  services.k3s.serverAddr = "https://10.0.10.10:6443";
  services.k3s.settings.node-label."exsules.com/lan-l2" = "true";

  users.users.${adminUser.name}.shell = lib.mkForce pkgs.bashInteractive;

  boot.initrd.availableKernelModules = [
    "igc"
    "nvme"
    "ahci"
    "usbhid"
  ];

  system.autoUpgrade = {
    enable = true;
    flake = "github:blazed/cake";
    allowReboot = true;
    dates = "03:00";
    randomizedDelaySec = "5min";
    enableSentinel = true;
  };
}
