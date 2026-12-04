{
  description = "NixOS on WSL, set up start to finish by one command";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nixos-wsl,
      ...
    }@inputs:
    let
      inherit (nixpkgs) lib;

      # What makes this machine yours. The installer writes local.nix; see local.example.nix.
      defaults = import ./settings.nix;
      local = if builtins.pathExists ./local.nix then import ./local.nix else { };
      settings = lib.recursiveUpdate defaults local;

      system =
        settings:
        lib.nixosSystem {
          specialArgs = { inherit inputs settings; };
          modules = [
            nixos-wsl.nixosModules.default
            ./configuration.nix
          ];
        };
    in
    {
      # `nixos-rebuild switch` picks the configuration named after the machine's hostname.
      nixosConfigurations = {
        ${settings.hostname} = system settings;
        # Built in CI with nothing personal in it.
        example = system defaults;
      };

      formatter.x86_64-linux = nixpkgs.legacyPackages.x86_64-linux.nixfmt-tree;
    };
}
