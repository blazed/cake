{
  adminUser,
  config,
  lib,
  ...
}:
{
  imports = [ ./keep-prune.nix ];

  environment.persistence."/keep" = lib.mkIf config.ephemeralRoot {
    hideMounts = true;
    directories = [
      "/root"
      {
        directory = "/var/cache/private";
        mode = "0700";
      }
      "/var/lib/bluetooth"
      "/var/lib/containers"
      "/var/lib/docker"
      "/var/lib/flatpak"
      "/var/lib/libvirt"
      "/var/lib/nixos"
      "/var/lib/systemd"
      "/var/lib/tailscale"
      "/var/lib/wireguard"
      "/var/log"
      {
        directory = "/var/lib/private";
        mode = "0700";
      }
    ];
    files = [
      "/etc/machine-id"
      "/etc/ssh/ssh_host_ed25519_key"
      "/etc/ssh/ssh_host_ed25519_key.pub"
      "/etc/ssh/ssh_host_rsa_key"
      "/etc/ssh/ssh_host_rsa_key.pub"
    ];

    users.${adminUser.name} = {
      directories = [
        ".agents"
        ".aws"
        ".backup/undo"
        ".cache/chromium"
        ".cache/monero-project"
        ".cache/mozilla"
        ".cache/mu"
        ".cache/nix"
        ".cache/nix-index"
        ".cache/nvim"
        ".cache/restic"
        ".cache/spotify"
        ".cache/umu"
        ".cache/zellij"
        ".cargo"
        ".claude"
        ".codex"
        ".config/LM Studio"
        {
          directory = ".config/Paseo";
          mode = "0700";
        }
        ".config/Proton"
        ".config/Signal"
        ".config/Slack"
        ".config/WowUpCf"
        ".config/bruno"
        ".config/chromium"
        ".config/discord"
        ".config/faugus-launcher"
        ".config/gcloud"
        ".config/gcx"
        ".config/gh"
        ".config/github-copilot"
        ".config/lutris"
        ".config/monero-project"
        ".config/obs-studio"
        ".config/opencode"
        ".config/pipewire"
        ".config/pulse"
        ".config/spotify"
        ".config/vesktop"
        ".config/warcraftlogs"
        ".factorio"
        ".gemini"
        ".gnupg"
        ".lmstudio"
        ".local/share/Steam"
        ".local/share/TelegramDesktop"
        ".local/share/atuin"
        ".local/share/containers"
        ".local/share/direnv"
        ".local/share/faugus-launcher"
        ".local/share/fish"
        ".local/share/flatpak"
        ".local/share/keyrings"
        ".local/share/lutris"
        ".local/share/nix"
        ".local/share/proton-pass-cli"
        ".local/share/umu"
        ".local/share/vulkan"
        ".local/share/zoxide"
        ".local/state/pipewire/media-session.d"
        ".local/state/wireplumber"
        ".mail"
        ".mozilla"
        ".omp"
        {
          directory = ".paseo";
          mode = "0700";
        }
        ".pi"
        ".steam"
        ".terraform.d"
        ".var"
        ".wine"
        "Documents"
        "Downloads"
        "Faugus"
        "Games"
        "Photos"
        "Pictures"
        "code"
      ];
      files = [
        ".claude.json"
        ".cockroachsql_history"
        ".config/nushell/history.txt"
        ".kube/config"
        ".lmstudio-home-pointer"
        ".ssh/known_hosts"
      ];
    };
  };
}
