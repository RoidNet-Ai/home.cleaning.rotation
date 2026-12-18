#!/usr/bin/env python3
"""Remove ONLY legacy cleaning_plus_lifetime extras, guarded by live state.

Guards (abort that platform otherwise):
- Apple IAP productId == cleaning_plus_lifetime and state READY_TO_SUBMIT
- Play one-time product cleaning_plus_lifetime with all purchase options DRAFT
- RevenueCat product store_identifier == cleaning_plus_lifetime, not attached
  to any entitlement or offering package
The six approved pro_* products are never touched. Modes: inspect|apply.
After apply, independent read-back lists all three platforms.
"""
import json, os, sys, time
import jwt, requests
from google.oauth2 import service_account
from google.auth.transport.requests import AuthorizedSession

MODE = sys.argv[1] if len(sys.argv) > 1 else 'inspect'
LEGACY = 'cleaning_plus_lifetime'
BUNDLE = 'com.roidnet.home.cleaning.rotation'
PKG = BUNDLE
RC_PROJECT = 'proj70b3365c'
KEEP = ['pro_weekly','pro_monthly','pro_yearly','pro_yearly_discount',
        'pro_lifetime','pro_lifetime_discount']

# ---------- Apple ----------
ASC = 'https://api.appstoreconnect.apple.com'
def asc_token():
    now = int(time.time())
    return jwt.encode({'iss': os.environ['ASC_ISSUER_ID'], 'iat': now,
                       'exp': now + 900, 'aud': 'appstoreconnect-v1'},
                      os.environ['ASC_KEY_P8'], algorithm='ES256',
                      headers={'kid': os.environ['ASC_KEY_ID'], 'typ': 'JWT'})
def asc(method, path, **params):
    r = requests.request(method, ASC + path,
                         headers={'Authorization': 'Bearer ' + asc_token()},
                         params=params or None, timeout=60)
    print('ASC', method, path, '->', r.status_code)
    if r.status_code >= 300:
        print('  ERROR', r.text[:600])
    return r.status_code, (r.json() if r.text else {})
def asc_iaps(app_id):
    out, url = [], f'/v1/apps/{app_id}/inAppPurchasesV2'
    while url:
        s, d = asc('GET', url, limit=200)
        if s >= 300: break
        out += d.get('data', [])
        nxt = (d.get('links') or {}).get('next')
        url = nxt.replace(ASC, '') if nxt else None
    return out
def apple(app_id, apply):
    iaps = asc_iaps(app_id)
    for i in iaps:
        a = i['attributes']
        print('APPLE_IAP', a.get('productId'), a.get('state'), i['id'])
    legacy = [i for i in iaps if i['attributes'].get('productId') == LEGACY]
    if not legacy:
        print('APPLE legacy absent'); return True
    ok = True
    for i in legacy:
        state = i['attributes'].get('state')
        if state != 'READY_TO_SUBMIT':
            print('APPLE GUARD STOP state=', state); ok = False; continue
        if apply:
            s, _ = asc('DELETE', f"/v2/inAppPurchases/{i['id']}")
            print('APPLE_DELETE', LEGACY, i['id'], s)
            ok = ok and s < 300
    return ok

# ---------- Play ----------
def play_session():
    c = service_account.Credentials.from_service_account_file(
        'play-sa.json', scopes=['https://www.googleapis.com/auth/androidpublisher'])
    return AuthorizedSession(c)
