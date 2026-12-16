#!/usr/bin/env python3
"""Store text audit/fix: Play + Apple listing texts, release notes, contact,
image counts, Apple metadata/review notes/availability.

Mode audit (default): read-only, prints live state + flags.
Mode fix: writes repo fastlane metadata to both stores, plain-text release
notes per locale (never <en-US>/<ar> tags), commits Play edit with
changesNotSentForReview=false, then independent read-back. Apple 409s are
reported, never withdrawn. Credentials from CI env only, never printed.
"""
import glob
import json
import os
import re
import sys
import time

import jwt
import requests
from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

MODE = sys.argv[1] if len(sys.argv) > 1 else "audit"
PKG = os.environ["PACKAGE_NAME"]
BUNDLE = os.environ.get("BUNDLE_ID", PKG)
PRIVACY = "https://roidnet.com/links/app-privacy.html"
TERMS = "https://roidnet.com/links/app-terms.html"
CONTACT = {"contactEmail": "info@roidnet.com",
           "contactPhone": "+905510185488",
           "contactWebsite": "https://roidnet.com/"}
FAIL = []
BLOCKED = []


def rd(path):
    return open(path).read().strip() if os.path.exists(path) else None


def flags(label, text):
    if not text:
        print("FLAG", label, "EMPTY")
        return
    if re.search(r"</?(en-US|ar|ar-SA)>", text):
        print("FLAG", label, "LOCALE_TAGS", repr(text[:300]))
    if re.search(r"[٠-٩۰-۹]", text):
        print("FLAG", label, "ARABIC_INDIC_DIGITS",
              sorted(set(re.findall(r"[٠-٩۰-۹]", text))))
    if re.search(r"(?i)\b(todo|lorem|placeholder|tbd)\b", text):
        print("FLAG", label, "PLACEHOLDER")
    for m in re.findall(r"\+\d[\d\s-]{7,}\d", text):
        print("FLAG", label, "PHONE_IN_TEXT", m)


# ---------------- Google Play ----------------
def play_session():
    creds = service_account.Credentials.from_service_account_info(
        json.loads(os.environ["PLAY_SA_JSON"]),
        scopes=["https://www.googleapis.com/auth/androidpublisher"])
    return AuthorizedSession(creds)


PB = ("https://androidpublisher.googleapis.com/androidpublisher/v3"
      f"/applications/{PKG}")
PU = ("https://androidpublisher.googleapis.com/upload/androidpublisher/v3"
      f"/applications/{PKG}")


def play_edit(s):
    for i in range(4):
        e = s.post(PB + "/edits", json={})
        if e.ok or e.status_code < 500:
            return e
        print("PLAY edit retry", i, e.status_code)
        time.sleep(10)
    return e


def play_read(s, label):
    e = play_edit(s)
    print(label, "PLAY edit", e.status_code)
    if not e.ok:
        FAIL.append("play edit " + e.text[:300])
        return
    eid = e.json()["id"]
    d = s.get(f"{PB}/edits/{eid}/details")
    print(label, "PLAY details", d.status_code,
          json.dumps(d.json(), ensure_ascii=False) if d.ok else d.text[:300])
    lst = s.get(f"{PB}/edits/{eid}/listings")
    print(label, "PLAY listings status", lst.status_code)
    for loc in (lst.json().get("listings", []) if lst.ok else []):
        print(label, "PLAY listing", loc.get("language"),
              "title=", repr(loc.get("title")),
              "short=", repr(loc.get("shortDescription")),
              "full_len=", len(loc.get("fullDescription") or ""))
        print(label, "PLAY full", loc.get("language"),
              repr(loc.get("fullDescription")))
        for k in ("title", "shortDescription", "fullDescription"):
            flags(f"play {loc.get('language')} {k}", loc.get(k) or "")
        for itype in ("icon", "featureGraphic", "phoneScreenshots",
                      "sevenInchScreenshots", "tenInchScreenshots"):
            r = s.get(f"{PB}/edits/{eid}/listings/{loc['language']}/{itype}")
            n = len(r.json().get("images", [])) if r.ok else -1
            print(label, "PLAY images", loc["language"], itype, n,
                  "" if r.ok else r.status_code)
    tr = s.get(f"{PB}/edits/{eid}/tracks")
    print(label, "PLAY tracks status", tr.status_code)
    for t in (tr.json().get("tracks", []) if tr.ok else []):
        for rel in t.get("releases", []):
            print(label, "PLAY track", t["track"], "status",
                  rel.get("status"), "codes", rel.get("versionCodes"),
                  "name", repr(rel.get("name")),
                  "rollout", rel.get("userFraction"))
            for note in rel.get("releaseNotes", []):
                print(label, "PLAY releaseNotes", t["track"],
                      note.get("language"), repr(note.get("text")))
                flags(f"play notes {t['track']} {note.get('language')}",
                      note.get("text") or "")
    s.delete(f"{PB}/edits/{eid}")


