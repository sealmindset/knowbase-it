# /knowbase-it

A Claude Code skill that turns your documents into a small knowledge base for Even G2 glasses.

Give `/knowbase-it` a Confluence page, a web page, a PDF or a folder of notes. It reads all of it, cuts it into
short topic files, checks with you what may be private, and builds a ranked set of plain-text files to add to
the Knowledge Base in the Even app (beta, app 2.4.0 and later), where Conversate's Pro Mode draws on them for
live cues.

The files are your documents, cut small. Every line in an upload file is in its source word for word, held
there by a check that fails the build. Nothing is reworded.

## Install

macOS or Linux, from a clone or without one:

```bash
bash install.sh
curl -fsSL https://raw.githubusercontent.com/sealmindset/knowbase-it/main/install.sh | bash
```

Windows (PowerShell):

```powershell
.\install.ps1
irm https://raw.githubusercontent.com/sealmindset/knowbase-it/main/install.ps1 | iex
```

It installs `~/.claude/commands/knowbase-it.md` and the support files in `~/.claude/knowbase-it-support/`. To
update, type `/knowbase-it update` in Claude Code (it checks, shows what is new, then runs this installer), or
run the installer again. It never touches your own settings in `~/.claude/knowbase-it/` or your knowledge bases
in `~/knowbases/`, and it refuses to replace an installed file you changed unless you pass `--overwrite`.

Needs Python 3 and git. Reading Confluence needs the Atlassian connector in Claude Code. PDFs need `pdftotext`;
other formats need `pandoc`.

## Use

| You type | What happens |
|---|---|
| `/knowbase-it <link or document> [...]` | Reads them, cuts topics, screens them with you, and builds the upload set |
| `/knowbase-it <knowledge base folder>` | Goes on with one that was started |
| `/knowbase-it update` | Updates the skill and does nothing else |
| `/knowbase-it help` | Shows this list and does nothing else |

What you get, in `~/knowbases/<date>-<name>/`:

- `out/*.txt`: one file per topic. A title, the terms people say out loud, the lines as your document wrote
  them, and where they came from.
- `UPLOAD.md`: which files to add first, which can wait, and which are already there and unchanged.
- The small files those are built from, so a run that stopped goes on from where it was.

## What it will and will not do

- **It never uploads.** You add the files in the Even app. It can send them to your phone over Tailscale, and
  asks each time.
- **You approve what goes out.** Names, email and web addresses, repository names and anything marked internal
  are listed for you first; you keep or drop each. A secret is always dropped.
- **It keeps the set small.** Every file is built, the first five are recommended. Uploads spend beta credits
  that Conversate Pro Mode shares, and a later run asks only for what is new or changed.
- **The screen is a set of patterns.** It misses what it does not name. Read the files before you add them.

## What is not known

Even does not publish the Knowledge Base's upload limits, how its Knowledge Tree reads a file, or what an upload
costs in credits (looked for 2026-12-06). So:

- The files are plain text under 5 MB, the limits Even gives for Prep Notes. Put the real ones in
  `~/.claude/knowbase-it/limits.json` when the app shows them: `{"extension": "txt", "max_bytes": 5000000, "recommend": 5}`.
- The layout of a file is a best guess at what makes Pro Mode cue well. The first upload is the test.

## Tests

```bash
for t in tests/test-*.sh; do bash "$t"; done
```

`test-install.sh` runs both installers into a throwaway home: the one-line install, the update check, and that
your own settings are left byte-identical. `test-knowbase-it-build.sh` holds a knowledge base to its rules: word
for word, the screen, one file per topic, and nothing left from an earlier run.

This is not an Even Realities product and is not endorsed by them.
