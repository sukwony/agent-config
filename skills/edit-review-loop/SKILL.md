---
name: edit-review-loop
description: 리포 파일을 고쳐 PR로 머지하는 수정 작업의 진행 절차(기능 추가, 버그 수정, 문서·설정 변경). 수정 작업을 시작할 때와 PR 머지 뒤 정리할 때 쓴다.
---

수정 작업은 아래 순서로 진행한다. 각 단계는 완료 기준을 만족해야 끝난다.

## 0. 리포 조건 확인

현재 리포의 `AGENTS.md`·`CLAUDE.md`(하위 디렉터리 포함)와 프로젝트 메모리에서 이 절차에 더할 리포 조건을 찾는다: rebase 기준(예: 특정 디렉터리가 `main`에서 바뀌면 rebase), 머지 승인 조건(CODEOWNERS, 브랜치 보호), `main` CI 실패 처리 절차, worktree 만들기와 정리 방법, PR·커밋 형식(제목, 이슈 키).

**완료 기준**: 1~7단계마다 적용할 리포 조건을 말할 수 있다(없으면 "없음"). 리포 조건과 이 절차가 다르면 리포 조건을 따른다.

## 1. 구현

worktree에서 작업한다. 동작이 바뀌는 코드(기능 추가, 버그 수정)는 `/mattpocock-skills:tdd`로 구현한다. 리팩터링·문서·설정·빌드 스크립트에는 쓰지 않는다.

## 2. 리뷰 반복

리뷰어 teammate를 spawn해 변경을 리뷰받고, 꼭 고쳐야 하는 항목(MUST-FIX)만 고친다.

**리뷰어 수**: 기본은 1명이다. 아래 중 하나에 해당하면 렌즈(리뷰 관점)별로 최대 3명을 띄우고, 렌즈가 더 필요하면 남는 렌즈를 기존 리뷰어들에게 나눠 묶는다.
- 변경이 성격이 다른 여러 영역에 걸친다(예: 코드, CI 설정, 문서).
- 놓치면 비싼 영역을 건드린다(예: 보안, 권한, 데이터 삭제).
- one-way door 변경이다.
- 사용자가 요청했다.

렌즈는 변경 성격에 맞게 고른다(예: 정확성, 리포 규칙 준수, 요구사항 충족, 보안). 리뷰어는 모두 전체 diff를 보고 자기 렌즈에 집중한다.

**MUST-FIX 판정**: 리뷰어의 분류를 따르고, 같은 지적은 하나로 합친다. 동의하지 않는 MUST-FIX는 근거를 붙여 그 리뷰어에게 다시 판정받고, 다시 판정한 결과를 따른다. 한 리뷰어가 MUST-FIX로 낸 부분을 다른 리뷰어가 고치지 말아야 한다고 하면, 양쪽 근거를 붙여 사용자에게 결정을 받는다.

**다시 리뷰**: 고친 것이 있으면 이미 고친 항목과 사용자가 결정한 내용을 함께 전해, MUST-FIX를 낸 리뷰어에게 다시 리뷰받는다. 수정이 다른 리뷰어의 렌즈에 걸리면 그 리뷰어도 다시 리뷰한다.

**완료 기준**: 사용자가 결정한 항목을 빼고, 리뷰어마다 가장 최근 리뷰(다시 판정 포함)의 MUST-FIX가 0건이다.

## 3. PR

PR 본문은 `/mattpocock-skills:pr` 형식으로 쓴다.

## 4. PR 모니터

PR마다 모니터를 두고, 사용자 알림을 기다리지 않는다. 모니터를 직접 짜지 않는다. `Monitor` 도구로 `~/.claude/skills/edit-review-loop/watch-pr.sh <owner>/<repo> <PR> <상태 파일>`을 실행하고 `timeout_ms`는 최대로 둔다. 상태 파일은 scratchpad에 PR마다 하나 둔다. 스크립트는 30초마다 폴링해 바뀐 것만 한 줄씩 출력하고, 첫 실행에서는 현재 상태를 출력한다. `MERGED`·`CLOSED` 없이 끝나면(시간 제한 포함) 같은 상태 파일로 다시 띄운다.

| 출력 줄 | 처리 |
|---|---|
| `MERGE_STATE DIRTY` | `origin/main`으로 rebase하고 검사를 다시 실행한 뒤 `--force-with-lease`로 push. conflict가 있으면 CI가 돌지 않으므로 CI 결과를 기다리지 않는다 |
| `MERGE_STATE BEHIND` | 리포 조건이 요구할 때만 위와 같이 rebase |
| 그 밖의 `MERGE_STATE` | 처리하지 않는다 |
| `CI_FAILED <check>, ...` | 원인을 고쳐 push |
| `CI_PASSED`, `NEW_REVIEW APPROVED` | 머지 조건(5단계)을 확인한다 |
| `NO_CHECKS <SHA>` | 그 커밋에 10분 동안 CI가 없다. 워크플로 조건과 conflict를 확인하고, 원인을 모르면 사용자에게 보고 |
| 그 밖의 `NEW_REVIEW`, `NEW_COMMENT` | 내용(`gh pr view <PR> --json reviews,comments`와 줄 코멘트 `gh api repos/<owner>/<repo>/pulls/<PR>/comments`)과 선택지를 사용자에게 보고. 설계 판단이 필요한 항목은 사용자가 결정한 뒤 반영 |
| `MONITOR_ERROR ...` | CI 실패가 아니라 모니터 오류로 보고. gh·jq 실패면 스크립트는 계속 돈다. 인자 오류면 명령을 고쳐 다시 띄운다 |
| `MERGED` | 6단계로 |
| `CLOSED` | 사용자에게 보고하고 멈춘다 |

