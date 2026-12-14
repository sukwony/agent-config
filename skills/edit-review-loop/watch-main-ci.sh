#!/usr/bin/env bash
# 머지된 PR의 머지 커밋에서 돈 main push CI가 모두 끝날 때까지 지켜보고 끝에 결과 줄을 출력한다.
# 사용법: watch-main-ci.sh <owner/repo> <PR 번호>
# 결과 줄과 종료 코드:
#   OK | NO_RUNS                          0  (NO_RUNS: 10분 안에 run이 생기지 않음)
#   CI_FAILED <run-id>...                 1
#   MONITOR_ERROR <run-id 또는 이유>...   2  (CI 실패가 함께 있으면 CI_FAILED 줄 다음에 출력)
set -u

if [ $# -ne 2 ]; then
  echo "MONITOR_ERROR usage: watch-main-ci.sh <owner/repo> <pr>"
  exit 2
fi
repo=$1
if ! sha=$(gh pr view "$2" -R "$repo" --json mergeCommit -q '.mergeCommit.oid // ""' 2>/dev/null); then
  echo "MONITOR_ERROR gh pr view failed"
  exit 2
fi
if [ ${#sha} -ne 40 ]; then
  echo "MONITOR_ERROR no merge commit for PR $2"
  exit 2
fi

list_runs() {
  gh run list -R "$repo" -c "$sha" -e push --json databaseId -q '.[].databaseId'
}

# run이 생길 때까지 최대 10분 기다린다.
ids=""
list_ok=0
for _ in $(seq 40); do
  if ids=$(list_runs); then
    list_ok=1
    [ -n "$ids" ] && break
  else
    list_ok=0
  fi
  sleep 15
done
if [ -z "$ids" ]; then
  if [ "$list_ok" -eq 1 ]; then echo "NO_RUNS"; exit 0; fi
  echo "MONITOR_ERROR gh run list failed"
  exit 2
fi

seen=" "
failed=""
errors=""
while :; do
  new=""
  for id in $ids; do
    case "$seen" in *" $id "*) ;; *) new="$new $id" ;; esac
  done
  [ -z "$new" ] && break

  for id in $new; do
    seen="$seen$id "
    gh run watch "$id" -R "$repo" --exit-status --compact -i 30 >/dev/null 2>&1
    # watch의 종료 코드는 API 오류에서도 0이 아니므로 결론은 run view로 판정한다.
    if result=$(gh run view "$id" -R "$repo" --json status,conclusion -q '.status + " " + .conclusion'); then
      echo "run $id $result"
      case "$result" in
        "completed success" | "completed skipped" | "completed neutral") ;;
        "completed "?*) failed="$failed $id" ;;
        *) errors="$errors $id" ;;
      esac
    else
      echo "run $id view-failed"
      errors="$errors $id"
    fi
  done

  if ! ids=$(list_runs); then
    errors="$errors list-failed"
    break
  fi
done

code=0
if [ -n "$failed" ]; then echo "CI_FAILED$failed"; code=1; fi
if [ -n "$errors" ]; then echo "MONITOR_ERROR$errors"; [ "$code" -eq 0 ] && code=2; fi
[ "$code" -eq 0 ] && echo "OK"
exit "$code"
