{
  lib,
  buildGoModule,
  fetchFromGitHub,
  gitMinimal,
  versionCheckHook,
}:
# Backport until the pinned nixpkgs provides gh-stack.
buildGoModule (finalAttrs: {
  pname = "gh-stack";
  version = "0.3.0";

  src = fetchFromGitHub {
    owner = "github";
    repo = "gh-stack";
    tag = "v${finalAttrs.version}";
    hash = "sha256-dENuxVuz68Y7P8WW5C7pzVbfJRxGMGIKQ2AnWrTacOs=";
  };
  vendorHash = "sha256-y+eTfmZTdSkHh943o/XtFrrMWv/lxvWekKUp/JKb0h4=";

  subPackages = [ "." ];
  ldflags = [
    "-s"
    "-X=github.com/github/gh-stack/cmd.Version=${finalAttrs.version}"
  ];

  nativeCheckInputs = [ gitMinimal ];
  preCheck = ''
    git init --quiet
    originalSubPackages="$subPackages"
    unset subPackages
  '';
  postCheck = ''
    subPackages="$originalSubPackages"
  '';
  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;

  meta = {
    description = "GitHub CLI extension for stacked pull requests";
    homepage = "https://github.com/github/gh-stack";
    license = lib.licenses.mit;
    mainProgram = "gh-stack";
  };
})
