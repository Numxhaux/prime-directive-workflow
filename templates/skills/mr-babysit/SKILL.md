---
name: mr-babysit
description: Drive {{CHANGE_REQUEST}}s in the {{WORKSPACE_NAME}} workspace to merge-ready (pipeline green, threads resolved, no conflicts). Use for "check on {{CHANGE_REQUEST}} n", "babysit", "get it green", "anything outstanding on my {{CHANGE_REQUEST}}s", or right after opening one.
license: MIT
compatibility: Needs git and bash, plus gh (GitHub) or glab (GitLab) and jq for agent-docs/scripts/mr-status.sh. Expects the prime-directive-workflow kit to be installed in the workspace (agent-docs/).
metadata:
  author: dcbert
  version: "1.0"
---

# {{CHANGE_REQUEST}} babysit

Status comes from `agent-docs/scripts/mr-status.sh` ({{FORGE}} on {{FORGE_HOST}}):

- `agent-docs/scripts/mr-status.sh mine` lists your open {{CHANGE_REQUEST}}s across the workspace repos.
- `agent-docs/scripts/mr-status.sh <alias|project> <number>` shows merge state, the pipeline and its failed jobs, and unresolved threads with file:line. Aliases: {{REPO_ALIASES}}.

## Steps

1. **Declare the mode** before polling. *Check* means one status pass, then report. *Drive* means loop until merge-ready or blocked. "Check on" or "anything outstanding" is check. "Babysit" or "get it green" is drive.
2. **Status pass.** Run the script for each {{CHANGE_REQUEST}} in scope.
3. **Failed jobs.** Read the job log. Reproduce locally before changing code. Rerun a flaky job only after the log shows an infrastructure cause (runner, network, registry), and say so.
4. **Threads.** Judge each on its merits. Fix it, or answer with a concrete reason why not. Ask the user only when it is a product call. Never resolve someone else's thread without answering it.
5. **Conflicts.** Rebase on `origin/{{DEFAULT_BRANCH}}`. Force-push only to your own ticket branch, with `--force-with-lease`. Ask first if someone else has pushed to it.
6. **Drive mode.** Use `/loop` with a delay that matches pipeline length. Stop when everything is green and resolved, or when blocked on a human.
7. **Never** merge, mark ready or approve unless the user asked for it in this chat.

**Reply:** per {{CHANGE_REQUEST}}, the link, state, what you fixed or answered, what still blocks it, and who it is waiting on.

If `git push` fails in your environment (no credentials), hand the push to the user as `! git push ...`.
