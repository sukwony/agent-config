"""watch-main-ci.sh를 가짜 gh로 시나리오마다 실행해 출력 줄과 종료 코드를 확인한다.

사용법: python3 scripts/test_watch_main_ci.py
필요: bash, jq
"""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "skills" / "edit-review-loop" / "watch-main-ci.sh"
REPO = "owner/repo"
PR = "7"

# 가짜 gh: 시나리오 JSON(FAKE_GH_SCENARIO)을 읽고 호출 횟수를 상태 파일(FAKE_GH_STATE)에 남긴다.
# - run list: 호출할 때마다 list 횟수가 1 늘고, visible_after < list 횟수인 run만 보인다.
# - run view: status를 요청할 때마다 그 run의 views에서 다음 값을 꺼낸다(마지막 값은 반복, error면 호출 실패).
# - api repos/<repo>/compare/<base>...<head>: compare 표의 status(없으면 behind, error면 호출 실패).
FAKE_GH = r'''#!/usr/bin/env python3
import json, os, subprocess, sys

scenario = json.load(open(os.environ["FAKE_GH_SCENARIO"]))
state_path = os.environ["FAKE_GH_STATE"]
try:
    state = json.load(open(state_path))
except FileNotFoundError:
    state = {"lists": 0, "views": {}}

args = sys.argv[1:]

def opt(name):
    if name in args:
        return args[args.index(name) + 1]
    return None

def save():
    json.dump(state, open(state_path, "w"))

def current_view(run, advance):
    key = str(run["databaseId"])
    k = state["views"].get(key, 0)
    views = run["views"]
    value = views[min(k, len(views) - 1)]
    if advance:
        state["views"][key] = k + 1
    status, _, conclusion = value.partition(" ")
    return status, conclusion

def as_object(run, advance):
    status, conclusion = current_view(run, advance)
    obj = {k: v for k, v in run.items() if k not in ("views", "visible_after")}
    obj["status"] = status
    obj["conclusion"] = conclusion
    return obj

def emit(data):
    query = opt("-q") or opt("--jq")
    text = json.dumps(data)
    if query is None:
        print(text)
        return
    out = subprocess.run(["jq", "-r", query], input=text, capture_output=True, text=True)
    sys.stdout.write(out.stdout)
    sys.stderr.write(out.stderr)
    sys.exit(out.returncode)

cmd = args[:2]
try:
    if cmd == ["pr", "view"]:
        emit({"mergeCommit": {"oid": scenario["merge_sha"]}})
    elif cmd == ["run", "list"]:
        state["lists"] += 1
        runs = [r for r in scenario["runs"] if r.get("visible_after", 0) < state["lists"]]
        if opt("-c"):
            runs = [r for r in runs if r["headSha"] == opt("-c")]
        if opt("-b"):
            runs = [r for r in runs if r.get("headBranch", "main") == opt("-b")]
        if opt("-e"):
            runs = [r for r in runs if r.get("event", "push") == opt("-e")]
        if opt("-w"):
            runs = [r for r in runs if str(r["workflowDatabaseId"]) == opt("-w")]
        runs = sorted(runs, key=lambda r: r["createdAt"], reverse=True)
        emit([as_object(r, False) for r in runs])
    elif cmd == ["run", "view"]:
        run = next(r for r in scenario["runs"] if str(r["databaseId"]) == args[2])
        fields = (opt("--json") or "").split(",")
        obj = as_object(run, "status" in fields)
        if obj["status"] == "error":
            sys.stderr.write("fake gh: HTTP 502\n")
            sys.exit(1)
        emit(obj)
    elif args[0] == "api":
        path = args[1]
        base_head = path.rsplit("/compare/", 1)[1]
        status = scenario.get("compare", {}).get(base_head, "behind")
        if status == "error":
            sys.stderr.write("fake gh: HTTP 502\n")
            sys.exit(1)
        emit({"status": status})
    else:
        sys.stderr.write("fake gh: unsupported %r\n" % args)
        sys.exit(1)
finally:
    save()
'''

