"""What a knowledge base folder holds, and the rules it is held to (references/knowledge-base.md).

  <kb>/kb.json                {"title": ..., "industry": ..., "language": ...}
  <kb>/sources/*.txt          the documents as text (new_kb.sh)
  <kb>/topics/<nn>-<slug>.json  one topic per file: {"title", "say": [...], "source_label", "priority" (optional),
                                "lines": [{"text", "source"}]}
  <kb>/screen.json            what the screen found, and the person's decision on each: keep or drop
  <kb>/uploaded.json          the sha256 of each file the person said they uploaded
  <kb>/out/*.txt, manifest.json, UPLOAD.md   written by build, from the files above, never by hand

The facts do not move: every line of a topic is in its source word for word.
"""
import hashlib
import json
import os
import re
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))
OWN = os.path.join(os.path.expanduser("~"), ".claude", "knowbase-it")   # the person's own settings; only ever read
PLAIN = {"\u2018": "'", "\u2019": "'", "\u201c": '"', "\u201d": '"', "\u2013": "-", "\u2014": "-", "\u2026": "...",
         "\u00a0": " "}
DECISIONS = ("keep", "drop")

# ponytail: plain patterns, not a data-loss-prevention product. They miss what they do not name, so the person
# still reads the upload set. Add a pattern here when a real miss turns up.
PATTERNS = (
    ("secret", r"-----BEGIN [A-Z ]*PRIVATE KEY-----|\bAKIA[0-9A-Z]{16}\b|\bgh[pousr]_[A-Za-z0-9]{20,}\b"
               r"|\bsk-[A-Za-z0-9_-]{20,}\b|(?i:\b(?:password|passwd|secret|api[_-]?key|token)\s*[:=]\s*\S{6,})"),
    ("email", r"[\w.+-]+@[\w-]+(?:\.[\w-]+)+"),
    ("url", r"https?://[^\s)>\]\"']+"),
    ("host", r"\b(?:[a-z0-9-]+\.)+(?:com|net|org|io|dev|cloud|internal|local|corp|legal|app|ai)\b"),
    ("repo", r"\b[A-Za-z][\w.-]{2,}/[\w.]*[-_][\w.-]*\b"),
    ("internal", r"(?i:\b(?:internal only|internal use|confidential|do not distribute|not for distribution|proprietary)\b)"),
    # two or more capitalized words, or one run-together name ("NorthwindCorp"): a person, a company, a product
    ("name", r"\b[A-Z][a-z]+(?: [A-Z][a-z]+)+\b|\b[A-Z][a-z0-9]+(?:[A-Z][a-z0-9]+)+\b"),
)


def plain(s):
    return "".join(PLAIN.get(c, c) for c in str(s))


def squash(s):
    return " ".join(plain(s).split())


def sha(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def read_json(path, default=None):
    if not os.path.isfile(path):
        return default
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def write_json(path, data):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, ensure_ascii=False, sort_keys=True)
        f.write("\n")
    os.replace(tmp, path)


def limits():
    out = read_json(os.path.join(HERE, "..", "references", "limits.json"), {})
    out.update(read_json(os.path.join(OWN, "limits.json"), {}) or {})
    return out


def allowed():
    p = os.path.join(OWN, "allow.txt")
    if not os.path.isfile(p):
        return set()
    with open(p, encoding="utf-8") as f:
        return {squash(line) for line in f if line.strip() and not line.startswith("#")}


def load(root):
    """(kb, sources, topics, broken): topics are (stem, dict) in file order; broken names files that are cut off."""
    kb = {}
    broken = []
    try:
        kb = read_json(os.path.join(root, "kb.json"), {}) or {}
    except ValueError:
        broken.append("kb.json")
    sources = {}
    sdir = os.path.join(root, "sources")
    for name in sorted(os.listdir(sdir)) if os.path.isdir(sdir) else []:
        if name.endswith(".txt"):
            with open(os.path.join(sdir, name), encoding="utf-8", errors="replace") as f:
                sources["sources/" + name] = squash(f.read())
    topics = []
    tdir = os.path.join(root, "topics")
    for name in sorted(os.listdir(tdir)) if os.path.isdir(tdir) else []:
        if not name.endswith(".json"):
            continue
        try:
            t = read_json(os.path.join(tdir, name))
            if not isinstance(t, dict):
                raise ValueError
            topics.append((name[:-5], t))
        except ValueError:
            broken.append("topics/" + name)
    return kb, sources, topics, broken


def fields(topic):
    """Every piece of a topic that ends up in the upload file: (where, text)."""
    out = [("title", topic.get("title", ""))]
    out += [(f"say {i}", s) for i, s in enumerate(topic.get("say") or [])]
    out += [("source_label", topic.get("source_label", ""))]
    out += [(f"line {i}", (ln or {}).get("text", "")) for i, ln in enumerate(topic.get("lines") or [])]
    return [(w, squash(t)) for w, t in out if t]


