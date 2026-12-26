#!/usr/bin/env bash
# 머지 뒤 정리: 원본 clone의 기본 브랜치를 pull하고, 이번 작업의 worktree와 로컬 브랜치를 검증해 지운다.
# 사용법: cleanup-merged.sh <owner/repo> <PR> [브랜치...]
#   원본 clone이나 그 worktree 안에서 실행한다(지울 worktree 안은 제외).
#   PR 브랜치는 자동으로 포함한다. 브랜치 인자에는 PR이 없는 브랜치(teammate 브랜치, worktree-agent-*)를 준다.
#   PR이 MERGED가 아니면 아무것도 지우지 않는다.
# 검증: 로컬 브랜치가 PR head의 조상(같은 커밋 포함)일 때만 지운다. squash merge라 git branch -d는 쓸 수 없다.
# 출력 줄:
#   PULLED | PULL_FAILED <이유>
#   STOPPED <pid> <명령>             지울 worktree의 프로그램(개발 서버 등)이 그 안에서 돌고 있어 껐다
#   REMOVED_WORKTREE <경로>
#   DELETED <브랜치>
#   KEPT <브랜치> <이유>             검증 실패나 커밋하지 않은 변경. 사용자에게 알린다
#   ABSENT <브랜치>                  로컬에 없음
#   OTHER_WORKTREE <경로> <브랜치>   이번 작업과 관계없이 남은 worktree. 지우지 않고 사용자에게 알린다
#   OTHER_BRANCH <브랜치>            이번 작업과 관계없이 남은 로컬 브랜치. 지우지 않고 사용자에게 알린다
#   SYNCED | NOT_SYNCED              로컬 기본 브랜치가 origin과 같은지
#   ERROR <이유>                     사용법 오류, 리포 밖 실행, PR 조회 실패, PR이 MERGED가 아님
# 종료 코드: 0 모두 정리됨, 1 KEPT·PULL_FAILED·NOT_SYNCED가 있음, 2 ERROR
set -u

