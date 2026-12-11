#!/bin/bash
input=$(cat)
dir=$(printf '%s' "$input" | jq -r '.workspace.current_dir // .cwd // empty' 2>/dev/null)
model=$(printf '%s' "$input" | jq -r '.model.display_name // empty' 2>/dev/null)
effort=$(printf '%s' "$input" | jq -r '.effort.level // empty' 2>/dev/null)
# used_percentage는 auto-compact window 기준 비율이다(Claude Code v2.1.336 이상, 이전 버전은 전체 context window 기준).
used=$(printf '%s' "$input" | jq -r '.context_window.used_percentage // empty' 2>/dev/null)

out=""
sep=$(printf ' \033[2m|\033[0m ')

if [ -n "$dir" ]; then
  branch=$(git --no-optional-locks -C "$dir" symbolic-ref --short -q HEAD 2>/dev/null || git --no-optional-locks -C "$dir" rev-parse --short HEAD 2>/dev/null)
  if [ -n "$branch" ]; then
    out=$(printf '\033[32m%s\033[0m' "$branch")
  fi
fi

if [ -n "$model" ]; then
  [ -n "$out" ] && out="$out$sep"
  out="$out$(printf '\033[36m%s\033[0m' "$model")"
  if [ -n "$effort" ]; then
    out="$out$(printf ' \033[35m(%s)\033[0m' "$effort")"
  fi
fi

if [ -n "$used" ]; then
  pct=$(printf '%.0f' "$used" 2>/dev/null)
  if [ -n "$pct" ]; then
    if [ "$pct" -ge 80 ]; then c=31; elif [ "$pct" -ge 50 ]; then c=33; else c=32; fi
    [ -n "$out" ] && out="$out$sep"
    out="$out$(printf '\033[%sm' "$c")ctx:${pct}%$(printf '\033[0m')"
  fi
fi

week=$(printf '%s' "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty' 2>/dev/null)
if [ -n "$week" ]; then
  wpct=$(printf '%.0f' "$week" 2>/dev/null)
  if [ -n "$wpct" ]; then
    if [ "$wpct" -ge 80 ]; then c=31; elif [ "$wpct" -ge 50 ]; then c=33; else c=32; fi
    [ -n "$out" ] && out="$out$sep"
    out="$out$(printf '\033[%sm' "$c")7d:${wpct}%$(printf '\033[0m')"
    wreset=$(printf '%s' "$input" | jq -r '.rate_limits.seven_day.resets_at // empty' 2>/dev/null)
    if [ -n "$wreset" ]; then
      # date -r <epoch>는 macOS(BSD), date -d @<epoch>는 Linux(GNU) 형식이다.
      wtime=$(date -r "${wreset%.*}" '+%m/%d %H:%M' 2>/dev/null || date -d "@${wreset%.*}" '+%m/%d %H:%M' 2>/dev/null)
      [ -n "$wtime" ] && out="$out$(printf ' \033[2m(%s)\033[0m' "$wtime")"
    fi
  fi
fi

printf '%s' "$out"
