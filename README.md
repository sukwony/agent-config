# agent-config

개인 코딩 에이전트 설정(공통 지침, 스킬, 상태줄, 설정)을 모아 관리하는 리포다. 현재 대상은 Claude Code이고, Claude Code 전용 파일은 `claude/`에 있다.

## 구성

| 경로 | 내용 | 설치 결과 |
|---|---|---|
| `claude/CLAUDE.md` | 모든 세션에 적용하는 공통 지침 | symlink → `~/.claude/CLAUDE.md` |
| `skills/<이름>/` | 개인 스킬 | symlink → `~/.claude/skills/<이름>` |
| `claude/statusline.sh` | 상태줄 스크립트 | symlink → `~/.claude/statusline-command.sh` |
| `claude/settings.base.json` | 컴퓨터마다 같게 둘 설정 키 | `~/.claude/settings.json`에 합침 |
| `AGENTS.md`, `CLAUDE.md` | 이 리포를 고칠 때 적용하는 지침 | 설치하지 않음 |
| `docs/agents/` | 엔지니어링 스킬이 읽는 이슈 트래커·triage 라벨·도메인 문서 설정 | 설치하지 않음 |
| `scripts/`, `.github/workflows/` | 스킬 frontmatter 검사, 스킬 스크립트 테스트, CI | 설치하지 않음 |

## 필요 조건

| 도구 | 쓰는 곳 | 구분 |
|---|---|---|
| `jq` | `install.sh`, 상태줄, `edit-review-loop`, `issue-pane` | 필수 |
| mattpocock-skills 플러그인 | 공통 지침(`grilling`), `edit-review-loop`(`tdd`, `pr`) | 필수 |
| `gh` | `edit-review-loop`, `issue-pane` | 필수 |
| Rex 터미널과 `rex` CLI | `issue-pane` | 선택: `issue-pane`을 쓸 때만 |

mattpocock-skills는 `claude/settings.base.json`의 `enabledPlugins`로 켜 두지만, 설치는 따로 해 둔다.

```sh
claude plugin install mattpocock-skills@claude-plugins-official
```

## 설치

```sh
git clone https://github.com/sukwony/agent-config ~/agent-config
~/agent-config/install.sh
```

- symlink가 리포 파일을 가리키므로 리포 위치는 `~/agent-config`로 고정한다. 다른 위치(worktree 등)에서 실행하면 중단한다.
- 기존 파일이 있으면 `~/.claude/backup/<시각>/` 아래에 같은 경로로 옮긴 뒤 연결한다. 이 리포를 가리키던 이전 symlink는 백업 없이 바꾸고, 리포에서 지운 스킬의 symlink는 지운다.
- `settings.json`은 Claude Code가 직접 고쳐 쓰는 파일이라 연결하지 않고, `claude/settings.base.json`의 키만 합친다. 같은 키는 이 파일 값을 따른다.
- 다른 컴퓨터에 반영할 때는 `git pull` 뒤 `install.sh`를 다시 실행한다. 새 스킬 연결과 설정 합치기는 여러 번 실행해도 결과가 같다.

## 고치기

리포 조건과 작성 기준은 `AGENTS.md`에 있다. `CLAUDE.md`는 `AGENTS.md`를 가리키는 symlink다.

## 라이선스

MIT. 전문은 `LICENSE`에 있다. `docs/agents/`의 문서는 [mattpocock/skills](https://github.com/mattpocock/skills)의 템플릿을 바탕으로 했으며, 원저작자의 MIT 고지는 `docs/agents/LICENSE`에 있다.
