# The defaults. local.nix (written by the installer, never committed) overrides any of these.
{
  # Your Linux account. WSL starts as this user.
  user = "nixos";

  # The machine's name: the prompt, `ssh <hostname>`, and the flake's configuration name.
  hostname = "nixos";

  # Set to the NixOS release this machine was first installed with, then left alone.
  stateVersion = "26.05";

  platform = "x86_64-linux";

  # Written into /etc/gitconfig. Leave null to set them yourself.
  git = {
    name = null;
    email = null;
  };

  # Public keys allowed to SSH in. The installer adds the ones in your Windows ~/.ssh.
  sshKeys = [ ];

  # A public key held by the Windows ssh-agent. When set, Linux reaches that agent and
  # signs every commit and tag with it (add it to GitHub as a Signing key).
  signingKey = null;

  # The SSH server: `ssh <hostname>` from Windows.
  ssh = {
    enable = true;
    port = 2222;
  };

  # direnv + nix-direnv, podman (as docker), distrobox, act, gh, nixd, nixfmt.
  dev = true;

  # Extra packages by attribute name, e.g. [ "nodejs" "python3" ].
  packages = [ ];
}
