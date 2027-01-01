#!/usr/bin/env python3
"""Tests for bin/skift-import-taskwarrior, on synthetic fixtures. Run: python3 scripts/test-skift-import-taskwarrior.py"""

import importlib.machinery
import importlib.util
import io
import json
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stdout

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
PATH = os.path.join(HERE, "..", "bin", "skift-import-taskwarrior")
loader = importlib.machinery.SourceFileLoader("skift_import", PATH)
spec = importlib.util.spec_from_loader("skift_import", loader)
imp = importlib.util.module_from_spec(spec)
loader.exec_module(imp)


def task(uuid, desc="a task", **kw):
    t = {"uuid": uuid, "description": desc, "status": "pending", "entry": "20260101T000000Z"}
    t.update(kw)
    return t


def patch_for(tasks, slug):
    projects, report = imp.plan_projects(tasks)
    reqs = {r["slug"]: r for r in imp.build_requests(projects)}
    return reqs[slug]["applyPatch"], report, reqs


def creates(patch):
    return [o["createNode"] for o in patch["ops"] if "createNode" in o]


class MappingTests(unittest.TestCase):
    def test_only_pending_and_waiting(self):
        ts = [task("a"), task("b", status="waiting"), task("c", status="completed"),
              task("d", status="deleted"), task("e", status="recurring")]
        patch, report, _ = patch_for(ts, "inbox")
        self.assertEqual(len(creates(patch)), 2)
        self.assertEqual(report["skipped_status_completed"], 1)
        self.assertEqual(report["skipped_status_deleted"], 1)

    def test_project_slug_is_whole_name_lowercased_with_dots(self):
        ts = [task("a", project="Home.Network.dns"), task("b", project="home"), task("c")]
        projects, report = imp.plan_projects(ts)
        self.assertEqual(sorted(projects), ["home", "home.network.dns", "inbox"])
        self.assertEqual(projects["home.network.dns"]["title"], "Home.Network.dns")
        patch, _, reqs = patch_for(ts, "home.network.dns")
        self.assertNotIn("labels", creates(patch)[0])  # no area: label
        self.assertEqual(reqs["inbox"]["createProject"]["title"], "inbox")
        self.assertEqual(report["project_slug_collisions"], 0)

    def test_slug_rules(self):
        self.assertEqual(imp.slugify("My  Proj_1!"), "my--proj_1!")
        self.assertEqual(imp.slugify("a/b#c d\te.F"), "a-b-c-d-e.f")
        self.assertEqual(len(imp.slugify("x" * 300)), 100)
        self.assertEqual(imp.slugify(""), "inbox")

    def test_slug_collisions_reported(self):
        ts = [task("a", project="Foo Bar"), task("b", project="foo/bar"), task("c", project="foo-bar")]
        projects, report = imp.plan_projects(ts)
        self.assertEqual(list(projects), ["foo-bar"])
        self.assertEqual(report["project_slug_collisions"], 1)

    def test_almanac_key_labels(self):
        # sha256("example-key") computed independently with `shasum -a 256`
        known = "c018c41c1afaf2c0"
        ts = [task("a", almanac_key="example-key", almanac_target="t", tags=["x"]),
              task("b", almanac_key="example-key", tags=["almanac"])]
        patch, report, _ = patch_for(ts, "inbox")
        a, b = creates(patch)
        self.assertEqual(a["labels"], ["x", "almanac", "almanac-key:" + known])
        self.assertEqual(b["labels"], ["almanac", "almanac-key:" + known])
        self.assertEqual(report["almanac_key_labels"], 2)
        self.assertNotIn("unmapped_field_almanac_key", report)
        self.assertEqual(report["unmapped_field_almanac_target"], 1)

    def test_tags_become_labels(self):
        patch, _, _ = patch_for([task("a", tags=["errand", "phone"])], "inbox")
        self.assertEqual(creates(patch)[0]["labels"], ["errand", "phone"])

    def test_priority(self):
        ts = [task("h", priority="H"), task("m", priority="M"), task("l", priority="L"), task("n")]
        patch, _, _ = patch_for(ts, "inbox")
        got = {n["alias"]: n["priority"] for n in creates(patch)}
        self.assertEqual(sorted(got.values()),
                         ["PRIORITY_P1", "PRIORITY_P2", "PRIORITY_P2", "PRIORITY_P3"])

    def test_annotations_oldest_first_with_date(self):
        ann = [{"entry": "20260301T100000Z", "description": "second"},
               {"entry": "20260201T090000Z", "description": "first"}]
        patch, _, _ = patch_for([task("a", annotations=ann)], "inbox")
        comments = [o["addComment"]["body"] for o in patch["ops"] if "addComment" in o]
        self.assertEqual(comments, ["[2026-02-01T09:00:00Z] first", "[2026-03-01T10:00:00Z] second"])

    def test_depends_same_project_becomes_blocked_by(self):
        # dependent listed first and sorted earlier by entry; must still be declared after its blocker
        ts = [task("a", depends=["b"], entry="20260101T000000Z"), task("b", entry="20260102T000000Z")]
        patch, report, _ = patch_for(ts, "inbox")
        nodes = creates(patch)
        self.assertEqual([n["alias"] for n in nodes], ["n1", "n2"])
        self.assertEqual(nodes[1]["blockedBy"], ["n1"])
        self.assertEqual(nodes[1]["title"], "a task")
        self.assertEqual(report["dep_other_project"], 0)

    def test_depends_string_form(self):
        ts = [task("a", depends="b,c"), task("b"), task("c")]
        patch, _, _ = patch_for(ts, "inbox")
        self.assertEqual(len(creates(patch)[-1]["blockedBy"]), 2)

    def test_depends_other_project_and_unimported_go_in_body(self):
        ts = [task("a", project="x", depends=["b", "gone", "done"]),
              task("b", project="y"), task("done", project="x", status="completed")]
        patch, report, _ = patch_for(ts, "x")
        node = creates(patch)[0]
        self.assertNotIn("blockedBy", node)
        self.assertIn("depends on (other project): b", node["body"])
        self.assertIn("depends on (not imported): gone", node["body"])
        self.assertIn("depends on (not imported): done", node["body"])
        self.assertEqual(report["dep_other_project"], 1)
        self.assertEqual(report["dep_not_imported"], 2)

    def test_dates_at_top_of_body(self):
        ts = [task("a", due="20261231T000000Z", scheduled="20261201T000000Z", wait="20261115T000000Z",
                   depends=["gone"])]
        body = creates(patch_for(ts, "inbox")[0])[0]["body"].split("\n")
        self.assertEqual(body[:3], ["due: 2026-12-31T00:00:00Z", "scheduled: 2026-12-01T00:00:00Z",
                                    "wait: 2026-11-15T00:00:00Z"])
        self.assertTrue(body[3].startswith("depends on"))

    def test_provenance_artifact(self):
        patch, _, _ = patch_for([task("abc-123")], "inbox")
        art = [o["attachArtifact"] for o in patch["ops"] if "attachArtifact" in o][0]
        self.assertEqual(art["artifact"]["metadata"], {"source": "taskwarrior", "uuid": "abc-123"})
        self.assertEqual(art["node"], "n1")

    def test_cycle_does_not_hang(self):
        ts = [task("a", depends=["b"]), task("b", depends=["a"])]
        _, report, _ = patch_for(ts, "inbox")
        self.assertGreater(report["dep_cycle_broken"], 0)

    def test_unmapped_fields_counted(self):
        _, report, _ = patch_for([task("a", until="20270101T000000Z", urgency=3.1, entry="x")], "inbox")
        self.assertEqual(report["unmapped_field_until"], 1)
        self.assertNotIn("unmapped_field_urgency", report)


