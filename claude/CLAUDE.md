# 공통 지침

- 사용자에게 하는 말(답변, 질문, 보고)은 한국어로 쓴다. 코드, 명령, 식별자, 인용한 원문은 그대로 둔다.
- 결정이 필요한 질문은 AskUserQuestion 대화상자 대신 `mattpocock-skills:grilling` 스킬 형식으로 묻는다. 이 대화에 grilling 스킬이 아직 로드되지 않았으면 Skill 도구로 먼저 불러온다.
- 모든 프로젝트에 적용할 피드백을 받으면, 프로젝트 메모리에 저장하기 전에 개인 설정 리포 `~/agent-config`(`claude/CLAUDE.md`나 `skills/`)에 반영하자고 먼저 제안한다. 한 프로젝트에만 해당하는 피드백은 그 프로젝트 메모리에 저장한다.
- `~/agent-config/AGENTS.md`(리포 조건, 작성 기준)는 `~/agent-config` 파일을 고칠 때만 따른다.
- secret 값을 사람이 붙여 넣거나 옮겨야 하는 작업(token 등록, 키 교체 등)은 명령을 채팅에 적어 사람이 직접 입력하게 하지 않는다. `mattpocock-skills:wizard` 스킬로 스크립트를 만들고, 에이전트가 `rex split --keep-open -- bash <스크립트>`로 Rex pane을 직접 열어 실행한다. secret은 `--env`로 넘기지 않는다.
