# agent-config 작업 지침

이 리포를 고칠 때 적용한다. 리포 구성과 설치 방법은 `README.md`에 있다.

## 변경 절차

1. `~/agent-config`는 `~/.claude`가 symlink로 가리키는 원본이라, 이 checkout에서 브랜치를 바꾸면 모든 세션의 설정이 함께 바뀐다. 작업은 worktree(예: `git worktree add ../agent-config-<주제> -b <브랜치>`)에서 한다.
2. 고친 뒤 PR을 올린다. CI `check-skills`가 모든 `skills/*/SKILL.md`의 frontmatter(YAML 문법, `name`과 디렉터리 이름 일치, `description`)를 검사한다. 로컬에서는 `uv run --no-project --with pyyaml python scripts/check_skills.py`로 실행한다.
3. 머지는 `gh pr merge --squash --delete-branch --author-email sukwony@gmail.com`으로 한다. GitHub 계정의 기본 이메일이 이 주소가 아니므로 작성자 이메일을 지정한다.
4. 머지 뒤 `~/agent-config`에서 `git pull --ff-only`를 실행하고, 파일을 추가·이동했으면 `./install.sh`를 다시 실행한다. worktree와 로컬 브랜치를 지운다.

## 작성 기준

- 리포에 넣는 내용은 어느 회사·리포에서도 쓸 수 있게 일반화한다. 회사·고객사 이름, 사내 이슈 키, 내부 PR 번호, 내부 문서 이름은 넣지 않는다. 특정 리포에만 해당하는 조건은 그 리포의 `AGENTS.md`·`CLAUDE.md`나 프로젝트 메모리에 둔다.
- 모든 세션에 항상 적용할 규칙은 `claude/CLAUDE.md`, 특정 작업에서만 쓰는 절차는 `skills/`에 둔다. 최상위 `CLAUDE.md`는 이 파일을 가리키는 symlink다.
- 스킬이 정하는 절차 중 판단이 필요 없는 부분(폴링, 상태 비교, 데이터 조회·가공)은 스크립트로 두고, SKILL.md에는 스크립트 실행법과 에이전트가 기본으로 하지 않을 판단·정책만 적는다.
- 커밋 작성자는 `sukwony <sukwony@gmail.com>`이다. `install.sh`가 리포 로컬 git 설정에 넣는다.

## Agent skills

### Issue tracker

이슈는 이 리포의 GitHub Issues에서 관리하고 `gh` CLI로 처리한다. `docs/agents/issue-tracker.md` 참고.

### Triage labels

기본 라벨 다섯 개(`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`)를 그대로 쓴다. `docs/agents/triage-labels.md` 참고.

### Domain docs

single-context 구성이다(루트의 `GLOSSARY.md`와 `docs/adr/`). `docs/agents/domain.md` 참고.
