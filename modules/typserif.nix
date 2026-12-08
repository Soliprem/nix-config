{
  perSystem = {pkgs, ...}: {
    packages = {
      typserif = pkgs.callPackage ../packages/typserif.nix {};
      typserif-desktop = pkgs.callPackage ../packages/typserif-desktop.nix {};
    };
  };
}
