{inputs, ...}: {
  flake.modules.nixos.gaming = {pkgs, ...}: {
    home-manager.sharedModules = [
      inputs.self.modules.homeManager.gaming
    ];

    programs = {
      steam = {
        enable = true;
        gamescopeSession.enable = true;
        protontricks.enable = true;
        extraCompatPackages = with pkgs; [
          proton-ge-bin
        ];
      };
      gamescope = {
        enable = true;
        # NixOS/nixpkgs#523200 (setuid bubblewrap) is fixed upstream, so the
        # capability can be enabled again.
        capSysNice = true;
      };
    };

    environment.systemPackages = with pkgs; [
      # gamma-launcher
      protonup-ng
      wineWow64Packages.stagingFull
      winetricks
    ];
  };

  flake.modules.homeManager.gaming = {pkgs, ...}: {
    programs = {
      vesktop.enable = true;
      lutris = {
        enable = true;
        extraPackages = with pkgs; [
          umu-launcher
        ];
        protonPackages = [
          pkgs.proton-ge-bin
        ];
      };
      mangohud.enable = true;
    };
    xdg.configFile."gamescope/scripts/stutter-fix.lua".text = ''
      function info(text)
        gamescope.log(gamescope.log_priority.info, text)
      end

      -- TODO: Disabling DRM explicit sync fixed Warframe stutter. Retest without this
      -- workaround after Gamescope or NVIDIA updates and remove it if playback stays smooth.
      info("drm_debug_disable_explicit_sync: " .. tostring(gamescope.convars.drm_debug_disable_explicit_sync.value) .. " -> " .. tostring(true))
      gamescope.convars.drm_debug_disable_explicit_sync.value = true
    '';
  };
}
