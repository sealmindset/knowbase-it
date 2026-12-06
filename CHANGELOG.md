# Changelog

## 0.1.1 -- 2026-12-06

From the first real run, on five pages about one framework.

- The screen now lists a run-together name ("NorthwindCorp"). It had let an organisation's name through, because
  it only looked for two or more separate capitalized words.
- A topic can carry a `priority`, and those come first on the upload sheet. Ranking by size alone had put the
  definition of the subject seventh.

## 0.1.0 -- 2026-12-06

The first release.

- Reads Confluence pages, web pages, local files, a `/story-it` folder or a talk's Prep Note, and cuts them into
  topic files for the Knowledge Base of Even G2 glasses.
- Every line is held to its source word for word, and every term to its topic's lines.
- A screen lists names, addresses, repository names, secrets and anything marked internal; nothing is built
  until each has a keep or a drop, and a secret is only ever dropped.
- Files are ranked and the first five recommended; an upload sheet says what to add now and what can wait, and
  a later run asks only for what is new or changed.
- One-line install, `/knowbase-it update`, and one small file per topic put together by a script, each with a test.
