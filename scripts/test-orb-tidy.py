#!/usr/bin/env python3
# test: manual (builds Docker images, writes under /private/tmp)
"""Seeded-fixture self-test for bin/orb-tidy. Creates throwaway Docker state (tidyfix*), asserts every verdict, cleans up.
Exit 0 only if every control passes."""
import os, shutil, subprocess, sys, tempfile
import importlib.machinery, importlib.util
sys.dont_write_bytecode = True
_p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "bin", "orb-tidy")
_spec = importlib.util.spec_from_loader("tidy", importlib.machinery.SourceFileLoader("tidy", _p))
tidy = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(tidy)

PB = "debian:trixie"
ANON = "fee1dead" * 8  # 64 hex chars, looks like an anonymous volume
PW = "mcr.microsoft.com/playwright:v1.64.1-noble"   # pulled from a registry that is not Docker Hub (Hub rate-limits)
SCOPE = r"^(tidyfix|mcr\.microsoft\.com/playwright:|fee1dead)"
POLICY = [r"^tidyfix-cache-"]

def sh(*a, cwd=None, check=True):
    p = subprocess.run(a, capture_output=True, text=True, cwd=cwd)
    if check and p.returncode:
        raise RuntimeError(f"{a}: {p.stderr.strip()[:300]}")
    return p.stdout

def vol(name, script):
    sh("docker", "run", "--rm", "-v", f"{name}:/v", PB, "sh", "-c", f"cd /v; {script}")

