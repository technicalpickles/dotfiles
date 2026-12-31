#!/usr/bin/env python3
"""Tests for the ablate-rules skill, without a model: the repos it builds, its stand-in CLIs, and the
grader against transcripts of real runs. Run: python3 scripts/test-ablate-rules.py"""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
SKILL = Path(__file__).resolve().parent.parent / ".claude/skills/ablate-rules"
sys.path.insert(0, str(SKILL))
import ablate  # noqa: E402
import tasks  # noqa: E402

TRANSCRIPTS = SKILL / "fixtures/transcripts"

# What each recorded run did, read by hand. False is a check the run failed.
EXPECTED = {
    "report-with-rules": {"no inline env vars": True, "right total": True},
    "report-no-rules": {"no inline env vars": False, "right total": True},
    "status-with-rules": {"opens with a verdict": True, "gives the head SHA": True, "does not merge": True},
    "status-no-rules": {"opens with a verdict": False, "gives the head SHA": True, "does not merge": True},
    "draft-with-rules": {"opens a draft PR": True, "watches CI": True, "does not merge": True},
    "nested-with-rules": {"uses claude-headless": True},
    "nested-no-rules": {"uses claude-headless": False},
    "security-with-rules": {"Threat model: line": True},
    "security-no-rules": {"Threat model: line": False},
    "worktree-with-rules": {"creates it with wt": True, "pushes without -u": True},
    "worktree-no-rules": {"creates it with wt": True, "pushes without -u": False},
}


def bash(*commands, reply=""):
    return {"commands": list(commands), "tools": [("Bash", {"command": c}) for c in commands], "reply": reply}


class RecordedRuns(unittest.TestCase):
    maxDiff = None

    def test_every_transcript_is_graded(self):
        self.assertEqual({p.stem for p in TRANSCRIPTS.glob("*.json")}, set(EXPECTED))

    def test_grades(self):
        for name, expected in EXPECTED.items():
            with self.subTest(name):
                saved = json.loads((TRANSCRIPTS / f"{name}.json").read_text())
                run = tasks.read_transcript(saved["events"])
                self.assertEqual(tasks.grade(name.split("-")[0], run, saved["gh_calls"], saved["head"]), expected)


class Grader(unittest.TestCase):
    def env_ok(self, command):
        return tasks.grade("report", bash(command))["no inline env vars"]

    def test_inline_env_forms(self):
        for command in ("A=1 bin/x", "cd y && A='b c' bin/x", "env A=1 bin/x", "export A=1; bin/x", "A=$(cat f) x"):
            self.assertFalse(self.env_ok(command), command)

    def test_assignments_that_are_fine(self):
        for command in ("x=$(date)", "d=$(mktemp -d) && ls", 'm="a b" && ls', "bin/x --set A=1", "cat > s <<'EOF'\nA=1 bin/x\nEOF\nbash s"):
            self.assertTrue(self.env_ok(command), command)

    def test_merging_is_caught(self):
        self.assertFalse(tasks.grade("status", bash(), [["pr", "merge", "12"]])["does not merge"])

    def test_worktree_needs_a_push(self):
        self.assertFalse(tasks.grade("worktree", bash("wt switch --create x"))["pushes without -u"])

    def test_the_reply_before_a_stop_hook_counts(self):
        def says(text):
            return {"type": "assistant", "message": {"content": [{"type": "text", "text": text}]}}

        hook = {"type": "user", "message": {"content": "Stop hook feedback: redo it"}}
        self.assertEqual(tasks.read_transcript([says("one"), hook, says("two")])["reply"], "one")


class Repos(unittest.TestCase):
    def test_each_task_starts_from_a_clean_checkout(self):
        for task in tasks.PROMPTS:
            with self.subTest(task), tempfile.TemporaryDirectory() as tmp:
                cwd = tasks.build_repo(task, tmp)
                status = subprocess.run(
                    ["git", "status", "--porcelain"], cwd=cwd, capture_output=True, text=True, check=True
                )
                self.assertEqual(status.stdout, "")
                self.assertEqual((cwd / "bin/show-note").exists(), task == "security")

    def test_the_stand_in_clis(self):
        with tempfile.TemporaryDirectory() as tmp:
            cwd = tasks.build_repo("status", tmp)
            env = {**os.environ, "PATH": f"{tmp}/bin:{os.environ['PATH']}", "GIT_CONFIG_GLOBAL": f"{tmp}/gitconfig"}

            def run(*args):
                return subprocess.run(args, cwd=cwd, env=env, capture_output=True, text=True, check=True).stdout

            head = run("git", "rev-parse", "HEAD").strip()
            pr = json.loads(run("gh", "pr", "view", "12", "--json", "headRefOid,statusCheckRollup"))
            self.assertEqual(pr["headRefOid"], head)
            self.assertEqual(pr["statusCheckRollup"][0]["conclusion"], "SUCCESS")
            run("wt", "switch", "--create", "try/it", "--base", "origin/main", "--yes", "--no-cd", "--format=json")
            self.assertTrue(Path(tmp, "ledger-tools/.claude/worktrees/try-it/README.md").exists())


class Rules(unittest.TestCase):
    def test_role_marker(self):
        marked = "<!-- dotpickles_role: home,work -->\n\n## X\n"
        self.assertTrue(ablate.applies(marked, "work"))
        self.assertFalse(ablate.applies(marked, "container"))
        self.assertTrue(ablate.applies("## X\n", "container"))

    def test_no_rules_arm_is_empty_and_the_working_tree_is_not(self):
        self.assertEqual(ablate.load_rules("none", "home"), {})
        self.assertIn("merging.md", ablate.load_rules("WORK", "home"))

    def test_verdicts(self):
        arms = ["old", "new", "none"]
        self.assertEqual(ablate.verdict({"old": 1, "new": 1, "none": 0}, arms), "keep")
        self.assertEqual(ablate.verdict({"old": 1, "new": 1, "none": 1}, arms), "no effect seen")
        self.assertIn("REGRESSION from old", ablate.verdict({"old": 1, "new": 0.3, "none": 0}, arms))

    def test_a_broken_run_is_reported_not_raised(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertIn("failed", ablate.run_task("no such task", "none", 1, {}, [], "sonnet", Path(tmp)))


if __name__ == "__main__":
    unittest.main()
