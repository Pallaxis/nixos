{inputs, ...}: {
  flake.modules.nixos.thinkpad = {lib, pkgs, ...}: let
    skillsRepos = {
      reef-agents-update = "agents";
      rvp-agents-update = "rvp-agents";
    };
  in {
    imports = with inputs.self.modules.nixos; [
      henry
    ];
    home-manager.users.henry = {
      imports = [
        inputs.self.modules.homeManager.system-desktop
      ];

      programs.chromium.enable = true;
      programs.libreoffice = {
        enable = true;
        package = pkgs.libreoffice-stable;
      };

      programs.zsh.shellAliases.ffplay = "ffplay -fflags nobuffer -flags low_delay -probesize 32 -analyzeduration 1";

      programs.opencode.settings.skills = [
        "~/git/agents/skills"
        "~/git/rvp-agents/skills"
      ];

      systemd.user.services = lib.mapAttrs (_: repo: {
        Unit.Description = "Update ${repo} opencode skills repo";
        Service = {
          Type = "exec";
          ExecStart = ''${pkgs.git}/bin/git -C %h/git/${repo} -c "core.sshCommand=ssh -o BatchMode=yes" pull --ff-only'';
          Environment = ["PATH=${pkgs.openssh}/bin:${pkgs.git}/bin"];
          Restart = "on-failure";
          RestartSec = "30min";
        };
      }) skillsRepos;

      systemd.user.timers = lib.mapAttrs (_: repo: {
        Unit.Description = "Daily update of ${repo} opencode skills repo";
        Timer = {
          OnCalendar = "daily";
          Persistent = true;
          RandomizedDelaySec = "15min";
        };
        Install.WantedBy = ["timers.target"];
      }) skillsRepos;
    };
  };
}
