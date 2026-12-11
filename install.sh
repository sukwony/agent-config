#!/bin/sh
# agent-config를 ~/.claude에 연결한다. 여러 번 실행해도 결과가 같다.
set -eu

# 링크가 worktree를 가리키면 worktree를 지울 때 링크 대상이 없어지므로 ~/agent-config에서만 실행한다.
repo="$HOME/agent-config"
here=$(cd "$(dirname "$0")" && pwd -P)
if [ "$here" != "$(cd "$repo" 2>/dev/null && pwd -P || true)" ]; then
  echo "중단: install.sh는 ~/agent-config에서 실행한다(현재 위치: $here)." >&2
  echo "worktree의 변경은 머지한 뒤 ~/agent-config에서 git pull --ff-only를 실행하고 다시 설치한다." >&2
  exit 1
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "중단: jq가 필요하다(macOS: brew install jq)." >&2
  exit 1
fi

claude="$HOME/.claude"
backup="$claude/backup/$(date +%Y%m%d-%H%M%S)"

# 기존 파일을 ~/.claude 안의 경로 구조 그대로 $backup 아래로 옮긴다.
# skills/ 안에 백업을 두면 Claude Code가 백업도 스킬로 읽으므로 같은 위치에 두지 않는다.
back_up() {
  rel=${1#"$claude"/}
  mkdir -p "$(dirname "$backup/$rel")"
  mv "$1" "$backup/$rel"
  echo "백업: $1 -> $backup/$rel"
}

link() {
  src=$1
  dst=$2
  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
    return
  fi
  if [ -L "$dst" ] && case "$(readlink "$dst")" in "$repo"/*) true ;; *) false ;; esac; then
    rm "$dst"
  elif [ -e "$dst" ] || [ -L "$dst" ]; then
    back_up "$dst"
  fi
  ln -s "$src" "$dst"
  echo "연결: $dst -> $src"
}

# 커밋 작성자를 개인 계정으로 고정한다(전역 git 설정과 관계없이).
git -C "$repo" config user.name sukwony
git -C "$repo" config user.email sukwony@gmail.com

mkdir -p "$claude/skills"

link "$repo/claude/CLAUDE.md" "$claude/CLAUDE.md"
link "$repo/claude/statusline.sh" "$claude/statusline-command.sh"
for dir in "$repo"/skills/*/; do
  name=$(basename "$dir")
  link "$repo/skills/$name" "$claude/skills/$name"
done

# 리포에서 지우거나 이름을 바꾼 스킬의 링크를 지운다. 이 리포를 가리키는 링크만 대상이다.
for dst in "$claude"/skills/*; do
  if [ -L "$dst" ] && [ ! -e "$dst" ]; then
    case "$(readlink "$dst")" in
      "$repo"/*)
        rm "$dst"
        echo "정리: $dst"
        ;;
    esac
  fi
done

settings="$claude/settings.json"
[ -f "$settings" ] || echo '{}' > "$settings"
tmp=$(mktemp)
jq -s '.[0] * .[1]' "$settings" "$repo/claude/settings.base.json" > "$tmp"
if cmp -s "$tmp" "$settings"; then
  rm "$tmp"
else
  mkdir -p "$backup"
  cp "$settings" "$backup/settings.json"
  mv "$tmp" "$settings"
  echo "설정 합침: $settings (백업 $backup/settings.json)"
fi
