import json,os,re,glob,sys,collections
from judge import *
import importlib
def zaps(apps,home):
    d=json.load(open('cask.json')); out={}
    byapp=collections.defaultdict(list)
    for c in d:
        for a in c['artifacts']:
            for x in a.get('app',[]) or []:
                if isinstance(x,str): byapp[os.path.basename(x).lower()].append(c)
    def lst(x): return x if isinstance(x,list) else [x] if x else []
    for p in apps:
        cs=byapp.get(os.path.basename(p.path).lower(),[]) if p.path else []
        cs=[c for c in cs if '@' not in c['token']] or cs
        if not cs: continue
        paths=set()
        for c in cs[:1]:
            for a in c['artifacts']:
                for k in('zap','uninstall'):
                    for z in lst(a.get(k)):
                        if not isinstance(z,dict): continue
                        for key in('trash','delete','rmdir'):
                            for q in lst(z.get(key)):
                                q=re.sub(r"\{([^}]*)\}",lambda m:"\0"+m.group(1)+"\0",q)
                                qs=[q]
                                while any("\0" in y for y in qs):
                                    n=[]
                                    for y in qs:
                                        if "\0" in y:
                                            a0,b0,c0=y.split("\0",2)
                                            n+= [a0+o+c0 for o in b0.split(",")]
                                        else: n.append(y)
                                    qs=n
                                for y in qs: paths|=set(glob.glob(os.path.expanduser(y)))
        out[p.id]=(cs[0]['token'],{x for x in paths if not x.startswith('/Applications')})
    return out
if __name__=="__main__":
    j=Judge(json.load(open('facts.json'))); z=zaps(j.apps,j.H)
    old={r['app'][0]:set(r['left']) for r in json.load(open('old.json'))}
    known={u['path'] for u in j.units}; T=collections.Counter()
    def kept(path):
        for u in j.units:
            if u['path']==path: v,ss=j.verdict(u); return f"{v}: "+",".join(f"{x[1]!r} {x[0]:.0f}" for x in ss[:3])
        return "oʻqilmagan"
    for p in sorted([p for p in j.apps if p.kind=='app'],key=lambda p:p.name.lower()):
        o=set()
        for q in [p.path]+p.also: o|=old.get(q,set())
        m={u['path'] for u,s in j.claims(p)}; tk,zz=z.get(p.id,('-',set()))
        inside=lambda x: any(x==y or x.startswith(y+'/') or y.startswith(x+'/') for y in m)
        miss=[x for x in zz if not inside(x)]
        T['old']+=len(o); T['new']+=len(m); T['temp']+=sum('/var/folders' in x for x in m); T['zap']+=len(zz); T['zapmiss']+=len(miss)
        if tk!='-': T['zapapps']+=1; T['new_z']+=len(m); T['old_z']+=len(o); T['zap_notold']+=len([x for x in zz if x not in o])
        print(f"{p.name[:26]:26} old {len(o):3} new {len(m):3} zap {len(zz):3}")
        for x in miss: print("       zap'da bor, menda yoʻq:",j.rel(x) if hasattr(j,'rel') else x.replace(j.H+'/',''),'|',kept(x))
        for x in o: 
            if not inside(x): print("       hozirgi Cubeam topgan, menda yoʻq:",x.replace(j.H+'/',''),'|',kept(x))
    print(T)
