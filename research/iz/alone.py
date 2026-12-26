"""The hardest question: an app the algorithm does not know is here. Would it give that app's files to a neighbour?"""
from judge import *
from multiprocessing import Pool
f=json.load(open("facts.json"))
def one(a):
    i,paths=a; g=json.loads(json.dumps(f)); g["programs"]=[p for p in g["programs"] if p["id"]!=i]; j=Judge(g); r=[]
    for u in j.units:
        if u["path"] in paths and u["depth"]==0:
            v,s=j.verdict(u); w=v=="app" and s[0][1].kind=="app"
            r.append((v if not w else "wrong",i,u["r"],repr(s[0][1]) if s else "",[x[1] for x in s[0][2].values()] if s else ""))
    return r
if __name__=="__main__":
    whole=Judge(json.load(open("facts.json"))); truth=collections.defaultdict(set)
    for u in whole.units:
        if u["depth"]==0 and not whole.apple(u):
            t=whole.sure(u)
            if t and t.kind=="app": truth[t.id].add(u["path"])
    with Pool(6) as p: rows=[x for r in p.map(one,truth.items()) for x in r]
    c=collections.Counter(x[0] for x in rows); n=len(rows)
    print(f"{len(truth)} ta dastur navbat bilan yashirildi, {n} ta fayl: qoʻshnisiga berib yuborildi {c['wrong']} ({c['wrong']/n:.1%}), qolgani {dict(c)}")
    for x in rows:
        if x[0]=="wrong": print("   ",*x[1:])
