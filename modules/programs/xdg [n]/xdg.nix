{
  flake.modules.homeManager.xdg = {config, ...}: let
    inherit (config.home) homeDirectory;
  in {
    xdg = {
      enable = true;

      userDirs = {
        enable = true;
        desktop = "${homeDirectory}/desktop";
        documents = "${homeDirectory}/documents";
        download = "${homeDirectory}/downloads";
        music = "${homeDirectory}/music";
        pictures = "${homeDirectory}/pictures";
        publicShare = "${homeDirectory}/public";
        templates = "${homeDirectory}/templates";
        videos = "${homeDirectory}/videos";
      };

      mimeApps.enable = true;
      mimeApps.defaultApplications = {
        "video/mp4" = "mpv.desktop";
        "video/x-msvideo" = "mpv.desktop";
        "video/x-matroska" = "mpv.desktop";
        "video/x-flv" = "mpv.desktop";
        "video/x-ms-wmv" = "mpv.desktop";
        "video/mpeg" = "mpv.desktop";
        "video/ogg" = "mpv.desktop";
        "video/webm" = "mpv.desktop";
        "video/quicktime" = "mpv.desktop";
        "video/3gpp" = "mpv.desktop";
        "video/3gpp2" = "mpv.desktop";
        "video/x-ms-asf" = "mpv.desktop";
        "video/x-ogm+ogg" = "mpv.desktop";
        "video/x-theora+ogg" = "mpv.desktop";
        "application/ogg" = "mpv.desktop";

        "image/png" = "imv.desktop";
        "image/jpeg" = "imv.desktop";
        "image/gif" = "imv.desktop";
        "image/webp" = "imv.desktop";
        "image/bmp" = "imv.desktop";
        "image/tiff" = "imv.desktop";

        "text/plain" = "nvim.desktop";
        "text/english" = "nvim.desktop";
        "text/x-makefile" = "nvim.desktop";
        "text/x-c++hdr" = "nvim.desktop";
        "text/x-c++src" = "nvim.desktop";
        "text/x-chdr" = "nvim.desktop";
        "text/x-csrs" = "nvim.desktop";
        "text/x-java" = "nvim.desktop";
        "text/x-moc" = "nvim.desktop";
        "text/x-pascal" = "nvim.desktop";
        "text/x-tcl" = "nvim.desktop";
        "text/x-tex" = "nvim.desktop";
        "application/x-shellscript" = "nvim.desktop";
        "text/x-c" = "nvim.desktop";
        "text/x-c++" = "nvim.desktop";
        "application/xml" = "nvim.desktop";
        "text/xml" = "nvim.desktop";
      };
    };
  };
}
