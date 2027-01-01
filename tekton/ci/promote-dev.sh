#!/bin/sh
set -eu

source_commit=$(cat ../commit-sha)
printf '%s\n' "$source_commit" | grep -Eq '^[0-9a-f]{40}$'
registry=image-registry.openshift-image-registry.svc:5000/sharoq1356-dev

read_digest() {
  repository="$registry/livepoll-$1"
  ref=$(cat "../$1-image")
  case "$ref" in
    "$repository"@sha256:*) ;;
    *) echo "Unexpected image reference for $1" >&2; return 1 ;;
  esac
  digest=${ref##*@}
  printf '%s\n' "$digest" | grep -Eq '^sha256:[0-9a-f]{64}$'
  printf '%s\n' "$digest"
}

api_digest=$(read_digest server)
ui_digest=$(read_digest client)
source_repo=https://github.com/shariq1356/LivePoll.git
gitops_repo=ssh://git@ssh.github.com:443/shariq1356/LivePoll.git
branch=gitops/dev

latest_main() {
  git ls-remote --exit-code "$source_repo" refs/heads/main | cut -f1
}

tmp=$(mktemp -d /tmp/livepoll-gitops.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
install -m 600 /gitops-ssh/ssh-privatekey "$tmp/key"
export GIT_SSH_COMMAND="ssh -i $tmp/key -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=/gitops-ssh/known_hosts"

git clone --branch "$branch" --single-branch "$gitops_repo" "$tmp/checkout"
cd "$tmp/checkout"
git config user.name 'LivePoll Tekton'
git config user.email 'livepoll-tekton@users.noreply.github.com'

values=deploy/livepoll/values-dev.yaml
for attempt in 1 2 3; do
  # An older run must not roll dev back after a newer push.
  current_main=$(latest_main)
  test -n "$current_main"
  if [ "$source_commit" != "$current_main" ]; then
    printf 'Skipping dev promotion for %s. main now points to %s.\n' "$source_commit" "$current_main"
    exit 0
  fi

  awk -v api="$api_digest" -v ui="$ui_digest" '
    /^[^ #][^:]*:/ { section = $1 }
    section == "api:" && /^  digest:/ { $0 = "  digest: " api; api_count++ }
    section == "ui:" && /^  digest:/ { $0 = "  digest: " ui; ui_count++ }
    { print }
    END { if (api_count != 1 || ui_count != 1) exit 1 }
  ' "$values" > "$tmp/values.yaml"
  cat "$tmp/values.yaml" > "$values"

  if git diff --quiet -- "$values"; then
    echo 'Dev already pins both verified digests.'
    exit 0
  fi
  git add -- "$values"
  git commit -m "Promote LivePoll dev from $source_commit"

  # Recheck after preparing the commit and use a normal fast-forward push.
  current_main=$(latest_main)
  test -n "$current_main"
  if [ "$current_main" != "$source_commit" ]; then
    echo 'main advanced while preparing the dev update. Skipping promotion.'
    exit 0
  fi
  if git push origin "HEAD:refs/heads/$branch"; then
    printf 'GitOps commit %s\n' "$(git rev-parse HEAD)"
    printf 'Verified API %s\nVerified UI  %s\n' "$api_digest" "$ui_digest"
    exit 0
  fi
  if [ "$attempt" -lt 3 ]; then
    git fetch origin "$branch"
    git reset --hard FETCH_HEAD
  fi
done

echo 'Failed to push the dev GitOps update after three attempts.' >&2
exit 1
