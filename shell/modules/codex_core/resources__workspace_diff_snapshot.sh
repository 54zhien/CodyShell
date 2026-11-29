set -euo pipefail

# Unstaged-only native workspace preview semantics. Never stage files or write Git objects.
export GIT_OPTIONAL_LOCKS=0
export GIT_LITERAL_PATHSPECS=1
include_file_contents="$1"
maximum_inline_changed_line_count="$2"
maximum_inline_total_changed_line_count="$3"
path_argument_batch_size=1024
temp_files=()
cleanup() {
  if ((${#temp_files[@]})); then
    rm -f "${temp_files[@]}"
  fi
}
trap cleanup EXIT

make_temp_file() {
  temp_path="$(mktemp)"
  temp_files+=("$temp_path")
}

emit_encoded() {
  printf '%s\0' "$1"
  base64 <"$2" | tr -d '\n'
  printf '\0'
}

run_git_capture() {
  local output_file="$1"
  shift
  make_temp_file
  local error_file="$temp_path"
  # Successful Git diffs can warn; stderr must not corrupt the snapshot protocol.
  set +e
  "$@" >"$output_file" 2>"$error_file"
  local status=$?
  set -e
  if [[ "$status" != 0 && "$status" != 1 ]]; then
    emit_encoded commandFailed "$error_file"
    cat "$error_file" >&2
    exit 1
  fi
}

if ! repository_root_path="$(git rev-parse --show-toplevel 2>/dev/null)"; then
  printf 'notGitRepository\0'
  exit 0
fi
cd "$repository_root_path"

# Disable repository-configured programs and diff's index stat-cache refresh.
snapshot_git_arguments=(-c core.fsmonitor=false -c diff.autoRefreshIndex=false)
make_temp_file
filter_options_file="$temp_path"
run_git_capture "$filter_options_file" git config --null --name-only --get-regexp '^filter\..*\.(clean|process|required)$'
while IFS= read -r -d '' filter_option; do
  case "$filter_option" in
    *.required) snapshot_git_arguments+=(-c "$filter_option=false") ;;
    *) snapshot_git_arguments+=(-c "$filter_option=") ;;
  esac
done <"$filter_options_file"

make_temp_file
untracked_paths_file="$temp_path"
run_git_capture "$untracked_paths_file" git "${snapshot_git_arguments[@]}" ls-files --others --exclude-standard -z

printf 'git\0%s\0' "$repository_root_path"
make_temp_file
tracked_numstat_file="$temp_path"
run_git_capture "$tracked_numstat_file" git "${snapshot_git_arguments[@]}" diff --find-renames --numstat -z --no-ext-diff --no-textconv --
make_temp_file
comparison_file="$temp_path"
while IFS= read -r -d '' path; do
  # --no-index reports a new path as a NUL-separated /dev/null → path pair.
  run_git_capture "$comparison_file" git "${snapshot_git_arguments[@]}" diff --no-index --numstat -z --no-ext-diff --no-textconv -- /dev/null "$path"
  cat "$comparison_file" >>"$tracked_numstat_file"
done <"$untracked_paths_file"
emit_encoded trackedNumstat "$tracked_numstat_file"

if [[ "$include_file_contents" == true && -s "$tracked_numstat_file" ]]; then
  make_temp_file
  tracked_diff_file="$temp_path"
  inline_path_batch=()
  inline_changed_line_count=0

  append_inline_diff_batch() {
    ((${#inline_path_batch[@]})) || return 0
    run_git_capture "$comparison_file" git "${snapshot_git_arguments[@]}" diff --find-renames --src-prefix=a/ --dst-prefix=b/ --unified=2 --no-ext-diff --no-textconv -- "${inline_path_batch[@]}"
    cat "$comparison_file" >>"$tracked_diff_file"
    inline_path_batch=()
  }

  while IFS= read -r -d '' numstat_entry; do
    # Preserve tabs and newlines in filenames; only the first two tabs delimit counts.
    lines_added="${numstat_entry%%$'\t'*}"
    remainder="${numstat_entry#*$'\t'}"
    lines_removed="${remainder%%$'\t'*}"
    path="${remainder#*$'\t'}"
    previous_path=""
    if [[ -z "$path" ]]; then
      IFS= read -r -d '' previous_path
      IFS= read -r -d '' path
    fi
    [[ "$lines_added" =~ ^[0-9]+$ ]] || lines_added=0
    [[ "$lines_removed" =~ ^[0-9]+$ ]] || lines_removed=0
    changed_line_count=$((lines_added + lines_removed))
    if ((changed_line_count == 0 || changed_line_count > maximum_inline_changed_line_count || inline_changed_line_count + changed_line_count > maximum_inline_total_changed_line_count)); then
      continue
    fi
    # Match native: spend the inline budget incrementally; retain every file's counts.
    inline_changed_line_count=$((inline_changed_line_count + changed_line_count))
    if [[ "$previous_path" == /dev/null ]]; then
      append_inline_diff_batch
      run_git_capture "$comparison_file" git "${snapshot_git_arguments[@]}" diff --no-index --src-prefix=a/ --dst-prefix=b/ --unified=2 --no-ext-diff --no-textconv -- /dev/null "$path"
      cat "$comparison_file" >>"$tracked_diff_file"
    else
      if ((${#inline_path_batch[@]} + 2 > path_argument_batch_size)); then
        append_inline_diff_batch
      fi
      if [[ -n "$previous_path" ]]; then
        inline_path_batch+=("$previous_path")
      fi
      inline_path_batch+=("$path")
    fi
  done <"$tracked_numstat_file"
  append_inline_diff_batch
  if [[ -s "$tracked_diff_file" ]]; then
    emit_encoded trackedDiff "$tracked_diff_file"
  fi
fi
