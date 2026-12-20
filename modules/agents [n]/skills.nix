{
  flake.modules.homeManager.agent-skills = {lib, pkgs, ...}: let
    dependencies = [pkgs.python3 pkgs.git pkgs.openssh pkgs.libnotify];
    skillsBin = "$HOME/.agents/bin";
  in {
    home.packages = dependencies;
    home.sessionPath = [skillsBin];
    # Existing desktop sessions can inherit a PATH from before activation.
    programs.zsh.initContent = lib.mkAfter ''
      path=("${skillsBin}" "''${path[@]}")
    '';

    systemd.user.services.agent-skills-check = {
      Unit = {
        Description = "Sync approved agent skills and report pending updates";
        ConditionFileIsExecutable = "%h/.agents/bin/agent-skills";
      };
      Service = {
        Type = "oneshot";
        Environment = [
          "PATH=${lib.makeBinPath dependencies}:/run/current-system/sw/bin"
          "GIT_SSH_COMMAND=ssh -o BatchMode=yes -o ConnectTimeout=15"
        ];
        ExecStart = "%h/.agents/bin/agent-skills sync --notify";
        TimeoutStartSec = "10min";
      };
    };

    systemd.user.timers.agent-skills-check = {
      Unit.Description = "Sync approved agent skills daily";
      Timer = {
        OnCalendar = "daily";
        Persistent = true;
        RandomizedDelaySec = "15min";
      };
      Install.WantedBy = ["timers.target"];
    };
  };
}
