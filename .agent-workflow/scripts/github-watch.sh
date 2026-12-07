#!/usr/bin/env bash
# GitHub Actions watched: the github workflow's third step
# (.agent-workflow/workflows/github.yml). The runs of origin's main (its last
# commit, as pushed) watched until they're all done: finished already, their
# verdict at once; none at all (GITHUB_APPEAR seconds): said, on, if none
# was to run (see none_ran below), else the run asks you. While it
# waits, a line each time where they are changes (07b23a4: 2 of 4 done ·
# Tests ✓ · End-to-end tests …): its run's pane shows them as they come.
#
# Exit status: 0 all passed (or none ran); 1 one failed: its failed jobs'
# logs printed (the workflow gives them to its ci agent, which fixes the
# code or its test and commits; then the job runs again from its push); 2 it
# can't (gh failing, a run cancelled, none started though one should have):
# the run asks you.
#
# gh is asked about GITHUB_REMOTE's own repository (-R, from its URL), not
# its default one (upstream, in a fork).
#
# GITHUB_REMOTE (origin), GITHUB_POLL (30: seconds between looks),
# GITHUB_APPEAR (300: seconds a pushed commit's runs have to show up),
# GITHUB_LOG_LINES (150: a failed job's last lines printed).

set -uo pipefail

remote=${GITHUB_REMOTE:-origin}
poll=${GITHUB_POLL:-30}
appear=${GITHUB_APPEAR:-300}
log_lines=${GITHUB_LOG_LINES:-150}
main=${MAIN_BRANCH:-main}

if ! git fetch -q "$remote" "$main"; then
  echo "github-watch.sh: git fetch $remote $main failed" >&2
  exit 2
fi
target=$(git rev-parse "$remote/$main")

# gh asked about the remote's own repository (HOST/OWNER/NAME, from its URL
# as configured, before any insteadOf), not its default one (upstream, in a
# fork): -R. A URL not naming one (a local path): gh's default.
repo=()
url=$(git config --get "remote.$remote.url")
slug=$(printf '%s\n' "$url" | sed -nE 's#^(https?://|ssh://|git://)([^@/]+@)?([^/:]+)(:[0-9]+)?/([^/]+)/([^/]+)$#\3/\5/\6#p;
                                    s#^([^@/]+@)([^/:]+):([^/]+)/([^/]+)$#\2/\3/\4#p' | head -1)
slug=${slug%/}
slug=${slug%.git}
[ -n "$slug" ] && repo=(-R "$slug")

# No run showed up in time: nothing to check (0) only when none was to run:
# its message asks GitHub to skip them ([skip ci]...), or no workflow of its
# tree runs on a push. Else one should have run and GitHub didn't start it
# (an outage, Actions turned off, the repository moved): the run asks you
# (2), never green with nothing checked.
#
# grep -q reads git's output from < <(...), not a pipe: done at its first
# match, git still writing a long text is killed (SIGPIPE), and under
# pipefail a pipe's status was git's: a match missed.
none_ran() {
  if grep -Eiq '\[(skip ci|ci skip|no ci|skip actions|actions skip)\]|^skip-checks: *true' \
       < <(git log -1 --format=%B "$target"); then
    echo "github-watch.sh: ${target:0:7} asks GitHub to skip its Actions (its message): nothing to check"
    exit 0
  fi
  local file expected=
  while IFS= read -r file; do
    case $file in *.yml|*.yaml) ;; *) continue ;; esac
    # on: push, on: [push, ...], or push under on: (a key, a list's item).
    if grep -Eq '^[[:space:]]*.?on.?[[:space:]]*:.*push|^[[:space:]]*push[[:space:]]*:|^[[:space:]]*-[[:space:]]*push[[:space:]]*$' \
         < <(git show "$target:$file" 2>/dev/null); then
      expected="$expected${expected:+, }${file#.github/workflows/}"
    fi
  done < <(git ls-tree -r --name-only "$target" -- .github/workflows 2>/dev/null)
  if [ -z "$expected" ]; then
    echo "github-watch.sh: no GitHub Actions run for ${target:0:7} after ${appear}s, and none runs on a push: nothing to check"
    exit 0
  fi
  echo "github-watch.sh: no GitHub Actions run for ${target:0:7} after ${appear}s, though $expected runs on a push: GitHub didn't start it (see the repository's Actions; start it by hand: gh workflow run), then go on" >&2
  exit 2
}

waited=0
said=
# Where they are, said once it changed: waiting for them to show up, or
# each run's state (… running, ✓ passed, ✗ not).
say() {
  if [ "$1" != "$said" ]; then
    echo "$1"
    said=$1
  fi
}
while :; do
  runs=$(gh run list ${repo[@]+"${repo[@]}"} --commit "$target" --limit 50 --json databaseId,workflowName,status,conclusion \
           --jq '.[] | "\(.databaseId)\t\(.status)\t\(.conclusion)\t\(.workflowName)"' 2>&1) || {
    echo "github-watch.sh: gh run list failed: $runs" >&2
    exit 2
  }
  if [ -z "$runs" ]; then
    say "${target:0:7}: waiting for its GitHub Actions runs to show up"
  else
    say "${target:0:7}: $(printf '%s\n' "$runs" | awk -F'\t' '
      { total++
        if ($2 != "completed") mark = "…"
        else { finished++; mark = ($3 == "success" || $3 == "skipped" || $3 == "neutral") ? "✓" : "✗" }
        names = names " · " $4 " " mark }
      END { printf "%d of %d done%s", finished, total, names }')"
  fi
  if [ -z "$runs" ]; then
    if [ "$waited" -ge "$appear" ]; then
      none_ran
    fi
  elif ! printf '%s\n' "$runs" | awk -F'\t' '$2 != "completed" { found = 1 } END { exit !found }'; then
    break
  fi
  sleep "$poll"
  waited=$((waited + poll))
done

failed=$(printf '%s\n' "$runs" | awk -F'\t' '$3 != "success" && $3 != "skipped" && $3 != "neutral"')
if [ -z "$failed" ]; then
  echo "github-watch.sh: ${target:0:7} green: $(printf '%s\n' "$runs" | awk -F'\t' '{ printf "%s%s", sep, $4; sep = ", " }') passed"
  exit 0
fi
if printf '%s\n' "$failed" | awk -F'\t' '$3 == "cancelled" { found = 1 } END { exit !found }'; then
  printf '%s\n' "$failed" >&2
  echo "github-watch.sh: a run of ${target:0:7} was cancelled: run it again on GitHub (gh run rerun ID), then go on" >&2
  exit 2
fi
echo "GitHub Actions failed on $main (${target:0:7}):"
printf '%s\n' "$failed" | while IFS=$'\t' read -r id _status conclusion name; do
  echo
  echo "== $name: $conclusion (gh run view $id)"
  gh run view ${repo[@]+"${repo[@]}"} "$id" --log-failed 2>&1 | tail -n "$log_lines"
done
exit 1
