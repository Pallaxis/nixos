{
  flake.modules.homeManager.restic = {
    config,
    lib,
    osConfig,
    pkgs,
    ...
  }: let
    resticHost = "137.23.31.130";
    requiresDock = osConfig.networking.hostName == "thinkpad";
    backup = config.services.restic.backups.remoteBackup;
    retryLock = "--retry-lock=5m";
    dockReady = pkgs.writeShellScript "restic-dock-ready" ''
      interface=enp0s20f0u2u4
      [[ -r "/sys/class/net/$interface/carrier" ]] || exit 1
      read -r carrier < "/sys/class/net/$interface/carrier" || exit 1
      [[ "$carrier" == 1 ]] || exit 1
      route=$(${pkgs.iproute2}/bin/ip -o -4 route get ${resticHost} 2>/dev/null) || exit 1
      [[ "$route" == *" dev $interface "* ]]
    '';
    resticWrapper = pkgs.writeShellScriptBin "restic" ''
      # Wraps restic so i don't need to source a .env file
      export RESTIC_REPOSITORY_FILE="${config.sops.secrets.restic-remote-repo.path}"
      export RESTIC_PASSWORD_FILE="${config.sops.secrets.restic-password.path}"

      exec ${pkgs.restic}/bin/restic "$@"
    '';
  in {
    sops.secrets = {
      # used for wrapper
      restic-remote-repo = {};
      restic-password = {};

      restic-ssh-key = {};
      restic-known-hosts = {};
    };

    programs.ssh = {
      enable = true;
      enableDefaultConfig = false;

      settings."restic-oracle" = {
        hostname = resticHost;
        user = "ubuntu";
        identityFile = config.sops.secrets.restic-ssh-key.path;
        # Use the backup key directly and keep it out of the development agent.
        identityAgent = "none";
        addKeysToAgent = "no";
        identitiesOnly = true;
        userKnownHostsFile = config.sops.secrets.restic-known-hosts.path;
        connectTimeout = 30;
        serverAliveInterval = 60;
        serverAliveCountMax = 3;
      };
    };

    services.restic = {
      enable = true;
      backups = {
        remoteBackup = {
          paths = [config.home.homeDirectory];
          repository = "sftp:restic-oracle:/srv/restic";
          passwordFile = config.sops.secrets.restic-password.path;
          exclude = [
            ".cache/"
            ".config/vesktop/sessionData/Cache/"
            ".config/vesktop/sessionData/Code Cache/"
            ".local/share/BeamNG/BeamNG.drive/current/temp/"
            ".local/share/Steam/"
            ".local/share/Trash/"
            ".local/share/baloo/"
            ".local/share/containers/"
            ".local/share/lutris/runtime/"
            ".local/share/nvim/lazy/"
            ".local/share/raven/**/drive_c/Games/"
            ".local/share/umu/steamrt3/"
            ".local/state/agent-sandbox/"
            ".npm/_cacache/"
            "Downloads/*.iso"
            "downloads/"
            "backup/"
            "git/"
            "projects/work/"
            "work/firmware/"
            "work/burnin/"
            "go/"
            "games/"
          ];
          timerConfig = {
            OnCalendar = "Daily";
            Persistent = true;
          };
          extraBackupArgs = [retryLock];
          backupPrepareCommand = lib.mkIf requiresDock ''
            until ${dockReady}; do
              ${pkgs.coreutils}/bin/sleep 60
            done
          '';
          backupCleanupCommand = ''
            # Track actual attempts in the user session, independent of time offline.
            counter="$XDG_RUNTIME_DIR/restic-remote-backup-failures"
            if [[ "$SERVICE_RESULT" == success ]]; then
              printf '0\n' > "$counter"
              exit 0
            fi

            ${lib.optionalString requiresDock ''
              # A dock disconnect during a backup is an offline period.
              ${dockReady} || exit 0
            ''}
            failures=0
            if [[ -f "$counter" ]]; then
              read -r failures < "$counter"
            fi
            (( failures < 3 )) || exit 0
            failures=$((failures + 1))
            printf '%s\n' "$failures" > "$counter"
            (( failures == 3 )) || exit 0

            message="This device's Restic backup job failed three attempts in a row. Check the backup service journal for details."
            printf '%s\n' "$message" >&2
            ${lib.optionalString config.services.dunst.enable ''
              ${pkgs.coreutils}/bin/timeout 10 ${pkgs.dunst}/bin/dunstify \
                --app-name=Restic --stack-tag=restic-remote-backup \
                "Restic backup needs attention" "$message" || true
            ''}
          '';
          pruneOpts = [
            retryLock
            "--keep-last 10"
          ];
          checkOpts = [retryLock];
        };
      };
    };

    systemd.user.services."restic-backups-remoteBackup" = {
      Unit = {
        # Let an in-flight backup finish without blocking Home Manager activation.
        X-SwitchMethod = "keep-old";
        Wants = ["sops-nix.service"];
        After = ["sops-nix.service"];
      };
      Service = {
        # ExecStartPre waits for the dock on ThinkPad. Clear stale locks before backup.
        ExecStart = lib.mkBefore ["${lib.getExe backup.package} unlock"];
        Restart = "on-failure";
        RestartSec = "5min";
      };
    };

    # TODO: setup a rest server for faster transfers & over https
    # https://github.com/restic/rest-server

    home.packages = [resticWrapper];
  };
}
