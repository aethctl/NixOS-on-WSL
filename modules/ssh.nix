# SSH server: `ssh <hostname>` from Windows (the installer adds the Host entry). Keys only.
{ lib, settings, ... }:

let
  s = settings;
in
{
  config = lib.mkIf s.ssh.enable {
    users.users.${s.user}.openssh.authorizedKeys.keys = s.sshKeys;

    services.openssh = {
      enable = true;
      ports = [ s.ssh.port ];
      openFirewall = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
        AllowUsers = [ s.user ];
      };
    };
  };
}
