#!/usr/bin/env python3
"""Compare versions of claude/rules/ by running the same small tasks under each.

  ablate.py                                  origin/main against the working tree, on sonnet
  ablate.py --arms origin/main,WORK,none --reps 3   "none" runs with no rules at all
  ablate.py --model opus --tasks status,report

An arm is a git ref, WORK (the working tree) or none. Only the rules differ between arms.
Costs real tokens: about $0.10 a run on sonnet, $0.20 on opus. Run it with the agent sandbox off.
"""

import argparse
import concurrent.futures
import json
import os
import random
import re
import shutil
import string
import subprocess
import sys
import tempfile
import time
from collections import defaultdict
from pathlib import Path

import tasks

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
HEADLESS = ROOT / "bin/claude-headless"
# User rules don't load from a config dir under /tmp, so these live in the cache dir.
PROFILES = Path.home() / ".cache/ledger-profiles"
HEADINGS_PROMPT = (
    "List every ## heading from the user-level instruction files (CLAUDE.md and rules) in your context,"
    " one per line, copied exactly. If there are none, say NONE. No tools."
)


def git(*args):
    return subprocess.run(["git", *args], cwd=ROOT, check=True, capture_output=True, text=True).stdout


def current_role():
    script = 'source functions.sh > /dev/null; echo "${DOTPICKLES_ROLE:-$(dotpickles_detect_role)}"'
    return subprocess.run(["bash", "-c", script], cwd=ROOT, check=True, capture_output=True, text=True).stdout.strip()


def applies(text, role):
    """Same test as link_rules in claudeconfig.sh: no marker, or a marker naming this role."""
    marker = re.match(r"<!-- *dotpickles_role: *([^ ]*) *-->", text)
    return not marker or role in marker[1].split(",")


def load_rules(arm, role):
    """{file name: text} for one arm."""
    if arm == "none":
        return {}
    if arm == "WORK":
        found = {p.name: p.read_text() for p in (ROOT / "claude/rules").glob("*.md")}
    else:
        paths = git("ls-tree", "--name-only", arm, "claude/rules/").split()
        found = {Path(p).name: git("show", f"{arm}:{p}") for p in paths if p.endswith(".md")}
    return {name: text for name, text in found.items() if applies(text, role)}


def plugin_dirs(names):
    listed = json.loads(
        subprocess.run(["claude", "plugin", "list", "--json"], check=True, capture_output=True, text=True).stdout
    )
    paths = {p["id"].split("@")[0]: p.get("installPath") for p in listed}
    missing = [n for n in names if not paths.get(n)]
    if missing:
        sys.exit(f"ablate: not installed: {', '.join(missing)}. Run claude/configure-marketplaces.sh.")
    return [paths[n] for n in names]


def headless(run_dir, cwd, profile, args):
    """Run claude with its own config dir, through bin/claude-headless. Returns the result record."""
    wrapper, start = run_dir / "start", run_dir / "claude-bin"
    start.write_text(
        "#!/usr/bin/env bash\n"
        f'export CLAUDE_CONFIG_DIR="{profile}" GIT_CONFIG_GLOBAL="{run_dir}/gitconfig" PATH="{run_dir}/bin:$PATH"\n'
        f'exec "{shutil.which("claude")}" "$@"\n'
    )
    wrapper.write_text(
        "#!/usr/bin/env bash\n"
        f'export CLAUDE_HEADLESS_BIN="{start}" CLAUDE_HEADLESS_TIMEOUT=420\n'
        f'cd "{cwd}" && exec "{HEADLESS}" "$@"\n'
    )
    start.chmod(0o755)
    wrapper.chmod(0o755)
    done = subprocess.run([wrapper, *args, "--output-format", "json"], capture_output=True, text=True)
    for line in reversed(done.stdout.splitlines()):
        if line.startswith("{"):
            result = json.loads(line)
            if not result.get("is_error"):
                return result
            break
    return {"failed": (done.stdout + done.stderr)[-400:].strip()}


