"""Screen, check and build a knowledge base folder.

  python3 -I kb.py screen <kb> [--keep "kind|match" ...] [--drop "kind|match" ...]
        lists what in the topics may be private (names, emails, hosts, repositories, secrets, "internal" marks)
        and records the person's decision on each. A secret can only be dropped.
  python3 -I kb.py check <kb>
        fails when a line is not in its source word for word, a term is in none of its topic's lines, a file is
        over the size limit, a topic file is cut off, or something the screen found has no decision.
  python3 -I kb.py build <kb>
        checks, then writes out/*.txt, manifest.json and UPLOAD.md from the topic files. Nothing is left from an
        earlier run. Exit 1 and nothing written when the check fails.
  python3 -I kb.py uploaded <kb> <file>...
        records that the person uploaded these files, so the next build lists only what is new or changed.
Each failure prints as "FAIL <reason>"; any failure exits 1. An unknown command or option is refused.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kblib  # noqa: E402


def main(argv):
    if len(argv) < 2 or argv[0] not in ("screen", "check", "build", "uploaded"):
        print("usage: kb.py screen|check|build|uploaded <kb> ...", file=sys.stderr)
        return 1
    cmd, root, rest = argv[0], argv[1], argv[2:]
    if not os.path.isdir(root):
        print(f"FAIL {root} is not a knowledge base folder")
        return 1
    if cmd == "screen":
        keep, drop, into = [], [], None
        for a in rest:
            if a in ("--keep", "--drop"):
                into = keep if a == "--keep" else drop
            elif into is None or a.startswith("--"):
                print(f"knowbase-it: unknown argument '{a}' (known: --keep, --drop). Nothing was changed.", file=sys.stderr)
                return 1
            else:
                into.append(a)
        decisions, undecided = kblib.screen(root, keep, drop)
        for k, n in sorted(undecided.items()):
            print(f"UNDECIDED {k}  ({n} place{'s' if n != 1 else ''})")
        kept = sum(1 for v in decisions.values() if v == "keep")
        print(f"screen: {len(undecided)} undecided, {kept} kept, {len(decisions) - kept} dropped")
        return 0
    if cmd == "uploaded":
        if not rest:
            print("usage: kb.py uploaded <kb> <file>...", file=sys.stderr)
            return 1
        kblib.mark_uploaded(root, rest)
        print(f"uploaded: {len(rest)} recorded")
        return 0
    if rest:
        print(f"knowbase-it: unknown argument '{rest[0]}'. Nothing was changed.", file=sys.stderr)
        return 1
    bad = kblib.problems(root)
    for b in bad:
        print("FAIL " + b)
    if bad:
        return 1
    if cmd == "check":
        print("check: OK")
        return 0
    files, empty = kblib.build(root)
    rec = sum(1 for f in files if f["recommended"])
    print(f"build: {len(files)} files in out/, {rec} recommended first, {len(empty)} left out; see UPLOAD.md")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
