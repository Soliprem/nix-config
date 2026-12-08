{
  lib,
  rustPlatform,
  stdenvNoCC,
  fetchFromGitHub,
  bun,
  cargo-tauri,
  jq,
  pkg-config,
  wrapGAppsHook3,
  openssl,
  sqlite,
  webkitgtk_4_1,
  glib-networking,
  libayatana-appindicator,
  tinymist,
  pandoc,
}: let
  version = "2.4.0";

  src = fetchFromGitHub {
    owner = "SirBlobby";
    repo = "typserif-desktop";
    tag = "v${version}";
    hash = "sha256-oBzqt+nUROwflQ8lrOJLnhcT+S6P5ZGKsi0cEOSfRns=";
  };

  # scripts/fetch-typst.mjs clones this commit next to src-tauri.
  typstSrc = fetchFromGitHub {
    owner = "typst";
    repo = "typst";
    rev = "bd5ebec285505889e8ff1d4f68804ab147a699f3";
    hash = "sha256-V6/LY8EGzEYOnPDe66xmz243McAk3ox3HC8xosgEmOI=";
  };

  nodeModules = stdenvNoCC.mkDerivation {
    pname = "typserif-desktop-node-modules";
    inherit version src;

    nativeBuildInputs = [bun];

    dontConfigure = true;
    dontFixup = true;

    buildPhase = ''
      runHook preBuild
      export HOME=$TMPDIR
      bun install --frozen-lockfile --ignore-scripts --no-progress
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      rm -rf node_modules/.cache
      cp -r node_modules $out
      runHook postInstall
    '';

    outputHash = "sha256-3UZ/eR6xTb/aLYkZ5nLbFTSvZMAL1JB0lkJHzVe9XvQ=";
    outputHashMode = "recursive";
  };

  frontend = stdenvNoCC.mkDerivation {
    pname = "typserif-desktop-frontend";
    inherit version src;

    nativeBuildInputs = [bun];

    buildPhase = ''
      runHook preBuild
      cp -r ${nodeModules} node_modules
      chmod -R u+w node_modules
      bun --bun node_modules/vite/bin/vite.js build
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      cp -r build $out
      runHook postInstall
    '';
  };
in
  rustPlatform.buildRustPackage {
    pname = "typserif-desktop";
    inherit version src;

    postUnpack = ''
      cp -rT --no-preserve=mode ${typstSrc} $sourceRoot/typst
    '';
    preBuild = ''
      cp -r --no-preserve=mode ${frontend} build
    '';

    cargoRoot = "src-tauri";
    buildAndTestSubdir = "src-tauri";
    # The tagged Cargo.lock lacks tauri-plugin-autostart; upstream builds unlocked.
    cargoPatches = [./typserif-desktop-lock.patch];
    cargoHash = "sha256-9/QJ1nXVNfDVhrA2663b9bQ5kDj67SaLCU0GOR0Z2+Q=";

    # Skip the bundled tinymist/pandoc downloads; the wrapper puts nixpkgs' on PATH.
    postPatch = ''
      jq '.build.beforeBuildCommand = "" | del(.bundle.externalBin, .bundle.resources)' \
        src-tauri/tauri.conf.json > tauri.conf.json
      mv tauri.conf.json src-tauri/tauri.conf.json
    '';

    nativeBuildInputs = [cargo-tauri.hook jq pkg-config wrapGAppsHook3];
    buildInputs = [openssl sqlite webkitgtk_4_1 glib-networking libayatana-appindicator];

    preFixup = ''
      gappsWrapperArgs+=(
        --prefix PATH : ${lib.makeBinPath [tinymist pandoc]}
        --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [libayatana-appindicator]}
      )
    '';

    meta = {
      description = "Desktop Typst editor with live preview and Typserif sync";
      homepage = "https://github.com/SirBlobby/typserif-desktop";
      license = lib.licenses.asl20;
      platforms = lib.platforms.linux;
      mainProgram = "typserif-desktop";
    };
  }
