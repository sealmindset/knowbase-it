# A knowledge base for the glasses: what goes in, and how it is cut

Even's Knowledge Base (beta, Even app 2.4.0 and later, for the G2) takes files you upload and past Conversate
sessions, and arranges them into a "Knowledge Tree" of connected topics. Conversate's Pro Mode draws on it for
live cues, and Even AI answers questions from it.

The files are the person's documents, cut small. The facts do not move: every line is in its source word for
word. That is the one rule this file keeps coming back to.

## 1. What is known, and what is not

Read 2026-12-06. Check again before relying on any of it; the feature is in beta.

**Known**
- Knowledge Base and Conversate Pro Mode arrived in beta with app 2.4.0. Pro Mode is switched on from the
  Conversate home page before a conversation starts, and applies only to conversations started afterwards.
- Uploaded files, and Conversate records the person selects, sync to Even's cloud (a Google Cloud server in the
  EU, by Even's account). Even says uploaded context is not used to train its models.
- Knowledge Base and Pro Mode share one beta allowance that resets every 30 days. When it runs out, new uploads
  stop until it resets.
- Prep Notes, a separate feature, take PDF, DOCX or TXT, 5 MB a file, five files a note.
- The Even Hub SDK builds plugins for the glasses. It has no page about feeding the Knowledge Base, and no
  upload interface was found.

**From guidance the first user pasted, not checked against Even's own page**
- Start small: a few high-signal sources beat everything at once. Setup takes up to 10 Conversate records plus
  files, and building the tree takes a few minutes.
- Pick the industry and the language when setting up the tree.
- Removing a source from the Knowledge Base does not delete the original Conversate session. A completed edit in
  the update history cannot be undone.
- Automatic sync can spend credits on sessions that are not worth it.

**Not stated by Even, so never claim it**
- Which file types the Knowledge Base takes, how large, and how many. `references/limits.json` holds the Prep
  Note limits as a safe guess; the person's real ones go in `~/.claude/knowbase-it/limits.json`.
- How the Knowledge Tree reads a file, and so which layout makes Pro Mode cue best. The layout in section 3 is a
  best guess. The first real upload is the test; say so.
- What one upload costs in credits.

If the Even app differs from this, trust the app and say so.

## 2. Reading the sources

Read every source in full. A summary gives the headline; the terms people say in a meeting are in the body.

- **A Confluence link.** Read the page through the Atlassian connector as markdown. Then list the pages it links
  to in the same space, one level deep, and ask the person which to read (one select, all ticked by default).
  Save each page as its own `.md` file, with a first paragraph saying what it is: the page id, its version and
  date, the day it was read, and what the conversion lost (pictures and macros do not survive). Leave navigation
  links out and say so.
- **A web page.** Fetch it, save the text the same way, with the address and the day it was read.
- **A local file.** Pass it to `new_kb.sh` as it is.
- **A `/story-it` folder.** Pass its `sources/*.txt` files. Its facts are already quoted from those sources, so
  they are good candidates for lines; they still go through the check here.
- **A talk's Prep Note.** Pass `prep-note.txt`. Its answers are the person's own words, written for them, so say
  that these lines are theirs and not a document's.

Write a saved page with the file-writing tool, never through a shell heredoc: a safety hook may refuse a command
whose text happens to hold a word it guards against.

## 3. Cutting topics

One topic is one thing a person in a meeting might bring up: a product, a rule, a number, a decision, who owns
what. A page usually holds three to eight.

Each topic is one small JSON file in `topics/`, written the moment it is settled:

```json
{
 "title": "How the widget is checked",
 "say": ["12 checks", "release"],
 "source_label": "Widget guide, version 4, read 2026-01-02",
 "lines": [
  {"text": "The widget has 12 checks and runs before every release.", "source": "sources/guide.txt"}
 ]
}
```

- **`lines`** are copied from the source, never retyped and never reworded. A line is a whole sentence, or a
  table row turned into nothing: if a row does not read as a sentence on its own, leave it out and tell the
  person. Keep a line that states a limit ("it does not read ...") next to the claim it limits.
- **`say`** are the words people say out loud when this topic comes up: a product's name, a number, a term. They
  are what a live cue has to catch. Every one is in the topic's lines; the check fails on one that is not.
- **`title`** is the only text that is yours. Keep it to a plain label. No claim, no number.
- **`source_label`** says where the lines came from, in a few words.
- **`priority`** (optional, a whole number from 1) puts a topic ahead of the rest on the upload sheet, lowest
  first. Give 1 to the topic someone new to the subject needs before any other (what the thing is), then the next
  few in the order a newcomer would need them. Leave it off the rest. It is your judgment: say so, and show the order.
- Leave out: navigation, lists of links, change logs, install commands, anything that only makes sense on the
  page. A knowledge base of noise makes worse cues than a small one.
- Never join two sentences, fix a typo or tidy a number. If the source is wrong, tell the person; the line still
  says what the source says, or it is left out.

The upload file a topic becomes:

```
How the widget is checked

Terms people say: 12 checks, release

The widget has 12 checks and runs before every release.

Source: Widget guide, version 4, read 2026-01-02
```

## 4. The screen

The finished files go to Even's cloud. `kb.py screen` lists what in the topics may be private: people's names,
email addresses, web addresses and host names, repository names, anything marked internal or confidential, and
anything that looks like a secret.

- Show the person the list, grouped by kind, with how many places each appears. Ask once, as selects: keep or
  drop, kind by kind, with the exceptions named. Record the answers with `--keep` and `--drop`.
- **Drop** removes every line (or term, or source label) that holds the match. Nothing is blanked out inside a
  line, because a line with a hole in it is no longer what the source says.
- **A secret is only ever dropped.** The script refuses to keep one. Tell the person where it was found: a secret
  in a document is a problem of its own.
- The name pattern is loose: two or more capitalized words, or one run-together name ("NorthwindCorp"). It
  finds product names too ("Claude Code", "GitHub"). The person can put names that are always
  fine in `~/.claude/knowbase-it/allow.txt`, one per line; those are kept without asking.
- The screen is a set of patterns. It misses what it does not name. Say so, and tell the person to read the
  upload files before adding them.

## 5. Ranking, and the upload sheet

`kb.py build` puts the topics that have a `priority` first, in that order, then the rest by how much they hold,
and recommends the first five (the person's number, if they set one). Size alone is a poor guide: the definition
of the subject is often its shortest topic, which is why the first few carry a priority. It writes `UPLOAD.md`: what to upload now, what can wait, what is already there and unchanged.

When the person says which files they uploaded, record it with `kb.py uploaded`. The next build on the same
folder then asks only for what is new or changed, so credits are not spent twice.

## 6. What may never happen

- A line that is not in its source word for word.
- A term the source does not say.
- A secret in an upload file.
- An upload, a send or a post by the skill itself. It builds files on this computer. Sending them to the
  person's phone is offered, and asked each time.
- A claim about Even's Knowledge Base that section 1 lists as not stated.
