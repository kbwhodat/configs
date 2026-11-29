{ inputs, overlays }:
let
  # A host is built from two layers, for both system and home config:
  #   roles/<role>/{system,home}.nix      shared by every host with that role
  #   hosts/<hostname>/{system,home}.nix  optional, only what is unique to that machine
  optionalPath = p: if builtins.pathExists p then [ p ] else [ ];
  layers = role: hostname: file:
    [ (../roles + "/${role}/${file}") ]
    ++ optionalPath (../hosts + "/${hostname}/${file}");

  mkHost = {
    hostname,
    system,
    role,
    extraModules ? [],
  }:
    inputs.nixpkgs.lib.nixosSystem {
      inherit system;
      specialArgs = { inherit inputs; };
      modules = layers role hostname "system.nix" ++ [
        inputs.home-manager.nixosModules.home-manager
        {
          nixpkgs.overlays = overlays;
          home-manager = {
            useGlobalPkgs = true;
            useUserPackages = true;
            extraSpecialArgs = { inherit inputs; };
            users.katob.imports = layers role hostname "home.nix";
            backupFileExtension = "backup";
          };
        }
      ] ++ extraModules;
    };

  mkDarwin = {
    hostname,
    system,
    role,
    extraModules ? [],
  }:
    let
      # nixpkgs-unstable (26.11+) no longer supports Intel Macs.  On
      # x86_64-darwin, modules that ask for `inputs.unstable` get the
      # stable 26.05 input instead, which supports Intel until end of 2026.
      hostInputs =
        if system == "x86_64-darwin"
        then inputs // { unstable = inputs.nixpkgs; }
        else inputs;
    in
    inputs.darwin.lib.darwinSystem {
      inherit system;
      specialArgs = { inputs = hostInputs; inherit hostname; };
      modules = layers role hostname "system.nix" ++ [
        inputs.home-manager.darwinModules.home-manager
        {
          nixpkgs.overlays = overlays;
          users.users.katob = { name = "katob"; home = "/Users/katob"; };
          home-manager = {
            useGlobalPkgs = true;
            useUserPackages = true;
            extraSpecialArgs = { inputs = hostInputs; inherit hostname; };
            users.katob.imports = layers role hostname "home.nix";
            backupFileExtension = "backup";
          };
        }
      ] ++ extraModules;
    };
in {
  inherit mkHost mkDarwin;
}
