#!/usr/bin/env python3
"""Inspect/create/activate Play products pro_weekly/monthly/yearly/lifetime.
Prices US base weekly 1.99 monthly 3.99 yearly 19.99 yearly_discount 12.99 lifetime 49.99 lifetime_discount 29.99;
regional prices via pricing:convertRegionPrices. Modes: inspect|apply.
Never submits for review (product APIs are separate from edits)."""
import json,sys
from google.oauth2 import service_account
from google.auth.transport.requests import AuthorizedSession
pkg=sys.argv[1] if len(sys.argv)>1 else 'com.roidnet.home.cleaning.rotation'
mode=sys.argv[2] if len(sys.argv)>2 else 'inspect'
c=service_account.Credentials.from_service_account_file('play-sa.json',scopes=['https://www.googleapis.com/auth/androidpublisher'])
s=AuthorizedSession(c)
B=f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{pkg}'
TARGETS={'pro_weekly':1.99,'pro_monthly':3.99,'pro_yearly':19.99,'pro_yearly_discount':12.99,'pro_lifetime':49.99,'pro_lifetime_discount':29.99}
PERIODS={'pro_weekly':'P1W','pro_monthly':'P1M','pro_yearly':'P1Y','pro_yearly_discount':'P1Y'}
TITLES={'pro_weekly':('Pro Weekly','Unlock every room and checklist for a week'),'pro_monthly':('Pro Monthly','Unlock every room and checklist for a month'),'pro_yearly':('Pro Yearly','Unlock every room and checklist for a year'),'pro_yearly_discount':('Pro Yearly Discount','Unlock every room and checklist for a year at a discount'),'pro_lifetime':('Pro Lifetime','Unlock every room and checklist forever'),'pro_lifetime_discount':('Pro Lifetime Discount','Unlock every room and checklist forever at a discount')}
def money(v,cur='USD'):
    u=int(v); n=int(round((v-u)*1e9)); q={'currencyCode':cur,'units':str(u)}
    if n: q['nanos']=n
    return q
def val(p): return int(p.get('units','0'))+p.get('nanos',0)/1e9 if p else None
def convert(usd):
    r=s.post(B+'/pricing:convertRegionPrices',json={'price':money(usd)})
    print('CONVERT',usd,r.status_code, r.text[:500] if not r.ok else '')
    if not r.ok: return {},None
    d=r.json(); return d.get('convertedRegionPrices',{}),d.get('convertedOtherRegionsPrice',{})
def inspect():
    r=s.get(B+'/subscriptions'); print('SUBS',r.status_code)
    subs={x['productId']:x for x in (r.json().get('subscriptions',[]) if r.content else [])} if r.ok else {}
    for pid,x in subs.items():
        for bp in x.get('basePlans',[]):
            rc={c2['regionCode']:val(c2.get('price')) for c2 in bp.get('regionalConfigs',[]) if c2['regionCode']=='US'}
            print('SUB',pid,bp['basePlanId'],bp.get('state'),'US=',rc.get('US'),'regions=',len(bp.get('regionalConfigs',[])))
    r=s.get(B+'/oneTimeProducts'); print('OTPS',r.status_code)
    otps={x['productId']:x for x in (r.json().get('oneTimeProducts',[]) if r.content else [])} if r.ok else {}
    for pid,x in otps.items():
        for po in x.get('purchaseOptions',[]):
            rc={c2['regionCode']:val(c2.get('price')) for c2 in po.get('regionalPricingAndAvailabilityConfigs',[]) if c2['regionCode']=='US'}
            print('OTP',pid,po.get('purchaseOptionId'),po.get('state'),'US=',rc.get('US'),'regions=',len(po.get('regionalPricingAndAvailabilityConfigs',[])))
    return subs,otps
