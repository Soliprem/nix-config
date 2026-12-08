{inputs, ...}: {
  flake.modules.nixos.server = {
    config,
    lib,
    system,
    ...
  }: {
    age.secrets.typserif_env.file = ../../secrets/server_typserif_env.age;

    systemd.services.typserif = {
      description = "Typserif collaborative Typst editor";
      wantedBy = ["multi-user.target"];
      environment = {
        HOST = "127.0.0.1";
        PORT = "3030";
        DATABASE_URL = "sqlite:///var/lib/typserif/typserif.db?mode=rwc";
        PUBLIC_URL = "https://typst.soliprem.eu";
        TRUST_PROXY_HEADERS = "true";
        RUST_LOG = "info";
        # Typst Universe packages land in $XDG_CACHE_HOME/typst/packages.
        XDG_CACHE_HOME = "/var/cache/typserif";
        PREVIEW_CACHE_DIR = "/var/cache/typserif/previews";
      };
      serviceConfig = {
        ExecStart = lib.getExe inputs.self.packages.${system}.typserif;
        # COOKIE_SECRET
        EnvironmentFile = config.age.secrets.typserif_env.path;
        DynamicUser = true;
        StateDirectory = "typserif";
        StateDirectoryMode = "0700";
        CacheDirectory = "typserif";
        WorkingDirectory = "/var/lib/typserif";
        Restart = "on-failure";
        UMask = "0077";

        CapabilityBoundingSet = "";
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        NoNewPrivileges = true;
        PrivateDevices = true;
        PrivateTmp = true;
        PrivateUsers = true;
        ProtectClock = true;
        ProtectControlGroups = true;
        ProtectHome = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectProc = "invisible";
        ProtectSystem = "strict";
        RestrictAddressFamilies = ["AF_INET" "AF_INET6" "AF_UNIX"];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        SystemCallArchitectures = "native";
        SystemCallFilter = ["@system-service" "~@privileged @resources"];
      };
    };

    # TODO: add a DNS record for typst.soliprem.eu; Caddy then gets the certificate itself.
    services.caddy.virtualHosts."typst.soliprem.eu" = {
      logFormat = null;
      extraConfig = ''
        route {
          # The first visitor to /setup becomes admin and sign-up starts open. Drop
          # this after creating the admin account and choosing the sign-up policy.
          import tailscale_only
          reverse_proxy 127.0.0.1:3030
        }
      '';
    };
  };
}
