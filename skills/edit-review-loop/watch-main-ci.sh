#!/usr/bin/env bash
# 머지된 PR의 머지 커밋에서 돈 main push CI가 모두 끝날 때까지 지켜보고 끝에 결과 줄을 출력한다.
# 사용법: watch-main-ci.sh <owner/repo> <PR 번호>
# 결과 줄과 종료 코드:
#   OK | NO_RUNS                          0  (NO_RUNS: 10분 안에 run이 생기지 않음)
#   CI_FAILED <run-id>...                 1
#   MONITOR_ERROR <run-id 또는 이유>...   2  (CI 실패가 함께 있으면 CI_FAILED 줄 다음에 출력)
#   CANCELLED <run-id>...                 0  (취소된 뒤 10분 안에 후속 run이 없음. 다른 결과 줄이 있으면 그 다음에 출력하고 그 종료 코드를 따름)
# 취소된 run은 후속 run(같은 워크플로의 더 늦은 main push run 중 compare 결과가 ahead인 run)이 있으면
# 진행 줄 "run <id> cancelled, superseded by <후속 id> (<후속 SHA>)"를 출력하고 후속 run의 결과로 판정한다.
# 결과 줄의 run-id는 판정에 쓴 run의 id다.
# 대기 간격(초)과 횟수는 환경 변수로 바꿀 수 있다(테스트용):
#   WATCH_MAIN_CI_INTERVAL(15), WATCH_MAIN_CI_WAIT_TRIES(40), WATCH_MAIN_CI_RUN_TRIES(비우면 제한 없음)
set -u

interval=${WATCH_MAIN_CI_INTERVAL:-15}
wait_tries=${WATCH_MAIN_CI_WAIT_TRIES:-40}
run_tries=${WATCH_MAIN_CI_RUN_TRIES:-}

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

# run이 끝날 때까지 상태를 조회하고 "status conclusion"을 출력한다.
# run_tries번 조회해도 끝나지 않으면 마지막 상태를 출력한다. 조회가 3번 연속 실패하면 1을 돌려준다.
watch_run() {
  local id=$1 result n=0 errs=0
  while :; do
    if result=$(gh run view "$id" -R "$repo" --json status,conclusion -q '.status + " " + .conclusion'); then
      errs=0
      case "$result" in "completed "*) break ;; esac
      n=$((n + 1))
      if [ -n "$run_tries" ] && [ "$n" -ge "$run_tries" ]; then break; fi
    else
      errs=$((errs + 1))
      if [ "$errs" -ge 3 ]; then return 1; fi
    fi
    sleep "$interval"
  done
  echo "$result"
}

# 취소된 run의 후속 run을 찾아 "<id> <headSha>"를 출력한다.
# 종료 코드: 0 찾음, 1 대기 시간 안에 없음, 2 마지막 조회에서 gh 호출이 실패함
find_successor() {
  local id=$1 info wf created base cands cid csha status failed=0
  info=$(gh run view "$id" -R "$repo" --json workflowDatabaseId,createdAt,headSha \
    -q '"\(.workflowDatabaseId) \(.createdAt) \(.headSha)"') || return 2
  read -r wf created base <<<"$info"
  for _ in $(seq "$wait_tries"); do
    failed=0
    if cands=$(gh run list -R "$repo" -w "$wf" -b main -e push -L 50 \
      --json databaseId,createdAt,headSha \
      -q "sort_by(.createdAt) | reverse | .[]
          | select(.createdAt > \"$created\" and .headSha != \"$base\")
          | \"\(.databaseId) \(.headSha)\""); then
      while read -r cid csha; do
        [ -n "$cid" ] || continue
        if ! status=$(gh api "repos/$repo/compare/$base...$csha" -q .status </dev/null); then
          failed=1
        elif [ "$status" = ahead ]; then
          echo "$cid $csha"
          return 0
        fi
      done <<<"$cands"
    else
      failed=1
    fi
    sleep "$interval"
  done
  [ "$failed" -eq 0 ] && return 1
  return 2
}

# run이 생길 때까지 최대 10분 기다린다.
ids=""
list_ok=0
for _ in $(seq "$wait_tries"); do
  if ids=$(list_runs); then
    list_ok=1
    [ -n "$ids" ] && break
  else
    list_ok=0
  fi
  sleep "$interval"
done
if [ -z "$ids" ]; then
  if [ "$list_ok" -eq 1 ]; then echo "NO_RUNS"; exit 0; fi
  echo "MONITOR_ERROR gh run list failed"
  exit 2
fi

seen=" "
failed=""
cancelled=""
errors=""
while :; do
  new=""
  for id in $ids; do
    case "$seen" in *" $id "*) ;; *) new="$new $id" ;; esac
  done
  [ -z "$new" ] && break

  for id in $new; do
    seen="$seen$id "
    cur=$id
    while :; do
      if ! result=$(watch_run "$cur"); then
        echo "run $cur view-failed"
        errors="$errors $cur"
        break
      fi
      echo "run $cur $result"
      case "$result" in
        "completed success" | "completed skipped" | "completed neutral") ;;
        "completed cancelled")
          next=$(find_successor "$cur")
          case $? in
            0)
              echo "run $cur cancelled, superseded by ${next%% *} (${next#* })"
              cur=${next%% *}
              continue
              ;;
            1) cancelled="$cancelled $cur" ;;
            *) errors="$errors $cur-successor-lookup-failed" ;;
          esac
          ;;
        "completed "?*) failed="$failed $cur" ;;
        *) errors="$errors $cur" ;;
      esac
      break
    done
  done

  if ! ids=$(list_runs); then
    errors="$errors list-failed"
    break
  fi
done

code=0
if [ -n "$failed" ]; then echo "CI_FAILED$failed"; code=1; fi
if [ -n "$errors" ]; then echo "MONITOR_ERROR$errors"; [ "$code" -eq 0 ] && code=2; fi
if [ -n "$cancelled" ]; then echo "CANCELLED$cancelled"; fi
[ "$code" -eq 0 ] && [ -z "$cancelled" ] && echo "OK"
exit "$code"
