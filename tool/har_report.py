#!/usr/bin/env python3
"""Summarise a HAR file without ever emitting a secret.

Written for the StudyGo 401 invalid_token investigation. Two questions need
answering: which header carries auth and what shape its value has, and whether
any response carries dated history. Neither needs a single header, cookie or
token value, so this prints names, shapes, lengths and dates only -- never the
value of anything that could authenticate as the user.

Usage: python3 tool/har_report.py <file.har> [host-substring]
"""
import base64
import json
import re
import sys
from collections import Counter, defaultdict

SECRETISH = re.compile(r"auth|token|cookie|key|secret|session|bearer|jwt|csrf|xsrf", re.I)
DATEISH = re.compile(r"date|time|_at$|_on$|^at$|timestamp|deadline|due|expire", re.I)
ISO = re.compile(r"^\d{4}-\d{2}-\d{2}([T ]\d{2}:\d{2})?")
STATIC = re.compile(r"\.(js|css|png|jpe?g|gif|svg|webp|woff2?|ttf|ico|map|mp4)$", re.I)

MAX_ENDPOINTS = 60
MAX_KEYS = 25
MAX_DATE_SAMPLES = 3


def b64pad(s):
    return s + "=" * (-len(s) % 4)


def jwt_facts(value):
    """Decode a JWT's header and claim NAMES. Claim values stay hidden except
    the time claims, which are the whole point (is this thing expired?)."""
    parts = value.split(".")
    if len(parts) != 3:
        return None
    out = {}
    try:
        hdr = json.loads(base64.urlsafe_b64decode(b64pad(parts[0])))
        out["header"] = hdr
    except Exception:
        return None
    try:
        payload = json.loads(base64.urlsafe_b64decode(b64pad(parts[1])))
    except Exception:
        out["claims"] = "<opaque payload>"
        return out
    out["claims"] = sorted(payload.keys())
    import datetime
    times = {}
    for k in ("iat", "exp", "nbf", "auth_time"):
        if isinstance(payload.get(k), (int, float)):
            times[k] = datetime.datetime.fromtimestamp(
                payload[k], datetime.timezone.utc).isoformat()
    if times:
        out["times_utc"] = times
    return out


def shape(value):
    """Describe a sensitive value without revealing it."""
    if value is None:
        return "<absent>"
    n = len(value)
    bits = ["%d chars" % n]
    scheme = None
    rest = value
    if " " in value and n > 8:
        maybe, _, tail = value.partition(" ")
        if re.fullmatch(r"[A-Za-z]+", maybe):
            scheme, rest = maybe, tail
            bits.insert(0, 'scheme="%s"' % scheme)
    j = jwt_facts(rest)
    if j:
        bits.append("JWT")
        bits.append("alg=%s" % j["header"].get("alg"))
        if j["header"].get("kid"):
            bits.append("kid present")
        bits.append("claims=%s" % j["claims"])
        if "times_utc" in j:
            bits.append(str(j["times_utc"]))
    else:
        bits.append("%d dot-segment(s)" % len(rest.split(".")))
        if "%" in rest:
            bits.append("percent-encoded")
        if rest.startswith('"'):
            bits.append("quoted")
        if re.fullmatch(r"[0-9a-f]+", rest, re.I):
            bits.append("all hex")
        elif re.fullmatch(r"[A-Za-z0-9_-]+", rest):
            bits.append("url-safe opaque")
    return ", ".join(bits)


def sketch(obj, depth=0):
    """Compact structural sketch of a JSON body. Keys only, never values."""
    if depth > 3:
        return "..."
    if isinstance(obj, dict):
        keys = list(obj.keys())[:MAX_KEYS]
        inner = ", ".join("%s: %s" % (k, sketch(obj[k], depth + 1)) for k in keys)
        more = " +%d more" % (len(obj) - len(keys)) if len(obj) > len(keys) else ""
        return "{%s%s}" % (inner, more)
    if isinstance(obj, list):
        if not obj:
            return "[]"
        return "[%d x %s]" % (len(obj), sketch(obj[0], depth + 1))
    return type(obj).__name__


def find_dates(obj, path="", found=None):
    """Collect date-looking fields. Dates are exactly what we are hunting for
    and are not credentials, so sample values are printed."""
    if found is None:
        found = defaultdict(list)
    if isinstance(obj, dict):
        for k, v in obj.items():
            here = "%s.%s" % (path, k) if path else k
            if DATEISH.search(k) and not SECRETISH.search(k):
                if isinstance(v, str) and ISO.match(v):
                    found[here].append(v)
                elif isinstance(v, (int, float)) and 1_000_000_000 < v < 4_000_000_000_000:
                    found[here].append("epoch:%s" % v)
            find_dates(v, here, found)
    elif isinstance(obj, list):
        for item in obj[:5]:
            find_dates(item, path + "[]", found)
    return found