if [ $# -lt 2 ]; then
  echo "ERROR usage: cleanup-merged.sh <owner/repo> <pr> [branch...]"
  exit 2
fi
repo=$1
pr=$2
shift 2

main_dir=$(git worktree list --porcelain | sed -n '1s/^worktree //p')
[ -n "$main_dir" ] || { echo "ERROR not in a git repository"; exit 2; }
g() { git -C "$main_dir" "$@"; }

if ! info=$(gh pr view "$pr" -R "$repo" --json state,headRefName,headRefOid \
    -q '.state + " " + .headRefName + " " + .headRefOid'); then
  echo "ERROR gh pr view failed"
  exit 2
fi
read -r state head_branch head_oid <<<"$info"
if [ "$state" != "MERGED" ]; then echo "ERROR PR is $state"; exit 2; fi
cwd=$(pwd -P)

code=0
default=$(g symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##')
default=${default:-main}
if [ "$(g branch --show-current)" != "$default" ]; then
  echo "PULL_FAILED $main_dir is not on $default"; code=1
elif err=$(g pull --ff-only -q 2>&1); then
  echo "PULLED"
else
  echo "PULL_FAILED $(printf '%s\n' "$err" | tail -n 1)"; code=1
fi

worktree_of() {  # 브랜치를 checkout한 worktree 경로
  g worktree list --porcelain | awk -v b="refs/heads/$1" '
    /^worktree / { p = substr($0, 10) } $0 == "branch " b { print p }'
}

running_in() {  # worktree에 설치된 프로그램(실행 파일이나 인터프리터가 돌리는 스크립트가 그 안에 있음) 중 그 안에서 도는 것
  ps -axo pid=,command= | DIR="$1/" LC_ALL=C awk '
    { pid = $1; sub(/^ *[0-9]+ +/, ""); script = $0
      if (!sub(/^([^ ]*\/)?(node|bun|deno|ruby|[Pp]ython[0-9.]*)( +-[^ ]*)* +/, "", script)) script = ""
      if (index($0, ENVIRON["DIR"]) == 1 || index(script, ENVIRON["DIR"]) == 1) print pid }' | while read -r p; do
    case "$(lsof -a -p "$p" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p')/" in "$1/"*) echo "$p" ;; esac
  done
}

stop_running() {
  local pids lines left
  pids=$(running_in "$1")
  [ -n "$pids" ] || return 0
  lines=$(ps -o pid=,command= -p "$(echo $pids | tr ' ' ',')" | cut -c1-160 | sed 's/^ */STOPPED /')
  kill $pids 2>/dev/null
  for _ in 1 2 3 4 5; do
    left=$(running_in "$1" | grep -xF "$pids")
    [ -n "$left" ] || break
    sleep 1
  done
  [ -z "$left" ] || { kill -9 $left 2>/dev/null; sleep 1; }
  printf '%s\n' "$lines"
}

unremovable() {  # 지우면 안 되는 worktree면 이유를 출력한다
  if [ "$1" = "$main_dir" ]; then echo "is the main worktree"; return; fi
  g worktree list --porcelain | WT="$1" awk '
    /^worktree / { p = substr($0, 10); if (index(p, ENVIRON["WT"] "/") == 1) { print "contains another worktree: " p; exit } }
    /^locked/ && p == ENVIRON["WT"] { print "is locked"; exit }'
}

for b in "$head_branch" "$@"; do
  if ! g show-ref --verify -q "refs/heads/$b"; then echo "ABSENT $b"; continue; fi
  ref=refs/heads/$b  # 같은 이름의 태그와 헷갈리지 않게 전체 ref로 비교한다
  if ! g merge-base --is-ancestor "$ref" "$head_oid" 2>/dev/null; then
    echo "KEPT $b not contained in PR head"; code=1; continue
  fi
  wt=$(worktree_of "$b")
  if [ -n "$wt" ]; then
    why=$(unremovable "$wt")
    if [ -n "$why" ]; then echo "KEPT $b $wt $why"; code=1; continue; fi
    wt_real=$(cd "$wt" 2>/dev/null && pwd -P)  # 디렉터리가 이미 없으면 비어 있다
    if [ -n "$wt_real" ]; then
      case "$cwd/" in "$wt_real/"*) echo "KEPT $b cwd is inside $wt"; code=1; continue ;; esac
    fi
    if [ -n "$wt_real" ]; then
      if ! changes=$(git -C "$wt" status --porcelain 2>/dev/null); then echo "KEPT $b git status failed in $wt"; code=1; continue; fi
      if [ -n "$changes" ]; then echo "KEPT $b uncommitted changes in $wt"; code=1; continue; fi
    fi
    [ -z "$wt_real" ] || stop_running "$wt_real"
    if ! g worktree remove "$wt" 2>/dev/null; then echo "KEPT $b worktree remove failed: $wt"; code=1; continue; fi
    echo "REMOVED_WORKTREE $wt"
  fi
  if g branch -D -q "$b" >/dev/null 2>&1; then echo "DELETED $b"; else echo "KEPT $b branch -D failed"; code=1; fi
done

# 이번 작업의 브랜치(KEPT 포함)는 위에서 보고했으므로 빼고 나머지를 알린다.
mine=$(printf '%s\n' "$default" "$head_branch" "$@")
g worktree list --porcelain | MINE=$mine awk -v m="$main_dir" '
  BEGIN { n = split(ENVIRON["MINE"], a, "\n"); for (i = 1; i <= n; i++) skip[a[i]] = 1 }
  /^worktree / { p = substr($0, 10) }
  /^branch / && p != m && !(substr($0, 19) in skip) { print "OTHER_WORKTREE " p " " substr($0, 19) }
  /^detached/ && p != m { print "OTHER_WORKTREE " p " (detached)" }'
g for-each-ref --format='%(refname:lstrip=2)' refs/heads | grep -vxF "$mine" | sed 's/^/OTHER_BRANCH /'

if [ "$(g rev-parse "$default")" = "$(g rev-parse "origin/$default" 2>/dev/null)" ]; then
  echo "SYNCED"
else
  echo "NOT_SYNCED"; code=1
fi
exit "$code"
