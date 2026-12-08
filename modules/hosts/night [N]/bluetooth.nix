{
  flake.modules.nixos.night = {
    hardware.bluetooth.settings.General = {
      experimental = true; # show battery

      # https://www.reddit.com/r/NixOS/comments/1ch5d2p/comment/lkbabax/
      # for pairing bluetooth controller
      Privacy = "device";
      JustWorksRepairing = "always";
      Class = "0x000100";
      FastConnectable = true;
    };

    boot.extraModprobeConfig = ''
      options bluetooth disable_ertm=Y
    '';
  };
}
