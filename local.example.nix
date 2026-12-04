# Copy to local.nix (the installer does this for you). Anything here overrides settings.nix.
# local.nix stays on your machine: it is in .gitignore.
{
  user = "alex";
  hostname = "nixos";
  stateVersion = "26.05";

  git = {
    name = "Alex";
    email = "alex@example.com";
  };

  sshKeys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAA... alex@windows"
  ];

  # signingKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAA... alex@windows";

  # ssh.port = 2222;
  # dev = false;
  # packages = [ "nodejs" "python3" ];
}
