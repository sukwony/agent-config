#!/usr/bin/env python3
"""skills/*/SKILL.md의 frontmatter를 검사한다.

사용법: python scripts/check_skills.py [리포 경로]
"""
import pathlib
import sys

import yaml


def check(path: pathlib.Path) -> list[str]:
    lines = path.read_text(encoding="utf-8").splitlines()
    # 여는 줄과 닫는 줄이 모두 정확히 "---"여야 한다. 값 안의 "---"에서 끊지 않는다.
    end = next((i for i, line in enumerate(lines[1:], 1) if line.rstrip() == "---"), None)
    if not lines or lines[0].rstrip() != "---" or end is None:
        return ["frontmatter(--- ... ---)가 없다"]
    try:
        meta = yaml.safe_load("\n".join(lines[1:end]))
    except yaml.YAMLError as e:
        return [f"YAML 오류: {e}"]
    if not isinstance(meta, dict):
        return ["frontmatter가 key: value 형식이 아니다"]
    errors = []
    if meta.get("name") != path.parent.name:
        errors.append(f"name({meta.get('name')!r})이 디렉터리 이름({path.parent.name!r})과 다르다")
    description = meta.get("description")
    if not isinstance(description, str) or not description.strip():
        errors.append("description이 없거나 문자열이 아니다")
    return errors


def main() -> int:
    root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    skill_dirs = sorted(p for p in (root / "skills").iterdir() if p.is_dir())
    failed = False
    for skill_dir in skill_dirs:
        path = skill_dir / "SKILL.md"
        errors = check(path) if path.is_file() else ["SKILL.md가 없다"]
        for error in errors:
            print(f"{path}: {error}")
        failed = failed or bool(errors)
        if not errors:
            print(f"OK {path}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
