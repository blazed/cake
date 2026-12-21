{
  adminUser,
  config,
  lib,
  ...
}:
{
  age.secrets = {
    restic-env = {
      file = ../secrets/restic-env.age;
      owner = "1447";
    };
    restic-pw = {
      file = ../secrets/restic-password.age;
      owner = "1447";
    };
  };

  # The shared repository's prune cache can fill the tmpfs root.
  environment.persistence."/keep".directories = lib.mkIf config.ephemeralRoot [
    {
      directory = "/var/cache/restic-backups-remote-prune";
      mode = "0700";
    }
  ];

  services.restic = {
    backups = {
      remote = {
        paths = [
          "/home/${adminUser.name}/.factorio"
          "/home/${adminUser.name}/Documents"
          "/home/${adminUser.name}/Faugus/battlenet/drive_c/Program Files (x86)/World of Warcraft/_retail_/Interface"
          "/home/${adminUser.name}/Faugus/battlenet/drive_c/Program Files (x86)/World of Warcraft/_retail_/WTF"
          "/home/${adminUser.name}/Photos"
          "/home/${adminUser.name}/Pictures"
          "/home/${adminUser.name}/code"
        ];
        environmentFile = "/run/agenix/restic-env";
        passwordFile = "/run/agenix/restic-pw";
        repository = "s3:http://storage01:3900/computer-backups";
        initialize = true;
        timerConfig.OnCalendar = "00/2:00";
        timerConfig.RandomizedDelaySec = "30m";
        extraBackupArgs = [
          "--retry-lock=10m"
          # Stay on each explicit backup root, skipping nested mounts such as NFS.
          "--one-file-system"
          # Avoid triggering the workstation automount even when storage01 is offline.
          "--exclude=\"/home/${adminUser.name}/Documents/nfs/blazed\""
          "--exclude-caches"
          "--exclude=\".arduino/data/packages\""
          "--exclude=\".arduino/downloads\""
          "--exclude=\".cache/huggingface/hub\""
          "--exclude=\".devenv\""
          "--exclude=\".direnv\""
          "--exclude=\".mypy_cache\""
          "--exclude=\".next\""
          "--exclude=\".pnpm-store\""
          "--exclude=\".pytest_cache\""
          "--exclude=\".ruff_cache\""
          "--exclude=\".terraform\""
          "--exclude=\".tox\""
          "--exclude=\".venv\""
          "--exclude=\"__pycache__\""
          "--exclude=\"auxiliary/EMERGENCY_BALLAST\""
          "--exclude=\"go/pkg/mod\""
          "--exclude=\"node_modules/*\""
          "--exclude=\"result\""
          "--exclude=\"target\""

          # Preserve blueprints, settings and active mods alongside saves.
          "--exclude=\".factorio/mods-backup*\""
          "--exclude=\".factorio/temp\""
          "--exclude=\".factorio/crop-cache.dat\""
          "--exclude=\".factorio/*.log\""
        ];
      };

      remote-prune = {
        inherit (config.services.restic.backups.remote) environmentFile passwordFile repository;
        createWrapper = false;
        timerConfig = {
          OnCalendar = "Sun *-*-* 05:00:00";
          Persistent = true;
          RandomizedDelaySec = "15m";
        };
        pruneOpts = [
          "--retry-lock=10m"
          "--host=${config.networking.hostName}"
          "--group-by=host"
          "--keep-hourly=24"
          "--keep-daily=7"
          "--keep-weekly=4"
          "--keep-monthly=12"
        ];
      };
    };
  };
}
