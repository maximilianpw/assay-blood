{
  lib,
  stdenv,
  blood,
  llvmPackages,
  procps,
  util-linux,
}:
stdenv.mkDerivation {
  pname = "shakedown";
  version = "0.2.0";

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../LICENSE
      ../shakedown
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
    substituteInPlace shakedown/package.blood --replace-fail ', source: .Blood' ""
    substituteInPlace workspace.blood --replace-fail '"shakedown"' '"shakedown", "pkg/regex", "pkg/toml", "pkg/verify"'
    runHook postConfigure
  '';

  buildPhase = ''
    runHook preBuild
    blood build shakedown.main --release -o ./shakedown-bin
    runHook postBuild
  '';

  doCheck = true;
  nativeCheckInputs = [
    procps
    util-linux
  ];
  checkPhase = ''
    runHook preCheck
    blood test shakedown
    sh crash_test.sh ./shakedown-bin
    sh example_test.sh ./shakedown-bin
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 shakedown-bin $out/bin/shakedown
    install -Dm644 LICENSE -t $out/share/licenses/shakedown
    install -Dm644 ${blood.src}/{LICENSE,THIRD-PARTY-NOTICES.md} -t $out/share/licenses/shakedown/blood
    runHook postInstall
  '';

  meta = {
    description = "Proves that a build works on a real, throwaway stage, and remembers how far it got";
    homepage = "https://tangled.org/maximilian.pw/shakedown";
    license = lib.licenses.mit;
    mainProgram = "shakedown";
    platforms = [ "x86_64-linux" ];
  };
}
