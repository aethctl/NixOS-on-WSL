# Development: per-repo toolchains (direnv + nix develop), containers (podman as docker),
# Arch/Fedora/Ubuntu boxes (distrobox), GitHub Actions locally (act), and signed commits
# with the key that already lives in the Windows ssh-agent.
{
  lib,
  pkgs,
  settings,
  ...
}:

let
  s = settings;
  home = "/home/${s.user}";
  powershell = "/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe";
  signing = s.signingKey != null;
in
{
  config = lib.mkMerge [
    (lib.mkIf s.dev {
      # cd into a repo with a flake and an .envrc saying `use flake`, and its devShell loads
      programs.direnv = {
        enable = true;
        nix-direnv.enable = true;
        silent = true;
      };

      virtualisation.podman = {
        enable = true;
        dockerCompat = true; # `docker` runs podman
        dockerSocket.enable = true; # /run/docker.sock for act and other docker clients
        defaultNetwork.settings.dns_enabled = true;
      };
      users.users.${s.user}.extraGroups = [ "podman" ];

      environment.systemPackages = with pkgs; [
        gh # GitHub CLI
        act # run .github/workflows locally
        distrobox # distrobox create -i archlinux -n arch
        cachix
        nixd # Nix language server
        nixfmt
      ];

      # ~/dev: repos on the Linux disk are many times faster than on /mnt/c
      systemd.tmpfiles.rules = [ "d ${home}/dev 0755 ${s.user} users -" ];
    })

    (lib.mkIf signing {
      # The Windows ssh-agent, reachable from Linux at $SSH_AUTH_SOCK (wsl2-ssh-agent). The private
      # key never leaves Windows; git and ssh in Linux sign and log in with it.
      environment.systemPackages = [ pkgs.wsl2-ssh-agent ];
      environment.variables.SSH_AUTH_SOCK = "${home}/.ssh/wsl2-ssh-agent.sock";
      programs.zsh.interactiveShellInit = ''
        ${pkgs.wsl2-ssh-agent}/bin/wsl2-ssh-agent -powershell-path ${powershell} >/dev/null 2>&1
      '';
      systemd.tmpfiles.rules = [ "d ${home}/.ssh 0700 ${s.user} users -" ];

      # Every commit and tag signed (GitHub: add the same key as a Signing key)
      programs.git.config = {
        gpg.format = "ssh";
        gpg.ssh.allowedSignersFile = "/etc/ssh/allowed_signers";
        user.signingkey = "key::${s.signingKey}";
        commit.gpgsign = true;
        tag.gpgsign = true;
      };
      environment.etc."ssh/allowed_signers".text = "${
        if s.git.email != null then s.git.email else "*"
      } ${s.signingKey}\n";
    })
  ];
}
