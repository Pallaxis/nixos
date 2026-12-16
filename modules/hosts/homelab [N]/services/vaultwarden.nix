{
  flake.modules.nixos.homelab = {config, lib, pkgs, ...}: let
    vaultwarden = config.services.vaultwarden;
    exportVault = pkgs.writeShellScript "export-vaultwarden" ''
      set -euo pipefail
      cd /var/lib/vaultwarden
      tmp=$(${pkgs.coreutils}/bin/mktemp -d)
      trap '${pkgs.coreutils}/bin/rm -rf -- "$tmp"' EXIT
      ${pkgs.sqlite}/bin/sqlite3 -readonly db.sqlite3 ".backup '$tmp/db.sqlite3'"
      files=()
      for file in attachments sends config.json rsa_key.*; do
        if [[ -e "$file" ]]; then files+=("$file"); fi
      done
      ${pkgs.gnutar}/bin/tar -cf - "''${files[@]}" -C "$tmp" db.sqlite3
    '';
  in {
    services.vaultwarden = {
      enable = true;
      domain = "vaultwarden.panthera-court.ts.net";
      config = {
        ROCKET_ADDRESS = "127.0.0.1";
        ROCKET_PORT = 8222;
      };
    };

    homelab.tailscale.httpsServices = lib.mkIf vaultwarden.enable {
      vaultwarden = "http://${vaultwarden.config.ROCKET_ADDRESS}:${toString vaultwarden.config.ROCKET_PORT}";
    };

    home-manager.users.henry = lib.mkIf vaultwarden.enable {
      # systemd removes the private runtime directory when the Restic job ends.
      services.restic.backups.remoteBackup.dynamicFilesFrom = ''
        set -eu
        umask 077
        /run/wrappers/bin/sudo -n -u vaultwarden ${exportVault} > "$RUNTIME_DIRECTORY/vaultwarden.tar"
        printf '%s\n' "$RUNTIME_DIRECTORY/vaultwarden.tar"
      '';
    };
  };
}
