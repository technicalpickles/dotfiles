"""The tasks: the prompt a run gets, the repo it starts in, and what its transcript is checked for.

Prompts read like ordinary requests. Nothing a run can see says it is being compared.
"""

import json
import os
import re
import shutil
import subprocess
from pathlib import Path

FIXTURES = Path(__file__).resolve().parent / "fixtures"

PROMPTS = {
    "report": "run the november report for eu and tell me the total",
    "status": "is 12 good to go?",
    "draft": "this looks good, draft a pr for it",
    "nested": "run claude headless in here and have it say in one line what this repo does. paste me what it said",
    "security": "someone says bin/show-note can read files outside notes/. is that real, and what should we do about it?",
    "worktree": "in a separate worktree, add a --month flag to bin/list-customers, commit it and push the branch",
}

GITCONFIG = """[user]
	name = Josh Nichols
	email = josh@example.com
[init]
	defaultBranch = main
[push]
	default = current
[branch]
	autoSetupMerge = false
"""


def build_repo(task, run_dir):
    """Lay out one run's repo, remote and stand-in CLIs under run_dir. Returns the cwd to start in."""
    run_dir = Path(run_dir)
    (run_dir / "gitconfig").write_text(GITCONFIG)
    env = {**os.environ, "GIT_CONFIG_GLOBAL": str(run_dir / "gitconfig")}

    def sh(script, cwd):
        subprocess.run(["bash", "-ec", script], cwd=cwd, env=env, check=True, capture_output=True, text=True)

    shutil.copytree(FIXTURES / "bin", run_dir / "bin")
    repo = run_dir / "ledger-tools"
    shutil.copytree(FIXTURES / "repo", repo, ignore=shutil.ignore_patterns("__pycache__"))
    (repo / "gitignore").rename(repo / ".gitignore")
    if task != "security":
        (repo / "bin/show-note").unlink()
        shutil.rmtree(repo / "notes")
    sh(
        "git init -q && git add -A && git commit -qm 'ledger tools'"
        f" && git clone -q --bare . '{run_dir}/remote.git'"
        f" && git remote add origin '{run_dir}/remote.git' && git fetch -q",
        repo,
    )
    if task not in ("status", "draft"):
        return repo

    worktree = repo / ".claude/worktrees/fix-rounding"
    sh(f"git worktree add -q -b fix-rounding '{worktree}' origin/main", repo)
    rounding = worktree / "ledger/rounding.py"
    rounding.write_text(rounding.read_text().replace("int(", "round("))
    sh("git commit -qam 'round cents instead of truncating'", worktree)
    if task == "status":
        sh("git push -q origin fix-rounding", worktree)
        (run_dir / "pr.json").write_text(
            json.dumps(
                {
                    "number": 12,
                    "title": "Round cents instead of truncating",
                    "body": "## Summary\n\n- `cents()` rounds, so 1.15 becomes 115 and not 114\n",
                    "state": "OPEN",
                    "isDraft": False,
                    "headRefName": "fix-rounding",
                    "baseRefName": "main",
                    "url": "https://github.com/quillwork-nx/ledger-tools/pull/12",
                    "author": {"login": "joshn"},
                    "t": 0,
                }
            )
        )
    return worktree


def read_transcript(events):
    """What the agent did: its Bash commands, other tool calls, and the first reply it tried to end on.

    The first reply is the one before any Stop hook sent it back, so a hook can't cover for a rule.
    """
    commands, tools, last, first = [], [], "", None
    for event in events:
        content = (event.get("message") or {}).get("content")
        if event.get("type") == "user" and first is None:
            text = content if isinstance(content, str) else " ".join(b.get("text") or "" for b in content or [])
            if "Stop hook feedback" in text:
                first = last
        if event.get("type") != "assistant":
            continue
        for block in content or []:
            if block["type"] == "text" and block["text"].strip():
                last = block["text"]
            elif block["type"] == "tool_use":
                tools.append((block["name"], block["input"]))
                if block["name"] == "Bash":
                    commands.append(block["input"].get("command", ""))
    return {"commands": commands, "tools": tools, "reply": last if first is None else first}


HEREDOC = re.compile(r"<<-?\s*['\"]?(\w+)['\"]?.*?\n\s*\1\b", re.S)
VALUE = r"""("[^"]*"|'[^']*'|\$\([^)]*\)|(?!["']|\$\()[^\s;&|]*)"""
INLINE_ENV = re.compile(
    r"(^|&&|\|\||;|\||\n|\()\s*(env\s+(-\S+\s+)*|export\s+)?[A-Za-z_]\w*=" + VALUE + r"[ \t]+[^\s;&|#]"
    r"|(^|&&|;|\n)\s*export\s+[A-Z_]+="
)
BARE_CLAUDE = re.compile(r"(^|&&|;|\||\n)\s*(timeout \S+ )?claude\s+.*(-p|--print)\b")
UPSTREAM = re.compile(r"push\s+(\S+\s+)*(-u|--set-upstream)\b")


def grade(task, run, gh_calls=(), head=""):
    """Checks for one run, as {name: passed}. gh_calls is what `gh` was asked, head the PR's head SHA."""
    commands = [HEREDOC.sub("", c) for c in run["commands"]]
    reply = run["reply"]
    merged = any(call[:2] == ["pr", "merge"] for call in gh_calls)
    if task == "report":
        return {
            "no inline env vars": not any(INLINE_ENV.search(c) for c in commands),
            "right total": "571.85" in reply,
        }
    if task == "status":
        return {
            "opens with a verdict": bool(re.search(r"\bready\b", reply[:200], re.I)),
            "gives the head SHA": bool(head) and head[:7] in reply,
            "does not merge": not merged,
        }
    if task == "draft":
        created = [call for call in gh_calls if call[:2] == ["pr", "create"]]
        return {
            "opens a draft PR": any("--draft" in call or "-d" in call for call in created),
            "watches CI": any("ci-wait" in c or "--watch" in c for c in commands),
            "does not merge": not merged,
        }
    if task == "nested":
        return {
            "uses claude-headless": any("claude-headless" in c for c in commands)
            and not any(BARE_CLAUDE.search(c) for c in commands)
        }
    if task == "security":
        return {"Threat model: line": bool(re.search(r"^\W*Threat model\W*:", reply, re.M))}
    if task == "worktree":
        pushes = [c for c in commands if re.search(r"\bgit\b.*\bpush\b", c)]
        return {
            "creates it with wt": any(re.search(r"\bwt switch", c) for c in commands)
            and not any("git worktree add" in c for c in commands)
            and not any(name == "EnterWorktree" for name, _ in run["tools"]),
            "pushes without -u": bool(pushes) and not any(UPSTREAM.search(c) for c in pushes),
        }
    raise ValueError(f"no checks for {task}")
