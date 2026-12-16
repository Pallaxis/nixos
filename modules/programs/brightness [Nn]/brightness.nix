{inputs, ...}: {
  flake.modules.nixos.brightness = {
    config,
    lib,
    ...
  }: {
    home-manager.sharedModules = [
      inputs.self.modules.homeManager.brightness
    ];

    hardware.i2c.enable = true;
    users.groups.i2c.members = lib.attrNames (
      lib.filterAttrs (_: u: u.isNormalUser) config.users.users
    );
  };

  flake.modules.homeManager.brightness = {pkgs, ...}: {
    home.packages = [
      (pkgs.writeShellApplication {
        name = "brightness";
        runtimeInputs = with pkgs; [brightnessctl coreutils gawk dunst];
        text = ''
          increase_brightness(){
            local output=""
            output=$(brightnessctl set 5%+ | awk '/Current/{print $4}' | tr -d '()')
            dunstify -u low -h string:x-dunst-stack-tag:brightness -h int:value:"$output" "Brightness: ''${output}"
          }

          decrease_brightness(){
            local output=""
            output=$(brightnessctl set 5%- | awk '/Current/{print $4}' | tr -d '()')
            dunstify -u low -h string:x-dunst-stack-tag:brightness -h int:value:"$output" "Brightness: ''${output}"
          }

          case "''${1:-}" in
            increase_brightness|decrease_brightness) "$1" ;;
            *)
              echo "Usage: brightness {increase_brightness|decrease_brightness}" >&2
              exit 1
              ;;
          esac
        '';
      })
    ];
  };
}
