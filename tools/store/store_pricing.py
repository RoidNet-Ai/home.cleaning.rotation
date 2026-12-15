#!/usr/bin/env python3
"""Apply decided US-base prices (2026-12-15 competitor study) to Play.
weekly $1.99, monthly $3.99, yearly $19.99, yearly_discount $12.99, lifetime $49.99, lifetime_discount $29.99.
Other Play regions scaled by USD ratio. Apple pricing is applied by
tools/ios/asc_iap_align.py (USA price point + equalizations).
Modes: inspect | apply. Never submits for review."""
import json,os,sys,subprocess
mode=sys.argv[1] if len(sys.argv)>1 else 'inspect'
targets={'pro_weekly':{'USD':1.99},'pro_monthly':{'USD':3.99},'pro_yearly':{'USD':19.99},'pro_yearly_discount':{'USD':12.99},'pro_lifetime':{'USD':49.99},'pro_lifetime_discount':{'USD':29.99}}
# Reuse proven .github/play_pricing.py (ported from sibling app).
sa=os.environ.get('PLAY_SA_JSON','')
if sa and not os.path.exists('play-sa.json'):
    open('play-sa.json','w').write(sa)
pkg=os.environ.get('PACKAGE_NAME','com.roidnet.home.cleaning.rotation')
r=subprocess.run([sys.executable,'.github/play_pricing.py',pkg,mode,json.dumps(targets)])
sys.exit(r.returncode)
