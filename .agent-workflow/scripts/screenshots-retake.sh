#!/usr/bin/env bash
# The examples whose screenshots the screenshots agent found wrong, taken again
# once it fixed what made them so (the capture job's retake step,
# .agent-workflow/workflows/screenshots.yml). It lists them, by name (merge,
# git...: examples/NAME.el), in .agent-shell/screenshots-retake in the job's
# place (out of git); this takes those again (scripts/screenshots.sh NAME...)
# and empties the list.
#
# Exit status: 0 none listed, nothing to take again; 1 taken again (or a name
# that's no example's, or one not captured): the agent told, to look at them
# and say done, the step then run again (its retries, then the run asks you).

LIST=.agent-shell/screenshots-retake

names=()
if [ -f "$LIST" ]; then
  # Names, one or more a line, spaces or commas between.
  read -r -a names <<<"$(tr ',\n\t' '   ' <"$LIST")"
fi
if [ ${#names[@]} -eq 0 ]; then
  rm -f "$LIST"
  echo "none listed in $LIST: nothing to take again"
  exit 0
fi

unknown=()
for name in "${names[@]}"; do
  if ! [[ "$name" =~ ^[a-z0-9][a-z0-9-]*$ ]] || [ ! -f "examples/$name.el" ]; then
    unknown+=("$name")
  fi
done
if [ ${#unknown[@]} -gt 0 ]; then
  echo "$LIST: no example named ${unknown[*]} (examples/NAME.el): list the examples to take again by name, and say done"
  exit 1
fi

rm -f "$LIST"
if scripts/screenshots.sh "${names[@]}"; then
  echo "Taken again: ${names[*]}. Look at each as before (git status --short examples/; unchanged, it looks as HEAD's"
  echo "does): commit the good ones; one still wrong: fix what makes it so and list it again in $LIST, else put it"
  echo "back and say why in your notes. Then say done."
  exit 1
fi
echo "Not every one of ${names[*]} was captured (above): fix what broke it, list those to take again in $LIST, and"
echo "say done."
exit 1
