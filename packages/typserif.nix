{
  lib,
  rustPlatform,
  stdenvNoCC,
  fetchFromGitHub,
  bun,
  makeBinaryWrapper,
  pkg-config,
  openssl,
  sqlite,
  tinymist,
  pandoc,
  git,
  openssh,
}: let
  version = "2.4.1";

  src = fetchFromGitHub {
    owner = "SirBlobby";
    repo = "Typserif";
    tag = version;
    hash = "sha256-Ns4jlxI1xOG7R51a/YJqzaeQ2GBa5SqkNxQmDd7fRRk=";
  };

  # Upstream's `typst` gitlink has no .gitmodules entry; the Dockerfile clones this commit.
  typstSrc = fetchFromGitHub {
    owner = "typst";
    repo = "typst";
    rev = "bd5ebec285505889e8ff1d4f68804ab147a699f3";
    hash = "sha256-V6/LY8EGzEYOnPDe66xmz243McAk3ox3HC8xosgEmOI=";
  };

  nodeModules = stdenvNoCC.mkDerivation {
    pname = "typserif-node-modules";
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

    outputHash = "sha256-SXBP8aZEACuI+J0ZbGyvoNfm39ulp6G20CL0Czt/Y8Q=";
    outputHashMode = "recursive";
  };

  frontend = stdenvNoCC.mkDerivation {
    pname = "typserif-frontend";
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
    pname = "typserif";
    inherit version src;

    postUnpack = ''
      cp -rT --no-preserve=mode ${typstSrc} $sourceRoot/typst
    '';
    # Upstream links with lld.
    postPatch = ''
      rm server/.cargo/config.toml
    '';

    cargoRoot = "server";
    buildAndTestSubdir = "server";
    cargoHash = "sha256-uLFcNnLTrHt86USCWeyifezOw4F9Am/Lbpxq099YkvQ=";

    nativeBuildInputs = [makeBinaryWrapper pkg-config];
    buildInputs = [openssl sqlite];

    postInstall = ''
      mv $out/bin/server $out/bin/typserif
      mkdir -p $out/share/typserif
      cp -r ${frontend} $out/share/typserif/build
      wrapProgram $out/bin/typserif \
        --set-default STATIC_DIR $out/share/typserif/build \
        --prefix PATH : ${lib.makeBinPath [tinymist pandoc git openssh]}
    '';

    meta = {
      description = "Self-hosted real-time collaborative Typst editor";
      homepage = "https://github.com/SirBlobby/Typserif";
      license = lib.licenses.asl20;
      platforms = lib.platforms.linux;
      mainProgram = "typserif";
    };
  }
