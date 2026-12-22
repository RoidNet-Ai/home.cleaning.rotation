#!/usr/bin/env python3
"""ASC screenshots/localization assets.
Modes: inspect | apply-iphone | apply-ipad | apply-footer | apply-metadata | apply-all
inspect: screenshot sets per locale (read-only).
apply-iphone: upload 10 designed iPhone screenshots per locale (en/ar).
apply-ipad: if APP_IPAD_PRO_3GEN_129 set missing/short per locale, generate
  2048x2732 framed images from the locale designed iPhone set (en/ar),
  upload 10. TARGETED_DEVICE_FAMILY is 1,2 so iPad set required.
apply-metadata: version/appInfo localizations, copyright, MANUAL release.
apply-footer: append labeled Terms of Use (EULA)+Privacy footer to every
  version localization description missing it (EULA rejection lesson).
Never submits for review."""
import os,sys,time,json,glob,hashlib,io
import jwt,requests
MODE=sys.argv[1] if len(sys.argv)>1 else 'inspect'
API='https://api.appstoreconnect.apple.com'
BUNDLE=os.environ.get('BUNDLE_ID','com.roidnet.home.cleaning.rotation')
FOOTER="\n\nTerms of Use (EULA): https://roidnet.com/links/app-terms.html\nPrivacy Policy: https://roidnet.com/links/app-privacy.html"
def token():
    now=int(time.time())
    return jwt.encode({'iss':os.environ['ASC_ISSUER_ID'],'iat':now,'exp':now+900,'aud':'appstoreconnect-v1'},os.environ['ASC_KEY_P8'],algorithm='ES256',headers={'kid':os.environ['ASC_KEY_ID'],'typ':'JWT'})
def call(method,path,body=None,**params):
    h={'Authorization':'Bearer '+token()}
    if body is not None: h['Content-Type']='application/json'
    r=requests.request(method,API+path,headers=h,params=params or None,json=body,timeout=120)
    d=r.json() if r.content else {}
    print(method,path,'->',r.status_code,flush=True)
    if r.status_code>=300: print(json.dumps(d)[:1500],flush=True)
    return r.status_code,d
def getall(path,**params):
    out,url,first=[],path,True
    while url:
        if first: _,d=call('GET',url,**params); first=False
        else: d=requests.get(url,headers={'Authorization':'Bearer '+token()},timeout=60).json()
        out+=d.get('data',[]); url=(d.get('links') or {}).get('next')
    return out
def app_version():
    app=getall('/v1/apps',**{'filter[bundleId]':BUNDLE})[0]
    vers=getall(f"/v1/apps/{app['id']}/appStoreVersions",**{'filter[platform]':'IOS','limit':20})
    ver=next((v for v in vers if v['attributes'].get('versionString')=='1.0'),vers[0] if vers else None)
    print('APP',app['id'],'VERSION',ver['attributes'].get('versionString'),ver['attributes'].get('appStoreState'),'releaseType=',ver['attributes'].get('releaseType'))
    return app,ver
