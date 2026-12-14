{
  flake.modules.homeManager.brave-origin = {
    xdg.mimeApps.defaultApplications = {
      "x-scheme-handler/http" = "brave-origin.desktop";
      "x-scheme-handler/https" = "brave-origin.desktop";
      "application/pdf" = "brave-origin.desktop";
    };

    programs.brave-origin = {
      enable = true;

      extensions = [
        "nngceckbapebfimnlniiiahkandclblb" # Bitwarden Password Manager
        "mnjggcdmjocbbbhaepdhchncahnbgone" # SponsorBlock
      ];
    };
  };
}
