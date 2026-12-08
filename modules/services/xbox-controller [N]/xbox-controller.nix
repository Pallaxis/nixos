{inputs, ...}: {
  flake.modules.nixos.xbox-controller = {
    imports = [inputs.self.modules.nixos.bluetooth];
    hardware.xpadneo.enable = true;
  };
}
