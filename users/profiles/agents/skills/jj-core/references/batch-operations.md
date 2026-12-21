# Updating multiple JJ descriptions

For task flags, use `jj-todo` rather than text replacement. For other approved
rewrites, work sequentially in the writer workspace. Record the operation ID
first and stop if another writer is active.

1. Inspect the graph and select explicit, stable change IDs. Each must resolve
   to exactly one intended revision. Do not mask multiple matches with `-n1`:
   `jj describe` can apply the same message to every match.
2. Preview each transformation in memory. Use the `description` template, not
   formatted log output. For example, with `$rev` set to a selected change ID:

```nu
jj log -r $rev -G -T 'commit_id ++ "\n"'
let old = (jj log -r $rev -G -T description | complete)
if $old.exit_code != 0 { error make {msg: $old.stderr} }
let proposed = ($old.stdout | str replace --all 'L123' '@label')
print $proposed
```

3. Verify the entire result, including trailers. Skip unchanged output. Stop on
   empty or unexpected output, a failed command or a changed source description.
   Never pipe an unchecked transformation directly into `jj describe --stdin`.
   Avoid predictable shared temporary files.
4. Apply the reviewed value to that revision only and inspect the stored result:

```nu
$proposed | jj describe $rev --stdin
jj log -r $rev -G -T description
```

5. Recheck the affected graph and all rewritten descriptions. If a batch stops
   partway, report completed IDs and the failure; do not automatically restore
   an operation or repeat the whole batch.