def play_fix(s):
    e = play_edit(s)
    print("FIX PLAY edit", e.status_code)
    e.raise_for_status()
    eid = e.json()["id"]
    d = s.get(f"{PB}/edits/{eid}/details")
    details = d.json() if d.ok else {}
    details.update(CONTACT)
    details["defaultLanguage"] = "en-US"
    r = s.put(f"{PB}/edits/{eid}/details", json=details)
    print("FIX PLAY details", r.status_code, r.text[:300] if not r.ok else "")
    if not r.ok:
        FAIL.append("play details")
    lst = s.get(f"{PB}/edits/{eid}/listings")
    for loc in (lst.json().get("listings", []) if lst.ok else []):
        if loc.get("language") not in ("en-US", "ar") and not loc.get("title"):
            r = s.delete(f"{PB}/edits/{eid}/listings/{loc['language']}")
            print("FIX PLAY delete empty listing", loc["language"],
                  r.status_code, r.text[:200] if not r.ok else "")
    notes = []
    for code, folder in (("en-US", "en-US"), ("ar", "ar")):
        m = f"fastlane/metadata/android/{folder}"
        body = {"language": code, "title": rd(f"{m}/title.txt"),
                "shortDescription": rd(f"{m}/short_description.txt"),
                "fullDescription": rd(f"{m}/full_description.txt")}
        r = s.put(f"{PB}/edits/{eid}/listings/{code}", json=body)
        print("FIX PLAY listing", code, r.status_code,
              r.text[:300] if not r.ok else "")
        if not r.ok:
            FAIL.append(f"play listing {code}")
        note = rd(f"{m}/changelogs/default.txt")
        if note:
            assert not re.search(r"</?(en-US|ar)>", note), "tags in notes"
            notes.append({"language": code, "text": note[:500]})
        # Images: repair only when counts are wrong.
        want = {"icon": [f"{m}/images/icon.png"],
                "featureGraphic": [f"{m}/images/featureGraphic.png"],
                "phoneScreenshots": sorted(glob.glob(
                    f"{m}/images/phoneScreenshots/designed/*.png"))[:8]}
        for itype, files in want.items():
            r = s.get(f"{PB}/edits/{eid}/listings/{code}/{itype}")
            n = len(r.json().get("images", [])) if r.ok else -1
            print("FIX PLAY images live", code, itype, n, "want", len(files))
            if n == len(files) and n > 0:
                continue
            if not files or not all(os.path.exists(f) for f in files):
                FAIL.append(f"play images src {code} {itype}")
                continue
            r = s.delete(f"{PB}/edits/{eid}/listings/{code}/{itype}")
            print("FIX PLAY images delete", code, itype, r.status_code)
            for f in files:
                with open(f, "rb") as fh:
                    r = s.post(f"{PU}/edits/{eid}/listings/{code}/{itype}",
                               params={"uploadType": "media"}, data=fh,
                               headers={"Content-Type": "image/png"})
                print("FIX PLAY image upload", code, itype, f, r.status_code,
                      r.text[:200] if not r.ok else "")
                if not r.ok:
                    FAIL.append(f"play image {code} {itype} {f}")
    # Production release notes: preserve release, plain text per locale.
    if notes:
        tr = s.get(f"{PB}/edits/{eid}/tracks/production")
        print("FIX PLAY production get", tr.status_code)
        if tr.ok:
            track = tr.json()
            for rel in track.get("releases", []):
                rel["releaseNotes"] = notes
            r = s.put(f"{PB}/edits/{eid}/tracks/production", json=track)
            print("FIX PLAY production notes PUT", r.status_code,
                  r.text[:500] if not r.ok else "")
            if not r.ok:
                FAIL.append("play production notes")
        else:
            FAIL.append("play production get " + tr.text[:200])
    r = s.post(f"{PB}/edits/{eid}:commit",
               params={"changesNotSentForReview": "false"})
    print("FIX PLAY commit sent-for-review", r.status_code, r.text[:800])
    if not r.ok:
        FAIL.append("play commit " + r.text[:300])


