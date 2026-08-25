# Golden fixtures

Real StudyGo responses, captured 2026-08-25 against a live account, with
identifiers replaced by `tool/scrub_fixture.py`.

They are real rather than synthetic on purpose: their job is to fail loudly
when StudyGo changes a response format, and a hand-written approximation of a
payload can only ever assert what we already believed. See spec §10.

## What was changed

- **Identity scrubbed.** Name, username, email, account id and the profile
  image URL are placeholders. `feedback_url` embeds all three in its query
  string and is rewritten too. The account id becomes `100000000`; every other
  `id` is a topic, exercise, subject, book or chapter and is kept, because the
  traversal is keyed on them.
- **Two payloads trimmed**, marked inline with `[TRIMMED_FOR_FIXTURE]`:
  `topic_detail.summary.content` and the question HTML in
  `exercise_questions`. Both are long prose bodies that no code reads. Every
  structural field is intact.
- **`recent_items` holds 4 of the 20 entries** the live page returned, keeping
  `total_count: 105` as captured — which is also what makes it a useful test
  of the pagination-gap reporting.

Everything else is byte-for-byte as StudyGo sent it, including the Dutch text
and the `stream_id`/`localized_grade` oddities.

## Regenerating

Never commit an unscrubbed capture. Write it outside the repository, then:

```
python3 tool/scrub_fixture.py raw.json test/fixtures/name.json \
  "--redact=<username>=student-Xxxx0X" "--redact=<FirstName>=Student"
```

The literal redactions are arguments rather than defaults in the script,
because a default would mean committing the identifier to git.
