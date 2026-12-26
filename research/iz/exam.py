"""How often is it right when a trace is hidden? The certain owner is known from its own inner name; everything that rests on names of that kind is hidden, and the rest has to find the owner alone."""
from judge import *
import sys
def run(j,hide,label,floor=5,show=0):
    ok=bad=none=0; wrong=[]
    for u in j.units:
        if u["depth"]>0 or j.apple(u): continue
        t=j.sure(u)
        if not t: continue
        s=[x for x in j.weigh(u,off=hide) if x[1].kind in("app","elsewhere","ghost")]
        top=[x for x in s if x[0]>=floor]
        if not top: none+=1
        elif top[0][1] is t: ok+=1
        else: bad+=1; wrong.append((u,t,top[0]))
    n=ok+bad+none; print(f"{label:44} {n} ta: topdi {ok} ({ok/n:.0%}), topolmadi {none} ({none/n:.0%}), adashdi {bad} ({bad/n:.1%})")
    for u,t,x in wrong[:show]: print("    ",u["r"][:70],"| rost:",t,"| aytdi:",x[1],f"{x[0]:.0f}",[y[1] for y in x[2].values()])
j=Judge(json.load(open("facts.json")))
for f in(3,5,8): run(j,("proof","maker"),f"ichki nomlar yashirilgan, chegara {f}",f,show=25 if f==5 else 0)
run(j,("proof","maker","code"),"kod ham yashirilgan",5)
run(j,("proof","maker","trace"),"macOS belgilari ham yashirilgan",5)
run(j,("proof","maker","time"),"vaqt ham yashirilgan",5)
