# Managed paths and owner files follow CodexRemoteDraftWorkspaceService in superassistant
# 84a0cf877b4afc0d007672898c51a55981818c8e. codex-draft-id is a local cleanup claim.
# Inputs are argv values. The caller supplies separate read-only and write sandboxes.
set -euo pipefail

# Starting a mobile task must not invoke the source checkout's Git hooks.
git() {
  command git -c core.hooksPath=/dev/null "$@"
}

probe() {
  # Each Git launch can cold-start Apple's developer-tool shim on a sandboxed Mac.
  local failure
  if ! failure=$(LC_ALL=C git rev-parse --verify --quiet 'HEAD^{commit}' 2>&1); then
    # An ordinary folder or unborn HEAD has no checkout to offer.
    if [[ -z "$failure" || "$failure" == "fatal: not a git repository"* ]]; then exit 66; fi
    return 1
  fi
  git for-each-ref --sort=-committerdate --format='%(refname)%09%(HEAD)%09%(symref)' refs/heads refs/remotes/origin/HEAD |
    awk -F '\t' '
      $1 == "refs/remotes/origin/HEAD" {
        if ($3 ~ /^refs\/remotes\/origin\//) remote = $3
        next
      }
      {
        heads[$1] = 1
        if ($2 == "*") current = $1
        if (count < 8) recent[++count] = $1
      }
      END {
        if (remote != "") {
          local_ref = remote
          sub(/^refs\/remotes\/origin\//, "refs/heads/", local_ref)
          preferred = (local_ref in heads) ? local_ref : remote
        } else if ("refs/heads/main" in heads) {
          preferred = "refs/heads/main"
        } else if ("refs/heads/master" in heads) {
          preferred = "refs/heads/master"
        }
        # Native reserves one recent slot for the local default (or main/master).
        if (preferred in heads) pinned = preferred
        else if ("refs/heads/main" in heads) pinned = "refs/heads/main"
        else if ("refs/heads/master" in heads) pinned = "refs/heads/master"
        print current
        print preferred
        if (pinned != "") { print pinned; emitted++ }
        for (i = 1; i <= count && emitted < 8; i++) {
          if (recent[i] != pinned) { print recent[i]; emitted++ }
        }
      }' |
    while IFS= read -r ref; do printf '%s\0' "$ref"; done
}

prepare() {
  local storage=$1 codex_home=$2 root git_dir common relative workspace digest variant
  workspace=$(pwd -P)
  root=$(git rev-parse --show-toplevel)
  root=$(cd "$root" && pwd -P)
  git_dir=$(git rev-parse --absolute-git-dir)
  common=$(git rev-parse --path-format=absolute --git-common-dir)
  case "$workspace" in
    "$root") relative="" ;;
    "$root"/*) relative=${workspace#"$root"/} ;;
    *) exit 1 ;;
  esac
  if [[ -z "$storage" ]]; then
    storage="${HOME:?}/.codex-workspaces"
    if [[ "${codex_home%/}" != "${HOME%/}/.codex" ]]; then
      # UUIDv5(URL namespace, absolute Codex home), matching Desktop's custom homes.
      local hash_command=(shasum -a 1)
      if command -v sha1sum >/dev/null; then hash_command=(sha1sum); fi
      digest=$({ printf '\x6b\xa7\xb8\x11\x9d\xad\x11\xd1\x80\xb4\x00\xc0\x4f\xd4\x30\xc8'; printf '%s' "${codex_home%/}"; } | "${hash_command[@]}")
      variant=$(printf '%x' "$(( (16#${digest:16:1} & 3) | 8 ))")
      storage="$storage/instances/${digest:0:8}-${digest:8:4}-5${digest:13:3}-$variant${digest:17:3}-${digest:20:12}"
    fi
    storage="$storage/worktrees"
  fi
  printf '%s\0' "$root" "$git_dir" "$common" "$storage" "$relative"
}

# This trap runs only after this invocation exclusively reserved the parent.
# 65 proves checkout rollback. The caller releases the remaining empty reservation.
rollback() {
  local status=$?
  if [[ -n "${scratch:-}" ]]; then rm -rf -- "$scratch"; fi
  if [[ "$status" -eq 0 ]]; then return; fi
  if [[ -e "$root/.git" ]]; then
    git -C "$source_root" worktree remove --force -- "$root" || exit 74
  fi
  # Git also rolls back a failed add itself. Refuse to discard unexpected files.
  rm -f -- "$container/.codex-worktree-name"
  [[ ! -e "$root" ]] || exit 74
  exit 65
}

# Enabling the extension changes how linked checkouts interpret shared core.bare
# and core.worktree. Stage those main-only keys first, then publish the shared
# config in one rename under Git's config lock. A failed migration leaves the
# original shared config active and every existing checkout usable.
enable_worktree_config() (
  local common config lock key value
  common=$(git -C "$root" rev-parse --path-format=absolute --git-common-dir) || return 1
  config=$(git -C "$root" rev-parse --path-format=absolute --git-path config) || return 1
  lock="$config.lock"
  (set -C; : > "$lock") || return 1
  trap 'rm -f -- "$lock"' EXIT
  cp -p -- "$config" "$lock" || return 1
  if [[ "$(git config --file "$lock" --bool extensions.worktreeConfig)" == true ]]; then return 0; fi
  for key in core.bare core.worktree; do
    if value=$(git config --file "$lock" --get "$key"); then
      if [[ "$key" == core.bare ]]; then
        value=$(git config --file "$lock" --bool core.bare) || return 1
        if [[ "$value" != true ]]; then continue; fi
      fi
      git config --file "$common/config.worktree" "$key" "$value" || return 1
      git config --file "$lock" --unset-all "$key" || return 1
    fi
  done
  # Do not rewrite an included config owned by another repository.
  if git -C "$root" config --file "$lock" --includes --get core.worktree >/dev/null ||
    [[ "$(git -C "$root" config --file "$lock" --includes --bool core.bare)" == true ]]; then return 1; fi
  git config --file "$lock" extensions.worktreeConfig true || return 1
  mv -f -- "$lock" "$config" || return 1
  trap - EXIT
)

create() {
  source_root=$1
  root=$2
  container=${root%/*}
  local workspace=$3 branch=$4 ref commit path
  scratch=""
  trap rollback EXIT
  # Resolve the reference before Git mutates anything. A commit ID also pins the diff base.
  case "$branch" in
    "") ref=HEAD ;;
    refs/remotes/origin/HEAD) exit 65 ;;
    refs/heads/*|refs/remotes/origin/*)
      git check-ref-format "$branch" || exit 65
      # Exact lookup prevents rev-parse's tag/branch namespace guessing.
      ref=$(git -C "$source_root" show-ref --verify --hash "$branch") || exit 65
      ;;
    *) exit 65 ;;
  esac
  commit=$(git -C "$source_root" rev-parse --verify --end-of-options "$ref^{commit}") || exit 65
  git -C "$source_root" worktree add --detach -- "$root" "$commit"
  printf '%s\n' "$5" > "$(git -C "$root" rev-parse --path-format=absolute --git-path codex-draft-id)"
  : > "$container/.codex-worktree-name"
  # Desktop reads this explicit selection even when the source repo has an environment.
  local config_error
  if ! config_error=$(LC_ALL=C git -C "$root" config --worktree codex.localEnvironmentConfigPath __none__ 2>&1); then
    if [[ "$config_error" != *worktreeConfig* ]] ||
      ! enable_worktree_config ||
      ! git -C "$root" config --worktree codex.localEnvironmentConfigPath __none__; then
      printf '%s\n' 'Failed to store the worktree environment selection.' >&2
      # Native treats a write failure as a warning. Never start with a conflicting inherited selection.
      local inherited
      if inherited=$(git -C "$root" config --get codex.localEnvironmentConfigPath); then
        [[ "$inherited" == __none__ ]] || return 1
      else
        [[ "$?" -eq 1 ]] || return 1
      fi
    fi
  fi
  if [[ -z "$branch" ]]; then
    scratch=$(mktemp -d)
    # git apply strips one path component. Keep both prefixes even when the user
    # configured diffs for terminal display rather than patch generation.
    local patch_options=(--binary --unified=3 --src-prefix=a/ --dst-prefix=b/ --no-color --no-ext-diff --no-textconv)
    git -C "$source_root" diff "${patch_options[@]}" "$commit" -- > "$scratch/changes"
    git -C "$source_root" ls-files --others --exclude-standard -z > "$scratch/untracked"
    while IFS= read -r -d '' path; do
      git -C "$source_root" diff "${patch_options[@]}" --no-index -- /dev/null "$path" \
        >> "$scratch/changes" || test "$?" -eq 1
    done < "$scratch/untracked"
    if [[ -s "$scratch/changes" ]]; then git -C "$root" apply --whitespace=nowarn "$scratch/changes"; fi
  fi
  # A different branch can replace the chosen subdirectory with a symlink.
  # Admit only a cwd that is still inside the newly created checkout.
  local physical_root physical_workspace
  physical_root=$(cd "$root" && pwd -P)
  physical_workspace=$(cd "$workspace" && pwd -P)
  [[ "$physical_workspace" == "$physical_root" || "$physical_workspace" == "$physical_root/"* ]]
}

verify_checkout() {
  local marker
  marker=$(git -C "$1" rev-parse --path-format=absolute --git-path codex-draft-id)
  [[ -f "$marker" && "$(cat "$marker")" == "$2" ]]
}

register_owner() (
  local owner_path temporary
  verify_checkout . "$2"
  owner_path=$(git rev-parse --git-path codex-thread.json)
  if [[ -e "$owner_path" ]]; then
    [[ "$(cat "$owner_path")" == "$1" ]]
    return
  fi
  temporary=$(mktemp "${owner_path}.XXXXXX")
  trap 'rm -f -- "$temporary"' EXIT
  printf '%s\n' "$1" > "$temporary"
  # A racing owner cannot be overwritten.
  ln "$temporary" "$owner_path" || [[ "$(cat "$owner_path")" == "$1" ]]
)

case "$1" in
  probe) probe ;;
  prepare) shift; prepare "$@" ;;
  create) shift; create "$@" ;;
  register) register_owner "$2" "$3" ;;
  remove)
    root=$2
    container=${root%/*}
    verify_checkout "$root" "$3"
    owner_path=$(git -C "$root" rev-parse --path-format=absolute --git-path codex-thread.json)
    [[ -f "$container/.codex-worktree-name" && ! -e "$owner_path" ]] || exit 1
    git worktree remove --force -- "$root"
    rm -- "$container/.codex-worktree-name"
    ;;
  *) exit 64 ;;
esac
