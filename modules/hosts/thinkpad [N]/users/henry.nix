{inputs, ...}: {
  flake.modules.nixos.thinkpad = {pkgs, ...}: {
    imports = with inputs.self.modules.nixos; [
      henry
    ];
    home-manager.users.henry = {
      imports = [
        inputs.self.modules.homeManager.system-desktop
      ];

      programs.zsh.shellAliases.ffplay = "ffplay -fflags nobuffer -flags low_delay -probesize 32 -analyzeduration 1";

      programs.opencode.settings.skills = [
        "~/git/rvp-agents/skills"
      ];

      systemd.user.services.rvp-agents-update = {
        Unit.Description = "Update rvp-agents opencode skills repo";
        Service = {
          Type = "exec";
          ExecStart = ''${pkgs.git}/bin/git -C %h/git/rvp-agents -c "core.sshCommand=ssh -o BatchMode=yes" pull --ff-only'';
          Environment = ["PATH=${pkgs.openssh}/bin:${pkgs.git}/bin"];
          Restart = "on-failure";
          RestartSec = "30min";
        };
      };

      systemd.user.timers.rvp-agents-update = {
        Unit.Description = "Daily update of rvp-agents opencode skills repo";
        Timer = {
          OnCalendar = "daily";
          Persistent = true;
          RandomizedDelaySec = "15min";
        };
        Install.WantedBy = ["timers.target"];
      };
    };
  };
}
