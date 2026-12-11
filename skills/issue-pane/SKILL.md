---
name: issue-pane
description: Jira 이슈마다 지금 pane 옆에 Claude 작업자 pane을 띄워 진행시키고 완료 보고를 받는다. 예: /issue-pane 1043 1044
disable-model-invocation: true
---

입력은 Jira 이슈 하나 이상이다(`ABC-1043` 또는 `1043`). 숫자만 있으면 현재 리포의 `AGENTS.md`·`CLAUDE.md`(또는 그 문서가 가리키는 이슈 트래커 문서)에 적힌 Jira 프로젝트 키를 앞에 붙인다. 키를 찾지 못하면 사용자에게 묻는다.

## 띄우기

1. ListAgents 결과 첫 줄의 "This session is <이름>"에서 이 세션 이름을 확인한다.
2. 작업 디렉터리를 `git rev-parse --show-toplevel`로 정한다. worktree 안이면 원본 clone의 최상위(`git worktree list`의 첫 줄)를 쓴다.
3. 이슈마다 아래 지시문을 scratchpad에 `prompt-<KEY>.md`로 쓴다. Jira 설명만으로는 작업자가 모르는 사실이 이 대화에 있을 때만 `메모:` 줄을 덧붙인다. 다른 진행 중 작업과 파일이 겹치는 경우가 그 예다.

   ```
   Jira <KEY>를 진행한다. 판단이 필요하면 /mattpocock-skills:grilling 형식으로 이 pane에서 사용자에게 묻고, 코드나 테스트를 바꿀 때는 필요하면 /mattpocock-skills:tdd를 쓴다. edit-review-loop 스킬 절차대로 머지까지 마친 뒤 SendMessage로 `<이 세션 이름>`에 첫 줄 "[<KEY>] 완료"로 보고한다. 머지할 수 없거나 막히면 "[<KEY>] 막힘"으로 보고한다.
   ```

4. 이 pane과 같은 탭에 띄운다. 첫 이슈는 `-b "$REX_BLOCK" --split right`, 다음 이슈부터는 바로 앞 작업자 block에서 `--split below`로 띄운다.

   ```sh
   rex split -b <기준 block> --split <방향> --label <KEY> --focus=false --json \
     -c <작업 디렉터리> -- sh -c 'exec claude "$(cat <prompt 파일>)"'
   ```

   다음 이슈의 기준 block은 출력의 `block_ids[0]`이다.

5. 띄운 이슈마다 Jira 상태를 진행 중으로 바꾼다. 전환 ID는 프로젝트 workflow마다 다르므로 이슈의 가능한 전환 목록을 조회해 이름으로 고른다("In Progress", "진행 중" 등). 맞는 전환이 없으면 사용자에게 알린다.

## 보고를 받으면

- "완료": 보고에 적힌 PR이 머지되었는지 `gh pr view`로 확인한다. 보고를 요약해 Jira에 댓글로 남기고, 전환 목록에서 완료 전환("Done", "완료" 등)을 골라 바꾼다. 그 작업자 pane을 `rex block close`로 닫고, 사용자에게 요약을 전한다.
- "막힘": 사용자에게 그대로 전한다. 작업자의 권한 검사가 거부한 동작은 이 세션에서 대신 실행하지 않는다.