# ---------------- Apple ----------------
ASC = "https://api.appstoreconnect.apple.com"


def asc_token():
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900,
         "aud": "appstoreconnect-v1"},
        os.environ["ASC_KEY_P8"], algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def asc(method, path, body=None, **params):
    r = requests.request(method, ASC + path, params=params or None,
                         json=body,
                         headers={"Authorization": "Bearer " + asc_token(),
                                  "Content-Type": "application/json"},
                         timeout=60)
    if r.status_code == 429:
        print("ASC 429 RATE LIMIT on", method, path, "- stopping Apple scope")
        BLOCKED.append(f"apple 429 {method} {path}")
    try:
        return r.status_code, (r.json() if r.text else {})
    except ValueError:
        return r.status_code, {"raw": r.text[:500]}


def asc_all(path, **params):
    out, url, p = [], path, dict(params, limit=200)
    while url:
        s, d = asc("GET", url, **p)
        if s >= 300:
            print("ASC GET", url, s, json.dumps(d)[:300])
            break
        out += d.get("data", [])
        nxt = (d.get("links") or {}).get("next")
        url = nxt.replace(ASC, "") if nxt else None
        p = {}
    return out


def apple_app():
    apps = asc_all("/v1/apps", **{"filter[bundleId]": BUNDLE})
    return apps[0] if apps else None


def apple_read(label):
    app = apple_app()
    if not app:
        print(label, "APPLE app not found")
        FAIL.append("apple app missing")
        return None
    print(label, "APPLE app", app["id"], repr(app["attributes"].get("name")),
          "primaryLocale", app["attributes"].get("primaryLocale"))
    for info in asc_all(f"/v1/apps/{app['id']}/appInfos"):
        print(label, "APPLE appInfo", info["id"],
              info["attributes"].get("appStoreState"),
              info["attributes"].get("state"))
        for loc in asc_all(f"/v1/appInfos/{info['id']}/appInfoLocalizations"):
            a = loc["attributes"]
            print(label, "APPLE appInfoLoc", a.get("locale"),
                  "name=", repr(a.get("name")),
                  "subtitle=", repr(a.get("subtitle")),
                  "privacy=", a.get("privacyPolicyUrl"))
            flags(f"apple name {a.get('locale')}", a.get("name") or "")
            flags(f"apple subtitle {a.get('locale')}",
                  a.get("subtitle") or "")
    s, d = asc("GET", f"/v2/appAvailabilities/{app['id']}")
    tas = asc_all(f"/v2/appAvailabilities/{app['id']}"
                  "/territoryAvailabilities") if s < 300 else []
    avail = sum(1 for i in tas if i["attributes"].get("available"))
    print(label, "APPLE availability", s, "territories", len(tas),
          "available", avail, "availableInNewTerritories",
          (d.get("data") or {}).get("attributes", {})
          .get("availableInNewTerritories"))
    for ver in asc_all(f"/v1/apps/{app['id']}/appStoreVersions"):
        va = ver["attributes"]
        print(label, "APPLE version", va.get("versionString"),
              va.get("appStoreState"), "releaseType", va.get("releaseType"),
              "copyright", repr(va.get("copyright")), "id", ver["id"])
        for loc in asc_all(f"/v1/appStoreVersions/{ver['id']}"
                           "/appStoreVersionLocalizations"):
            a = loc["attributes"]
            print(label, "APPLE versionLoc", a.get("locale"),
                  "kw_len", len(a.get("keywords") or ""),
                  "keywords=", repr(a.get("keywords")),
                  "promo=", repr(a.get("promotionalText")),
                  "support=", a.get("supportUrl"),
                  "marketing=", a.get("marketingUrl"),
                  "whatsNew=", repr(a.get("whatsNew")),
                  "desc_len", len(a.get("description") or ""))
            print(label, "APPLE desc", a.get("locale"),
                  repr(a.get("description")))
            for k in ("description", "keywords", "promotionalText",
                      "whatsNew"):
                flags(f"apple {a.get('locale')} {k}", a.get(k) or "")
            desc = a.get("description") or ""
            if TERMS not in desc:
                print("FLAG apple", a.get("locale"), "MISSING_TERMS_FOOTER")
            if PRIVACY not in desc:
                print("FLAG apple", a.get("locale"), "MISSING_PRIVACY_FOOTER")
            kw = [w for w in (a.get("keywords") or "").split(",") if w]
            if len(kw) != len(set(kw)):
                print("FLAG apple", a.get("locale"), "KEYWORD_REPEATS", kw)
            for sset in asc_all(
                    f"/v1/appStoreVersionLocalizations/{loc['id']}"
                    "/appScreenshotSets"):
                shots = asc_all(f"/v1/appScreenshotSets/{sset['id']}"
                                "/appScreenshots")
                states = [x["attributes"].get("assetDeliveryState", {})
                          .get("state") for x in shots]
                print(label, "APPLE screenshots", a.get("locale"),
                      sset["attributes"].get("screenshotDisplayType"),
                      len(shots), states)
        s, d = asc("GET", f"/v1/appStoreVersions/{ver['id']}"
                          "/appStoreReviewDetail")
        if s < 300 and d.get("data"):
            a = d["data"]["attributes"]
            print(label, "APPLE reviewDetail notes_len",
                  len(a.get("notes") or ""), "contactEmail",
                  a.get("contactEmail"), "demoRequired",
                  a.get("demoAccountRequired"))
            print(label, "APPLE reviewNotes", repr(a.get("notes")))
        else:
            print(label, "APPLE reviewDetail", s, json.dumps(d)[:300])
        for loc in asc_all(f"/v1/appStoreVersions/{ver['id']}"
                           "/appStoreVersionLocalizations"):
            pls = asc_all(f"/v1/appStoreVersionLocalizations/{loc['id']}"
                          "/placements", limit=50)
            print(label, "APPLE placements",
                  loc["attributes"].get("locale"),
                  sorted(p["attributes"].get("placementType")
                         for p in pls))
    return app


