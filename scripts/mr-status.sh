#!/usr/bin/env bash
# One-shot status of a merge/pull request: merge state, pipeline + failed jobs, unresolved threads.
# Usage: mr-status.sh <repo-alias|group/project> <number>
#        mr-status.sh mine        (your open requests across the workspace repos)
# Uses the CLI's own login (glab auth login / gh auth login); no token is read or stored here.
# Needs glab (FORGE=gitlab) or gh (FORGE=github), plus jq.
set -euo pipefail
here="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=../lib/lib.sh
source "$here/../lib/lib.sh"
case "${1:-}" in -h|--help) sed -n '2,/^set /p' "${BASH_SOURCE[0]}" | sed '$d; s/^# \{0,1\}//'; exit 0 ;; esac
wf_load "$here/.."

uri() { jq -rn --arg s "$1" '$s|@uri'; }

resolve_project() {
  local want="$1" alias proj
  while IFS=$'\t' read -r _ alias proj; do
    [[ "$want" == "$alias" ]] && { echo "$proj"; return; }
  done < <(wf_repos)
  # Only a plain group/name is accepted, so the value cannot alter the API path.
  [[ "$want" =~ ^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)+$ && "$want" != *..* ]] && { echo "$want"; return; }
  echo "unknown repo alias: $want" >&2; exit 2
}

gitlab_mine() {
  local me proj
  me=$(glab api user | jq -r .username)
  while IFS=$'\t' read -r _ _ proj; do
    glab api "projects/$(uri "$proj")/merge_requests?state=opened&author_username=$(uri "$me")&per_page=100" \
      | jq -r --arg r "${proj##*/}" '.[] | "\($r) !\(.iid)  \(.detailed_merge_status)  \(.title)"'
  done < <(wf_repos)
}

gitlab_one() {
  local p mr pid
  p=$(uri "$1")
  api() { glab api "projects/$p/$1"; }
  mr=$(api "merge_requests/$2")
  jq -r '"!\(.iid) \(.title)\n  \(.web_url)\n  state=\(.state) draft=\(.draft) merge_status=\(.detailed_merge_status) conflicts=\(.has_conflicts) threads_resolved=\(.blocking_discussions_resolved)\n  \(.source_branch) -> \(.target_branch)"' <<<"$mr"
  pid=$(jq -r '.head_pipeline.id // empty' <<<"$mr")
  if [[ -n "$pid" ]]; then
    jq -r '"pipeline #\(.head_pipeline.id): \(.head_pipeline.status)  \(.head_pipeline.web_url)"' <<<"$mr"
    api "pipelines/$pid/jobs?per_page=100&scope[]=failed" \
      | jq -r '.[] | "  FAILED \(.stage)/\(.name) allow_failure=\(.allow_failure)  \(.web_url)"'
  else
    echo "pipeline: none"
  fi
  api "merge_requests/$2/discussions?per_page=100" | jq -r '
    [ .[] | select(.notes[0].resolvable and (.notes[0].resolved | not)) ] as $open
    | "unresolved threads: \($open | length)",
      ( $open[] | .notes[0] | "  - \(.author.username) \(.position.new_path // "")\(if .position.new_line then ":\(.position.new_line)" else "" end): \(.body | gsub("\n"; " ") | .[0:160])" )'
}

github_mine() {
  local proj
  while IFS=$'\t' read -r _ _ proj; do
    gh pr list -R "$proj" --author @me --state open --json number,title,mergeStateStatus \
      | jq -r --arg r "${proj##*/}" '.[] | "\($r) #\(.number)  \(.mergeStateStatus)  \(.title)"'
  done < <(wf_repos)
}

github_one() {
  local proj="$1" n="$2"
  gh pr view "$n" -R "$proj" --json number,title,url,state,isDraft,mergeable,mergeStateStatus,reviewDecision,headRefName,baseRefName \
    | jq -r '"#\(.number) \(.title)\n  \(.url)\n  state=\(.state) draft=\(.isDraft) mergeable=\(.mergeable) merge_state=\(.mergeStateStatus) review=\(.reviewDecision)\n  \(.headRefName) -> \(.baseRefName)"'
  gh pr checks "$n" -R "$proj" --json name,state,link 2>/dev/null \
    | jq -r '"checks: \(length)", (.[] | select(.state=="FAILURE" or .state=="ERROR") | "  FAILED \(.name)  \(.link)")' \
    || echo "checks: none"
  # shellcheck disable=SC2016  # the $-variables belong to the GraphQL query, not to bash
  gh api graphql -F owner="${proj%%/*}" -F name="${proj#*/}" -F n="$n" -f query='
    query($owner:String!,$name:String!,$n:Int!){repository(owner:$owner,name:$name){pullRequest(number:$n){
      reviewThreads(first:100){nodes{isResolved path line comments(first:1){nodes{author{login} body}}}}}}}' \
    | jq -r '[.data.repository.pullRequest.reviewThreads.nodes[] | select(.isResolved|not)] as $open
      | "unresolved threads: \($open|length)",
        ($open[] | "  - \(.comments.nodes[0].author.login) \(.path // ""):\(.line // "") \(.comments.nodes[0].body | gsub("\n";" ") | .[0:160])")'
}

if [[ "$FORGE" == gitlab ]]; then
  export GITLAB_HOST="$FORGE_HOST"
  cd ~  # glab resolves the project from the current git checkout and fails inside worktrees
fi

if [[ "${1:-}" == "mine" ]]; then
  "${FORGE}_mine"
  exit 0
fi

proj=$(resolve_project "${1:?repo alias or group/project}")
num="${2:?request number}"
[[ "$num" =~ ^[0-9]+$ ]] || { echo "request number must be numeric" >&2; exit 2; }
"${FORGE}_one" "$proj" "$num"
