#!/usr/bin/env bash
# The rules a knowledge base is held to, run on a throwaway folder: every line is in its source word for word,
# what may be private needs the person's decision, a secret is only ever dropped, the upload set is built from one
# small file per topic with nothing left from an earlier run, and a later run lists only what is new or changed.
set -uo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
S="$root/support/scripts"
fail=0
ok() { echo "ok   $1"; }; bad() { echo "FAIL $1"; fail=1; }
t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
export HOME="$t/home"; mkdir -p "$HOME"
export KNOWBASE_IT_HOME="$t/kbs"
kb() { python3 -I "$S/kb.py" "$@" 2>&1; }

cat > "$t/guide.md" <<'EOF'
# Widget guide

The widget has 12 checks and runs before every release.
Every release is reviewed by a person before it goes live.
Questions go to Pat Example at pat@example.invalid.
The token is password: hunter2hunter2 and must never be shared.
It’s built on the “Northwind” platform.
The dashboard shows cost and activity, not value.
EOF

# --- new_kb.sh -----------------------------------------------------------------------------------------
dir="$(bash "$S/new_kb.sh" 2026-01-02 widget "$t/guide.md")"; rc=$?
[ $rc -eq 0 ] && [ "$dir" = "$t/kbs/2026-01-02-widget" ] && [ -f "$dir/sources/guide.txt" ] && [ -d "$dir/topics" ] \
  && grep -q "sources/guide.txt" "$dir/sources/SOURCES.tsv" \
  && ok "new_kb.sh makes the folder, copies the document in as text and records where it came from" || bad "new_kb.sh (exit $rc: $dir)"
out="$(KNOWBASE_IT_HOME="$t/Dropbox/kbs" bash "$S/new_kb.sh" 2026-01-02 widget "$t/guide.md" 2>&1)"; rc=$?
[ $rc -eq 3 ] && [ ! -e "$t/Dropbox" ] && ok "a folder that syncs to the cloud is refused (exit 3) and nothing is made" || bad "cloud folder (exit $rc: $out)"

topic() { cat > "$dir/topics/$1.json"; }
echo '{"title": "Widget", "industry": "Software", "language": "English"}' > "$dir/kb.json"
topic 01-checks <<'EOF'
{"title": "How the widget is checked", "say": ["12 checks", "release"], "source_label": "Widget guide",
 "lines": [{"text": "The widget has 12 checks and runs before every release.", "source": "sources/guide.txt"},
           {"text": "Every release is reviewed by a person before it goes live.", "source": "sources/guide.txt"}]}
EOF
topic 02-contact <<'EOF'
{"title": "Who to ask", "say": [], "source_label": "Widget guide",
 "lines": [{"text": "Questions go to Pat Example at pat@example.invalid.", "source": "sources/guide.txt"},
           {"text": "It's built on the \"Northwind\" platform.", "source": "sources/guide.txt"}]}
EOF
topic 03-dashboard <<'EOF'
{"title": "The dashboard", "say": ["cost and activity"],
 "lines": [{"text": "The dashboard shows cost and activity, not value.", "source": "sources/guide.txt"}]}
EOF

# --- the screen: nothing private goes in without a decision ---------------------------------------------
out="$(kb check "$dir")"; rc=$?
[ $rc -eq 1 ] && printf '%s' "$out" | grep -q "have no decision yet" && [ ! -e "$dir/out" ] \
  && ok "check fails while something the screen found has no decision" || bad "check before the screen (exit $rc: $out)"
out="$(kb build "$dir")"; rc=$?
[ $rc -eq 1 ] && [ ! -e "$dir/out" ] && ok "build writes nothing while the check fails" || bad "build before the screen (exit $rc: $out)"
out="$(kb screen "$dir")"
printf '%s' "$out" | grep -q "UNDECIDED email|pat@example.invalid" && printf '%s' "$out" | grep -q "UNDECIDED name|Pat Example" \
  && ok "the screen lists the email and the name, each waiting for a decision" || bad "screen list: $out"