subs,otps=inspect()
if mode!='apply': sys.exit(0)
ok=True
for suf in ('pro_weekly','pro_monthly','pro_yearly','pro_yearly_discount'):
    pid=suf
    if pid in subs:
        print(suf,'exists')
        for bp in subs[pid].get('basePlans',[]):
            if bp.get('state')!='ACTIVE':
                r=s.post(f"{B}/subscriptions/{pid}/basePlans/{bp['basePlanId']}:activate",json={})
                print(' ACTIVATE',bp['basePlanId'],r.status_code,r.text[:500]); ok=ok and r.ok
        continue
    conv,other=convert(TARGETS[suf])
    regional=[{'regionCode':rc,'newSubscriberAvailability':True,'price':(price.get('price') if isinstance(price,dict) and 'price' in price else price)} for rc,price in conv.items()]
    if not any(x['regionCode']=='US' for x in regional):
        regional.append({'regionCode':'US','newSubscriberAvailability':True,'price':money(TARGETS[suf])})
    title,desc=TITLES[suf]
    body={'productId':pid,'listings':[{'languageCode':'en-US','title':title,'description':desc,'benefits':['Unlock every room and checklist']},{'languageCode':'ar','title':title,'description':desc,'benefits':['Unlock every room and checklist']}],'basePlans':[{'basePlanId':suf.replace('pro_','').replace('_','-'),'autoRenewingBasePlanType':{'billingPeriodDuration':PERIODS[suf],'gracePeriodDuration':'P3D','resubscribeState':'RESUBSCRIBE_STATE_ACTIVE'},'regionalConfigs':regional,'otherRegionsConfig':{'usdPrice':(other or {}).get('usdPrice',money(TARGETS[suf])),'eurPrice':(other or {}).get('eurPrice',money(round(TARGETS[suf]*0.92,2),'EUR')),'newSubscriberAvailability':True}}]}
    r=s.post(B+'/subscriptions',params={'productId':pid,'regionsVersion.version':'2026/01'},json=body)
    print('CREATE_SUB',pid,r.status_code,r.text[:1000]); ok=ok and r.ok
    if r.ok:
        bp_id=suf.replace('pro_','').replace('_','-')
        r=s.post(f'{B}/subscriptions/{pid}/basePlans/{bp_id}:activate',json={})
        print(' ACTIVATE',bp_id,r.status_code,r.text[:500]); ok=ok and r.ok
for suf in ('pro_lifetime','pro_lifetime_discount'):
    pid=suf
    if pid in otps:
        print(suf,'exists')
        for po in otps[pid].get('purchaseOptions',[]):
            if po.get('state')!='ACTIVE':
                r=s.post(f"{B}/oneTimeProducts/{pid}/purchaseOptions:batchUpdateStates",json={'requests':[{'activatePurchaseOptionRequest':{'packageName':pkg,'productId':pid,'purchaseOptionId':po['purchaseOptionId']}}]})
                print(' ACTIVATE_OTP batchUpdateStates',po['purchaseOptionId'],r.status_code,r.text[:800]); ok=ok and r.ok
        continue
    conv,other=convert(TARGETS[suf])
    regional=[{'regionCode':rc,'price':(price.get('price') if isinstance(price,dict) and 'price' in price else price),'availability':'AVAILABILITY_AVAILABLE'} for rc,price in conv.items()]
    if not any(x['regionCode']=='US' for x in regional):
        regional.append({'regionCode':'US','price':money(TARGETS[suf]),'availability':'AVAILABILITY_AVAILABLE'})
    title,desc=TITLES[suf]
    body={'packageName':pkg,'productId':pid,'listings':[{'languageCode':'en-US','title':title,'description':desc},{'languageCode':'ar','title':title,'description':desc}],'purchaseOptions':[{'purchaseOptionId':'buy','buyOption':{'legacyCompatible':True},'regionalPricingAndAvailabilityConfigs':regional,'newRegionsConfig':{'usdPrice':(other or {}).get('usdPrice',money(TARGETS[suf])),'eurPrice':(other or {}).get('eurPrice',money(round(TARGETS[suf]*0.92,2),'EUR')),'availability':'AVAILABILITY_AVAILABLE'}}]}
    r=s.patch(f'{B}/onetimeproducts/{pid}',params={'allowMissing':'true','updateMask':'listings,purchaseOptions','regionsVersion.version':'2026/01'},json=body)
    print('CREATE_OTP',pid,r.status_code,r.text[:1000]); ok=ok and r.ok
    if r.ok:
        r=s.post(f"{B}/oneTimeProducts/{pid}/purchaseOptions:batchUpdateStates",json={'requests':[{'activatePurchaseOptionRequest':{'packageName':pkg,'productId':pid,'purchaseOptionId':'buy'}}]})
        print(' ACTIVATE_OTP buy',r.status_code,r.text[:500]); ok=ok and r.ok
inspect()
print('RESULT','ok' if ok else 'failures')
sys.exit(0 if ok else 1)
