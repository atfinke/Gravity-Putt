#!/bin/bash

set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPOSITORY_ROOT=$(cd "$SCRIPT_DIR/.." && pwd)
PROJECT_RELATIVE_PATH="Gravity Putt/Gravity Putt.xcodeproj/project.pbxproj"
TEMP_ROOT=""
ISOLATED_REPOSITORY=""

usage() {
  cat <<'EOF'
Usage:
  scripts/release.sh candidate [--dry-run] [--yes]
  scripts/release.sh promote <vVERSION-rc.N> [--dry-run] [--yes]

Commands:
  candidate  Merge origin/main into release in an isolated checkout, then
             atomically publish release with the next vVERSION-rc.N tag.
  promote    Add vVERSION to the exact commit identified by a published RC tag.

Options:
  --dry-run  Validate and print the planned operation without changing local
             branches or tags, or changing the remote repository.
  --yes      Skip the interactive confirmation.
EOF
}

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

cleanup() {
  if [ -n "$TEMP_ROOT" ] && [ -d "$TEMP_ROOT" ]; then
    rm -rf -- "$TEMP_ROOT"
  fi
}

trap cleanup EXIT

require_clean_tree() {
  if [ -n "$(git status --porcelain)" ]; then
    fail "working tree must be clean"
  fi
}

read_marketing_version() {
  local project_file=$1
  [ -f "$project_file" ] || fail "Xcode project not found: $project_file"

  local versions
  versions=$(sed -n 's/.*MARKETING_VERSION = \([^;][^;]*\);.*/\1/p' "$project_file" | sort -u)
  [ -n "$versions" ] || fail "MARKETING_VERSION was not found in $project_file"
  if [ "$(printf '%s\n' "$versions" | wc -l | tr -d ' ')" -ne 1 ]; then
    fail "expected one MARKETING_VERSION, found: $(printf '%s' "$versions" | tr '\n' ' ')"
  fi
  printf '%s' "$versions"
}

confirm() {
  local assume_yes=$1
  local message=$2
  if [ "$assume_yes" = "true" ]; then
    return
  fi
  printf '%s [y/N] ' "$message"
  read -r answer
  case "$answer" in
    y|Y|yes|YES) ;;
    *) fail "cancelled" ;;
  esac
}

make_isolated_clone() {
  local origin_fetch_url=$1
  local origin_push_url=$2
  TEMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/gravity-putt-release.XXXXXX")
  local repository="$TEMP_ROOT/repository"
  local allow_bootstrap=${3:-false}
  local branch=release remote_release
  remote_release=$(git ls-remote --heads "$origin_fetch_url" refs/heads/release) ||
    fail "could not query origin/release"
  if [ -z "$remote_release" ]; then
    [ "$allow_bootstrap" = "true" ] || fail "origin/release does not exist"
    branch=main
  fi
  git clone --quiet --no-tags --branch "$branch" "$origin_fetch_url" "$repository" ||
    fail "origin/$branch could not be cloned"
  git -C "$repository" remote set-url --push origin "$origin_push_url"

  local user_name user_email
  user_name=$(git config --get user.name || true)
  user_email=$(git config --get user.email || true)
  [ -n "$user_name" ] || fail "Git user.name is not configured"
  [ -n "$user_email" ] || fail "Git user.email is not configured"
  git -C "$repository" config user.name "$user_name"
  git -C "$repository" config user.email "$user_email"

  ISOLATED_REPOSITORY="$repository"
}

remote_candidate_tags() {
  local repository=$1
  local version=$2
  git -C "$repository" ls-remote --tags --refs origin "refs/tags/v${version}-rc.*" |
    sed 's|.*refs/tags/||'
}

next_candidate_tag() {
  local version=$1
  local published_tags=$2
  local highest=0
  local tag suffix
  while IFS= read -r tag; do
    [ -n "$tag" ] || continue
    suffix=${tag##*.}
    case "$suffix" in
      ''|*[!0-9]*) fail "invalid release-candidate tag: $tag" ;;
    esac
    if [ "$suffix" -gt "$highest" ]; then
      highest=$suffix
    fi
  done <<<"$published_tags"
  printf 'v%s-rc.%s' "$version" "$((highest + 1))"
}

latest_candidate_tag() {
  local version=$1
  local published_tags=$2
  local highest=0
  local latest=""
  local tag suffix
  while IFS= read -r tag; do
    [ -n "$tag" ] || continue
    suffix=${tag##*.}
    case "$suffix" in
      ''|*[!0-9]*) fail "invalid release-candidate tag: $tag" ;;
    esac
    if [ "$suffix" -gt "$highest" ]; then
      highest=$suffix
      latest=$tag
    fi
  done <<<"$published_tags"
  printf '%s' "$latest"
}