! printf '%s' "$out" | grep -q "host|example.invalid" && ok "a host inside an email is not listed a second time" || bad "host found twice: $out"
out="$(kb screen "$dir" --keep "email|nobody@example.invalid")"; rc=$?
[ $rc -ne 0 ] && printf '%s' "$out" | grep -q "is not something the screen found" && ok "a decision on something the screen did not find is refused" || bad "unknown key (exit $rc: $out)"
out="$(kb screen "$dir" --kep "email|pat@example.invalid")"; rc=$?
[ $rc -ne 0 ] && printf '%s' "$out" | grep -q "unknown argument '--kep'" && ok "an unknown option is refused, never ignored" || bad "unknown option (exit $rc: $out)"
out="$(kb frobnicate "$dir")"; [ $? -ne 0 ] && ok "an unknown command is refused" || bad "unknown command: $out"
kb screen "$dir" --drop "email|pat@example.invalid" --keep "name|Pat Example" >/dev/null
out="$(kb check "$dir")"; rc=$?
[ $rc -eq 0 ] && ok "with every finding decided, the check passes" || bad "check after decisions (exit $rc: $out)"

# --- the build: from the topic files, word for word ------------------------------------------------------
out="$(kb build "$dir")"; rc=$?
[ $rc -eq 0 ] && [ -f "$dir/out/widget-01-checks.txt" ] && [ -f "$dir/out/widget-02-contact.txt" ] && [ -f "$dir/UPLOAD.md" ] && [ -f "$dir/manifest.json" ] \
  && ok "build writes one upload file per topic, the manifest and the upload sheet" || bad "build (exit $rc: $out)"
grep -qx "The widget has 12 checks and runs before every release." "$dir/out/widget-01-checks.txt" \
  && grep -qx "Terms people say: 12 checks, release" "$dir/out/widget-01-checks.txt" && grep -qx "Source: Widget guide" "$dir/out/widget-01-checks.txt" \
  && ok "an upload file holds the title, the terms, the lines as written and the source" || bad "file content: $(cat "$dir/out/widget-01-checks.txt")"
! grep -q "pat@example.invalid" "$dir/out/widget-02-contact.txt" && grep -q 'built on the "Northwind" platform' "$dir/out/widget-02-contact.txt" \
  && ok "a dropped line is not in the upload file, and curly quotes come out plain" || bad "drop or plain quotes: $(cat "$dir/out/widget-02-contact.txt")"
