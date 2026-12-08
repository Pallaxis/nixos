{
  flake.modules.nixos.tv = {pkgs, ...}: {
    services = {
      # bigscreen seems to depend on this
      desktopManager.plasma6.enable = true;

      displayManager = {
        sddm = {
          enable = true;
          wayland.enable = true;
        };
        defaultSession = "plasma-bigscreen-wayland";
        sessionPackages = [pkgs.kdePackages.plasma-bigscreen];
      };
    };

    # another dependency
    qt.enable = true;

    # strips unneeded default packages
    environment.plasma6.excludePackages = with pkgs.kdePackages; [
      ark
      baloo-widgets
      discover
      dolphin
      dolphin-plugins
      elisa
      gwenview
      kate
      khelpcenter
      konsole
      ktexteditor
      okular
      plasma-browser-integration
      spectacle
    ];

    # something to do with the desktop portal
    xdg.portal.configPackages = [pkgs.kdePackages.plasma-bigscreen];

    # Bigscreen needs KDE Connect's QML modules on its import path. Add them
    # to the session environment instead of overriding the package, so the
    # cached plasma-bigscreen build can be used.
    environment.sessionVariables.QML2_IMPORT_PATH = [
      "${pkgs.kdePackages.kdeconnect-kde}/lib/qt-6/qml"
    ];

    # vacuum-tube: enable VAAPI. This is a cheap repack, not a compile.
    nixpkgs.overlays = [
      (final: prev: {
        vacuum-tube = prev.vacuum-tube.overrideAttrs (old: {
          installPhase = old.installPhase + ''
            wrapProgram $out/bin/VacuumTube \
              --prefix LD_LIBRARY_PATH : "${final.libva.out}/lib" \
              --add-flags "--ignore-gpu-blocklist --disable-gpu-driver-bug-workarounds --enable-zero-copy --enable-features=VaapiIgnoreDriverChecks"
          '';
        });
      })
    ];

    # unrelated to bigscreen
    environment.systemPackages = with pkgs; [
      vacuum-tube
      imv
      mpv
    ];
  };
}
