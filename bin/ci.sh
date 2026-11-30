#!/bin/bash

# Diff against the state before the push, so every commit pushed together is covered.
# Fall back to the parent commit when there is no usable before SHA (new branch, force push).
diff_base="$GITHUB_BEFORE_SHA"
if [[ -z "$diff_base" || "$diff_base" =~ ^0+$ ]] || ! git cat-file -e "$diff_base^{commit}" 2>/dev/null; then
  diff_base="$GITHUB_SHA~1"
fi
# Deleted files are skipped, as there is nothing left to compute for them.
# Only top-level files are statistics; statistics/abstract/ holds base classes, not pages.
changed_statistic_files=`git diff --name-only --diff-filter=d $diff_base..$GITHUB_SHA | grep -E '^statistics/[^/]+\.rb$' | grep -v '^statistics/index.rb$'`

# A base class in statistics/abstract/ feeds pages that may not be in the diff themselves,
# so a push that touches one (deleted ones included) recomputes every page, like the cron run.
full_build=false
if [[ "$GITHUB_EVENT_NAME" == "schedule" || "$GITHUB_EVENT_NAME" == "workflow_dispatch" ]]; then
  full_build=true
elif git diff --name-only $diff_base..$GITHUB_SHA | grep -q '^statistics/abstract/'; then
  echo "A base class in statistics/abstract/ has changed, computing all statistics."
  full_build=true
fi

if [[ "$full_build" != "true" && "$changed_statistic_files" == "" ]]; then
  echo "There is nothing to compute."
else
  # Set up database.
  bin/init.rb
  printf "database: \"wca_statistics\"\nusername: \"root\"\npassword: \"root\"" > database.yml
  bin/update_database.rb
  # A full build computes all statistics, otherwise just the updated and new ones.
  if [[ "$full_build" == "true" ]]; then
    bin/compute_all.rb || exit 1
  else
    # A for loop, not a piped while loop: the pipe runs the loop in a subshell, where exit 1 does not stop the script.
    for file in $changed_statistic_files; do
      echo "File has changed: $file"
      bin/compute.rb $file || exit 1
    done
  fi
  # Update the index file in both cases.
  bin/compute_index.rb
  # Add the GitHub repository link in the corner of each page.
  github_repo_slug="${GITHUB_REPOSITORY:-jonatanklosko/wca_statistics}"
  github_corner_template_html=`cat bin/templates/github_corner.html`
  github_corner_html="${github_corner_template_html/"<<<GITHUB_REPO_SLUG>>>"/$github_repo_slug}"
  grep --files-without-match "github-corner" build/* | while read file; do
    echo -e "\n\n$github_corner_html" >> $file
  done
fi
