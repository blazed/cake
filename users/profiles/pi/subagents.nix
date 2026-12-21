{ pkgs }:
let
  # Edxeth v2.9.2; the npm package named pi-subagents belongs to Nico.
  src = pkgs.fetchFromGitHub {
    owner = "edxeth";
    repo = "pi-subagents";
    rev = "cf6dbf41c17986f3882e6804a68e8fb8282d25e6";
    hash = "sha256-Z95FzKiENUM8BsmkW3uiBNY97/+DTCaa94wA2XCAMcI=";
  };
  # Edxeth sends POSIX syntax to the new pane. Remove when upstream supports Nushell.
  shellArgs = ''"--", "${pkgs.bash}/bin/bash", "--noprofile", "--norc"'';
in
pkgs.runCommand "pi-subagents-2.9.2" { } ''
  mkdir -p "$out"
  cd "$out"
  cp -r ${src}/{LICENSE,package.json,src} .
  chmod u+w src/mux/surfaces.ts
  substituteInPlace src/mux/surfaces.ts \
    --replace-fail '["cli", "spawn", "--cwd", process.cwd()]' \
                   '["cli", "spawn", "--cwd", process.cwd(), ${shellArgs}]' \
    --replace-fail 'if (fromSurface) args.push("--pane-id", fromSurface);' \
                   'if (fromSurface) args.push("--pane-id", fromSurface); args.push(${shellArgs});'
''