def find(text):
    """[(kind, match)] in one text. An earlier pattern claims its span, so a host inside an email is not found twice."""
    out = []
    for kind, pat in PATTERNS:
        def take(m):
            out.append((kind, m.group(0)))
            return " " * len(m.group(0))
        text = re.sub(pat, take, text)
    return out


def findings(topics):
    out = []
    for stem, t in topics:
        for where, text in fields(t):
            out += [{"kind": k, "match": m, "topic": stem, "where": where} for k, m in find(text)]
    return out


def key(f):
    return f"{f['kind']}|{f['match']}"


def screen(root, keep=(), drop=()):
    """Find again, carry the decisions over, record new ones, and return (decisions, undecided keys with counts)."""
    _, _, topics, _ = load(root)
    path = os.path.join(root, "screen.json")
    old = read_json(path, {}) or {}
    decisions = dict(old.get("decisions") or {})
    found = findings(topics)
    keys = {key(f) for f in found}
    for k in keep:
        if k not in keys:
            raise SystemExit(f"knowbase-it: '{k}' is not something the screen found. Nothing was changed.")
        if k.startswith("secret|"):
            raise SystemExit(f"knowbase-it: '{k}' looks like a secret and can only be dropped. Nothing was changed.")
    for k in drop:
        if k not in keys:
            raise SystemExit(f"knowbase-it: '{k}' is not something the screen found. Nothing was changed.")
    decisions.update({k: "keep" for k in keep})
    decisions.update({k: "drop" for k in drop})
    ok = allowed()
    for f in found:
        if key(f) not in decisions and f["kind"] != "secret" and squash(f["match"]) in ok:
            decisions[key(f)] = "keep"
    write_json(path, {"decisions": decisions, "findings": found})
    counts = {}
    for f in found:
        if key(f) not in decisions:
            counts[key(f)] = counts.get(key(f), 0) + 1
    return decisions, counts


def dropped(text, decisions):
    return any(decisions.get(f"{k}|{m}") == "drop" for k, m in find(squash(text)))


def kept(topic, decisions):
    """(lines, say, source_label) as they go into the upload file, after the person's drops."""
    lines = [squash(ln["text"]) for ln in topic.get("lines") or [] if not dropped(ln.get("text", ""), decisions)]
    body = " ".join(lines).casefold()
    say = [squash(s) for s in topic.get("say") or [] if not dropped(s, decisions) and squash(s).casefold() in body]
    label = topic.get("source_label", "")
    return lines, say, "" if dropped(label, decisions) else squash(label)


def render(topic, decisions):
    lines, say, label = kept(topic, decisions)
    if not lines:
        return ""
    parts = [squash(topic["title"]), ""]
    if say:
        parts += ["Terms people say: " + ", ".join(say), ""]
    parts += lines
    if label:
        parts += ["", "Source: " + label]
    return "\n".join(parts) + "\n"


def problems(root):
    root = os.path.realpath(root)
    if not os.path.isdir(root):
        return [f"{root} is not a knowledge base folder"]
    kb, sources, topics, broken = load(root)
    out = [f"{b} is cut off or is not valid JSON: write it again" for b in broken]
    if not kb.get("title"):
        out.append("kb.json does not say 'title'")
    if not sources:
        out.append("sources/ holds no document")
    if not topics:
        out.append("topics/ holds no topic")
    lim = limits()
    sc = read_json(os.path.join(root, "screen.json"), {}) or {}
    decisions = sc.get("decisions") or {}
    for stem, t in topics:
        if not t.get("title"):
            out.append(f"{stem}: no title")
        lines = t.get("lines") or []
        if not lines:
            out.append(f"{stem}: no lines")
        body = ""
        for i, ln in enumerate(lines):
            text, src = squash((ln or {}).get("text", "")), (ln or {}).get("source", "")
            body += " " + text
            if not text:
                out.append(f"{stem}: line {i} is empty")
            elif src not in sources:
                out.append(f"{stem}: line {i} names '{src}', which is not a file under sources/")
            elif text not in sources[src]:
                out.append(f"{stem}: line {i} is not in {src} word for word: \"{text[:70]}\"")
        for s in t.get("say") or []:
            if squash(s).casefold() not in body.casefold():
                out.append(f"{stem}: the term '{s}' is in none of the topic's lines: a term is something the source says")
        if t.get("title") and dropped(t["title"], decisions):
            out.append(f"{stem}: its title holds something you chose to drop: give it another title")
        size = len(render(t, decisions).encode("utf-8")) if t.get("title") and lines else 0
        if size > int(lim.get("max_bytes", 5_000_000)):
            out.append(f"{stem}: {size} bytes is over the limit of {lim['max_bytes']}: split the topic")
        pr = t.get("priority")
        if pr is not None and (isinstance(pr, bool) or not isinstance(pr, int) or pr < 1):
            out.append(f"{stem}: priority is '{pr}', not a whole number from 1 up (1 is uploaded first)")
    found = findings(topics)
    undecided = sorted({key(f) for f in found if key(f) not in decisions})
    if undecided:
        out.append(f"{len(undecided)} things the screen found have no decision yet (run: kb.py screen): "
                   + "; ".join(undecided[:8]) + (" ..." if len(undecided) > 8 else ""))
    for k, v in sorted(decisions.items()):
        if v not in DECISIONS:
            out.append(f"screen.json: '{k}' is '{v}', not keep or drop")
        elif v == "keep" and k.startswith("secret|"):
            out.append(f"screen.json: '{k}' looks like a secret and is kept: a secret is only ever dropped")
    return out


