# configuration.nix for WSL2.0 made by aethctl (github.com/aethctl)
# each section is commented and seperated by category to make it easier to edit and understand
# for help and documentation refer to https://nix-community.github.io/NixOS-WSL


{ config, lib, pkgs, ... }:

let
  user = "aethctl";
  # Public keys allowed to SSH in as aethctl (first one = Windows key, C:\Users\dylan\.ssh\id_ed25519.pub)
  sshKeys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIK0rF5WLX46BhOjfu0kwkxNeseoFuRZOzwjVRod4swVx aethctl@windows"
  ];
in
{
  imports = [
    <nixos-wsl/modules>
    ./modules/shell.nix
    ./modules/starship.nix
    ./modules/fastfetch.nix
    ./modules/dev.nix
  ];

  # --- WSL
  wsl.enable = true;
  wsl.defaultUser = user;
  wsl.wslConf.network.hostname = "nixos";
  networking.hostName = "nixos";


  # --- User
  users.users.${user} = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = sshKeys;
    shell = pkgs.zsh;
  };
  # WSL doesnt need a sudo password so it is disabled
  security.sudo.wheelNeedsPassword = false;


  # --- Nix
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nix.settings.trusted-users = [ "root" user ];
  nix.gc = { automatic = true; dates = "weekly"; options = "--delete-older-than 14d"; };
  programs.nix-ld.enable = true;


  # --- SSH server: `ssh nixos` (port 2222, keys only)
  services.openssh = {
    enable = true;
    ports = [ 2222 ];
    openFirewall = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AllowUsers = [ user ];
    };
  };


  # --- Git
  programs.git = {
    enable = true;
    config = {
      init.defaultBranch = "main";
      core.sshCommand = "/mnt/c/Windows/System32/OpenSSH/ssh.exe";
    };
  };


# --- Packages
  environment.systemPackages = with pkgs; [
    curl
    wget
    neovim
    btop
    ripgrep
  ];

# --- Version
  # Dont edit this unless you know what youre doing
  system.stateVersion = "26.05";
}
