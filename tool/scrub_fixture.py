#!/usr/bin/env python3
"""Strip personal identifiers out of a captured StudyGo response.

Golden fixtures have to be real responses — that is what makes them catch an
upstream format change — but a real response identifies a real child. This
replaces every identifying value with a stable placeholder while leaving the
*shape* byte-identical, so the fixture still fails loudly if StudyGo renames
a field.

Substitution is by key, recursively, wherever the key appears at any depth.
Matching on the value instead would be fragile: names recur inside URLs and
free text, and a value-based pass silently misses whatever it has not been
told to look for.

Key-based scrubbing cannot see an identifier that has been interpolated into
a relative URL path or free text — `"feature_url":"/<username>/achievements"`
is a real example from `items_overview`, and it survived the first pass. So a
final literal pass runs over the serialised output.

Those literals are supplied as arguments, never as constants in this file: a
default value here would mean committing the identifier to the repository,
which is the exact thing the script exists to prevent.

Usage:
  python3 tool/scrub_fixture.py <in.json> <out.json> [--redact FROM=TO ...]
"""
import json
import re
import sys
from urllib.parse import parse_qs, urlencode, urlsplit, urlunsplit

# Key -> replacement. Applied at every depth.
BY_KEY = {
    "id": None,             # handled contextually; see _scrub
    "username": "student-Xxxx0X",
    "full_name": "Student Example",
    "first_name": "Student",
    "last_name": "Example",
    "public_profile_name": "student-Xxxx0X",
    "email": "student@example.invalid",
    "video_shared_by_first_name": None,
}

# Only these objects have an `id` that identifies a person. Every other `id`
# in these payloads is a topic, exercise, subject, book or chapter, and those
# are content identifiers the tests need to keep.
PERSON_ID = 100000000
PERSON_ID_PARENTS = {"student"}

# Query parameters that carry identity inside feedback_url.
URL_PARAMS = {
    "user_first_name": "Student",
    "user_id": str(PERSON_ID),
    "email": "student@example.invalid",
}


def _scrub_url(value):
    """Rewrite identity out of a URL's query string and user-asset path."""
    if not isinstance(value, str) or "://" not in value:
        return value
    parts = urlsplit(value)
    if parts.query:
        query = parse_qs(parts.query, keep_blank_values=True)
        for key, replacement in URL_PARAMS.items():
            if key in query:
                query[key] = [replacement]
        parts = parts._replace(query=urlencode(query, doseq=True))
    rebuilt = urlunsplit(parts)
    # Profile images are keyed by an upload id that is unique to one account.
    rebuilt = re.sub(r"/user/[0-9a-f-]+\.(jpg|jpeg|png)",
                     "/user/0000000000-placeholder.jpg", rebuilt)
    return rebuilt


def _scrub(node, parent_key=None):
    if isinstance(node, dict):
        out = {}
        for key, value in node.items():
            if key == "id" and parent_key in PERSON_ID_PARENTS:
                out[key] = PERSON_ID
            elif key in BY_KEY and key != "id":
                out[key] = BY_KEY[key]
            else:
                out[key] = _scrub(value, key)
        return out
    if isinstance(node, list):
        return [_scrub(item, parent_key) for item in node]
    return _scrub_url(node)


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    literals = []
    for arg in sys.argv[3:]:
        if arg.startswith("--redact="):
            frm, _, to = arg[len("--redact="):].partition("=")
            literals.append((frm, to))
    with open(sys.argv[1], encoding="utf-8") as fh:
        data = json.load(fh)

    # A top-level `id` beside a top-level `email` is the account itself —
    # get_user_data's shape. Nothing else in these payloads looks like that.
    if isinstance(data, dict) and "email" in data and "id" in data:
        data["id"] = PERSON_ID

    text = json.dumps(_scrub(data), ensure_ascii=False, separators=(",", ":"))
    for frm, to in literals:
        text = text.replace(frm, to)

    with open(sys.argv[2], "w", encoding="utf-8") as fh:
        fh.write(text + "\n")
    print(f"scrubbed {sys.argv[1]} -> {sys.argv[2]}")


if __name__ == "__main__":
    main()
