{inputs, ...}: {
  flake.modules.nixos.homelab = {
    imports = with inputs.self.modules.nixos; [
      henry
    ];
    users.users.henry.linger = true;

    home-manager.users.henry.imports = [
      inputs.self.modules.homeManager.brave-origin
    ];
  };
}
