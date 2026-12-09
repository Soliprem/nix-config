{inputs, ...}: {
  flake.modules.nixos.gitModule = {pkgs, ...}: {
    imports = [
      inputs.agenix.nixosModules.default
    ];
    age.secrets = {
      github_authinfo = {
        file = ../../secrets/github_authinfo.age;
        owner = "soliprem";
        mode = "600";
      };
    };
    environment.systemPackages = [pkgs.git];
    hjem.users.soliprem = {
      lib,
      osConfig,
      ...
    }: {
      files = {
        ".authinfo".source = osConfig.age.secrets.github_authinfo.path;
        ".gitconfig".text = lib.generators.toGitINI {
          alias = {
            forward = ''!f() { git rebase --onto "$1" "$(git merge-base "$1" HEAD)"; }; f'';
          };
          commit = {
            gpgSign = true;
          };
          github = {
            user = "Soliprem";
          };
          user = {
            email = "me@soliprem.eu";
            name = "Soliprem";
            signingKey = "FBD7572DC702AA94535BB0DBE3634B83360048B7!";
          };
          url = {
            "ssh://git@github.com/" = {
              insteadOf = [
                "https://github.com/"
                "gh:"
              ];
            };
          };
        };
      };
    };
  };
}
