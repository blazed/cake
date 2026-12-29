# GitHub Stacked Pull Requests

Keep JJ responsible for local history and publishing. Use `gh stack` only for
GitHub stack relationships and explicitly approved remote operations.

1. Prepare a linear chain of commits with a bookmark at each intended PR boundary.
2. Inspect every revision being published, including ancestors, for conflicts,
   missing descriptions, and private WIP/draft/task commits. Never bypass
   `git.private-commits` with `--allow-private` or a Git push.
3. Push explicitly selected bookmarks with JJ, then create PRs with explicit
   heads and bases. Each upper PR targets the bookmark immediately below it.
4. Link full PR URLs in bottom-to-top order:

```nu
jj git push --bookmark blzd/first --bookmark blzd/second

gh pr create --head blzd/first --base main
gh pr create --head blzd/second --base blzd/first

# Replace these with the full PR URLs returned above.
gh stack link https://github.com/owner/repo/pull/1501 https://github.com/owner/repo/pull/1502
```

Use only verified PR URLs. `gh stack link` can interpret a bare number as a
branch name if the PR is missing. It pushes branches through Git, bypassing
JJ's private-commit checks. Linking is a remote mutation:
it can create stack relationships and retarget existing PR bases. Obtain the
same publishing authorization as for opening a PR.

For later edits, use JJ to rewrite/rebase and push all affected bookmarks. To add
a layer, create its PR and link the full ordered list of PR URLs again.
Do not use `gh stack init`, `submit`, `push`, `sync`, `rebase`, or checkout/navigation
commands in a JJ workspace; they introduce Git-based local state or bypass JJ
publishing safeguards.

After GitHub rebases a stack or merges its lower layers, `jj git fetch` and inspect
local/remote bookmarks and ancestry before rebasing or pushing again. Remote
rewrites may differ from local revisions; never blindly overwrite them.

Merging an upper PR can merge every layer below it; auto-merge applies to that
whole group too. Confirm the full affected PR list and merge method before an
explicit remote merge such as `gh stack merge <pr-number>`. Permission to push,
link, or open PRs is not permission to merge them.

References: [CLI commands](https://docs.github.com/en/pull-requests/reference/stacked-prs-cli-commands)
and [JJ interoperability](https://docs.github.com/en/pull-requests/reference/use-other-tools-with-stacked-pull-requests).