def main():
    for need in (PB, PW):
        if not sh("docker", "image", "ls", "-q", need).strip():
            sys.exit(f"need {need} locally (volume probe image / pulled-image control)")
    T = tempfile.mkdtemp(prefix="tidyfix-", dir="/private/tmp")
    made_imgs, made_vols, made_ctrs = [], [], []
    results = []
    def check(label, ok, detail=""):
        results.append(ok); print(f"  {'PASS' if ok else 'FAIL'}  {label}" + (f"   [{detail}]" if detail else ""))

    def build(tag, ctx, body):
        open(os.path.join(ctx, "Dockerfile"), "w").write(f"FROM {PB}\nRUN echo {body} > /x\n")
        sh("docker", "build", "-q", "-t", tag, ctx); made_imgs.append(tag)

    try:
        print("== seeding fixture state")
        work, origin = os.path.join(T, "work"), os.path.join(T, "origin.git")
        sh("git", "init", "-q", "--bare", "-b", "main", origin)
        os.makedirs(work); g = lambda *a: sh("git", "-C", work, *a)
        sh("git", "init", "-q", "-b", "main", work); g("config", "user.email", "t@t"); g("config", "user.name", "t")
        g("remote", "add", "origin", origin)
        open(os.path.join(work, "Dockerfile"), "w").write(f"FROM {PB}\nRUN echo pushed > /x\n")
        g("add", "-A"); g("commit", "-qm", "c1"); g("push", "-q", "origin", "main")
        C1 = g("rev-parse", "HEAD").strip()
        build("tidyfix/pushed:1", work, "pushed")                       # built from the committed+pushed clean tree
        build("tidyfix/dirty:1", work, "dirty")                          # Dockerfile edited, NOT committed
        g("checkout", "Dockerfile")
        open(os.path.join(work, "Dockerfile"), "w").write(f"FROM {PB}\nRUN echo unpushed > /x\n")
        g("add", "-A"); g("commit", "-qm", "c2"); build("tidyfix/unpushed:1", work, "unpushed")   # committed, never pushed
        os.makedirs(os.path.join(T, "nogit")); build("tidyfix/tmpnogit:1", os.path.join(T, "nogit"), "nogit")
        os.makedirs(os.path.join(T, "gone")); build("tidyfix/gone:1", os.path.join(T, "gone"), "gone"); shutil.rmtree(os.path.join(T, "gone"))
        for n, s in [("tidyfix-pg-unref", "echo 17 > PG_VERSION; echo x > base"),            # unreferenced Postgres data
                     ("tidyfix-empty", "true"),
                     ("tidyfix-cache-ok", "echo x > a; echo y > b"),                          # policy cache, no markers
                     ("tidyfix-cache-pg", "echo 17 > PG_VERSION"),                            # policy-named but holds Postgres data
                     ("tidyfix-unknown", "echo x > a"),                                       # named, non-empty, matches nothing
                     (ANON, "echo x > a"),                                                    # anonymous-looking, unknown contents
                     ("tidyfix-pg-attached", "echo 17 > PG_VERSION")]:
            vol(n, s); made_vols.append(n)
        os.makedirs(os.path.join(T, "ctrbase")); build("tidyfix/ctrbase:1", os.path.join(T, "ctrbase"), "ctr")
        sh("docker", "create", "--name", "tidyfix-db-1", "-v", "tidyfix-pg-attached:/v", "tidyfix/ctrbase:1", "true"); made_ctrs.append("tidyfix-db-1")

        print("\n== (1) classifier verdicts vs seeded truth")
        rows = tidy.classify(scope=SCOPE, cache_policy=POLICY, roots=[work])
        got = {(r.kind, r.name): r for r in rows}
        want = [("image", "tidyfix/pushed:1", {"rebuildable"}, "clean + pushed commit"),
                ("image", "tidyfix/unpushed:1", {"KEEP-unclassified"}, "commit never pushed -> MUST keep"),
                ("image", "tidyfix/dirty:1", {"KEEP-unclassified"}, "dirty tree -> MUST keep"),
                ("image", "tidyfix/tmpnogit:1", {"KEEP-unclassified"}, "temp-dir build, no git -> MUST keep"),
                ("image", "tidyfix/gone:1", {"KEEP-unclassified"}, "context deleted -> MUST keep"),
                ("image", PW, {"re-pullable", "re-pullable-moved"}, "pulled image, registry resolves it"),
                ("volume", "tidyfix-pg-unref", {"KEEP-data"}, "unreferenced Postgres volume -> MUST keep"),
                ("volume", "tidyfix-empty", {"regenerable"}, "empty"),
                ("volume", "tidyfix-cache-ok", {"regenerable"}, "policy cache"),
                ("volume", "tidyfix-cache-pg", {"KEEP-data"}, "policy name must NOT override Postgres marker"),
                ("volume", "tidyfix-unknown", {"KEEP-unclassified"}, "unknown contents -> MUST keep"),
                ("volume", ANON, {"KEEP-unclassified"}, "anonymous unknown -> MUST keep"),
                ("volume", "tidyfix-pg-attached", {"KEEP-data"}, "attached Postgres volume"),
                ("stopped-container", "tidyfix-db-1", {"KEEP-data"}, "stopped container holding Postgres volume")]
        for kind, name, ok_set, why in want:
            r = got.get((kind, name))
            check(f"{kind:17} {name[:24]:24} -> {r.cls if r else 'MISSING':18} want {'/'.join(sorted(ok_set))}  ({why})",
                  bool(r) and r.cls in ok_set, (r.evidence[:70] if r else ""))

        print("\n== (2) registry digest check")
        pb = got[("image", PW)]
        check("pulled playwright image resolved by digest", "digest matches" in pb.evidence or "tag now points" in pb.evidence, pb.evidence[:80])
        loc = tidy.registry_check("docker.io/library/tidyfix-localonly", "1", "sha256:0")
        real_no = loc[0] == "error" and any(w in loc[1] for w in ("does not exist", "not found", "denied", "unauthorized"))
        check("CONTROL local-only name is NOT proven re-pullable (registry said it doesn't exist)", real_no,
              f"{loc[0]}: {loc[1][:70]}" + ("  <- rate-limited, control cannot be evaluated; rerun later" if "429" in loc[1] else ""))
        class Boom(Exception): pass
        def boom(*a, **k): raise Boom("network down")
        err = tidy.registry_check("mcr.microsoft.com/playwright", "v1.64.1-noble", "sha256:0", runner=boom)
        check("CONTROL network failure => error (not a verdict)", err[0] == "error", err[1])
        down = tidy.classify(scope=r"^mcr\.microsoft\.com/playwright:", registry_fn=lambda *a: ("error", "simulated network down"))
        check("pulled image + registry error => KEEP", [r.cls for r in down] == ["KEEP-unclassified"], down[0].evidence[:60])
        # a pulled image with a different digest must be reported as moved, not as matched
        mv = tidy.registry_check("mcr.microsoft.com/playwright", "v1.64.1-noble", "sha256:" + "0" * 64)
        check("CONTROL wrong local digest => 'moved', not 'match'", mv[0] == "moved", mv[0])

        print("\n== (3) provenance read from inside an image")
        import time
        t0 = time.time()
        pr = tidy.read_provenance(sh("docker", "image", "inspect", "tidyfix/pushed:1", "--format", "{{.Id}}").strip())
        check("provenance inside the image names the exact commit it was built from",
              pr.get("revision") == C1, f"read {str(pr.get('revision'))[:7]} want {C1[:7]} in {time.time()-t0:.1f}s")
        ok_all, seen = True, []
        for n in range(5):                                  # several builds so both blob orderings in `docker save` are exercised
            open(os.path.join(work, "extra"), "w").write(str(n)); g("add", "-A"); g("commit", "-qm", f"p{n}")
            build(f"tidyfix/prov{n}:1", work, f"prov{n}"); head = g("rev-parse", "HEAD").strip()
            got_rev = tidy.read_provenance(sh("docker", "image", "inspect", f"tidyfix/prov{n}:1", "--format", "{{.Id}}").strip()).get("revision")
            ok_all &= got_rev == head; seen.append((got_rev or "None")[:7])
        check("5 more builds: provenance read returns the right commit every time", ok_all, ",".join(seen))
        puller = [i for i in sh("docker", "image", "ls", "--format", "{{.Repository}}:{{.Tag}}", "brined-almanac-puller").split() if i.endswith(":smoke")]
        if puller:
            t0 = time.time(); pid = sh("docker", "image", "inspect", puller[0], "--format", "{{.Id}}").strip()
            pp = tidy.read_provenance(pid)
            check("brined-almanac-puller:smoke revision starts 9aef9ff", (pp.get("revision") or "").startswith("9aef9ff"), f"{str(pp.get('revision'))[:7]} in {time.time()-t0:.1f}s")
        else:
            check("brined-almanac-puller:smoke present for the real-image control", False, "image not found")

    finally:
        print("\n== cleanup")
        for c in made_ctrs: subprocess.run(["docker", "rm", "-f", c], capture_output=True)
        for v in made_vols: subprocess.run(["docker", "volume", "rm", "-f", v], capture_output=True)
        for i in set(made_imgs): subprocess.run(["docker", "rmi", "-f", i], capture_output=True)
        shutil.rmtree(T, ignore_errors=True)
        left = sh("sh", "-c", "docker volume ls -q | grep -E '^(tidyfix|fee1dead)'; docker image ls --format '{{.Repository}}' | grep ^tidyfix; docker ps -a --format '{{.Names}}' | grep ^tidyfix; true").strip()
        print("  leftovers:", left or "none")
    ok = all(results)
    print(f"\n{sum(results)}/{len(results)} controls passed" + ("" if ok else "  <-- FAILURES"))
    sys.exit(0 if ok else 1)

if __name__ == "__main__":
    main()
