{config, ...}: {
  flake.modules.nixos.ssh-host-keys = {options, ...}: {
    services.openssh.hostKeys = builtins.filter (key: key.type != "rsa") options.services.openssh.hostKeys.default;
  };

  flake.modules.nixos.networking = {pkgs, ...}: let
    ip = "${pkgs.iproute2}/bin/ip";
    # Points table 41641 at the physical uplink, skipping Proton's kill switch.
    syncUplink = pkgs.writeShellScript "tailscale-uplink" ''
      ${ip} -4 route flush table 41641 2>/dev/null || true
      ${ip} -4 route show table main default |
        ${pkgs.gawk}/bin/awk '$2 == "via" && $5 != "pvpnksintrf0" { print $3, $5; exit }' |
        while read -r gw dev; do
          ${ip} -4 route replace default via "$gw" dev "$dev" onlink table 41641
        done
    '';
  in {
    imports = [config.flake.modules.nixos.ssh-host-keys];

    networking = {
      # These HTTPS sites reach Caddy over Tailscale.
      # Mail stays public: isync/msmtp connect directly.
      hosts."100.95.235.17" = [
        "al.soliprem.eu"
        "nv.soliprem.eu"
        "gatus.soliprem.eu"
        "search.soliprem.eu"
        "autodiscover.soliprem.eu"
        "autoconfig.soliprem.eu"
        "stalwart.soliprem.eu"
        "calendar.soliprem.eu"
        "dav.soliprem.eu"
      ];
      networkmanager = {
        enable = true;
        dispatcherScripts = [
          {
            type = "basic";
            source = syncUplink;
          }
        ];
      };
      firewall = {
        checkReversePath = "loose";
        trustedInterfaces = ["tailscale0"];
      };
    };
    services = {
      resolved.enable = true;
      tailscale.enable = true;
      openssh.enable = true;
    };

    # Proton's kill switch owns main's default route, which blackholes the
    # traffic kernel-mode tailscaled marks (0x80000) for main. Send all of
    # tailscaled's own traffic, direct WireGuard and DERP relays alike, over
    # the uplink instead. Without Proton this changes nothing. P2P apps
    # never carry the mark, so they can't match it.
    systemd.services.tailscale-uplink = {
      description = "Route tailscaled's own traffic around ProtonVPN";
      wantedBy = ["multi-user.target"];
      before = ["tailscaled.service"];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        ${ip} -4 rule del pref 5200 2>/dev/null || true
        ${ip} -4 rule add pref 5200 fwmark 0x80000/0xff0000 lookup 41641
        ${ip} -4 rule del pref 5201 2>/dev/null || true
        ${ip} -4 rule add pref 5201 to 49.12.104.79/32 ipproto tcp dport 22 lookup 41641
        ${syncUplink}
      '';
      postStop = "${ip} -4 rule del pref 5200 2>/dev/null || true";
    };

    # Send nix-daemon's tunnel-bound traffic (substitutions, fetchers) over
    # the uplink by cgroup rather than by CDN address, which keeps moving.
    # Rerouting after the source address is picked needs masquerading. There
    # is no IPv6 uplink, so IPv6 attempts get reset and curl falls back to
    # IPv4. Lix spawns a nix-daemon@ instance per connection, all under one
    # slice; xt_cgroup resolves the path when a rule is added, so the slice
    # is started first and kept for the rules' lifetime.
    systemd.services.nix-skip-proton = let
      ipt = "${pkgs.iptables}/bin/iptables";
      ip6t = "${pkgs.iptables}/bin/ip6tables";
      slice = "system-nix\\x2ddaemon.slice";
      cgroup = "'system.slice/${slice}'";
      mark = "0x1000000/0x1000000";
    in {
      description = "Route nix-daemon's traffic around ProtonVPN";
      wantedBy = ["multi-user.target"];
      requires = [slice];
      after = [slice];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        ${ipt} -t mangle -N nix-skip-proton 2>/dev/null || ${ipt} -t mangle -F nix-skip-proton
        ${ipt} -t mangle -C OUTPUT -o proton0 -j nix-skip-proton 2>/dev/null ||
          ${ipt} -t mangle -A OUTPUT -o proton0 -j nix-skip-proton
        ${ipt} -t mangle -A nix-skip-proton -m cgroup --path ${cgroup} -j MARK --set-xmark ${mark}
        ${ipt} -t nat -C POSTROUTING -m mark --mark ${mark} -j MASQUERADE 2>/dev/null ||
          ${ipt} -t nat -A POSTROUTING -m mark --mark ${mark} -j MASQUERADE
        ${ip6t} -N nix-skip-proton 2>/dev/null || ${ip6t} -F nix-skip-proton
        ${ip6t} -C OUTPUT -o proton0 -j nix-skip-proton 2>/dev/null ||
          ${ip6t} -A OUTPUT -o proton0 -j nix-skip-proton
        ${ip6t} -A nix-skip-proton -m cgroup --path ${cgroup} -p tcp -j REJECT --reject-with tcp-reset
        ${ip} -4 rule del pref 5202 2>/dev/null || true
        ${ip} -4 rule add pref 5202 fwmark ${mark} lookup 41641
      '';
    };
  };
  flake.modules.nixos.desktop-networking = {pkgs, ...}: {
    networking.networkmanager.plugins = with pkgs; [
      networkmanager-l2tp
      networkmanager-openconnect
      networkmanager-openvpn
      networkmanager-libreswan
      networkmanager-strongswan
    ];
    environment.systemPackages = with pkgs; [
      networkmanagerapplet
      overskride
      bluetui
      wifitui
      proton-vpn-cli
      proton-vpn
    ];
  };
}