def locs(ver):
    return {l['attributes']['locale']:l for l in getall(f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations",**{'limit':50})}
def sets(loc_id):
    out={}
    for s in getall(f"/v1/appStoreVersionLocalizations/{loc_id}/appScreenshotSets",**{'limit':50}):
        shots=getall(f"/v1/appScreenshotSets/{s['id']}/appScreenshots",**{'limit':50})
        out[s['attributes'].get('screenshotDisplayType')]=(s,shots)
    return out
def inspect(app,ver):
    for locale,loc in sorted(locs(ver).items()):
        ss=sets(loc['id'])
        print('LOC',locale,{k:(len(v[1]),{ (sh['attributes'].get('assetDeliveryState') or {}).get('state') for sh in v[1]}) for k,v in ss.items()} or 'NO_SETS')
def upload_shot(set_id,filename,data):
    st,d=call('POST','/v1/appScreenshots',{'data':{'type':'appScreenshots','attributes':{'fileName':filename,'fileSize':len(data)},'relationships':{'appScreenshotSet':{'data':{'type':'appScreenshotSets','id':set_id}}}}})
    if st>=300: return False
    shot=d['data']
    for op in shot['attributes'].get('uploadOperations',[]):
        off,ln=op['offset'],op['length']
        headers={h['name']:h['value'] for h in op.get('requestHeaders',[])}
        r=requests.request(op['method'],op['url'],headers=headers,data=data[off:off+ln],timeout=300)
        print(' chunk',off,ln,'->',r.status_code)
        if r.status_code>=300: print(r.text[:500]); return False
    st,d=call('PATCH',f"/v1/appScreenshots/{shot['id']}",{'data':{'type':'appScreenshots','id':shot['id'],'attributes':{'uploaded':True,'sourceFileChecksum':hashlib.md5(data).hexdigest()}}})
    return st<300
def ensure_set(loc_id,dtype):
    ss=sets(loc_id)
    if dtype in ss: return ss[dtype]
    st,d=call('POST','/v1/appScreenshotSets',{'data':{'type':'appScreenshotSets','attributes':{'screenshotDisplayType':dtype},'relationships':{'appStoreVersionLocalization':{'data':{'type':'appStoreVersionLocalizations','id':loc_id}}}}})
    if st>=300: return None,[]
    return d['data'],[]
def dtype_for(w,h):
    return {(1290,2796):'APP_IPHONE_67',(1320,2868):'APP_IPHONE_67',(1179,2556):'APP_IPHONE_61',(2048,2732):'APP_IPAD_PRO_3GEN_129',(2064,2752):'APP_IPAD_PRO_3GEN_129'}.get((w,h))
def read_meta(folder,name):
    p=f'fastlane/metadata/ios/{folder}/{name}'
    return open(p,encoding='utf-8').read().strip() if os.path.exists(p) else None

def apply_iphone(app,ver):
    src={'en-US':sorted(glob.glob('fastlane/screenshots/en-US/designed/*.png')),
         'ar-SA':sorted(glob.glob('fastlane/screenshots/ar-SA/designed/*.png'))}
    for k in src: src[k]=[x for x in src[k] if os.path.basename(x)[0].isdigit()][:10]
    ok=True
    for locale,loc in sorted(locs(ver).items()):
        files=src.get(locale,[])
        if len(files)<10: print('BLOCKER iphone src',locale,len(files)); ok=False; continue
        # display type by size: designed set is 1290x2796 (APP_IPHONE_67)
        from PIL import Image
        w,h=Image.open(files[0]).size
        dt=dtype_for(w,h) or 'APP_IPHONE_67'
        print('IPHONE',locale,w,h,dt)
        sset,shots=ensure_set(loc['id'],dt)
        if sset is None: ok=False; continue
        cur=len(shots)
        print('IPHONE existing',locale,cur)
        for path in files[cur:10]:
            ok=upload_shot(sset['id'],os.path.basename(path),open(path,'rb').read()) and ok
    inspect(app,ver)
    return 0 if ok else 1

def apply_ipad(app,ver):
    from PIL import Image
    src={'en-US':sorted(glob.glob('fastlane/screenshots/en-US/designed/*.png')),
         'ar-SA':sorted(glob.glob('fastlane/screenshots/ar-SA/designed/*.png'))}
    # designed dirs also contain header/search; keep numbered only
    for k in src: src[k]=[f for f in src[k] if os.path.basename(f)[0].isdigit()][:10]
    ok=True
    for locale,loc in sorted(locs(ver).items()):
        ss=sets(loc['id']); cur=len(ss.get('APP_IPAD_PRO_3GEN_129',(None,[]))[1])
        print('IPAD',locale,'existing=',cur,'src=',len(src.get(locale,[])))
        if cur>=10: continue
        files=src.get(locale,[])
        if len(files)<10: print('BLOCKER no ipad source for',locale); ok=False; continue
        sset,shots=ensure_set(loc['id'],'APP_IPAD_PRO_3GEN_129')
        if sset is None: ok=False; continue
        for f in files[cur:10]:
            im=Image.open(f).convert('RGB')
            canvas=Image.new('RGB',(2048,2732),(13,27,42))
            scale=min(1500/im.width,2400/im.height)
            im2=im.resize((int(im.width*scale),int(im.height*scale)))
            canvas.paste(im2,((2048-im2.width)//2,(2732-im2.height)//2))
            buf=io.BytesIO(); canvas.save(buf,format='PNG')
            print(' IPAD_UPLOAD',locale,f,buf.tell())
            ok=upload_shot(sset['id'],'ipad-'+os.path.basename(f),buf.getvalue()) and ok
    inspect(app,ver)
    return 0 if ok else 1
def apply_footer(app,ver):
    ok=True
    for locale,loc in sorted(locs(ver).items()):
        desc=loc['attributes'].get('description') or ''
        print('FOOTER_CHECK',locale,'terms=','app-terms' in desc,'privacy=','app-privacy' in desc,'len=',len(desc))
        if 'app-terms' in desc and 'app-privacy' in desc: continue
        st,d=call('PATCH',f"/v1/appStoreVersionLocalizations/{loc['id']}",{'data':{'type':'appStoreVersionLocalizations','id':loc['id'],'attributes':{'description':desc.rstrip()+FOOTER}}})
        print(' FOOTER_PATCH',locale,st); ok=ok and st<300
    return 0 if ok else 1
def apply_metadata(app,ver):
    ok=True
    # Copyright + manual release on the version itself.
    st,d=call('PATCH',f"/v1/appStoreVersions/{ver['id']}",{'data':{'type':'appStoreVersions','id':ver['id'],'attributes':{'copyright':'2026 RoidNet','releaseType':'AFTER_APPROVAL'}}})
    print('VERSION_COPYRIGHT_MANUAL',st); ok=ok and st<300
    infos=getall(f"/v1/apps/{app['id']}/appInfos")
    ilocs={}
    if infos:
        ilocs={l['attributes']['locale']:l for l in getall(f"/v1/appInfos/{infos[0]['id']}/appInfoLocalizations",**{'limit':50})}
    for locale,folder in (('en-US','en-US'),('ar-SA','ar-SA')):
        L=locs(ver)
        if locale not in L:
            st,d=call('POST','/v1/appStoreVersionLocalizations',{'data':{'type':'appStoreVersionLocalizations','attributes':{'locale':locale},'relationships':{'appStoreVersion':{'data':{'type':'appStoreVersions','id':ver['id']}}}}})
            print('META_CREATE_LOC',locale,st)
            if st>=300: ok=False; continue
            L[locale]=d['data']
        desc=read_meta(folder,'description.txt') or ''
        if 'app-terms' not in desc: desc+=FOOTER
        attrs={'description':desc,'keywords':read_meta(folder,'keywords.txt'),'supportUrl':read_meta(folder,'support_url.txt') or 'https://roidnet.com/','marketingUrl':read_meta(folder,'marketing_url.txt') or 'https://roidnet.com/'}
        promo=read_meta(folder,'promotional_text.txt')
        if promo: attrs['promotionalText']=promo
        st,d=call('PATCH',f"/v1/appStoreVersionLocalizations/{L[locale]['id']}",{'data':{'type':'appStoreVersionLocalizations','id':L[locale]['id'],'attributes':attrs}})
        print('META_PATCH',locale,st,'desc_len=',len(desc)); ok=ok and st<300
        iattrs={'name':read_meta(folder,'name.txt'),'subtitle':read_meta(folder,'subtitle.txt'),'privacyPolicyUrl':read_meta(folder,'privacy_url.txt') or 'https://roidnet.com/links/app-privacy.html'}
        if locale in ilocs:
            st,d=call('PATCH',f"/v1/appInfoLocalizations/{ilocs[locale]['id']}",{'data':{'type':'appInfoLocalizations','id':ilocs[locale]['id'],'attributes':iattrs}})
            print('APPINFO_PATCH',locale,st,iattrs); ok=ok and st<300
        elif infos:
            st,d=call('POST','/v1/appInfoLocalizations',{'data':{'type':'appInfoLocalizations','attributes':dict(iattrs,locale=locale),'relationships':{'appInfo':{'data':{'type':'appInfos','id':infos[0]['id']}}}}})
            print('APPINFO_CREATE',locale,st); ok=ok and st<300
    # Independent read-back
    st,d=call('GET',f"/v1/appStoreVersions/{ver['id']}")
    a=(d.get('data') or {}).get('attributes') or {}
    print('VERIFY_VERSION copyright=',a.get('copyright'),'releaseType=',a.get('releaseType'),'state=',a.get('appStoreState'))
    for locale,loc in sorted(locs(ver).items()):
        at=loc['attributes']; print('VERIFY_LOC',locale,'desc_len=',len(at.get('description') or ''),'terms=','app-terms' in (at.get('description') or ''),'privacy=','app-privacy' in (at.get('description') or ''),'support=',at.get('supportUrl'),'marketing=',at.get('marketingUrl'),'promo_len=',len(at.get('promotionalText') or ''))
    if infos:
        for l in getall(f"/v1/appInfos/{infos[0]['id']}/appInfoLocalizations",**{'limit':50}):
            at=l['attributes']; print('VERIFY_APPINFO',at.get('locale'),at.get('name'),at.get('subtitle'),at.get('privacyPolicyUrl'))
    return 0 if ok else 1
def main():
    app,ver=app_version()
    inspect(app,ver)
    if MODE=='inspect': return 0
    if MODE=='apply-iphone': return apply_iphone(app,ver)
    if MODE=='apply-ipad': return apply_ipad(app,ver)
    if MODE=='apply-footer': return apply_footer(app,ver)
    if MODE=='apply-metadata': return apply_metadata(app,ver)
    if MODE=='apply-all':
        rc=apply_metadata(app,ver); rc=apply_iphone(app,ver) or rc; rc=apply_ipad(app,ver) or rc; rc=apply_footer(app,ver) or rc; return rc
    print('unknown mode',MODE); return 2
if __name__=='__main__': sys.exit(main())