LC_ALL=C grep -q '[^ -~]' "$dir"/out/*.txt && bad "an upload file holds a character that is not plain" || ok "every upload file is plain characters only"

# --- the facts do not move --------------------------------------------------------------------------------
cp "$dir/topics/03-dashboard.json" "$t/keep.json"
topic 03-dashboard <<'EOF'
{"title": "The dashboard", "say": [], "lines": [{"text": "The dashboard shows value.", "source": "sources/guide.txt"}]}
EOF
before="$(cat "$dir/out/widget-03-dashboard.txt")"
out="$(kb build "$dir")"; rc=$?
[ $rc -eq 1 ] && printf '%s' "$out" | grep -q "03-dashboard: line 0 is not in sources/guide.txt word for word" && [ "$(cat "$dir/out/widget-03-dashboard.txt")" = "$before" ] \
  && ok "a line that is not in its source word for word fails, is named, and the last build is left as it was" || bad "reworded line (exit $rc: $out)"
topic 03-dashboard <<'EOF'
{"title": "The dashboard", "say": ["return on investment"], "lines": [{"text": "The dashboard shows cost and activity, not value.", "source": "sources/guide.txt"}]}
EOF
out="$(kb check "$dir")"; [ $? -eq 1 ] && printf '%s' "$out" | grep -q "the term 'return on investment' is in none of the topic's lines" \
  && ok "a term the source does not say fails" || bad "invented term: $out"
topic 03-dashboard <<'EOF'
{"title": "The dashboard", "say": [], "lines": [{"text": "The dashboard shows cost and activity, not value.", "source": "sources/missing.txt"}]}
EOF
out="$(kb check "$dir")"; [ $? -eq 1 ] && printf '%s' "$out" | grep -q "names 'sources/missing.txt', which is not a file under sources/" \
  && ok "a line that names a source that is not there fails" || bad "missing source: $out"
printf '{"title": "The dashboard", "lines": [{"text": "The dash' > "$dir/topics/03-dashboard.json"
out="$(kb check "$dir")"; [ $? -eq 1 ] && printf '%s' "$out" | grep -q "topics/03-dashboard.json is cut off" \
  && ok "a topic file that was cut off is named" || bad "cut-off file: $out"
cp "$t/keep.json" "$dir/topics/03-dashboard.json"

# --- a secret is only ever dropped -------------------------------------------------------------------------
topic 04-secret <<'EOF'
{"title": "Access", "say": [], "lines": [{"text": "The token is password: hunter2hunter2 and must never be shared.", "source": "sources/guide.txt"}]}
EOF
out="$(kb screen "$dir")"; printf '%s' "$out" | grep -q "UNDECIDED secret|password: hunter2hunter2" && ok "the screen finds what looks like a secret" || bad "secret not found: $out"
out="$(kb screen "$dir" --keep "secret|password: hunter2hunter2")"; rc=$?
[ $rc -ne 0 ] && printf '%s' "$out" | grep -q "can only be dropped" && ok "keeping a secret is refused" || bad "secret kept (exit $rc: $out)"
python3 -I - "$dir/screen.json" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1])); d["decisions"]["secret|password: hunter2hunter2"] = "keep"; json.dump(d, open(sys.argv[1], "w"))
EOF
out="$(kb check "$dir")"; [ $? -eq 1 ] && printf '%s' "$out" | grep -q "looks like a secret and is kept" \
  && ok "a secret marked keep by hand still fails the check" || bad "hand-kept secret: $out"
kb screen "$dir" --drop "secret|password: hunter2hunter2" >/dev/null
out="$(kb build "$dir")"; rc=$?
[ $rc -eq 0 ] && [ ! -e "$dir/out/widget-04-secret.txt" ] && grep -q "04-secret" "$dir/UPLOAD.md" && ! grep -rq "hunter2" "$dir/out" \
  && ok "a topic whose every line was dropped is left out, named on the sheet, and the secret is in no upload file" || bad "secret topic (exit $rc: $out)"
rm "$dir/topics/04-secret.json"

# --- ranked, short, and nothing left from an earlier run ----------------------------------------------------
mkdir -p "$HOME/.claude/knowbase-it"; echo '{"recommend": 2}' > "$HOME/.claude/knowbase-it/limits.json"
kb build "$dir" >/dev/null
python3 -I - "$dir/manifest.json" <<'EOF' && ok "files are ranked by how much they hold, and only the person's number of them is recommended" || bad "ranking: $(cat "$dir/manifest.json")"
import json, sys
f = json.load(open(sys.argv[1]))["files"]
assert [x["rank"] for x in f] == [1, 2, 3] and [x["recommended"] for x in f] == [True, True, False], f
assert f[0]["file"] == "widget-01-checks.txt" and f[0]["score"] >= f[1]["score"] >= f[2]["score"], f
EOF
mv "$dir/topics/03-dashboard.json" "$t/out-of-the-way.json"
kb build "$dir" >/dev/null
[ ! -e "$dir/out/widget-03-dashboard.txt" ] && ok "a topic that was removed leaves no upload file behind" || bad "a stale upload file was left in out/"
mv "$t/out-of-the-way.json" "$dir/topics/03-dashboard.json"
echo '{"recommend": 2, "max_bytes": 40}' > "$HOME/.claude/knowbase-it/limits.json"
out="$(kb check "$dir")"; [ $? -eq 1 ] && printf '%s' "$out" | grep -q "is over the limit of 40: split the topic" && ok "a file over the size limit fails" || bad "size limit: $out"
echo '{"recommend": 2}' > "$HOME/.claude/knowbase-it/limits.json"

# --- a later run lists only what is new or changed ----------------------------------------------------------
kb build "$dir" >/dev/null
out="$(kb uploaded "$dir" nope.txt)"; [ $? -ne 0 ] && printf '%s' "$out" | grep -q "is not a file in out/" && ok "recording a file that was not built is refused" || bad "uploaded, unknown file: $out"
kb uploaded "$dir" widget-01-checks.txt widget-02-contact.txt >/dev/null
kb build "$dir" >/dev/null
st() { python3 -I -c "import json,sys; print({x['file']: x['status'] for x in json.load(open(sys.argv[1]))['files']}[sys.argv[2]])" "$dir/manifest.json" "$1"; }
[ "$(st widget-01-checks.txt)" = "uploaded, unchanged" ] && [ "$(st widget-03-dashboard.txt)" = "new" ] \
  && ok "after an upload is recorded, the next build marks it unchanged and the rest new" || bad "statuses: $(cat "$dir/manifest.json")"
topic 01-checks <<'EOF'
{"title": "How the widget is checked", "say": ["12 checks"], "source_label": "Widget guide",
 "lines": [{"text": "The widget has 12 checks and runs before every release.", "source": "sources/guide.txt"}]}
EOF
kb build "$dir" >/dev/null
[ "$(st widget-01-checks.txt)" = "changed since upload" ] && [ "$(st widget-02-contact.txt)" = "uploaded, unchanged" ] \
  && ok "a topic changed after its upload is marked changed, and the others are not" || bad "changed status: $(cat "$dir/manifest.json")"
sed -n '/^## Upload now/,/^## Later/p' "$dir/UPLOAD.md" | grep -q "widget-01-checks.txt" \
  && ! sed -n '/^## Upload now/,/^## Later/p' "$dir/UPLOAD.md" | grep -q "widget-02-contact.txt" \
  && ok "the upload sheet asks only for what is new or changed" || bad "upload sheet: $(cat "$dir/UPLOAD.md")"

# --- a priority someone set comes before size, and a run-together name is screened ------------------------------
python3 -I - "$dir/topics/03-dashboard.json" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1])); d["priority"] = 1; json.dump(d, open(sys.argv[1], "w"))
EOF
kb build "$dir" >/dev/null
python3 -I - "$dir/manifest.json" <<'EOF' && ok "a topic with a priority is ranked ahead of larger ones" || bad "priority: $(cat "$dir/manifest.json")"
import json, sys
f = json.load(open(sys.argv[1]))["files"]
assert f[0]["file"] == "widget-03-dashboard.txt" and f[0]["rank"] == 1 and f[0]["score"] < f[1]["score"], f
EOF
python3 -I - "$dir/topics/03-dashboard.json" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1])); d["priority"] = "first"; json.dump(d, open(sys.argv[1], "w"))
EOF
out="$(kb check "$dir")"; [ $? -eq 1 ] && printf '%s' "$out" | grep -q "priority is 'first', not a whole number" && ok "a priority that is not a whole number fails" || bad "bad priority: $out"
cp "$t/keep.json" "$dir/topics/03-dashboard.json"
printf 'The code lives with NorthwindCorp and nowhere else.\n' >> "$dir/sources/guide.txt"
topic 06-org <<'EOF'
{"title": "Where it lives", "say": [], "lines": [{"text": "The code lives with NorthwindCorp and nowhere else.", "source": "sources/guide.txt"}]}
EOF
out="$(kb screen "$dir")"; printf '%s' "$out" | grep -q "UNDECIDED name|NorthwindCorp" && ok "a run-together name is listed by the screen" || bad "run-together name: $out"
rm "$dir/topics/06-org.json"; kb screen "$dir" >/dev/null

# --- the person's own allow list -------------------------------------------------------------------------------
topic 05-team <<'EOF'
{"title": "The platform", "say": [], "lines": [{"text": "It's built on the \"Northwind\" platform.", "source": "sources/guide.txt"},
 {"text": "Questions go to Pat Example at pat@example.invalid.", "source": "sources/guide.txt"}]}
EOF
printf 'Pat Example\npassword: hunter2hunter2\n' > "$HOME/.claude/knowbase-it/allow.txt"
python3 -I - "$dir/screen.json" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1])); d["decisions"].pop("name|Pat Example"); json.dump(d, open(sys.argv[1], "w"))
EOF
out="$(kb screen "$dir")"; printf '%s' "$out" | grep -q "screen: 0 undecided" && ok "a match on the person's own allow list is kept without asking" || bad "allow list: $out"

# --- the command file -------------------------------------------------------------------------------------------
cmd="$root/commands/knowbase-it.md"
grep -q "One topic per file" "$cmd" && grep -q "kb.py build" "$cmd" && grep -q "never typed whole" "$cmd" \
  && ok "the command writes one small file per topic and lets the script put the set together" || bad "the command does not say how the set is batched"
grep -q "never uploads" "$cmd" && grep -q "each time" "$cmd" && ok "the command never uploads and asks before each send" || bad "the command does not rule out sending"
exit $fail
