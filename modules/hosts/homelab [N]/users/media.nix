{
  flake.modules.nixos.homelab = {pkgs, ...}: {
    users.users.media = {
      isNormalUser = true;
      hashedPassword = "!";
      shell = "${pkgs.shadow}/bin/nologin";
    };

    services.openssh.settings.DenyUsers = ["media"];

    services.displayManager = {
      autoLogin = {
        enable = true;
        user = "media";
      };
      sddm.autoLogin.relogin = true;
    };

    home-manager.users.media = {config, lib, osConfig, ...}: let
      desktopClosure = pkgs.closureInfo {
        rootPaths = [osConfig.system.path config.home.path pkgs.kdePackages.plasma-bigscreen];
      };
    in {
      home.stateVersion = "26.05";
      programs.brave-origin.enable = true;

      home.activation.disableKRunner = lib.hm.dag.entryAfter ["writeBoundary"] ''
        run ${lib.getExe' pkgs.kdePackages.kconfig "kwriteconfig6"} \
          --file "${config.xdg.configHome}/kdeglobals" \
          --group "KDE Action Restrictions" --key run_command --type bool false
      '';

      home.activation.disableAutomaticScreenLock = lib.hm.dag.entryAfter ["writeBoundary"] ''
        for key in Autolock LockOnResume; do
          run ${lib.getExe' pkgs.kdePackages.kconfig "kwriteconfig6"} \
            --file "${config.xdg.configHome}/kscreenlockerrc" \
            --group Daemon --key "$key" --type bool false
        done
      '';

      # shortcut: covers the installed Milou search providers, recheck krunner --list after upgrades.
      xdg.configFile.krunnerrc.text = ''
        [Plugins]
        baloosearchEnabled=false
        calculatorEnabled=false
        helprunnerEnabled=false
        krunner_appstreamEnabled=false
        krunner_bookmarksrunnerEnabled=false
        krunner_charrunnerEnabled=false
        krunner_colorsEnabled=false
        krunner_dictionaryEnabled=false
        krunner_katesessionsEnabled=false
        krunner_keysEnabled=false
        krunner_killEnabled=false
        krunner_konsoleprofilesEnabled=false
        krunner_kwinEnabled=false
        krunner_placesrunnerEnabled=false
        krunner_plasma-desktopEnabled=false
        krunner_powerdevilEnabled=false
        krunner_recentdocumentsEnabled=false
        krunner_servicesEnabled=false
        krunner_sessionsEnabled=false
        krunner_shellEnabled=false
        krunner_spellcheckEnabled=false
        krunner_systemsettingsEnabled=false
        krunner_webshortcutsEnabled=false
        locationsEnabled=false
        org.kde.activities2Enabled=false
        org.kde.datetimeEnabled=false
        unitconverterEnabled=false
        windowsEnabled=false
      '';

      # Bigscreen 6.8 reads an exclusion list, generated here from the TV app allowlist.
      xdg.configFile."applications-blacklistrc".source = pkgs.runCommand "tv-applications-blacklistrc" {} ''
        printf '%s\n' brave-origin com.moonlight_stream.Moonlight systemsettings VacuumTube | sort -u > allowed
        while IFS= read -r package; do
          if [ -d "$package/share/applications" ]; then
            find -L "$package/share/applications" -name '*.desktop' -printf '%f\n'
          fi
        done < ${desktopClosure}/store-paths | sed 's/\.desktop$//' | sort -u > installed
        diff -u allowed <(comm -12 allowed installed)
        {
          echo '[Applications]'
          printf 'blacklist='
          comm -23 installed allowed | paste -sd ','
        } > "$out"
      '';

      xdg.mimeApps = {
        enable = true;
        defaultApplications = {
          "x-scheme-handler/http" = "brave-origin.desktop";
          "x-scheme-handler/https" = "brave-origin.desktop";
        };
      };
    };
  };
}