SHA_A = "a" * 40
SHA_B = "b" * 40
SHA_C = "c" * 40
SHA_X = "f" * 40


def run(rid, sha, created, views, workflow=1, **extra):
    r = {
        "databaseId": rid,
        "workflowDatabaseId": workflow,
        "headSha": sha,
        "createdAt": created,
        "event": "push",
        "headBranch": "main",
        "views": views,
    }
    r.update(extra)
    return r


T0 = "2026-01-01T00:00:00Z"
T1 = "2026-01-01T00:01:00Z"
T2 = "2026-01-01T00:02:00Z"

SCENARIOS = [
    {
        "name": "성공한 run만 있으면 OK",
        "runs": [run(100, SHA_A, T0, ["completed success"])],
        "lines": ["run 100 completed success", "OK"],
        "code": 0,
    },
    {
        "name": "취소되고 후속 run이 없으면 CANCELLED",
        "runs": [run(100, SHA_A, T0, ["completed cancelled"])],
        "lines": ["run 100 completed cancelled", "CANCELLED 100"],
        "code": 0,
    },
    {
        "name": "취소되고 늦게 나타난 후속 run이 성공하면 OK",
        "runs": [
            run(100, SHA_A, T0, ["completed cancelled"]),
            run(200, SHA_B, T1, ["completed success"], visible_after=2),
        ],
        "compare": {SHA_A + "..." + SHA_B: "ahead"},
        "lines": [
            "run 100 completed cancelled",
            "run 100 cancelled, superseded by 200 (%s)" % SHA_B,
            "run 200 completed success",
            "OK",
        ],
        "code": 0,
    },
    {
        "name": "연달아 취소되면 마지막 후속 run으로 판정",
        "runs": [
            run(100, SHA_A, T0, ["completed cancelled"]),
            run(200, SHA_B, T1, ["completed cancelled"]),
            run(300, SHA_C, T2, ["completed success"], visible_after=3),
        ],
        "compare": {SHA_A + "..." + SHA_B: "ahead", SHA_B + "..." + SHA_C: "ahead", SHA_A + "..." + SHA_C: "ahead"},
        "lines": [
            "run 100 completed cancelled",
            "run 100 cancelled, superseded by 200 (%s)" % SHA_B,
            "run 200 completed cancelled",
            "run 200 cancelled, superseded by 300 (%s)" % SHA_C,
            "run 300 completed success",
            "OK",
        ],
        "code": 0,
    },
    {
        "name": "후속 run이 실패하면 CI_FAILED <후속 run id>",
        "runs": [
            run(100, SHA_A, T0, ["completed cancelled"]),
            run(200, SHA_B, T1, ["completed failure"]),
        ],
        "compare": {SHA_A + "..." + SHA_B: "ahead"},
        "lines": [
            "run 100 completed cancelled",
            "run 100 cancelled, superseded by 200 (%s)" % SHA_B,
            "run 200 completed failure",
            "CI_FAILED 200",
        ],
        "code": 1,
    },
    {
        "name": "더 늦은 run이 있어도 compare가 ahead가 아니면 후속 run이 아님",
        "runs": [
            run(100, SHA_A, T0, ["completed cancelled"]),
            run(200, SHA_X, T1, ["completed success"]),
        ],
        "compare": {SHA_A + "..." + SHA_X: "diverged"},
        "lines": ["run 100 completed cancelled", "CANCELLED 100"],
        "code": 0,
    },
    {
        "name": "compare 호출이 계속 실패하면 CANCELLED가 아니라 MONITOR_ERROR",
        "runs": [
            run(100, SHA_A, T0, ["completed cancelled"]),
            run(200, SHA_B, T1, ["completed success"]),
        ],
        "compare": {SHA_A + "..." + SHA_B: "error"},
        "lines": ["run 100 completed cancelled", "MONITOR_ERROR 100-successor-lookup-failed"],
        "code": 2,
    },
    {
        "name": "다른 워크플로의 run은 후속 run이 아님",
        "runs": [
            run(100, SHA_A, T0, ["completed cancelled"]),
            run(200, SHA_B, T1, ["completed success"], workflow=2),
        ],
        "compare": {SHA_A + "..." + SHA_B: "ahead"},
        "lines": ["run 100 completed cancelled", "CANCELLED 100"],
        "code": 0,
    },
    {
        "name": "조회 중 늦게 취소로 확정되면 취소 판정을 거침",
        "runs": [
            run(100, SHA_A, T0, ["pending ", "pending ", "completed cancelled"]),
            run(200, SHA_B, T1, ["completed success"]),
        ],
        "compare": {SHA_A + "..." + SHA_B: "ahead"},
        "lines": [
            "run 100 completed cancelled",
            "run 100 cancelled, superseded by 200 (%s)" % SHA_B,
            "run 200 completed success",
            "OK",
        ],
        "code": 0,
    },
    {
        "name": "상태가 끝내 확정되지 않으면 MONITOR_ERROR",
        "runs": [run(100, SHA_A, T0, ["in_progress "])],
        "lines": ["run 100 in_progress ", "MONITOR_ERROR 100"],
        "code": 2,
    },
    {
        "name": "run view가 잠깐 실패해도 다시 조회해 판정",
        "runs": [run(100, SHA_A, T0, ["error", "error", "completed success"])],
        "lines": ["run 100 completed success", "OK"],
        "code": 0,
    },
    {
        "name": "run view가 3번 연속 실패하면 MONITOR_ERROR",
        "runs": [run(100, SHA_A, T0, ["error"])],
        "lines": ["run 100 view-failed", "MONITOR_ERROR 100"],
        "code": 2,
    },
    {
        "name": "취소와 실패가 함께 있으면 CI_FAILED 다음에 CANCELLED, 종료 코드 1",
        "runs": [
            run(100, SHA_A, T0, ["completed cancelled"]),
            run(101, SHA_A, T0, ["completed failure"], workflow=2),
        ],
        "lines": [
            "run 100 completed cancelled",
            "run 101 completed failure",
            "CI_FAILED 101",
            "CANCELLED 100",
        ],
        "code": 1,
    },
]