머지 조건을 충족하면 0단계의 rebase 기준을 확인해 해당하면 위와 같이 rebase한다. 해당하지 않으면 PR에 `proposed` 상태 ADR이 있을 때 `accepted`로 바꾸고, CI 통과 뒤 머지한다.

## 5. 머지 조건

- CI 통과
- PR 본문 Merge Danger의 door가 two-way
- 리포가 승인을 요구하는 파일을 바꿨으면 **유효한 승인**: GitHub 리뷰 상태가 `APPROVED`이고, 승인한 커밋 뒤의 변경이 ADR `accepted` 변경과 기계적 conflict 해소(이름·경로 맞추기)뿐이다. 다른 변경이 있으면 바뀐 점을 PR 코멘트로 남기고 다시 승인받는다. `APPROVED` 표시만으로 판단하지 않는다.

조건을 충족하면 사용자에게 묻지 않고 머지한다. 이 절차를 따르라는 지시가 PR 생성과 머지의 승인이다. 충족하지 않으면 머지하지 않고 PR 링크와 이유를 사용자에게 보고한다.

## 6. 머지 뒤 `main` CI 확인

머지 커밋 SHA(`gh pr view <PR> --json mergeCommit -q .mergeCommit.oid`의 40자 전체)의 `main` push CI를 **모니터**에 맡기고, 결과를 기다리지 않고 바로 7단계로 넘어간다.

- 작업을 맡긴 세션의 지시문에 그 세션이 `main` CI를 지켜본다고 적혀 있으면: 모니터를 띄우지 않고, 7단계를 마친 뒤 보고한다. 이 세션은 보고 직후 닫힐 수 있다.
- 그 밖의 경우: 직접 백그라운드 모니터를 띄우고, 7단계를 마친 뒤 최종 보고를 한다.

**모니터**: 원본 clone이나 worktree 밖의 디렉터리에서 `~/.claude/skills/edit-review-loop/watch-main-ci.sh <owner>/<repo> <SHA>`를 백그라운드로 실행한다. 스크립트는 그 SHA의 push run이 모두 끝날 때까지 지켜보고 끝에 결과 줄을 출력한다. CI 실패와 모니터 오류가 함께 있으면 두 줄을 모두 출력한다.

| 결과 줄 | 처리 |
|---|---|
| `OK`, `NO_RUNS`(10분 안에 run 없음) | 보고하지 않는다 |
| `CI_FAILED <run-id>...` | 리포의 `main` CI 실패 처리 절차(0단계에서 찾은 것. 0단계를 하지 않은 세션이면 리포의 `AGENTS.md`·`CLAUDE.md`에서 찾는다)를 따르고, 절차가 없으면 원인을 보고한다. revert 여부는 사용자가 결정한다 |
| `MONITOR_ERROR ...` | CI 실패가 아니라 모니터 오류로 보고한다 |

## 7. 머지 뒤 정리

묻지 않고 바로 실행한다.

1. 로컬 `main` checkout(worktree가 아닌 원본 clone)에서 `git pull --ff-only`를 실행한다.
2. 이번 작업에서 만든 worktree와 로컬 브랜치(PR 브랜치, teammate 브랜치, harness가 만든 `worktree-agent-*`)를 지운다. worktree는 커밋하지 않은 변경이 없는지 확인한 뒤 지운다. 브랜치는 아래 검증을 통과하면 `git branch -D`로 지운다. 검증에 `git diff <branch> main`은 쓰지 않는다.
   - PR 브랜치: `gh pr view <branch> --json state,headRefOid`에서 `state`가 `MERGED`이고 `headRefOid`가 `git rev-parse <branch>`와 같다.
   - PR이 없는 브랜치(teammate 브랜치, `worktree-agent-*`): `git merge-base --is-ancestor <branch> <PR의 headRefOid>`가 성공한다.

   검증에 실패한 브랜치는 지우지 않고 사용자에게 알린다.
3. 이번 작업과 관계없는 worktree·브랜치(이전 세션의 것)는 그대로 두고 사용자에게 목록을 알린다.

**완료 기준**: 로컬 `main`이 `origin/main`과 같고, 이번 작업의 worktree와 브랜치가 남아 있지 않다.
