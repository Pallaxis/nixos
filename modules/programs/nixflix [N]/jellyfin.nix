{
  flake.modules.nixos.nixflix-playback = {config, lib, ...}: let
    admin = "henry";
  in lib.mkIf config.nixflix.enable {
    sops.secrets = lib.genAttrs [
      "jellyfin/api_key"
      "jellyfin/password"
      "seerr/api_key"
    ] (_: {sopsFile = config.nixflixDeployment.secretsFile;});

    nixflix = {
      jellyfin = {
        enable = true;
        apiKey._secret = config.sops.secrets."jellyfin/api_key".path;
        encoding.hardwareDecodingCodecs = [
          "h264"
          "hevc"
          "mpeg2video"
          "vc1"
          "vp8"
          "vp9"
        ];

        users = {
          ${admin} = {
            mutable = false;
            policy.isAdministrator = true;
            password._secret = config.sops.secrets."jellyfin/password".path;
          };
        };
      };

      seerr = {
        enable = true;
        apiKey._secret = config.sops.secrets."seerr/api_key".path;
      };
    };
  };
}
