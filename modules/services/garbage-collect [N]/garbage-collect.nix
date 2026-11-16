let
  keepGenerations = 10;
in {
  flake.modules.nixos.garbageCollect = {pkgs, ...}: {
    # Keep the last N system generations as rollback candidates (count-based, not age-based).
    # This only prunes profile generation links; it does not run store garbage collection.
    systemd.services.prune-system-generations = {
      description = "Prune old NixOS system generations, keeping the last ${toString keepGenerations}";
      serviceConfig = {
        Type = "oneshot";
        User = "root";
        ExecStart = "${pkgs.nix}/bin/nix-env --profile /nix/var/nix/profiles/system --delete-generations +${toString keepGenerations}";
      };
    };

    systemd.timers.prune-system-generations = {
      wantedBy = ["timers.target"];
      timerConfig = {
        OnCalendar = "weekly";
        Persistent = true;
      };
    };

    nix = {
      # Space/pressure-based store GC. No --delete-older-than so old but still-rooted/kept
      # generations are not removed just for being old.
      gc = {
        automatic = true;
        dates = "weekly";
        options = "";
      };

      # Deduplicate identical files in the store.
      optimise = {
        automatic = true;
        dates = ["weekly"];
      };

      settings = {
        # Trigger GC when free space is low and free up to a comfortable buffer.
        min-free = 50 * 1024 * 1024 * 1024; # 50 GiB
        max-free = 100 * 1024 * 1024 * 1024; # 100 GiB

        # Preserve outputs/derivations for live roots to improve rebuild reuse (uses more disk).
        keep-outputs = true;
        keep-derivations = true;
      };
    };
  };
}