class RequestTests(unittest.TestCase):
    def test_one_patch_per_project_and_idempotent_ids(self):
        ts = [task("a", project="p"), task("b", project="q"), task("c", project="p")]
        projects, _ = imp.plan_projects(ts)
        reqs = imp.build_requests(projects)
        self.assertEqual(len(reqs), 2)
        again = imp.build_requests(imp.plan_projects(ts)[0])
        self.assertEqual([r["applyPatch"]["requestId"] for r in reqs],
                         [r["applyPatch"]["requestId"] for r in again])
        self.assertTrue(all(r["applyPatch"]["requestId"].startswith("tw-import-") for r in reqs))
        changed = imp.build_requests(imp.plan_projects(ts + [task("d", project="p")])[0])
        self.assertNotEqual(reqs[0]["applyPatch"]["requestId"], changed[0]["applyPatch"]["requestId"])


def dump(obj, path):
    with open(path, "w") as f:
        json.dump(obj, f)


def load(path):
    with open(path) as f:
        return json.load(f)


class CliTests(unittest.TestCase):
    def run_cli(self, argv):
        out = io.StringIO()
        with redirect_stdout(out):
            imp.main(argv)
        return out.getvalue()

    def test_dry_run_and_plan(self):
        with tempfile.TemporaryDirectory() as d:
            src, plan = os.path.join(d, "t.json"), os.path.join(d, "plan.json")
            dump([task("a", project="p"), task("b", status="completed")], src)
            out = self.run_cli(["--input", src, "--dry-run", "--plan", plan])
            self.assertIn("TOTAL", out)
            self.assertIn("skipped_status_completed", out)
            self.assertNotIn("a task", out)  # summary carries counts, never task text
            self.assertEqual(load(plan)[0]["slug"], "p")

    def test_apply_writes_map(self):
        calls = []

        def fake_post(address, method, payload):
            calls.append((method, payload))
            if method == "CreateProject":
                return {"project": {"slug": payload["slug"] + "-2"}}
            return {"aliases": {"n1": "p-2#7"}}

        imp.post = fake_post
        with tempfile.TemporaryDirectory() as d:
            src, mp = os.path.join(d, "t.json"), os.path.join(d, "sub", "map.json")
            dump([task("u-1", project="p")], src)
            self.run_cli(["--input", src, "--apply", "--address", "http://h:1", "--map-file", mp])
            self.assertEqual(load(mp), {"u-1": "p-2#7"})
            self.assertEqual(calls[1][1]["project"], "p-2")  # uses the slug the server assigned


if __name__ == "__main__":
    unittest.main()
