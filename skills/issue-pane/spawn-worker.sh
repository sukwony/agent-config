#!/usr/bin/env bash
# 이 pane과 같은 탭에 작업자 Claude pane을 띄운다. 이미 띄운 작업자 pane(label이 issue-로 시작)이
# 있으면 마지막 것 아래에, 없으면 이 pane 오른쪽에 띄운다. 작업 디렉터리는 원본 clone의 최상위다.
# 사용법: spawn-worker.sh <FILE-ID> <prompt 파일>   (리포 안에서 실행)
# 출력: 성공하면 새 block ID 한 줄(종료 코드 0), 실패하면 ERROR <이유>(종료 코드 1)
set -u

if [ $# -ne 2 ]; then
  echo "ERROR usage: spawn-worker.sh <FILE-ID> <prompt-file>"
  exit 1
fi
file_id=$1
prompt=$2
[ -s "$prompt" ] || { echo "ERROR prompt file missing or empty: $prompt"; exit 1; }
[ -n "${REX_BLOCK:-}" ] || { echo "ERROR REX_BLOCK is not set"; exit 1; }

# git worktree list의 첫 줄이 원본 clone이다(worktree 안에서 실행해도 같다).
workdir=$(git worktree list --porcelain | sed -n '1s/^worktree //p')
[ -n "$workdir" ] || { echo "ERROR not in a git repository"; exit 1; }

window=$(rex whoami --json | jq -r '.window_id // empty')
[ -n "$window" ] || { echo "ERROR rex whoami failed"; exit 1; }
blocks=$(rex block ls -w "$window" --json) || { echo "ERROR rex block ls failed"; exit 1; }
last=$(jq -r '[.blocks[] | select(.label // "" | startswith("issue-"))] | last | .block_id // empty' <<<"$blocks")
if [ -n "$last" ]; then
  anchor=$last direction=below
else
  anchor=$REX_BLOCK direction=right
fi

prompt=$(cd "$(dirname "$prompt")" && pwd)/$(basename "$prompt")
out=$(rex split -b "$anchor" --split "$direction" --label "issue-$file_id" --focus=false --json \
  -c "$workdir" -- sh -c "exec claude \"\$(cat $(printf %q "$prompt"))\"") || { echo "ERROR rex split failed"; exit 1; }
id=$(jq -r '.block_ids[0] // empty' <<<"$out")
[ -n "$id" ] || { echo "ERROR rex split returned no block ID"; exit 1; }
echo "$id"