def score(topic, decisions):
    # ponytail: a naive measure of "how much is in it" (words, terms, figures). Replace it when the Knowledge
    # Tree shows which files actually earn their credits.
    lines, say, _ = kept(topic, decisions)
    text = " ".join(lines)
    return len(text.split()) + 15 * len(say) + 10 * len(re.findall(r"\d[\d,.]*", text))


def build(root):
    """Write out/, manifest.json and UPLOAD.md from the topic files. Nothing is left from an earlier run."""
    root = os.path.realpath(root)
    kb, _, topics, _ = load(root)
    lim = limits()
    decisions = (read_json(os.path.join(root, "screen.json"), {}) or {}).get("decisions") or {}
    uploaded = read_json(os.path.join(root, "uploaded.json"), {}) or {}
    slug = re.sub(r"^\d{4}-\d{2}-\d{2}-", "", os.path.basename(root))
    ext = str(lim.get("extension", "txt")).lstrip(".")
    out = os.path.join(root, "out")
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(out)
    files, empty = [], []
    for stem, t in topics:
        text = render(t, decisions)
        if not text:
            empty.append(stem)
            continue
        name = f"{slug}-{stem}.{ext}"
        with open(os.path.join(out, name), "w", encoding="utf-8") as f:
            f.write(text)
        h = hashlib.sha256(text.encode("utf-8")).hexdigest()
        status = "new" if name not in uploaded else ("uploaded, unchanged" if uploaded[name] == h else "changed since upload")
        files.append({"file": name, "title": squash(t["title"]), "bytes": len(text.encode("utf-8")), "sha256": h,
                      "score": score(t, decisions), "status": status, "priority": t.get("priority")})
    # a priority someone set comes first, lowest number first; the rest follow by how much they hold
    files.sort(key=lambda x: (x["priority"] is None, x["priority"] or 0, -x["score"], x["file"]))
    top = int(lim.get("recommend", 5))
    for i, f in enumerate(files):
        f["rank"] = i + 1
        f["recommended"] = i < top
    write_json(os.path.join(root, "manifest.json"), {"title": kb.get("title", ""), "files": files, "left_out": empty})
    now = [f for f in files if f["recommended"] and f["status"] != "uploaded, unchanged"]
    later = [f for f in files if not f["recommended"] and f["status"] != "uploaded, unchanged"]
    done = [f for f in files if f["status"] == "uploaded, unchanged"]
    row = lambda f: f"| {f['rank']} | `{f['file']}` | {f['title']} | {f['bytes']} | {f['status']} |"
    head = ["| Rank | File | Topic | Bytes | Status |", "|---|---|---|---|---|"]
    md = [f"# Upload sheet: {kb.get('title', '')}", "",
          "Files are in `out/`. Add them in the Even app's Knowledge Base; this skill never uploads anything.", "",
          f"- **Industry to pick when you set up the tree:** {kb.get('industry') or 'not set: ask'}",
          f"- **Language:** {kb.get('language') or 'not set: ask'}",
          "- **Credits:** every upload spends the 30-day beta allowance that Conversate Pro Mode shares. Start with"
          " the first list; add from the second when credits allow.",
          f"- **File type and size:** {ext}, at most {lim.get('max_bytes')} bytes. {lim.get('note', '')}", "",
          f"## Upload now ({len(now)})", ""] + (head + [row(f) for f in now] if now else ["Nothing new or changed."])
    md += ["", f"## Later, if credits allow ({len(later)})", ""] + (head + [row(f) for f in later] if later else ["None."])
    md += ["", f"## Already uploaded and unchanged ({len(done)})", ""] + (head + [row(f) for f in done] if done else ["None."])
    if empty:
        md += ["", "## Left out", "", "Every line was dropped at the screen: " + ", ".join(empty) + "."]
    with open(os.path.join(root, "UPLOAD.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(md) + "\n")
    return files, empty


def mark_uploaded(root, names):
    root = os.path.realpath(root)
    path = os.path.join(root, "uploaded.json")
    uploaded = read_json(path, {}) or {}
    for n in names:
        p = os.path.join(root, "out", os.path.basename(n))
        if not os.path.isfile(p):
            raise SystemExit(f"knowbase-it: {n} is not a file in out/. Nothing was recorded.")
    for n in names:
        uploaded[os.path.basename(n)] = sha(os.path.join(root, "out", os.path.basename(n)))
    write_json(path, uploaded)
    return uploaded