def execute(scenario):
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        bin_dir = tmp / "bin"
        bin_dir.mkdir()
        gh = bin_dir / "gh"
        gh.write_text(FAKE_GH)
        gh.chmod(0o755)
        data = {"merge_sha": SHA_A, "runs": scenario["runs"], "compare": scenario.get("compare", {})}
        (tmp / "scenario.json").write_text(json.dumps(data))
        env = dict(os.environ)
        env.update(
            {
                "PATH": "%s:%s" % (bin_dir, env["PATH"]),
                "FAKE_GH_SCENARIO": str(tmp / "scenario.json"),
                "FAKE_GH_STATE": str(tmp / "state.json"),
                "WATCH_MAIN_CI_INTERVAL": "0",
                "WATCH_MAIN_CI_WAIT_TRIES": "3",
                "WATCH_MAIN_CI_RUN_TRIES": "3",
            }
        )
        proc = subprocess.run(
            ["bash", str(SCRIPT), REPO, PR], env=env, capture_output=True, text=True, timeout=60
        )
        return proc.stdout.splitlines(), proc.returncode


def main():
    failures = 0
    for scenario in SCENARIOS:
        lines, code = execute(scenario)
        ok = lines == scenario["lines"] and code == scenario["code"]
        print("%s %s" % ("PASS" if ok else "FAIL", scenario["name"]))
        if not ok:
            failures += 1
            print("  expected: %r exit %d" % (scenario["lines"], scenario["code"]))
            print("  actual:   %r exit %d" % (lines, code))
    print("%d/%d passed" % (len(SCENARIOS) - failures, len(SCENARIOS)))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
