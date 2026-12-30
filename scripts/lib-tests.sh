#!/usr/bin/env bash
# The tests that cover a change to one of the agent libraries (sourced by
# scripts/lib-check.sh for its --quick, after scripts/lib-where.sh).
#
# A file changed since BASE, the branch the library's working copy is on (its
# GitHub's when that's nearer), committed or not:
#
#   X.el                  tests/X-tests.el, and those lib_tests_table names
#   tests/X-tests.el      itself
#   tests/HELPER.el       each test file that requires it, or requires a
#                         helper that does
#   any other             those lib_tests_table names
#
# One that none covers (a doc, a file with no tests, one deleted with its
# tests) is in LIB_UNCOVERED, for lib-check.sh to say.

# The tests of FILE of library NAME that its name doesn't tell, short
# (minimap: tests/agent-workspace-minimap-tests.el): a file with no test file
# of its own, or one that others cover too. By what each test file says it
# tests, and whose functions it calls. A new file with no test file of its
# own: a line here.
lib_tests_table() {
  case $1/$2 in
    agent-ui/agent-ui.el) echo mcp agent doctor request ;;
    agent-ui/agent-ui-canvas.el) echo sections ;;
    agent-ui/agent-ui-catalog.el|agent-ui/scripts/catalog.el) echo components agent ;;
    agent-ui/agent-ui-parts.el) echo core components ;;
    agent-ui/agent-ui-review.el) echo staging components ;;
    agent-ui/assets/*) echo math doctor ;;
    agent-ui/bin/*) echo request mcp bug ;;
    agent-ui/scripts/test-docker.sh|agent-ui/scripts/test.Dockerfile) echo test-docker ;;
    agent-ui/skills/*) echo agent source ;;
    agent-ui/tests/fixtures/agent-ui-dashboards/*) echo dashboards ;;
    agent-ui/tests/fixtures/image.png) echo panel ;;

    agent-workflow/agent-workflow.el) echo pool runs steps files ;;
    agent-workflow/agent-workflow-agents.el) echo files skill steps ;;
    agent-workflow/agent-workflow-answers.el) echo pane runs ;;
    agent-workflow/agent-workflow-back.el) echo runs steps pane ;;
    agent-workflow/agent-workflow-budget.el) echo runs pane pool ;;
    agent-workflow/agent-workflow-check.el) echo files skill ;;
    agent-workflow/agent-workflow-core.el) echo files runs steps ;;
    agent-workflow/agent-workflow-dry.el) echo files pick ;;
    agent-workflow/agent-workflow-imports.el) echo files ;;
    agent-workflow/agent-workflow-list.el) echo pane ;;
    agent-workflow/agent-workflow-log.el) echo pane steps ;;
    agent-workflow/agent-workflow-pane-*.el) echo pane ;;
    agent-workflow/agent-workflow-parts.el) echo files runs ;;
    agent-workflow/agent-workflow-queue.el) echo pick runs steps ;;
    agent-workflow/agent-workflow-request.el) echo runs steps ;;
    agent-workflow/agent-workflow-resume.el) echo runs steps pane ;;
    agent-workflow/agent-workflow-trust.el) echo files ;;
    agent-workflow/agent-workflow-watch.el) echo runs steps ;;
    agent-workflow/agent-workflow-where.el) echo pane steps ;;
    agent-workflow/agent-workflow-workflows.el) echo files flows ;;
    agent-workflow/agent-workflow-worktree.el) echo pool steps merge ;;
    agent-workflow/bin/*) echo files pane pool ;;
    agent-workflow/scripts/test-docker.sh|agent-workflow/scripts/test.Dockerfile) echo test-docker ;;
    agent-workflow/skills/*) echo skill ;;
    agent-workflow/starters/*) echo files ;;
    agent-workflow/tests/flows/*) echo flows ;;
    agent-workflow/tests/stand-in.el) echo pool runs steps ;;

    agent-workspace/agent-workspace.el) echo core request session ;;
    agent-workspace/agent-workspace-app-look.el) echo app minimap pulse ;;
    agent-workspace/agent-workspace-app-stage.el) echo app hands room-pane ;;
    agent-workspace/agent-workspace-coordinator-questions.el) echo coordinator-unfinished coordinator-steps flow-pane-coordinator ;;
    agent-workspace/agent-workspace-issues.el) echo app issues-watch issues-give issues-reader coordinator-dispatch ;;
    agent-workspace/agent-workspace-parts.el) echo core app ;;
    agent-workspace/agent-workspace-pins.el) echo favourites saved ;;
    agent-workspace/agent-workspace-scaling-remove.el) echo scaling-act flow-pane-scaling ;;
    agent-workspace/agent-workspace-worktree-names.el) echo worktree workers ;;
    agent-workspace/bin/*) echo request messages new ;;
    agent-workspace/README.md|agent-workspace/skills/*) echo skill ;;
    agent-workspace/docs/customization.md) echo scaling ;;
    agent-workspace/scripts/compile.sh) echo compile ;;
    agent-workspace/scripts/test-docker.sh|agent-workspace/scripts/test.Dockerfile) echo test-docker ;;
    agent-workspace/scripts/test.sh) echo test-script ;;
    agent-workspace/starters/crews/*) echo crews skill ;;
    agent-workspace/starters/flows/*) echo flow-starters flow-draft skill ;;
    agent-workspace/starters/monitors/*) echo monitors skill ;;
    agent-workspace/starters/roles/*) echo roles crews skill ;;
    agent-workspace/tests/fixtures/crews/*|agent-workspace/tests/fixtures/starters/*) echo crews coordinator-dispatch ;;
    agent-workspace/tests/fixtures/*) echo flows flow-pane request ;;
    agent-workspace/tests/stand-in-bd.pl) echo coordinator-dispatch coordinator-steps flow-move ;;
    agent-workspace/tests/stand-in.el) echo session messages hands app ;;

    agent-workspace-telegram/agent-workspace-telegram-bot-http.el) echo bot voice stand-in ;;
    agent-workspace-telegram/agent-workspace-telegram-crew-listing.el) echo crew-agents crew-monitors crew-pause crew-requests ;;
    agent-workspace-telegram/agent-workspace-telegram-crew-questions.el) echo crews crew-requests crew-talk ;;
    agent-workspace-telegram/agent-workspace-telegram-crew-topics.el) echo crew-threads ;;
    agent-workspace-telegram/agent-workspace-telegram-parts.el) echo tests crews ;;
    agent-workspace-telegram/scripts/compile.sh) echo compile ;;
    agent-workspace-telegram/scripts/test-docker.sh|agent-workspace-telegram/scripts/test.Dockerfile) echo test-docker ;;
    agent-workspace-telegram/scripts/test.sh) echo test-script ;;

    agent-panel/agent-panel-*.el|agent-panel/tests/fixtures/*) echo tests ;;
  esac
}

# The test file TEST of library NAME in DIR, as someone names it: its path,
# its name, or short (minimap; tests: the library's own). Nothing: none.
lib_test_file() {
  local dir=$1 name=$2 test=$3 file
  test=${test#tests/}
  test=${test%.el}
  test=${test%-tests}
  for file in "$test-tests" "$name-$test-tests" "$name-$test"; do
    [ -f "$dir/tests/$file.el" ] || continue
    case $file in *-tests) printf 'tests/%s.el' "$file"; return 0 ;; esac
  done
}

# The commit DIR's change starts from: where HEAD left BASE, or BASE on its
# GitHub, or main, whichever is nearest. Nothing: none of them is there.
lib_tests_base() {
  local dir=$1 base=$2 ref at best=''
  for ref in "refs/heads/$base" "refs/remotes/origin/$base" refs/remotes/origin/main refs/heads/main; do
    # The working copy's own branch isn't what it left.
    [ "$ref" != "refs/heads/$(lib_branch "$dir")" ] || continue
    at=$(git -C "$dir" merge-base HEAD "$ref" 2>/dev/null </dev/null) || continue
    if [ -z "$best" ] || git -C "$dir" merge-base --is-ancestor "$best" "$at" </dev/null; then
      best=$at
    fi
  done
  printf '%s' "$best"
}

# The files changed in DIR since COMMIT, committed or not, new ones too.
lib_tests_changed() {
  {
    git -C "$1" -c core.quotePath=false diff --name-only --no-renames "$2" -- </dev/null &&
      git -C "$1" -c core.quotePath=false ls-files --others --exclude-standard </dev/null
  } | sort -u
}

# The test files in DIR that require the helper tests/HELPER.el, or a helper
# that does.
lib_tests_requiring() {
  local dir=$1 todo=$2 seen=' ' helper file
  while [ -n "$todo" ]; do
    helper=${todo%% *}
    case $todo in *' '*) todo=${todo#* } ;; *) todo='' ;; esac
    case $seen in *" $helper "*) continue ;; esac
    seen="$seen$helper "
    for file in $(cd "$dir" && grep -lE "^[[:space:]]*\(require '${helper}[ )]" tests/*.el 2>/dev/null); do
      case $file in
        *-tests.el) echo "$file" ;;
        *) file=${file#tests/}; todo="${todo:+$todo }${file%.el}" ;;
      esac
    done
  done
}

# lib_tests DIR NAME BASE [TEST...]: what covers the change in DIR, a checkout
# of library NAME, since it left the branch BASE:
#
#   LIB_TESTS      its test files, tests/X-tests.el, sorted, a line each, the
#                  TESTs named among them
#   LIB_UNCOVERED  the files changed that none covers, a line each
#
# 2, said in LIB_TESTS_ERROR: a TEST that isn't there, or no commit to tell
# the change from.
# shellcheck disable=SC2034 # read by the script sourcing it
lib_tests() {
  local dir=$1 name=$2 base=$3 from file test found covered tests='' uncovered=''
  shift 3
  LIB_TESTS='' LIB_UNCOVERED='' LIB_TESTS_ERROR=''
  for test in "$@"; do
    found=$(lib_test_file "$dir" "$name" "$test")
    [ -n "$found" ] || { LIB_TESTS_ERROR="no test file $test in $dir/tests"; return 2; }
    tests="$tests$found"$'\n'
  done
  from=$(lib_tests_base "$dir" "$base")
  [ -n "$from" ] || { LIB_TESTS_ERROR="what changed can't be told: no $base in $dir to compare with"; return 2; }
  while IFS= read -r file; do
    [ -n "$file" ] || continue
    covered=''
    case $file in
      tests/*-tests.el) [ ! -f "$dir/$file" ] || covered=$file$'\n' ;;
      tests/*/*) ;;
      tests/*.el) covered=$(lib_tests_requiring "$dir" "$(basename "$file" .el)") ;;
      */*) ;;
      *.el) covered=$(lib_test_file "$dir" "$name" "${file%.el}-tests") ;;
    esac
    covered=$covered$'\n'
    for test in $(lib_tests_table "$name" "$file"); do
      found=$(lib_test_file "$dir" "$name" "$test")
      [ -z "$found" ] || covered=$covered$found$'\n'
    done
    if [ -n "${covered//$'\n'/}" ]; then
      tests=$tests$covered
    else
      [ -e "$dir/$file" ] || file="$file (deleted)"
      uncovered=$uncovered$file$'\n'
    fi
  done <<EOF
$(lib_tests_changed "$dir" "$from")
EOF
  LIB_TESTS=$(printf '%s' "$tests" | sed '/^$/d' | sort -u)
  LIB_UNCOVERED=${uncovered%$'\n'}
}
