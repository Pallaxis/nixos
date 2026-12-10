# NixOS configurations and dotfiles

My NixOS configurations for three Hyprland machines and a homelab media server. Home Manager applies my dotfiles as part of each system rebuild.

## Install NixOS on a new machine

This walkthrough starts with a blank host configuration for a 64-bit Intel or AMD PC booted in UEFI mode. It installs NixOS with encrypted storage, networking, and your own administrator account. After your first console login, you can add a graphical desktop. The starter host works without the repository owner's accounts or private keys.

You can practice in a VM. Enable UEFI, attach the ISO as a virtual DVD, and give the VM one blank virtual disk. A 40 GiB disk and 6 GiB of RAM work for the console install.

### 1. Boot the live USB and connect to the internet

Download the minimal x86-64 ISO and write the image to a spare USB drive. Writing the image erases the USB. Select its **UEFI** entry in the firmware boot menu. If the firmware refuses to start the ISO, check whether Secure Boot is enabled. The minimal ISO opens a console and logs you in as `nixos`, with `sudo` available. If you downloaded a graphical ISO, open its terminal to follow the same steps. [NixOS downloads](https://nixos.org/download/#nixos-iso), [NixOS installation manual](https://nixos.org/manual/nixos/stable/#sec-installation)

Ethernet usually connects automatically. For Wi-Fi, run `sudo nmtui` and choose **Activate a connection**. Check UEFI mode and internet connectivity before continuing.

```sh
ls /sys/firmware/efi/efivars
curl -I https://cache.nixos.org/
```

If the EFI directory is missing, reboot the USB in UEFI mode. If the network check fails, reconnect or try Ethernet. If `git` is unavailable, run `nix-shell -p git` first.

### 2. Create your host configuration

A *flake* is the entry point for this repository. It exposes named configurations, so `.#atlas` means “use the host named `atlas` from the checkout in this directory.” Change `atlas` and `alice` below to your machine name and login name. Use lowercase names without spaces and keep the same terminal open so the variables carry through the install.

```sh
git clone https://github.com/Pallaxis/nixos.git ~/.nixos
cd ~/.nixos

host=atlas
account=alice
host_dir="modules/hosts/$host [N]"
mkdir -p "$host_dir"
```

The first file registers the host with the flake. The second imports the base system, bootloader, firmware, and generated hardware settings. The `wheel` group gives your account access to `sudo`.

```sh
cat > "$host_dir/flake-parts.nix" <<EOF
{inputs, ...}: {
  flake.nixosConfigurations = inputs.self.lib.mkNixos "x86_64-linux" "$host";
}
EOF

cat > "$host_dir/configuration.nix" <<EOF
{inputs, ...}: {
  flake.modules.nixos.$host = {pkgs, ...}: {
    imports = [
      ./_hardware-configuration.nix
    ] ++ (with inputs.self.modules.nixos; [
      system-minimal
      systemd-boot
      firmware
    ]);

    networking.hostName = "$host";
    networking.networkmanager.enable = true;

    users.users.$account = {
      isNormalUser = true;
      extraGroups = ["wheel" "networkmanager"];
    };

    environment.systemPackages = [pkgs.git pkgs.nano];
  };
}
EOF
```

Generate hardware settings on the **new machine**. The underscore keeps the generated file out of automatic module discovery, and the explicit import above loads it as part of your host. Disko supplies the filesystem settings. [import-tree defaults](https://github.com/denful/import-tree#quick-start)

```sh
sudo nixos-generate-config --root /mnt --no-filesystems --show-hardware-config \
  > "$host_dir/_hardware-configuration.nix"
```

### 3. Pick the installation disk and check the configuration

Back up the target disk first. This layout uses the whole disk, including any existing operating system or recovery partitions. Match the disk's model, size, and serial number, and distinguish it from the installer USB.

```sh
lsblk -o NAME,SIZE,MODEL,SERIAL,TYPE,TRAN,MOUNTPOINTS
ls -l /dev/disk/by-id/
```

Replace the example in `disk=` with the real `/dev/disk/by-id/` path for the whole disk. Choose the entry that resolves to a device with type `disk` in `lsblk`. Entries ending in `-part1`, for example, point to individual partitions.

```sh
disk=/dev/disk/by-id/REPLACE_WITH_YOUR_DISK_ID
lsblk "$disk"
```

Once `lsblk` displays the intended disk, create the storage configuration. The example uses `diskoBtrfsLuks` for encrypted storage. For unencrypted storage, use `diskoBtrfs` in its place. Both use an EFI boot partition, Btrfs subvolumes for the system and your files, and a swapfile. The example reserves 8 GiB for swap.

```sh
cat > "$host_dir/filesystem.nix" <<EOF
{inputs, ...}: {
  flake.modules.nixos.$host.imports = [
    (inputs.self.factory.diskoBtrfsLuks {
      device = "$disk";
      swapSize = "8G";
    })
  ];
}
EOF

git add -- "$host_dir"
nix --extra-experimental-features 'nix-command flakes' eval --raw \
  ".#nixosConfigurations.$host.config.system.build.toplevel.drvPath"
```

A path ending in `.drv` means Nix evaluated the configuration. If you see a missing host or file error, check the host name and rerun `git add -- "$host_dir"`. Staging makes the new files visible to the Git-backed flake. No commit is needed.

### 4. Format the disk and install NixOS

**Disko will erase the configured disk.** Check the device it displays before typing `yes`. If you chose `diskoBtrfsLuks`, set a LUKS passphrase when prompted and keep it available for startup.

```sh
sudo nix --extra-experimental-features 'nix-command flakes' run \
  ".#nixosConfigurations.$host.config.system.build.destroyFormatMount"
```

Check that the target disk's filesystems are mounted under `/mnt`.

```sh
findmnt -R /mnt
```

Continue once you see mounts for `/mnt`, `/mnt/boot`, `/mnt/home`, and `/mnt/nix`. Set the root password when prompted. If a download or configuration error interrupts installation, fix it and rerun `nixos-install` while the filesystems are mounted. [NixOS installation manual](https://nixos.org/manual/nixos/stable/#sec-installation-manual-installing)

```sh
sudo nixos-install --flake ".#$host"
```

Set a password for your normal login and save the checkout on the new disk while still in the live session. `nixos-enter` runs the password and ownership commands inside the installed system.

```sh
sudo nixos-enter --root /mnt -c "passwd $account"
sudo cp -a "$HOME/.nixos" "/mnt/home/$account/.nixos"
sudo nixos-enter --root /mnt -c "chown -R $account:users /home/$account/.nixos"
```

### 5. Boot, log in, and make your first change

On a physical machine, run `sudo reboot` and remove the USB when the machine restarts. In a VM, run `sudo poweroff`, detach the ISO, and start the VM from the virtual disk.

If you chose `diskoBtrfsLuks`, enter the LUKS passphrase at startup. Log in at the console using the account and password you set with `passwd`. If you used Wi-Fi in the live session, reconnect with `sudo nmtui` on the installed system. Run `sudo -v` to check that your account has administrator access.

For a graphical desktop, open your host's `configuration.nix` and add these settings inside the same block as `networking.hostName`. This gives you KDE Plasma with an SDDM graphical login.

```nix
services.desktopManager.plasma6.enable = true;
services.displayManager.sddm.enable = true;
services.displayManager.sddm.wayland.enable = true;
```

Apply the change from your checkout. Use your host name in place of `atlas`.

```sh
cd ~/.nixos
sudo nixos-rebuild switch --flake .#atlas
```

If the graphical login does not appear immediately, reboot. After a rebuild, you can select an earlier NixOS generation from the boot menu if the new configuration has a problem. Keep the live USB until you have confirmed that the new system boots and you can log in. [NixOS manual on changing and rolling back configurations](https://nixos.org/manual/nixos/stable/#sec-changing-config)

## Repository layout

[`flake.nix`](flake.nix) uses flake-parts and `import-tree` to discover files under [`modules/`](modules). Feature files define reusable configuration modules, called *aspects*. A host imports the aspects it needs.

- [`modules/hosts/`](modules/hosts) contains per-machine configurations. The existing examples are [night](modules/hosts/night%20%5BN%5D) for gaming, [thinkpad](modules/hosts/thinkpad%20%5BN%5D) for work, [zombie](modules/hosts/zombie%20%5BN%5D) for hybrid AMD/NVIDIA graphics, and [homelab](modules/hosts/homelab%20%5BN%5D) for media and DNS.
- [`modules/system/`](modules/system), [`modules/programs/`](modules/programs), and [`modules/services/`](modules/services) contain shared profiles and features. Review what a profile imports before using it. The `system-default`, `system-cli`, and `system-desktop` NixOS profiles inherit Tailscale settings backed by SOPS secrets.
- [`modules/users/`](modules/users) contains my account and Home Manager dotfiles. Hyprland autologin names that account explicitly. Encrypted secrets live in [`secrets/`](secrets), with recipients in [`.sops.yaml`](.sops.yaml). If you add a secret-backed service, configure your own recipients and keep the private age keys outside the checkout.
- [`modules/factory/`](modules/factory) contains the shared Disko layout used in the walkthrough.

## Remote installation from an existing NixOS workstation

Use `nixos-anywhere` from a working NixOS machine to build there and install a **new host** over SSH. Start the target from its live USB and connect it to the network. On the target, use `ip -br address` to find its address and set a temporary password with `passwd` for the live `nixos` account, or authorize your workstation's SSH public key. Test that you can log in over SSH. [nixos-anywhere guide for live installers](https://github.com/nix-community/nixos-anywhere/blob/main/docs/howtos/no-os.md)

On the workstation, follow the checkout and file-creation commands in step 2. Use the commands below in place of the local hardware generation and disk listing. Set `target` to the live account and address you tested.

If the VM forwards SSH to a port other than 22, use `ssh -p PORT` for the checks below and add `--ssh-port PORT` to `nixos-anywhere`. Pass `-i PATH` to both commands if you use a separate SSH key for the install.

```sh
target=nixos@192.0.2.10
ssh "$target" 'lsblk -o NAME,SIZE,MODEL,SERIAL,TYPE,TRAN,MOUNTPOINTS; ls -l /dev/disk/by-id/'
ssh "$target" 'sudo -n nixos-generate-config --root /mnt --no-filesystems --show-hardware-config' \
  > "$host_dir/_hardware-configuration.nix"
```

Use the target's disk ID in `filesystem.nix`, then stage and evaluate the new host from the workstation as in step 3. The installation command below runs Disko on the target over SSH.

**The remote install erases the configured disk without asking for confirmation.** Check `filesystem.nix` against the target's disk listing before running the command. If you chose `diskoBtrfsLuks`, run from an interactive terminal so you can enter the LUKS passphrase when Disko prompts. These phases leave the target in the installer so you can set the installed account's password. [nixos-anywhere CLI reference](https://github.com/nix-community/nixos-anywhere/blob/main/docs/cli.md)

```sh
nix --extra-experimental-features 'nix-command flakes' run \
  github:nix-community/nixos-anywhere -- \
  --flake ".#$host" --target-host "$target" \
  --build-on local --phases kexec,disko,install
```

At the target's console, set the login password with `sudo nixos-enter --root /mnt -c 'passwd alice'` (substitute your account). Then remove the live media and boot from the installed disk as in step 5. The checkout stays on the workstation. Copy it to the new machine or clone your fork there when you want to rebuild locally. If you run against a target with an installed OS, nixos-anywhere can boot its own installer via kexec before doing the same destructive reinstall. For ordinary configuration changes on an existing NixOS machine, use `nixos-rebuild`. [nixos-anywhere quickstart](https://github.com/nix-community/nixos-anywhere/blob/main/docs/quickstart.md)