def body_json(msg):
    content = msg.get("content") or msg.get("postData") or {}
    text = content.get("text")
    if not text:
        return None
    if content.get("encoding") == "base64":
        try:
            text = base64.b64decode(text).decode("utf-8", "replace")
        except Exception:
            return None
    try:
        return json.loads(text)
    except Exception:
        return None


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    host_filter = sys.argv[2] if len(sys.argv) > 2 else "studygo.com"
    with open(sys.argv[1], "rb") as fh:
        har = json.load(fh)
    entries = har["log"]["entries"]

    endpoints = Counter()
    header_use = Counter()
    auth_shapes = {}
    cookie_names = set()
    date_hits = defaultdict(list)
    body_sketches = {}
    auth_flows = []
    total = len(entries)

    for e in entries:
        req, res = e["request"], e.get("response", {})
        url = req["url"]
        if host_filter not in url:
            continue
        path = url.split("?", 1)[0]
        if STATIC.search(path):
            continue
        status = res.get("status", 0)
        key = "%s %s -> %s" % (req["method"], path, status)
        endpoints[key] += 1

        for h in req.get("headers", []):
            name = h.get("name", "")
            if name.startswith(":"):
                continue
            header_use[name] += 1
            low = name.lower()
            if low == "cookie":
                for pair in h.get("value", "").split(";"):
                    if "=" in pair:
                        cookie_names.add(pair.split("=", 1)[0].strip())
            elif SECRETISH.search(low):
                auth_shapes.setdefault(name, shape(h.get("value")))

        if re.search(r"login|token|refresh|oauth|session|auth|signin", path, re.I):
            rq, rs = body_json(req), body_json(res)
            auth_flows.append({
                "call": key,
                "request_fields": sorted(rq.keys()) if isinstance(rq, dict) else None,
                "response_shape": sketch(rs) if rs is not None else None,
            })

        if 200 <= status < 300:
            data = body_json(res)
            if data is not None:
                body_sketches.setdefault(path, sketch(data))
                for k, vals in find_dates(data).items():
                    date_hits["%s :: %s" % (path.rsplit("/", 2)[-1], k)].extend(vals)

    def head(title):
        print("\n" + "=" * 72 + "\n%s\n" % title + "=" * 72)

    print("HAR: %s   entries=%d   matching '%s'=%d"
          % (sys.argv[1], total, host_filter, sum(endpoints.values())))

    head("1. ENDPOINTS (query strings stripped)")
    for k, n in endpoints.most_common(MAX_ENDPOINTS):
        print("  %3dx  %s" % (n, k))
    if len(endpoints) > MAX_ENDPOINTS:
        print("  ... %d more distinct endpoints not shown" % (len(endpoints) - MAX_ENDPOINTS))

    head("2. REQUEST HEADER NAMES (how many requests carried each)")
    for k, n in header_use.most_common():
        print("  %3dx  %s" % (n, k))

    head("3. AUTH-BEARING HEADERS -- shape only, values never printed")
    if auth_shapes:
        for k, v in auth_shapes.items():
            print("  %s:\n      %s" % (k, v))
    else:
        print("  NONE FOUND. The HAR was probably exported sanitized;")
        print("  re-export with 'Export HAR (with sensitive data)'.")

    head("4. COOKIE NAMES SENT (names only)")
    print("  " + (", ".join(sorted(cookie_names)) or "<none>"))

    head("5. AUTH / TOKEN ENDPOINTS -- field names only")
    for f in auth_flows[:15] or [None]:
        print("  " + (json.dumps(f) if f else "<none matched>"))

    head("6. RESPONSE SHAPES (2xx JSON, keys only)")
    for p, s in list(body_sketches.items())[:25]:
        print("  %s\n      %s" % (p, s[:1200]))

    head("7. DATE-LIKE FIELDS -- answers 'does the API return dated history?'")
    if date_hits:
        for k, vals in sorted(date_hits.items()):
            uniq = sorted(set(vals))
            print("  %s  (%d values, e.g. %s)"
                  % (k, len(uniq), ", ".join(uniq[:MAX_DATE_SAMPLES])))
    else:
        print("  <no dated fields found in any captured 2xx response>")


if __name__ == "__main__":
    main()
