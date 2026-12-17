{inputs, ...}: {
  flake.modules.homeManager.agents = {
    imports = with inputs.self.modules.homeManager; [
      opencode
      agent-skills
      codex
      copilot
      herdr
    ];
  };
}
