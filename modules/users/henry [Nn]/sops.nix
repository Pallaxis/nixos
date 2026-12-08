{
  flake.modules.homeManager.henry = {config, ...}: {
    sops = {
      age.keyFile = "${config.xdg.configHome}/sops/age/henry-age-key.txt";
      defaultSopsFile = ../../../secrets/henry.yaml;
    };
  };
}
