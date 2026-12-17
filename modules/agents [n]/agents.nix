{inputs, ...}: {
  flake.modules.homeManager.agents = {
    imports = with inputs.self.modules.homeManager; [
      opencode
      codex
      copilot
      herdr
    ];
  };
}
