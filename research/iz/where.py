"""Where does it stay silent when the names are hidden? And could a nameless thing lie there at all?"""
from judge import *
j=Judge(json.load(open("facts.json"))); T=collections.defaultdict(collections.Counter); miss=collections.Counter(); none=[]
for u in j.units:
    if u["depth"]>0 or j.apple(u): continue
    t=j.sure(u)
    if not t: continue
    d=os.path.basename(os.path.dirname(u["path"])); d="home" if u["r"].startswith(".") and "/" not in u["r"] else d
    s=[x for x in j.weigh(u,off=("proof","maker")) if x[1].kind in("app","elsewhere","ghost")]
    ok="topdi" if s and s[0][0]>=5 and s[0][1] is t else "xato" if s and s[0][0]>=5 else "jim"
    T[d][ok]+=1
    if ok=="jim" and d in("Application Support","Caches","Logs","home","LaunchAgents","T","C"):
        k=[x for x in s if x[1] is t]; none.append((d,u["r"][-60:],t,f"{k[0][0]:.0f}" if k else "-",[f"{y[1]} {y[0]:.0f}" for y in k[0][2].values()] if k else [], "belgisiz" if not u.get("marks") else "",f"{s[0][1]!r} {s[0][0]:.0f}" if s else ""))
for d,c in sorted(T.items(),key=lambda x:-sum(x[1].values())): n=sum(c.values()); print(f"{d[:24]:24} {n:4} topdi {c['topdi']:3} ({c['topdi']/n:.0%}) jim {c['jim']:3} xato {c['xato']}")
free=[d for d in T if d in("Application Support","Caches","Logs","home","T","C")]
a=sum(T[d]["topdi"] for d in free); n=sum(sum(T[d].values()) for d in free); print(f"nomsiz narsa yotishi mumkin boʻlgan joylar: {n} tadan {a} ({a/n:.0%})")
for x in none[:45]: print("  ",*x)
