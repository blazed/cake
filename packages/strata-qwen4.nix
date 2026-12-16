{
  lib,
  stdenv,
  autoPatchelfHook,
  fetchFromGitHub,
  fetchurl,
  makeWrapper,
  python3,
}:
let
  haloEngine = fetchurl {
    url = "https://github.com/Niko1221/Strata/releases/download/v0.2.28/strata-q4-lite-0.1.76-linux-x86_64-hip-halo.tar.gz";
    hash = "sha256-FacmE9q44PH8L12HQZkz/rVcgv6U5PEBrZ3Q+Y99QlU=";
  };
  tokenizerBase = "https://huggingface.co/strata-engine/Qwen4-35B-A3B-Strata/resolve/be0314cb8e869650794a139c336a62af475ec561/tokenizer";
  tokenizer = fetchurl {
    url = "${tokenizerBase}/tokenizer.json";
    hash = "sha256-rPuLXxrv5bZwXLM/S9guBSXvzWwmZY8moVOXaWmDJi4=";
  };
  chatTemplate = fetchurl {
    url = "${tokenizerBase}/chat_template.jinja";
    hash = "sha256-M9j+HLxJszIK9K/lSwC5yxTb8mdF4ihPpgG79G65WOA=";
  };
  python = python3.withPackages (
    ps: with ps; [
      jinja2
      numpy
      pillow
      psutil
      pyyaml
      regex
      requests
      zstandard
    ]
  );
in
stdenv.mkDerivation {
  pname = "strata-qwen4";
  version = "0.2.29";

  src = fetchFromGitHub {
    owner = "Niko1221";
    repo = "Strata";
    rev = "3f72fa282604d2405e00a73c928c5076bc0c0df0"; # v0.2.29
    hash = "sha256-R6x4TS2vj+8aZYD5hf2Jh5QJ5G9BGKelgNyRwxhM6f0=";
  };

  postPatch = ''
    # The packaged engine is not registered in Control's mutable component catalog.
    # Let the server pass the vision flags when its own --features probe succeeds.
    substituteInPlace terminal/strata_control/qwen4_family.py \
      --replace-fail '"mtp": True, "vision": False, "loop": True, "serve": True' \
        '"mtp": True, "vision": True, "loop": True, "serve": True'
    # Native Qwen4 vision already handles image requests; report it in /health and /v1/models too.
    substituteInPlace terminal/serve/server.py \
      --replace-fail '(self.hy4 or self.inkling or getattr(self, "ling32", False)) and (getattr(self.engine, "info", None) or {}).get("images") == 1' \
        '(self.hy4 or self.inkling or getattr(self, "ling32", False) or getattr(self, "q4s", False)) and (getattr(self.engine, "info", None) or {}).get("images") == 1'
  '';

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    python
  ];
  buildInputs = [ stdenv.cc.cc.lib ];
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    engine=$out/libexec/strata-qwen4
    share=$out/share/strata
    mkdir -p "$engine" "$share"
    # Keep the release's matching ROCm libraries and their data next to the executable.
    tar -xf ${haloEngine} -C "$engine" --exclude=strata \
      --exclude=strata-vision --exclude=strata-vision-hip --exclude=engine-component.json
    addAutoPatchelfSearchPath "$engine"

    cd terminal
    cp -r serve strata_control strata_cli tools data "$share/"
    mkdir tokenizer-hf
    cp ${tokenizer} tokenizer-hf/tokenizer.json
    cp ${chatTemplate} tokenizer-hf/chat_template.jinja
    PYTHONPATH=tools python - "$share" <<'PY'
    import sys
    from strata_tokenizer import extract_hf
    extract_hf("tokenizer-hf", sys.argv[1], pre="qwen35")
    PY

    makeWrapper "$engine/strata-q4-lite" "$out/bin/strata-q4-lite" \
      --set-default STRATA_HIPBLASLT_TUNING "$engine/tuning/gfx1151-hipblaslt-100401.txt"
    makeWrapper ${python}/bin/python "$out/bin/strata-server" \
      --add-flags "-m serve.server" --chdir "$share"

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/strata-q4-lite" --version
    "$out/bin/strata-server" --help > /dev/null
    cd "$out/share/strata"
    python - "$out/bin/strata-q4-lite" <<'PY'
    import os
    import sys
    from pathlib import Path
    from types import SimpleNamespace
    from serve import qwen4_kind, server

    exe = sys.argv[1]
    mtp = Path(os.environ["TMPDIR"]) / "qwen4-test-mtp.strata"
    mtp.touch()
    args = qwen4_kind.strata_engine_args({
        "backend": "hip",
        "args": ["--model", "Qwen4-35B-A3B-Ultra.strata", "--vision", "Vision.strata", "--vision-device", "cpu"],
        "qwen4_mtp": str(mtp),
    }, exe, announce=False)
    for flag, value in [("--vision", "Vision.strata"), ("--vision-device", "cpu"), ("--mtp", str(mtp)), ("--spec", "2")]:
        assert args[args.index(flag) + 1] == value, args
    engine = SimpleNamespace(info={"images": 1})
    svc = SimpleNamespace(vision=None, hy4=False, inkling=False, q4s=True, engine=engine)
    assert server.Service.has_vision(svc)
    engine.info["images"] = 0
    assert not server.Service.has_vision(svc)
    PY
    runHook postInstallCheck
  '';

  meta = {
    description = "Strata Qwen4 server with the upstream gfx1151 HIP engine";
    homepage = "https://github.com/Niko1221/Strata";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "strata-server";
  };
}
