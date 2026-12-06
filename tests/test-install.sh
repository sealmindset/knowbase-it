#!/usr/bin/env bash
# install.sh and install.ps1 (under pwsh, when it is there) install into a throwaway HOME: the files land, the
# own notes in ~/.claude/knowbase-it/ stay byte-identical, and a changed installed file is refused unless --overwrite.
set -uo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
fail=0
ok() { echo "ok   $1"; }; bad() { echo "FAIL $1"; fail=1; }
sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT

shells=(sh); command -v pwsh >/dev/null 2>&1 && shells+=(ps)
for kind in "${shells[@]}"; do
  H="$t/$kind/home"; C="$H/.claude"; mkdir -p "$C/knowbase-it"
  printf '{"recommend": 3}\n' > "$C/knowbase-it/limits.json"
  before="$(sha "$C/knowbase-it/limits.json")"
  inst() {
    if [ "$kind" = sh ]; then HOME="$H" bash "$root/install.sh" "$@" 2>&1
    else HOME="$H" USERPROFILE="$H" pwsh -NoProfile -File "$root/install.ps1" "$@" 2>&1; fi
  }
  profile_same() { [ "$(sha "$C/knowbase-it/limits.json")" = "$before" ] && [ "$(ls -A "$C/knowbase-it")" = "limits.json" ]; }

  # --check (what `/knowbase-it update` runs first): it changes nothing; 0 = current, 2 = an update is there
  out="$(inst --check)"; rc=$?
  [ $rc -eq 2 ] && printf '%s' "$out" | grep -q "installed none, latest $(cat "$root/VERSION")" && [ ! -e "$C/commands" ] && [ ! -e "$C/knowbase-it-support" ] \
    && ok "$kind: --check before any install says an update is there (exit 2) and installs nothing" || bad "$kind: --check, nothing installed (exit $rc: $out)"

  # an argument the installer does not know (a typo, or a flag from a newer version) is refused, never ignored
  out="$(inst --chek)"; rc=$?
  [ $rc -eq 1 ] && printf '%s' "$out" | grep -q "unknown argument '--chek'" && [ ! -e "$C/commands" ] && [ ! -e "$C/knowbase-it-support" ] \
    && ok "$kind: an unknown argument is refused, named, and nothing is installed" || bad "$kind: unknown argument (exit $rc: $out)"

  out="$(inst)"; rc=$?
  [ $rc -eq 0 ] && [ -f "$C/commands/knowbase-it.md" ] && [ -f "$C/knowbase-it-support/scripts/kb.py" ] \
    && [ -f "$C/knowbase-it-support/references/knowledge-base.md" ] && [ -f "$C/knowbase-it-support/INSTALLED" ] \
    && ok "$kind: a fresh install lands the command and the support folder" || bad "$kind: fresh install (exit $rc: $out)"
  [ "$(printf '%s\n' "$out" | grep -c .)" -eq 1 ] && printf '%s' "$out" | grep -q "^Installed /knowbase-it $(cat "$root/VERSION")" \
    && ok "$kind: it prints one plain line" || bad "$kind: output was: $out"
  cmp -s "$root/commands/knowbase-it.md" "$C/commands/knowbase-it.md" && ok "$kind: the command is the repo's" || bad "$kind: command differs"
  [ -x "$C/knowbase-it-support/scripts/new_kb.sh" ] || [ "$kind" = ps ] && ok "$kind: scripts stay executable" || bad "$kind: new_kb.sh lost its mode"
  profile_same && ok "$kind: the person's settings is byte-identical after an install" || bad "$kind: the person's settings changed"

  out="$(inst)"; [ $? -eq 0 ] && ok "$kind: a second install over an unchanged copy just works" || bad "$kind: reinstall ($out)"
  out="$(inst --check)"; rc=$?
  [ $rc -eq 0 ] && printf '%s' "$out" | grep -q "is up to date" && ok "$kind: --check on a current install says so (exit 0)" || bad "$kind: --check, current (exit $rc: $out)"
  # an older install: the check gives both versions and what is new since the installed one, and no older entry
  rec="$(sha "$C/knowbase-it-support/INSTALLED")"; echo "0.0.1" > "$C/knowbase-it-support/VERSION"
  out="$(inst --check)"; rc=$?
  [ $rc -eq 2 ] && printf '%s' "$out" | grep -q "installed 0.0.1, latest $(cat "$root/VERSION")" && printf '%s' "$out" | grep -q "knowbase-it-support/VERSION" \
    && ok "$kind: --check on an older install gives both versions and the files that differ (exit 2)" || bad "$kind: --check, older (exit $rc: $out)"
  printf '%s' "$out" | grep -q "^## 0.1.0" && ! printf '%s' "$out" | grep -q "^## 0.0.1" \
    && ok "$kind: and it shows the changelog entries newer than the installed version, no older one" || bad "$kind: --check, what is new: $out"
  [ "$(cat "$C/knowbase-it-support/VERSION")" = "0.0.1" ] && [ "$(sha "$C/knowbase-it-support/INSTALLED")" = "$rec" ] \
    && ok "$kind: --check changed nothing" || bad "$kind: --check changed an installed file"
  cp "$root/VERSION" "$C/knowbase-it-support/VERSION"
  # a real run of a script: Python writes its cache beside the scripts; the Finder may drop a .DS_Store
  ( cd "$t" && HOME="$H" python3 "$C/knowbase-it-support/scripts/kb.py" "$t/no-such-kb" >/dev/null 2>&1 )  # without -I here, so Python writes its cache
  [ -n "$(find "$C/knowbase-it-support" -name '*.pyc')" ] && ok "$kind: (control) running a script wrote Python's cache" || bad "$kind: no .pyc was written, so the next check proves nothing"
  touch "$C/knowbase-it-support/references/.DS_Store"
  out="$(inst)"; [ $? -eq 0 ] && ok "$kind: an update after a real run is not refused over Python's cache or a .DS_Store" || bad "$kind: update after a run ($out)"
  mkdir -p "$t/elsewhere"; ln -s "$t/elsewhere" "$C/knowbase-it-support/linked"
  out="$(inst)"; [ $? -ne 0 ] && printf '%s' "$out" | grep -q "linked (a link)" && [ -L "$C/knowbase-it-support/linked" ] \
    && ok "$kind: a folder link inside the support folder is refused, named and left alone" || bad "$kind: folder link ($out)"
  rm "$C/knowbase-it-support/linked"

  echo "# my note" >> "$C/knowbase-it-support/references/knowledge-base.md"; changed="$(sha "$C/knowbase-it-support/references/knowledge-base.md")"
  out="$(inst)"; rc=$?
  [ $rc -ne 0 ] && printf '%s' "$out" | grep -q "references.knowledge-base.md" && [ "$(sha "$C/knowbase-it-support/references/knowledge-base.md")" = "$changed" ] \
    && ok "$kind: a changed installed file is refused, named and left alone" || bad "$kind: changed file (exit $rc: $out)"
  echo x > "$C/knowbase-it-support/scripts/mine.py"
  out="$(inst)"; [ $? -ne 0 ] && printf '%s' "$out" | grep -q "mine.py" && [ -f "$C/knowbase-it-support/scripts/mine.py" ] \
    && ok "$kind: a file someone added to the support folder is refused, named and left alone" || bad "$kind: added file ($out)"
  out="$(inst --overwrite)"; rc=$?
  [ $rc -eq 0 ] && cmp -s "$root/support/references/knowledge-base.md" "$C/knowbase-it-support/references/knowledge-base.md" && [ ! -e "$C/knowbase-it-support/scripts/mine.py" ] \
    && ok "$kind: --overwrite replaces them" || bad "$kind: --overwrite (exit $rc: $out)"
  profile_same && ok "$kind: the person's settings is byte-identical after a refusal and an overwrite" || bad "$kind: the person's settings changed"

  profile_same && ok "$kind: the person's settings is byte-identical at the end" || bad "$kind: the person's settings changed"