def apple_fix():
    app = apple_app()
    if not app:
        FAIL.append("apple app missing")
        return
    territories = asc_all("/v1/territories")
    tas = asc_all(f"/v2/appAvailabilities/{app['id']}"
                  "/territoryAvailabilities")
    avail = sum(1 for i in tas if i["attributes"].get("available"))
    print("FIX APPLE availability territories", len(territories),
          "listed", len(tas), "available", avail)
    if avail < len(territories):
        rels, included = [], []
        for i, terr in enumerate(territories):
            key = "${ta%d}" % i
            rels.append({"type": "territoryAvailabilities", "id": key})
            included.append(
                {"type": "territoryAvailabilities", "id": key,
                 "attributes": {"available": True},
                 "relationships": {"territory": {
                     "data": {"type": "territories", "id": terr["id"]}}}})
        s, d = asc("POST", "/v2/appAvailabilities",
                   {"data": {"type": "appAvailabilities",
                             "attributes": {
                                 "availableInNewTerritories": True},
                             "relationships": {
                                 "app": {"data": {"type": "apps",
                                                  "id": app["id"]}},
                                 "territoryAvailabilities":
                                     {"data": rels}}},
                    "included": included})
        print("FIX APPLE availability POST all", s,
              json.dumps(d)[:400] if s >= 300 else "")
        if s >= 300:
            FAIL.append(f"apple availability {s}")
    for info in asc_all(f"/v1/apps/{app['id']}/appInfos"):
        for loc in asc_all(f"/v1/appInfos/{info['id']}/appInfoLocalizations"):
            locale = loc["attributes"].get("locale")
            m = f"fastlane/metadata/ios/{locale}"
            want = {"name": rd(f"{m}/name.txt"),
                    "subtitle": rd(f"{m}/subtitle.txt"),
                    "privacyPolicyUrl": rd(f"{m}/privacy_url.txt") or PRIVACY}
            cur = loc["attributes"]
            diff = {k: v for k, v in want.items()
                    if v and cur.get(k) != v}
            print("FIX APPLE appInfoLoc", locale, "diff", list(diff))
            if diff:
                s, d = asc("PATCH", f"/v1/appInfoLocalizations/{loc['id']}",
                           {"data": {"type": "appInfoLocalizations",
                                     "id": loc["id"], "attributes": diff}})
                print("FIX APPLE appInfoLoc PATCH", locale, s,
                      json.dumps(d)[:400] if s >= 300 else "")
                if s == 409:
                    BLOCKED.append(f"apple appInfoLoc {locale} 409")
                elif s >= 300:
                    FAIL.append(f"apple appInfoLoc {locale} {s}")
    notes = (rd("docs/store/app-review-notes.txt")
             or rd("docs/store/review_notes.txt"))
    for ver in asc_all(f"/v1/apps/{app['id']}/appStoreVersions"):
        va = ver["attributes"]
        state = va.get("appStoreState")
        print("FIX APPLE version", va.get("versionString"), state,
              va.get("releaseType"), repr(va.get("copyright")))
        vwant = {}
        if va.get("copyright") != "2026 RoidNet":
            vwant["copyright"] = "2026 RoidNet"
        if va.get("releaseType") != "MANUAL":
            vwant["releaseType"] = "MANUAL"
        if vwant:
            s, d = asc("PATCH", f"/v1/appStoreVersions/{ver['id']}",
                       {"data": {"type": "appStoreVersions", "id": ver["id"],
                                 "attributes": vwant}})
            print("FIX APPLE version PATCH", vwant, s,
                  json.dumps(d)[:400] if s >= 300 else "")
            if s == 409:
                BLOCKED.append(f"apple version attrs {vwant} 409 state={state}")
            elif s >= 300:
                FAIL.append(f"apple version attrs {s}")
        for loc in asc_all(f"/v1/appStoreVersions/{ver['id']}"
                           "/appStoreVersionLocalizations"):
            locale = loc["attributes"].get("locale")
            m = f"fastlane/metadata/ios/{locale}"
            want = {"description": rd(f"{m}/description.txt"),
                    "keywords": rd(f"{m}/keywords.txt"),
                    "promotionalText": rd(f"{m}/promotional_text.txt"),
                    "supportUrl": rd(f"{m}/support_url.txt"),
                    "marketingUrl": rd(f"{m}/marketing_url.txt")
                    or "https://roidnet.com/"}
            wn = rd(f"{m}/release_notes.txt")
            if wn and loc["attributes"].get("whatsNew"):
                want["whatsNew"] = wn
            cur = loc["attributes"]
            diff = {k: v for k, v in want.items()
                    if v and cur.get(k) != v}
            print("FIX APPLE versionLoc", locale, "diff", list(diff))
            if diff:
                s, d = asc("PATCH",
                           f"/v1/appStoreVersionLocalizations/{loc['id']}",
                           {"data": {"type": "appStoreVersionLocalizations",
                                     "id": loc["id"], "attributes": diff}})
                print("FIX APPLE versionLoc PATCH", locale, s,
                      json.dumps(d)[:500] if s >= 300 else "")
                if s == 409:
                    BLOCKED.append(
                        f"apple versionLoc {locale} {list(diff)} 409 "
                        f"state={state}")
                elif s >= 300:
                    FAIL.append(f"apple versionLoc {locale} {s}")
        s, d = asc("GET", f"/v1/appStoreVersions/{ver['id']}"
                          "/appStoreReviewDetail")
        if s < 300 and d.get("data") and notes:
            cur = d["data"]["attributes"]
            if (cur.get("notes") or "").strip() != notes:
                s2, d2 = asc("PATCH",
                             f"/v1/appStoreReviewDetails/{d['data']['id']}",
                             {"data": {"type": "appStoreReviewDetails",
                                       "id": d["data"]["id"],
                                       "attributes": {"notes": notes}}})
                print("FIX APPLE review notes PATCH", s2,
                      json.dumps(d2)[:400] if s2 >= 300 else "")
                if s2 == 409:
                    BLOCKED.append("apple review notes 409")
                elif s2 >= 300:
                    FAIL.append(f"apple review notes {s2}")
            else:
                print("FIX APPLE review notes already match")
        else:
            print("FIX APPLE reviewDetail", s, "notes_file", bool(notes))


if __name__ == "__main__":
    s = play_session()
    if MODE == "fix":
        play_fix(s)
        apple_fix()
        print("=== READBACK ===")
        play_read(s, "READBACK")
        apple_read("READBACK")
    else:
        play_read(s, "AUDIT")
        apple_read("AUDIT")
    print("BLOCKED", json.dumps(BLOCKED, ensure_ascii=False))
    print("FAIL", json.dumps(FAIL, ensure_ascii=False))
    sys.exit(1 if FAIL else 0)
