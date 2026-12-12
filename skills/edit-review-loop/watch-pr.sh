#!/usr/bin/env bash
# PR 상태를 폴링해 바뀐 것만 한 줄씩 출력한다. Monitor 도구로 실행한다.
# 사용법: watch-pr.sh <owner/repo> <PR 번호> <상태 파일>
# 상태 파일이 있으면 이미 출력한 이벤트는 다시 출력하지 않는다. 다시 띄울 때 같은 파일을 쓴다.
# 출력 줄:
#   MERGE_STATE <mergeStateStatus>   값이 바뀔 때(UNKNOWN 제외). head가 바뀌면 다시 출력
#   CI_FAILED <check>, <check>...    실패 상태가 아니던 check가 실패했을 때(재실행 뒤 다시 실패 포함)
#   CI_PASSED                        check가 모두 끝나고 실패가 없는 상태가 될 때(재실행 뒤 포함)
#   NO_CHECKS <head SHA>             head마다, check가 0개인 채로 10분이 지났을 때
#   NEW_REVIEW <state> <login>       본인이 아닌 새 리뷰
#   NEW_COMMENT <login>              본인이 아닌 새 PR 코멘트
#   MONITOR_ERROR <이유>             gh 호출이나 처리가 3번 연속 실패했을 때(성공하면 다시 보고 가능)
#   MERGED | CLOSED                  출력하고 종료(코드 0)
set -u

if [ $# -ne 3 ]; then
  echo "MONITOR_ERROR usage: watch-pr.sh <owner/repo> <pr> <state-file>"
  exit 2
fi
repo=$1
pr=$2
state_file=$3
interval=${WATCH_PR_INTERVAL:-30}
no_checks_after=${WATCH_PR_NO_CHECKS_AFTER:-600}

if [ -s "$state_file" ]; then
  st=$(cat "$state_file")
else
  st='{"merge":null,"head":null,"head_since":0,"failed":[],"passed":false,"no_checks":false,"reviews":[],"comments":[]}'
fi

me=""
fails=0
reported=0
ok=""

while :; do
  why="gh api user failed"
  if [ -z "$me" ]; then me=$(gh api user -q .login 2>/dev/null) || me=""; fi
  if [ -n "$me" ] && data=$(gh pr view "$pr" -R "$repo" \
      --json state,headRefOid,mergeStateStatus,statusCheckRollup,reviews,comments 2>/dev/null); then
    out=$(jq -r --argjson st "$st" --arg me "$me" --argjson now "$(date +%s)" \
        --argjson after "$no_checks_after" '
      . as $pr
      | ($st | if .head != $pr.headRefOid
               then .head = $pr.headRefOid | .head_since = $now | .merge = null
                    | .failed = [] | .passed = false | .no_checks = false
               else . end) as $s
      | [$pr.statusCheckRollup[]
         | {name: (.name // .context),
            done: (if .status then .status == "COMPLETED"
                   else (.state != "PENDING" and .state != "EXPECTED") end),
            failed: ((.conclusion // "") as $c | (.state // "") as $t
                     | ($c | IN("FAILURE","TIMED_OUT","CANCELLED","ACTION_REQUIRED","STARTUP_FAILURE"))
                       or ($t | IN("FAILURE","ERROR")))}] as $checks
      | ([$checks[] | select(.failed) | .name] | unique) as $failing
      | ($failing - $s.failed) as $new_failed
      | ($checks | length > 0 and all(.done) and (any(.failed) | not)) as $all_passed
      | ($checks | length == 0 and ($now - $s.head_since) >= $after) as $no_checks
      | [$pr.reviews[] | select(.author.login != $me and (.id | IN($s.reviews[]) | not))] as $new_reviews
      | [$pr.comments[] | select(.author.login != $me and (.id | IN($s.comments[]) | not))] as $new_comments
      | (if $pr.state != "OPEN" then [$pr.state]
         else
           (if $pr.mergeStateStatus != "UNKNOWN" and $pr.mergeStateStatus != $s.merge
            then ["MERGE_STATE \($pr.mergeStateStatus)"] else [] end)
           + (if ($new_failed | length) > 0 then ["CI_FAILED \($new_failed | join(", "))"] else [] end)
           + (if $all_passed and ($s.passed | not) then ["CI_PASSED"] else [] end)
           + (if $no_checks and ($s.no_checks | not) then ["NO_CHECKS \($pr.headRefOid)"] else [] end)
           + [$new_reviews[] | "NEW_REVIEW \(.state) \(.author.login)"]
           + [$new_comments[] | "NEW_COMMENT \(.author.login)"]
         end) as $lines
      | ($s
         | (if $pr.mergeStateStatus != "UNKNOWN" then .merge = $pr.mergeStateStatus else . end)
         | .failed = $failing
         | .passed = $all_passed
         | .no_checks = (.no_checks or $no_checks)
         | .reviews += [$new_reviews[].id]
         | .comments += [$new_comments[].id]) as $next
      | ($next | tojson), $lines[]
    ' <<<"$data" 2>/dev/null) || out=""
    if [ -n "$out" ]; then
      fails=0
      reported=0
      st=$(head -n 1 <<<"$out")
      lines=$(tail -n +2 <<<"$out")
      [ -n "$lines" ] && echo "$lines"
      printf '%s\n' "$st" > "$state_file.tmp" && mv "$state_file.tmp" "$state_file"
      case "$lines" in MERGED | CLOSED) exit 0 ;; esac
      ok=1
    else
      why="jq failed"
    fi
  elif [ -n "$me" ]; then
    why="gh pr view failed"
  fi
  if [ -z "$ok" ]; then
    fails=$((fails + 1))
    if [ "$fails" -ge 3 ] && [ "$reported" -eq 0 ]; then
      echo "MONITOR_ERROR $why 3 times"
      reported=1
    fi
  fi
  ok=""
  sleep "$interval"
done
