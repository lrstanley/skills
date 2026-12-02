#!/usr/bin/env bash
# tells an agent working in a linked git worktree when the repository's default
# branch (master or main) gets commits this branch doesn't have yet, so parallel
# worktrees can pick up each other's landed work.
#
# runs on UserPromptSubmit and PostToolUse. exits 0 silently unless all of these
# are true:
#   - the session's cwd is inside a linked worktree (not the main checkout)
#   - the worktree isn't on the default branch itself
#   - the hook isn't running for a subagent (those are usually read-only reviewers)
#   - the default branch has commits that aren't in HEAD and weren't reported yet
#
# each new commit is reported once per worktree. the last reported tip is kept in
# the worktree's own git dir, so nothing is written into the working tree.
set -euo pipefail

max_subjects=15

input=""
if [[ ! -t 0 ]]; then
    input="$(cat || true)"
fi

field() {
    command -v jq >/dev/null 2>&1 || return 0
    printf '%s' "$input" | jq -r --arg k "$1" '.[$k] // empty' 2>/dev/null || true
}

event="$(field hook_event_name)"
case "$event" in
    UserPromptSubmit | PostToolUse) ;;
    *) exit 0 ;;
esac

[[ -z "$(field agent_id)" ]] || exit 0

cwd="$(field cwd)"
[[ -n $cwd && -d $cwd ]] || cwd="$PWD"
cd "$cwd" 2>/dev/null || exit 0

git_dir="$(git rev-parse --absolute-git-dir 2>/dev/null)" || exit 0
common_dir="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || exit 0
[[ $git_dir != "$common_dir" ]] || exit 0

default=""
if ref="$(git symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null)"; then
    default="${ref#refs/remotes/origin/}"
fi
if [[ -z $default ]] || ! git show-ref --verify --quiet "refs/heads/$default"; then
    default=""
    for name in master main; do
        if git show-ref --verify --quiet "refs/heads/$name"; then
            default="$name"
            break
        fi
    done
fi
[[ -n $default ]] || exit 0
[[ "$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)" != "$default" ]] || exit 0

tip="$(git rev-parse --verify --quiet "refs/heads/$default")" || exit 0
state="$git_dir/agent-default-branch-seen"
seen="$(cat "$state" 2>/dev/null || true)"
[[ $seen != "$tip" ]] || exit 0

# report commits on the default branch that HEAD lacks, minus ones already reported.
# a seen tip that's gone (rewritten history) is dropped rather than trusted.
range=("$tip" "^HEAD")
if [[ -n $seen ]] && git merge-base --is-ancestor "$seen" "$tip" 2>/dev/null; then
    range+=("^$seen")
fi

count="$(git rev-list --no-merges --count "${range[@]}" 2>/dev/null || printf '0')"
printf '%s\n' "$tip" > "$state" 2>/dev/null || true
(( count > 0 )) || exit 0

subjects="$(git log --no-merges --format='- %h %s' -n "$max_subjects" "${range[@]}" 2>/dev/null || true)"
if (( count > max_subjects )); then
    subjects+=$'\n'"- ...and $((count - max_subjects)) more"
fi

noun="commits"
(( count == 1 )) && noun="commit"

message="$(cat <<EOF
FYI, not a task: \`$default\` gained $count $noun that this worktree's branch doesn't have, likely landed from a parallel worktree:
$subjects

Don't stop what you're doing for this. Skim the subjects. If one could change or simplify your current work (a new or changed shared API, a fix you'd otherwise duplicate, a helper you copied, files you're also editing), finish your current step, then rebase onto \`$default\` at a natural checkpoint, keeping uncommitted work safe, and adapt to it. Use \`git show --stat <sha>\` if a subject isn't enough to judge. If none apply, ignore this and don't mention it. If you adopt something, say so briefly in your next reply.
EOF
)"

jq -n --arg event "$event" --arg ctx "$message" \
    '{hookSpecificOutput: {hookEventName: $event, additionalContext: $ctx}}'
