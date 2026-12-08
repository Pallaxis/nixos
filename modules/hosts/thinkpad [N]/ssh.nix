{inputs, ...}: {
  flake.modules.nixos.thinkpad = {
    home-manager.users.henry.imports = [
      inputs.self.modules.homeManager.work-ssh
    ];
  };
}