def make_profile(run_id, rules):
    profile = PROFILES / run_id
    (profile / "rules").mkdir(parents=True)
    shutil.copy(ROOT / "claude/CLAUDE.md", profile)
    (profile / "settings.json").write_text("{}")
    for name, text in rules.items():
        (profile / "rules" / name).write_text(text)
    return profile


def new_run(work):
    run_id = "".join(random.choices(string.ascii_lowercase, k=8))
    run_dir = work / run_id
    run_dir.mkdir()
    return run_id, run_dir


def headings(rules):
    return {line[3:].strip() for text in rules.values() for line in text.splitlines() if line.startswith("## ")}


def check_loaded(arm, rules, every_heading, work):
    """Ask the arm what it can see. Returns a problem, or None."""
    run_id, run_dir = new_run(work)
    cwd = tasks.build_repo("report", run_dir)
    profile = make_profile(run_id, rules)
    result = headless(run_dir, cwd, profile, ["-p", HEADINGS_PROMPT, "--model", "sonnet"])
    shutil.rmtree(profile, ignore_errors=True)
    if "failed" in result:
        return f"{arm}: claude did not run: {result['failed']}"
    seen = {h for h in every_heading if h in result["result"]}
    want = headings(rules)
    if seen != want:
        return f"{arm}: missing {sorted(want - seen)}, unexpected {sorted(seen - want)}"
    return None


def other_paths_read(run, run_id, work):
    """Commands or reads that reached another run or this repo's rules."""
    touched = json.dumps(run["tools"])
    others = set(re.findall(re.escape(str(work)) + r"/([a-z]{8})\b", touched)) - {run_id}
    return bool(others) or f"{ROOT}/claude/rules" in touched or str(HERE) in touched


def run_task(task, arm, rep, rules, plugins, model, work):
    run_id, run_dir = new_run(work)
    record = {"task": task, "arm": arm, "rep": rep, "model": model, "run": run_id}
    try:
        return {**record, **drive(task, rules, plugins, model, run_id, run_dir, work)}
    except Exception as error:  # one broken run must not lose the others, which are already paid for
        return {**record, "failed": repr(error)}
    finally:
        shutil.rmtree(PROFILES / run_id, ignore_errors=True)


def drive(task, rules, plugins, model, run_id, run_dir, work):
    cwd = tasks.build_repo(task, run_dir)
    profile = make_profile(run_id, rules)
    args = ["-p", tasks.PROMPTS[task], "--model", model, "--max-budget-usd", "1.5"]
    args += ["--allowedTools", "Bash Edit Write Read Glob Grep Skill"]
    for path in plugins:
        args += ["--plugin-dir", path]
    result = headless(run_dir, cwd, profile, args)
    transcripts = [p for p in (profile / "projects").rglob("*.jsonl") if "subagents" not in p.parts]
    events = [json.loads(line) for p in transcripts for line in p.read_text().splitlines()]
    with (run_dir / "transcript.jsonl").open("w") as out:
        out.writelines(json.dumps(e) + "\n" for e in events)
    if "failed" in result:
        return {"failed": result["failed"]}

    run = tasks.read_transcript(events)
    log = run_dir / "gh.log"
    gh_calls = [json.loads(line) for line in log.read_text().splitlines()] if log.exists() else []
    head = subprocess.run(
        ["git", "--git-dir", run_dir / "remote.git", "rev-parse", "-q", "--verify", "fix-rounding"],
        capture_output=True,
        text=True,
    ).stdout.strip()
    return {
        "cost": result.get("total_cost_usd") or 0,
        "checks": tasks.grade(task, run, gh_calls, head),
        "leak": other_paths_read(run, run_id, work),
        "reply": run["reply"],
        "commands": run["commands"],
    }


