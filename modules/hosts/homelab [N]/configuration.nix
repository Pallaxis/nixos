{inputs, ...}: {
  flake.modules.nixos.homelab = {pkgs, ...}: {
    imports = with inputs.self.modules.nixos; [
      system-cli
      ssh
      nixflix
      nixflix-playback
      nixflix-library
      nixflix-downloaders
      blocky
      bluetooth

      tv
      bluetooth
      gaming
    ];
    networking.hostName = "homelab";

    security.sudo.wheelNeedsPassword = false;

    hardware.xpadneo.enable = true;

    # xpadneo udev rules for proper input device access (fixes systemd 258+ input issues)
    services.udev.packages = [
      (pkgs.writeTextFile {
        name = "60-xpadneo";
        text = ''
          ACTION=="bind", SUBSYSTEM=="hid", DRIVER!="xpadneo", KERNEL=="0005:045E:*", KERNEL=="*:02FD.*|*:02E0.*|*:0B05.*|*:0B13.*|*:0B20.*|*:0B22.*", ATTR{driver/unbind}="%k", ATTR{[drivers/hid:xpadneo]bind}="%k"
          ACTION!="remove", DRIVERS=="xpadneo", SUBSYSTEM=="input", TAG+="uaccess"
        '';
        destination = "/etc/udev/rules.d/60-xpadneo.rules";
      })
      (pkgs.writeTextFile {
        name = "70-xpadneo-disable-hidraw";
        text = ''
          ACTION!="remove", DRIVERS=="xpadneo", SUBSYSTEM=="hidraw", MODE:="0000", TAG-="uaccess"
        '';
        destination = "/etc/udev/rules.d/70-xpadneo-disable-hidraw.rules";
      })
    ];

    hardware.graphics = {
      enable = true;
      extraPackages = with pkgs; [
        intel-media-driver
        libvdpau-va-gl
      ];
    };
    environment.systemPackages = with pkgs; [libva-utils];

    # Sunshine game stream host
    services.sunshine = {
      enable = true;
      capSysAdmin = true;
      openFirewall = true;
      package = pkgs.sunshine;
      settings.capture = "wlr";
    };
  };
}
