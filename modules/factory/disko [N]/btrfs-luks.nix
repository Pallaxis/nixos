{inputs, ...}: let
  mkBtrfs = encrypted: {
    device,
    swapSize,
  }: let
    btrfsMountOptions = [
      "compress=zstd"
      "noatime"
    ];

    subvolumes = {
      "/root" = {
        mountpoint = "/";
        mountOptions = btrfsMountOptions;
      };

      "/home" = {
        mountpoint = "/home";
        mountOptions = btrfsMountOptions;
      };

      "/nix" = {
        mountpoint = "/nix";
        mountOptions = btrfsMountOptions;
      };

      "/swap" = {
        mountpoint = "/.swapvol";
        swap.swapfile.size = swapSize;
      };
    };

    btrfsContent = {
      type = "btrfs";
      extraArgs = ["-f"];
      inherit subvolumes;
    };

    luksContent = {
      type = "luks";
      name = "nixos-root";
      settings = {
        allowDiscards = true;
      };
      content = btrfsContent;
    };

    espPartition = {
      size = "1024M";
      type = "EF00";
      content = {
        type = "filesystem";
        format = "vfat";
        mountpoint = "/boot";
        mountOptions = ["umask=0077"];
      };
    };

    partitions = {
      ESP = espPartition;

      ${if encrypted then "luks" else "root"} = {
        size = "100%";
        content = if encrypted then luksContent else btrfsContent;
      };
    };

    gptContent = {
      type = "gpt";
      inherit partitions;
    };
  in {
    imports = [
      inputs.disko.nixosModules.disko
    ];

    disko.devices.disk.main = {
      type = "disk";
      inherit device;
      content = gptContent;
    };
  };
in {
  config.flake.factory = {
    diskoBtrfs = mkBtrfs false;
    diskoBtrfsLuks = mkBtrfs true;
  };
}