done
# the check could not be made (no download): exit 1, never "up to date". install.sh on its own, with a git that fails.
mkdir -p "$t/alone" "$t/nogit" "$t/alone-home"; cp "$root/install.sh" "$t/alone/install.sh"
printf '#!/bin/sh\nexit 1\n' > "$t/nogit/git"; chmod +x "$t/nogit/git"
out="$(HOME="$t/alone-home" PATH="$t/nogit:$PATH" bash "$t/alone/install.sh" --check 2>&1)"; rc=$?
[ $rc -eq 1 ] && printf '%s' "$out" | grep -q "could not download" && ! printf '%s' "$out" | grep -q "up to date" \
  && ok "sh: --check that cannot download exits 1 and does not say up to date" || bad "sh: --check, no download (exit $rc: $out)"
cmd="$root/commands/knowbase-it.md"
grep -q 'name="update"' "$cmd" && grep -q 'install.sh | bash -s -- --check' "$cmd" && grep -q 'install.ps1' "$cmd" \
  && ok "the command catches 'update' and runs the installer's check" || bad "the command has no update step"
grep -q 'Never pass `--overwrite`' "$cmd" && ok "the update step never overwrites a changed file by itself" || bad "the update step does not rule out --overwrite"
[ "${#shells[@]}" -eq 1 ] && echo "note pwsh is not installed: install.ps1 was not run"
exit $fail
