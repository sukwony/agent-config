#!/bin/sh
# agent-config를 ~/.claude에 연결한다. 여러 번 실행해도 결과가 같다.
set -eu

repo=$(cd "$(dirname "$0")" && pwd)
claude="$HOME/.claude"
stamp=$(date +%Y%m%d-%H%M%S)

link() {
  src=$1
  dst=$2
  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
    return
  fi
  if [ -L "$dst" ] && case "$(readlink "$dst")" in "$repo"/*) true ;; *) false ;; esac; then
    rm "$dst"
  elif [ -e "$dst" ] || [ -L "$dst" ]; then
    mv "$dst" "$dst.bak-$stamp"
    echo "백업: $dst.bak-$stamp"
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

settings="$claude/settings.json"
[ -f "$settings" ] || echo '{}' > "$settings"
tmp=$(mktemp)
jq -s '.[0] * .[1]' "$settings" "$repo/claude/settings.base.json" > "$tmp"
if cmp -s "$tmp" "$settings"; then
  rm "$tmp"
else
  cp "$settings" "$settings.bak-$stamp"
  mv "$tmp" "$settings"
  echo "설정 합침: $settings (백업 $settings.bak-$stamp)"
fi
