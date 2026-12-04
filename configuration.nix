# NixOS on WSL, by aethctl (github.com/aethctl/NixOS-on-WSL)
# Each section is commented and separated by category, so it is easy to read and change.
# Your own values (user, hostname, keys) live in local.nix; the defaults in settings.nix.
# NixOS-WSL options: https://nix-community.github.io/NixOS-WSL  |  all options: https://search.nixos.org/options

{
  lib,
  pkgs,
  inputs,
  settings,
  ...
}:

let
  s = settings;
in
{
  imports = [
    ./modules/shell.nix
    ./modules/starship.nix
    ./modules/fastfetch.nix
    ./modules/ssh.nix
    ./modules/dev.nix
  ];

  # --- WSL
  wsl.enable = true;
  wsl.defaultUser = s.user;
  wsl.wslConf.network.hostname = s.hostname;
  networking.hostName = s.hostname;
  nixpkgs.hostPlatform = s.platform;

  # --- User
  users.users.${s.user} = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    shell = pkgs.zsh;
  };
  # WSL users have no password, so sudo does not ask for one
  security.sudo.wheelNeedsPassword = false;

  # --- Nix
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [
      "root"
      s.user
    ];
    auto-optimise-store = true;
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  # `nix shell nixpkgs#…` and `nix-shell -p …` use the same nixpkgs as the system
  nix.registry.nixpkgs.flake = inputs.nixpkgs;
  nix.nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];
  nix.channel.enable = false;
  # Lets prebuilt Linux binaries run (VS Code's server, language servers, …)
  programs.nix-ld.enable = true;

  # --- This configuration: /etc/nixos is yours to edit and commit, no sudo needed
  systemd.tmpfiles.rules = [ "Z /etc/nixos - ${s.user} users -" ];

  # --- Git
  programs.git = {
    enable = true;
    config = {
      init.defaultBranch = "main";
      pull.rebase = true;
      # root (nixos-rebuild) reads the flake in /etc/nixos, which you own
      safe.directory = "/etc/nixos";
      user = lib.filterAttrs (_: v: v != null) { inherit (s.git) name email; };
    };
  };

  # --- Packages
  environment.systemPackages =
    (with pkgs; [
      curl
      wget
      unzip
      neovim
      btop
      ripgrep
      fd
      jq
    ])
    ++ map (name: lib.getAttrFromPath (lib.splitString "." name) pkgs) s.packages;

  # --- Version
  # The release this machine was first installed with. Do not change it to upgrade.
  system.stateVersion = s.stateVersion;
}