candidate() {
  local dry_run=$1
  local assume_yes=$2
  require_clean_tree

  local origin_fetch_url origin_push_url repository
  origin_fetch_url=$(git remote get-url origin) || fail "origin remote does not exist"
  origin_push_url=$(git remote get-url --push origin) || fail "origin push URL does not exist"
  make_isolated_clone "$origin_fetch_url" "$origin_push_url" true
  repository=$ISOLATED_REPOSITORY
  git -C "$repository" fetch --quiet --no-tags origin \
    refs/heads/main:refs/remotes/origin/main || fail "origin/main does not exist"
  git -C "$repository" merge --quiet --no-edit refs/remotes/origin/main

  local version final_tag final_tag_refs published_tags next_tag latest_tag latest_commit
  version=$(read_marketing_version "$repository/$PROJECT_RELATIVE_PATH")
  final_tag="v$version"
  final_tag_refs=$(git -C "$repository" ls-remote --tags --refs origin "refs/tags/$final_tag") ||
    fail "could not query the published final tag"
  if [ -n "$final_tag_refs" ]; then
    fail "marketing version already finalized: $final_tag"
  fi
  published_tags=$(remote_candidate_tags "$repository" "$version") ||
    fail "could not query published release-candidate tags"
  next_tag=$(next_candidate_tag "$version" "$published_tags")
  latest_tag=$(latest_candidate_tag "$version" "$published_tags")
  if [ -n "$latest_tag" ]; then
    git -C "$repository" fetch --quiet --no-tags origin \
      "refs/tags/${latest_tag}:refs/tags/${latest_tag}"
    latest_commit=$(git -C "$repository" rev-parse "${latest_tag}^{commit}")
    if [ "$latest_commit" = "$(git -C "$repository" rev-parse HEAD)" ]; then
      fail "$latest_tag already tags the current release commit"
    fi
  fi

  echo "Marketing version: $version"
  echo "Next candidate: $next_tag"
  echo "Source: origin/main ($(git -C "$repository" rev-parse --short refs/remotes/origin/main))"
  echo "Release result: $(git -C "$repository" rev-parse --short HEAD)"

  if [ "$dry_run" = "true" ]; then
    echo "Dry run: no local branch, local tag, or remote changes made."
    return
  fi

  confirm "$assume_yes" "Publish the isolated release merge as $next_tag?"
  git -C "$repository" tag -a "$next_tag" -m "Gravity Putt $next_tag"
  git -C "$repository" push --atomic origin \
    HEAD:refs/heads/release \
    "refs/tags/${next_tag}:refs/tags/${next_tag}"
  echo "Published $next_tag at $(git -C "$repository" rev-parse HEAD)"
}

promote() {
  local candidate_tag=$1
  local dry_run=$2
  local assume_yes=$3
  require_clean_tree

  case "$candidate_tag" in
    v*-rc.*) ;;
    *) fail "candidate tag must match vVERSION-rc.N" ;;
  esac
  local rc_number=${candidate_tag##*.}
  case "$rc_number" in
    ''|*[!0-9]*) fail "candidate tag must end in a numeric RC" ;;
  esac

  local origin_fetch_url origin_push_url repository
  origin_fetch_url=$(git remote get-url origin) || fail "origin remote does not exist"
  origin_push_url=$(git remote get-url --push origin) || fail "origin push URL does not exist"
  make_isolated_clone "$origin_fetch_url" "$origin_push_url"
  repository=$ISOLATED_REPOSITORY
  if ! git -C "$repository" fetch --quiet --no-tags origin \
    "refs/tags/${candidate_tag}:refs/tags/${candidate_tag}"; then
    fail "published candidate tag does not exist: $candidate_tag"
  fi

  local final_tag=${candidate_tag%-rc.*}
  local final_tag_refs
  final_tag_refs=$(git -C "$repository" ls-remote --tags --refs origin "refs/tags/$final_tag") ||
    fail "could not query the published final tag"
  if [ -n "$final_tag_refs" ]; then
    fail "final tag already exists: $final_tag"
  fi

  local candidate_commit version
  candidate_commit=$(git -C "$repository" rev-parse "refs/tags/${candidate_tag}^{commit}")
  git -C "$repository" merge-base --is-ancestor "$candidate_commit" HEAD ||
    fail "$candidate_tag is not contained in origin/release"
  git -C "$repository" show "$candidate_commit:$PROJECT_RELATIVE_PATH" >"$TEMP_ROOT/project.pbxproj"
  version=$(read_marketing_version "$TEMP_ROOT/project.pbxproj")
  [ "$final_tag" = "v$version" ] ||
    fail "$candidate_tag does not match its MARKETING_VERSION ($version)"

  echo "Accepted candidate: $candidate_tag"
  echo "Release tag: $final_tag"
  echo "Commit: $candidate_commit"
  if [ "$dry_run" = "true" ]; then
    echo "Dry run: no local tag or remote changes made."
    return
  fi

  confirm "$assume_yes" "Promote $candidate_tag to $final_tag without rebuilding?"
  git -C "$repository" tag -a "$final_tag" "$candidate_commit" -m "Gravity Putt $final_tag"
  git -C "$repository" push origin "refs/tags/${final_tag}:refs/tags/${final_tag}"
  echo "Published $final_tag at $candidate_commit"
}

main() {
  cd "$REPOSITORY_ROOT"
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || fail "not inside a Git repository"

  [ "$#" -ge 1 ] || { usage; exit 1; }
  local command=$1
  shift
  local dry_run=false
  local assume_yes=false
  local candidate_tag=""

  if [ "$command" = "promote" ]; then
    [ "$#" -ge 1 ] || fail "promote requires an RC tag"
    candidate_tag=$1
    shift
  fi

  while [ "$#" -gt 0 ]; do
    case "$1" in
      --dry-run) dry_run=true ;;
      --yes) assume_yes=true ;;
      -h|--help) usage; exit 0 ;;
      *) fail "unknown argument: $1" ;;
    esac
    shift
  done

  case "$command" in
    candidate) candidate "$dry_run" "$assume_yes" ;;
    promote) promote "$candidate_tag" "$dry_run" "$assume_yes" ;;
    -h|--help) usage ;;
    *) usage; fail "unknown command: $command" ;;
  esac
}

main "$@"
