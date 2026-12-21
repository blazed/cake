{ pkgs, inputs, ... }:
let
  builders = import ../users/profiles/jailed-agents-builders.nix { inherit pkgs inputs; };
in
pkgs.runCommand "agent-ws-prepare"
  {
    nativeBuildInputs = [
      builders.hostLauncher
      pkgs.git
      pkgs.jujutsu
      pkgs.jq
    ];
  }
  ''
    export HOME="$TMPDIR/home" JJ_USER=Tester JJ_EMAIL=test@example.org
    mkdir "$HOME"
    jj git init --colocate "test repo"
    cd "test repo"
    echo 'touch "$HOME/activated"' > .envrc
    jj describe -m base
    base=$(jj log -G -r @ -T commit_id)
    jj new -m coordinator
    before=$(jj log -G -r @ -T change_id)

    info=$(agent-ws prepare feature-a --revision @-)
    ws=$(jq -er .path <<< "$info")
    test "$ws" = "$PWD-feature-a"
    test "$(jq -er .name <<< "$info")" = feature-a
    test "$(jq -er .parent <<< "$info")" = "$base"
    test "$(jj -R "$ws" log -G -r @- -T commit_id)" = "$base"
    test "$(jj -R "$ws" log -G -r @ -T change_id)" = "$(jq -er .changeId <<< "$info")"
    test "$(jj log -G -r @ -T change_id)" = "$before"
    task=$(jq -er .changeId <<< "$info")
    jj -R "$ws" describe -m "[task:todo] Example"
    jj -R "$ws" new -m other
    (cd "$ws" && agent-ws prepare feature-b --revision "$task") | jq -e --arg path "$PWD-feature-b" '.path == $path'
    jj -R "$PWD-feature-b" edit "$task"
    test "$(jj -R "$PWD-feature-b" log -G -r @ -T change_id)" = "$task"
    test ! -e "$HOME/activated"

    mkdir "$PWD-existing"
    ln -s missing "$PWD-link"
    for name in default ../escape existing link feature-a; do
      if agent-ws prepare "$name" --revision @; then exit 1; fi
    done
    for rev in 'none()' '@ | @-'; do
      if agent-ws prepare invalid --revision "$rev"; then exit 1; fi
    done
    test ! -e "$PWD-invalid"
    touch "$out"
  ''
