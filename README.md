# agent-config

개인 코딩 에이전트 설정(공통 지침, 스킬, 상태줄, 설정)을 모아 관리하는 리포다. 현재 대상은 Claude Code다.

## 구성

| 경로 | 내용 | 설치 결과 |
|---|---|---|
| `CLAUDE.md` | 모든 세션에 적용하는 공통 지침 | symlink → `~/.claude/CLAUDE.md` |
| `skills/<이름>/` | 개인 스킬 | symlink → `~/.claude/skills/<이름>` |
| `statusline.sh` | 상태줄 스크립트 | symlink → `~/.claude/statusline-command.sh` |
| `settings.base.json` | 컴퓨터마다 같게 둘 설정 키 | `~/.claude/settings.json`에 합침 |

## 설치

```sh
git clone https://github.com/sukwony/agent-config ~/agent-config
~/agent-config/install.sh
```

- symlink가 리포 파일을 가리키므로 리포 위치는 `~/agent-config`로 고정한다.
- 기존 파일이 있으면 `<파일>.bak-<시각>`으로 옮긴 뒤 연결한다.
- `settings.json`은 Claude Code가 직접 고쳐 쓰는 파일이라 연결하지 않고, `settings.base.json`의 키만 합친다. 같은 키는 `settings.base.json` 값을 따른다.
- 다른 컴퓨터에 반영할 때는 `git pull` 뒤 `install.sh`를 다시 실행한다. 새 스킬 연결과 설정 합치기는 여러 번 실행해도 결과가 같다.

## 변경 절차

1. 브랜치를 만들어 고치고 PR을 올린다. CI `check-skills`가 모든 `skills/*/SKILL.md`의 frontmatter(YAML 문법, `name`과 디렉터리 이름 일치, `description`)를 검사한다. 로컬에서는 `uv run --no-project --with pyyaml python scripts/check_skills.py`로 실행한다.
2. 머지는 `gh pr merge --squash --delete-branch --author-email sukwony@gmail.com`으로 한다. GitHub 계정의 기본 이메일이 이 주소가 아니므로 작성자 이메일을 지정한다.
3. 머지 뒤 `git switch main && git pull --ff-only`를 실행한다.

## 작성 기준

- 리포에 넣는 내용은 어느 회사·리포에서도 쓸 수 있게 일반화한다. 회사·고객사 이름, 사내 이슈 키, 내부 PR 번호, 내부 문서 이름은 넣지 않는다. 특정 리포에만 해당하는 조건은 그 리포의 `AGENTS.md`·`CLAUDE.md`나 프로젝트 메모리에 둔다.
- 항상 적용할 규칙은 `CLAUDE.md`, 특정 작업에서만 쓰는 절차는 스킬로 둔다.
- 커밋 작성자는 `sukwony <sukwony@gmail.com>`이다. `install.sh`가 리포 로컬 git 설정에 넣는다.