PB = f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PKG}'
def play(s, apply):
    r = s.get(PB + '/oneTimeProducts'); print('PLAY OTPS', r.status_code)
    otps = r.json().get('oneTimeProducts', []) if r.ok else []
    for x in otps:
        print('PLAY_OTP', x['productId'],
              [(p.get('purchaseOptionId'), p.get('state')) for p in x.get('purchaseOptions', [])])
    r = s.get(PB + '/subscriptions'); print('PLAY SUBS', r.status_code)
    for x in (r.json().get('subscriptions', []) if r.ok else []):
        print('PLAY_SUB', x['productId'],
              [(b.get('basePlanId'), b.get('state')) for b in x.get('basePlans', [])])
    legacy = [x for x in otps if x['productId'] == LEGACY]
    if not legacy:
        print('PLAY legacy absent'); return True
    states = [p.get('state') for x in legacy for p in x.get('purchaseOptions', [])]
    if not states or any(st != 'DRAFT' for st in states):
        print('PLAY GUARD STOP states=', states); return False
    if not apply:
        return True
    r = s.delete(f'{PB}/oneTimeProducts/{LEGACY}')
    print('PLAY_DELETE', LEGACY, r.status_code, r.text[:600])
    return r.ok

# ---------- RevenueCat ----------
RC = 'https://api.revenuecat.com/v2'
def rc(method, path):
    r = requests.request(method, RC + path, timeout=60, headers={
        'Authorization': 'Bearer ' + os.environ['REVENUECAT_DEV_KEY'],
        'Content-Type': 'application/json'})
    print('RC', method, path, '->', r.status_code)
    if r.status_code >= 300:
        print('  ERROR', r.text[:600])
    return r.status_code, (r.json() if r.text else {})
def rc_list(path):
    items, url = [], path + '?limit=100'
    while url:
        s, d = rc('GET', url)
        if s >= 300: break
        items += d.get('items', [])
        nxt = d.get('next_page')
        url = nxt.replace('/v2', '', 1) if nxt else None
    return items
def revenuecat(apply):
    products = rc_list(f'/projects/{RC_PROJECT}/products')
    for p in products:
        print('RC_PRODUCT', p.get('store_identifier'), p.get('type'),
              p.get('state'), p['id'])
    legacy = [p for p in products if p.get('store_identifier') == LEGACY]
    if not legacy:
        print('RC legacy absent'); return True
    # attachment check
    attached = set()
    for e in rc_list(f'/projects/{RC_PROJECT}/entitlements'):
        for x in rc_list(f"/projects/{RC_PROJECT}/entitlements/{e['id']}/products"):
            attached.add(x.get('id') or x.get('product_id'))
    for o in rc_list(f'/projects/{RC_PROJECT}/offerings'):
        for pkg in rc_list(f"/projects/{RC_PROJECT}/offerings/{o['id']}/packages"):
            for x in rc_list(f"/projects/{RC_PROJECT}/packages/{pkg['id']}/products"):
                attached.add(x.get('product_id') or x.get('id')
                             or (x.get('product') or {}).get('id'))
    ok = True
    for p in legacy:
        if p['id'] in attached:
            print('RC GUARD STOP attached', p['id']); ok = False; continue
        if apply:
            s, _ = rc('DELETE', f"/projects/{RC_PROJECT}/products/{p['id']}")
            print('RC_DELETE', LEGACY, p['id'], s)
            if s >= 300:
                s2, _ = rc('POST', f"/projects/{RC_PROJECT}/products/{p['id']}/actions/archive")
                print('RC_ARCHIVE_FALLBACK', p['id'], s2)
                ok = ok and s2 < 300
            else:
                ok = ok and True
    return ok

def main():
    apply = MODE == 'apply'
    s, d = asc('GET', '/v1/apps', **{'filter[bundleId]': BUNDLE})
    apps = d.get('data', [])
    if not apps:
        print('APP NOT FOUND'); return 1
    app_id = apps[0]['id']
    print('APP', app_id, BUNDLE, 'mode=', MODE)
    print('== BEFORE ==')
    ok1 = apple(app_id, apply)
    sess = play_session()
    ok2 = play(sess, apply)
    ok3 = revenuecat(apply)
    print('== READBACK ==')
    apple(app_id, False); play(sess, False); revenuecat(False)
    print('RESULT', 'ok' if (ok1 and ok2 and ok3) else 'guard_or_failure')
    return 0 if (ok1 and ok2 and ok3) else 1

if __name__ == '__main__':
    sys.exit(main())
