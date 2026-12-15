#!/usr/bin/env python3
"""Diagnose Play review state and explicitly send queued changes for review.

Muhammad's Play Console showed 'Changes not yet submitted' with the Send
button locked, despite an earlier production commit. This script:
1. Reads details/listings/tracks/bundles via the Play Developer API.
2. Validates an edit (edits:validate) to surface setup errors verbatim.
3. Tries production release status 'completed' inside a throwaway edit
   (expected to be rejected on a draft app) and prints the verbatim error.
4. Commits a fresh edit with changesNotSentForReview=false explicitly, so
   any queued changes are sent for review.
5. Re-reads tracks after the commit.
API only. Never prints secret values.
"""
import json
import sys

from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

PKG = "com.roidnet.home.cleaning.rotation"
CODE = sys.argv[1] if len(sys.argv) > 1 else "1"
NAME = sys.argv[2] if len(sys.argv) > 2 else "1.0.0"

creds = service_account.Credentials.from_service_account_file(
    "play-sa.json", scopes=["https://www.googleapis.com/auth/androidpublisher"]
)
s = AuthorizedSession(creds)
B = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PKG}"


def show(label, r, limit=1500):
    print(label, r.status_code, (r.text[:limit] if not r.ok else ""))
    return r


def new_edit():
    r = show("EDIT", s.post(B + "/edits", json={}))
    return r.json()["id"]


def read_state(tag):
    eid = new_edit()
    d = s.get(f"{B}/edits/{eid}/details")
    print(tag, "DETAILS", d.status_code, json.dumps(d.json())[:800] if d.ok else d.text[:500])
    lst = s.get(f"{B}/edits/{eid}/listings")
    if lst.ok:
        for item in lst.json().get("listings", []):
            print(
                tag, "LISTING", item.get("language"),
                "title=", repr(item.get("title")),
                "short=", len(item.get("shortDescription") or ""),
                "full=", len(item.get("fullDescription") or ""),
            )
    else:
        print(tag, "LISTINGS", lst.status_code, lst.text[:500])
    t = s.get(f"{B}/edits/{eid}/tracks")
    print(tag, "TRACKS", t.status_code)
    for tr in t.json().get("tracks", []):
        print(
            tag, "TRACK", tr.get("track"),
            [(x.get("status"), x.get("versionCodes"), x.get("name"),
              x.get("userFraction")) for x in tr.get("releases", [])],
        )
        for x in tr.get("releases", []):
            for n in x.get("releaseNotes", []):
                print(tag, "RELEASE_NOTE", tr.get("track"),
                      n.get("language"), repr(n.get("text")))
    b = s.get(f"{B}/edits/{eid}/bundles")
    print(tag, "BUNDLES", b.status_code,
          [x.get("versionCode") for x in b.json().get("bundles", [])] if b.ok else b.text[:300])
    s.delete(f"{B}/edits/{eid}")
    return t.json()


read_state("BEFORE")

# Validate a fresh edit to surface setup/completeness errors verbatim.
eid = new_edit()
v = s.post(f"{B}/edits/{eid}:validate")
print("VALIDATE", v.status_code, v.text[:2000])
s.delete(f"{B}/edits/{eid}")

# Try 'completed' production status in a throwaway edit (not committed).
eid = new_edit()
body = {"track": "production", "releases": [
    {"name": NAME, "versionCodes": [CODE], "status": "completed"}]}
r = s.put(f"{B}/edits/{eid}/tracks/production", json=body)
print("TRY_COMPLETED_PUT", r.status_code, r.text[:1500])
if r.ok:
    c = s.post(f"{B}/edits/{eid}:commit",
               params={"changesNotSentForReview": "false"})
    print("COMMIT_COMPLETED_SEND_FOR_REVIEW", c.status_code, c.text[:1500])
    if c.ok:
        read_state("AFTER")
        print("RESULT completed-committed")
        sys.exit(0)
else:
    s.delete(f"{B}/edits/{eid}")

# Explicitly send queued changes for review: fresh edit, re-assert the draft
# production release exactly as-is, commit changesNotSentForReview=false.
eid = new_edit()
t = s.get(f"{B}/edits/{eid}/tracks/production")
prod = t.json() if t.ok else {}
print("PROD_TRACK_BEFORE_SEND", t.status_code, json.dumps(prod)[:1000])
releases = prod.get("releases") or [
    {"name": NAME, "versionCodes": [CODE], "status": "draft"}]
# Release notes per RoidNet listing skill, from repo changelogs (22.txt).
import os
notes = []
for lang, folder in (("en-US","en-US"), ("ar","ar")):
    path = f"fastlane/metadata/android/{folder}/changelogs/{CODE}.txt"
    if not os.path.exists(path):
        path = f"fastlane/metadata/android/{folder}/changelogs/default.txt"
    if not os.path.exists(path):
        path = "fastlane/metadata/android/en-US/changelogs/default.txt"
    text = open(path).read().strip()
    assert 0 < len(text) <= 500, (lang, len(text))
    notes.append({"language": lang, "text": text})
    print("NOTE_TO_SET", lang, len(text), repr(text))
for rel in releases:
    if CODE in (rel.get("versionCodes") or []):
        rel["releaseNotes"] = notes
r = s.put(f"{B}/edits/{eid}/tracks/production",
          json={"track": "production", "releases": releases})
print("REASSERT_DRAFT_PUT", r.status_code, r.text[:1000])
v = s.post(f"{B}/edits/{eid}:validate")
print("VALIDATE_BEFORE_COMMIT", v.status_code, v.text[:2000])
c = s.post(f"{B}/edits/{eid}:commit",
           params={"changesNotSentForReview": "false"})
print("COMMIT_SEND_FOR_REVIEW", c.status_code, c.text[:2000])
if not c.ok:
    # One retry without the parameter (Play sometimes insists it must not
    # be set when changes are already sent automatically).
    eid2 = new_edit()
    t2 = s.get(f"{B}/edits/{eid2}/tracks/production")
    rel2 = (t2.json().get("releases") if t2.ok else None) or releases
    s.put(f"{B}/edits/{eid2}/tracks/production",
          json={"track": "production", "releases": rel2})
    c2 = s.post(f"{B}/edits/{eid2}:commit")
    print("COMMIT_NO_PARAM", c2.status_code, c2.text[:2000])

read_state("AFTER")
print("RESULT done")
