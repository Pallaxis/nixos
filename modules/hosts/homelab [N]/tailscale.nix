{
  flake.modules.nixos.homelab = {config, lib, pkgs, ...}: let
    httpsServices = config.homelab.tailscale.httpsServices;
    tailscale = lib.getExe config.services.tailscale.package;
    jq = lib.getExe pkgs.jq;
  in {
    options.homelab.tailscale.httpsServices = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = {};
      description = ''
        Tailscale Service names, without the svc: prefix, mapped to their backend URLs.
        Each Service must be defined in the tailnet with the tcp:443 endpoint.
      '';
    };

    config = {
      services.tailscale = {
        useRoutingFeatures = "server";
        extraSetFlags = ["--advertise-exit-node"];
      };

      # Explicit --https=443 preserves HTTPS in front of HTTP backends.
      # https://github.com/tailscale/tailscale/issues/18381
      services.tailscale.serve.enable = lib.mkIf (httpsServices != {}) false;
      systemd.services.tailscale-serve-https = lib.mkIf (httpsServices != {}) {
        description = "Register Tailscale HTTPS endpoints";
        after = ["tailscaled.service"];
        requires = ["tailscaled.service"];
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          # tailscaled can signal readiness before it has a netmap.
          for _ in {1..30}; do
            ${tailscale} status --json 2>/dev/null | ${jq} -e '.BackendState == "Running"' >/dev/null && break
            sleep 1
          done
          ${tailscale} status --json | ${jq} -e '.BackendState == "Running"' >/dev/null

          failed=0
          ${lib.concatStringsSep "\n" (lib.mapAttrsToList (name: target:
            "${tailscale} serve --bg --service=${lib.escapeShellArg "svc:${name}"} --https=443 ${lib.escapeShellArg target} || failed=1"
          ) httpsServices)}
          exit "$failed"
        '';
      };
    };
  };
}
