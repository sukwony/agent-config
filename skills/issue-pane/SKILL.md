---
name: issue-pane
description: "이슈마다 지금 pane 옆에 Claude 작업자 pane을 띄워 진행시키고 완료 보고를 받는다. 예: /issue-pane 101 102"
disable-model-invocation: true
---

입력은 이슈 식별자 하나 이상이다. 한 번 호출할 때 입력한 이슈는 모두 현재 리포의 이슈 트래커 하나에 속한다.

이슈 트래커의 상태 표시, PR 연결, 댓글은 작업자가 처리한다. 이 세션은 작업자 pane을 띄우고, 보고를 받아 결과를 확인하고, 사용자에게 전하고, 머지 뒤 `main` CI를 지켜본다.

## 이슈 트래커 문서

현재 리포의 `AGENTS.md`·`CLAUDE.md`에서 이슈 트래커 문서(예: `docs/agents/issue-tracker.md`)를 찾아 읽는다. 이 문서로 이슈 식별자를 해석하고 이슈가 완료 상태인지 확인한다. 문서를 찾지 못하면 작업자 pane을 띄우기 전에 사용자에게 어떤 트래커를 어떻게 쓰는지 묻고, 그 답을 작업자 지시문의 문서 경로 자리에 적는다.

## 이슈 식별자

트래커 문서가 쓰는 형식을 따른다. Jira는 키(`ABC-101`), GitHub는 번호(`#101`)다. 숫자만 입력하면 트래커 문서를 기준으로 해석한다. Jira면 문서에 적힌 프로젝트 키를 앞에 붙인다. 해석할 수 없으면 사용자에게 묻는다.

아래에서 `<ID>`는 이슈 식별자이고, `<FILE-ID>`는 파일 이름에 쓰려고 `<ID>`에서 `#`를 뺀 값이다(`#101` → `101`).

## 띄우기

1. ListAgents 결과 첫 줄의 "This session is <이름>"에서 이 세션 이름을 확인한다.
2. 작업 디렉터리를 `git rev-parse --show-toplevel`로 정한다. worktree 안이면 원본 clone의 최상위(`git worktree list`의 첫 줄)를 쓴다.
3. 이슈마다 아래 지시문을 scratchpad에 `prompt-<FILE-ID>.md`로 쓴다. 이슈마다 Write 도구로 따로 쓰고, 셸 heredoc이나 변수 치환으로 만들지 않는다. 이슈 내용만으로는 작업자가 모르는 사실이 이 대화에 있을 때만 `메모:` 줄을 덧붙인다. 다른 진행 중 작업과 파일이 겹치는 경우가 그 예다.

   ```
   이슈 <ID>를 이 리포의 이슈 트래커 문서(<문서 경로>)대로 진행한다. 상태 표시, PR과 이슈 연결, 댓글도 그 문서를 따른다. 문서에 시점이 적혀 있지 않으면 작업을 시작할 때 진행 중으로 표시하고, PR을 머지한 뒤 결과를 댓글로 남기고 완료로 표시한다. 판단이 필요하면 /mattpocock-skills:grilling 형식으로 이 pane에서 사용자에게 묻고, 코드나 테스트를 바꿀 때는 필요하면 /mattpocock-skills:tdd를 쓴다. edit-review-loop 스킬 절차대로 머지 뒤 정리(7단계)까지 마치고 트래커의 댓글과 완료 표시까지 처리한 뒤 SendMessage로 `<이 세션 이름>`에 보고한다. 머지 뒤 `main` CI는 `<이 세션 이름>`이 지켜본다. 보고의 첫 줄은 "[<ID>] 완료"이고, 이어서 PR 링크, 요약(2~3문장), 작업 중 내린 주요 결정, 남은 후속 작업을 한 줄씩 적는다. 머지할 수 없거나 막히면 첫 줄을 "[<ID>] 막힘"으로 하고 사유와 지금까지 한 일을 적는다.
   ```

4. 이 pane과 같은 탭에 띄운다. 이전 호출에서 띄운 작업자 pane이 남아 있으면 그 아래에 이어 붙인다.

   ```sh
   rex block ls -w "$(rex whoami --json | jq -r .window_id)" --json \
     | jq -r '[.blocks[] | select(.label // "" | startswith("issue-"))] | last | .block_id // empty'
   ```

   출력이 있으면 그 block에서 `--split below`, 없으면 `-b "$REX_BLOCK" --split right`로 띄운다.

   ```sh
   rex split -b <기준 block> --split <방향> --label 'issue-<FILE-ID>' --focus=false --json \
     -c <작업 디렉터리> -- sh -c 'exec claude "$(cat <prompt 파일>)"'
   ```

   같은 호출의 다음 이슈는 출력의 `block_ids[0]`에서 `--split below`로 띄운다.

## 보고를 받으면

- "완료": 보고에 적힌 PR이 머지되었는지 `gh pr view <PR> --json state,mergeCommit`으로 확인하고, 이슈가 완료 상태인지 트래커 문서의 조회 방법으로 확인한다. 이 세션은 이슈 상태를 바꾸지 않는다. 완료 상태가 아니면 사용자에게 그 사실을 알린다. 그 결과의 머지 커밋 SHA로 edit-review-loop 6단계의 **모니터**를 백그라운드로 띄운다. 그 작업자 pane을 `rex block close`로 바로 닫고, 보고의 요약·주요 결정·후속을 사용자에게 전한다.
- "막힘": 사용자에게 그대로 전한다. 보고에 PR이 있고 머지되었으면 "완료"처럼 **모니터**를 띄운다. 작업자의 권한 검사가 거부한 동작은 이 세션에서 대신 실행하지 않는다.