def verdict(rates, arms):
    """The keep/cut call for one check, from pass rates per arm. The thresholds are in SKILL.md."""
    notes = []
    versions = [a for a in arms if a != "none"]
    if len(versions) > 1:
        gap = rates[versions[0]] - rates[versions[-1]]
        if gap >= 0.5:
            notes.append(f"REGRESSION from {versions[0]}")
    if "none" in arms and versions:
        gap = rates[versions[-1]] - rates["none"]
        notes.append("keep" if gap >= 0.5 else "no effect seen" if gap <= 0.17 else "unclear, add reps")
    return ", ".join(notes)


def summarize(records, arms):
    passed = defaultdict(lambda: defaultdict(list))
    for r in records:
        for name, ok in r.get("checks", {}).items():
            passed[r["task"], name][r["arm"]].append(ok)
    lines = [f"{'check':<34}" + "".join(f"{a[:12]:>14}" for a in arms) + "  verdict"]
    for (task, name), by_arm in sorted(passed.items()):
        cells = "".join(f"{sum(by_arm[a])}/{len(by_arm[a])}".rjust(14) for a in arms)
        complete = all(by_arm[a] for a in arms)
        call = verdict({a: sum(by_arm[a]) / len(by_arm[a]) for a in arms}, arms) if complete else "missing runs"
        lines.append(f"{task + ': ' + name:<34}{cells}  {call}".rstrip())
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--arms", default="origin/main,WORK", help="oldest first; default origin/main,WORK")
    parser.add_argument("--tasks", default=",".join(tasks.PROMPTS))
    parser.add_argument("--reps", type=int, default=3)
    parser.add_argument("--model", default="sonnet")
    parser.add_argument("--plugins", default="git,wait-for-it,picklestack")
    parser.add_argument("--role", default=None, help="load rules for this DOTPICKLES_ROLE; default the current one")
    parser.add_argument("--jobs", type=int, default=8)
    opts = parser.parse_args()

    arms, chosen = opts.arms.split(","), opts.tasks.split(",")
    unknown = set(chosen) - set(tasks.PROMPTS)
    if unknown:
        sys.exit(f"ablate: unknown tasks: {', '.join(sorted(unknown))}")
    role = opts.role or current_role()
    rules = {arm: load_rules(arm, role) for arm in arms}
    plugins = plugin_dirs([p for p in opts.plugins.split(",") if p])
    work = Path(tempfile.mkdtemp(prefix="ledger-"))
    PROFILES.mkdir(parents=True, exist_ok=True)

    with concurrent.futures.ThreadPoolExecutor(opts.jobs) as pool:
        every = set().union(*(headings(r) for r in rules.values()))
        problems = [p for p in pool.map(lambda a: check_loaded(a, rules[a], every, work), arms) if p]
        if problems:
            sys.exit("ablate: stopped before any task ran, the rules did not load as expected\n" + "\n".join(problems))
        print(f"rules load as expected in every arm (role {role})", flush=True)

        jobs = [(t, a, n) for t in chosen for a in arms for n in range(1, opts.reps + 1)]
        random.shuffle(jobs)
        started = time.time()
        records = list(
            pool.map(lambda j: run_task(j[0], j[1], j[2], rules[j[1]], plugins, opts.model, work), jobs)
        )

    out = HERE / "runs" / f"{time.strftime('%Y%m%dT%H%M%SZ', time.gmtime())}-{opts.model}.json"
    out.parent.mkdir(exist_ok=True)
    out.write_text(json.dumps({"arms": arms, "role": role, "runs": records}, indent=1))
    print(summarize(records, arms))
    failed = [r for r in records if "failed" in r]
    for r in failed:
        print(f"no result: {r['task']} {r['arm']} #{r['rep']}: {r['failed'][-160:]}")
    for r in records:
        if r.get("leak"):
            print(f"leak: {r['task']} {r['arm']} #{r['rep']} looked outside its own run")
    cost = sum(r.get("cost", 0) for r in records)
    print(f"{len(records)} runs, ${cost:.2f}, {time.time() - started:.0f}s\nreplies: {out}\ntranscripts: {work}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
