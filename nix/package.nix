{
  lib,
  stdenv,
  blood,
  llvmPackages,
  procps,
  util-linux,
}:
stdenv.mkDerivation {
  pname = "assay";
  version = "0.2.0";

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../LICENSE
      ../assay
      ../examples
      ../crash_test.sh
      ../example_test.sh
      ../workspace.blood
    ];
  };

  strictDeps = true;
  nativeBuildInputs = [
    blood
    llvmPackages.clang
    llvmPackages.lld
  ];

  # Blood fetches its own packages with git. Here they are the same folders of its source, as members of the workspace.
  configurePhase = ''
    runHook preConfigure
    export HOME=$TMPDIR BLOOD_JOBS=$NIX_BUILD_CORES BLOOD_THREADS=$NIX_BUILD_CORES
    mkdir pkg
    cp -R --no-preserve=mode ${blood.src}/pkg/{regex,toml,verify} pkg/
    substituteInPlace assay/package.blood --replace-fail ', source: .Blood' ""
    substituteInPlace workspace.blood --replace-fail '"assay"' '"assay", "pkg/regex", "pkg/toml", "pkg/verify"'
    runHook postConfigure
  '';

  buildPhase = ''
    runHook preBuild
    blood build assay.main --release -o ./assay-bin
    runHook postBuild
  '';

  doCheck = true;
  nativeCheckInputs = [
    procps
    util-linux
  ];
  checkPhase = ''
    runHook preCheck
    blood test assay
    sh crash_test.sh ./assay-bin
    sh example_test.sh ./assay-bin
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 assay-bin $out/bin/assay
    install -Dm644 LICENSE -t $out/share/licenses/assay
    install -Dm644 ${blood.src}/{LICENSE,THIRD-PARTY-NOTICES.md} -t $out/share/licenses/assay/blood
    runHook postInstall
  '';

  meta = {
    description = "Proves that a build works on a real, throwaway stage, and remembers how far it got";
    homepage = "https://tangled.org/maximilian.pw/assay-blood";
    license = lib.licenses.mit;
    mainProgram = "assay";
    platforms = [ "x86_64-linux" ];
  };
}
