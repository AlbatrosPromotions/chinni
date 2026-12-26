"""Whose is it? Prototype. Reads facts, draws conclusions; touches nothing."""
import json,re,sys,os,math,collections
HELP=set("helper gpu renderer plugin installer shipit launcher agent updater autoupdater menu networking service daemon extension safari binarycookies alerts framework xpc xpcservice login loginitem loginhelper crashpad handler autoupdate privileged tool wake system sparkle widget widgets share quicklook finder findersync intents notificationservice sharemenu".split())
HOSTS={"com.github","io.github","com.gitlab","io.gitlab","com.electron","com.electronjs","com.todesktop","net.sourceforge","com.googlecode","com.install4j","com.yourcompany","com.example","com.company","com.wails","com.webcatalog","org.chromium","uk.co","jp.co","co.uk","com.apple","icloud.com","org.gnu","org.kde","net.java","com.oracle","org.cocoapods","com.unity","unity.defaultcompany"}
TLD=set("com org net io me de ru uz us co app dev company info cx ai fr jp uk eu ch at nl se cc tv so md to fm im is it pl xyz tech software studio art pro live homebrew edu gov cz br ca au in kr cn tw es pt no fi dk be ie il ua kz by abnerworks games ws gg sh be works tools design space one team online cloud systems digital media group unity".split())
W=dict(own=22,helper=18,part=14,sibling=4,borrowed=4,group=18,launch=16,master=16,package=16,declared=16,signer_id=14,team=6,said=9,spoken=9,word=5,name=12,namepart=3,maker=4,open=10,trace=9,time=10,inherit=14)
DAY=86400
def norm(s): return re.sub(r"[^\w]","",s.lower())
def core(n):
    s=n
    for e in(".plist",".savedState",".binarycookies"): 
        if s.endswith(e): s=s[:-len(e)]
    s=re.sub(r"\.[0-9A-F]{8}-[0-9A-F\-]{27}$","",s); s=re.sub(r"\.(?=[A-Za-z0-9]*[A-Z0-9])[A-Za-z0-9]{6}$","",s) if s.count(".")>2 else s
    for _ in 1,2: s=re.sub(r"^group\.","",s); s=re.sub(r"^[A-Z0-9]{10}\.","",s)
    return s.lower()
INNER=re.compile(r"^[a-z][a-z0-9\-]*(\.[a-z0-9\-_ ]+){2,}$")
BADEND=re.compile(r"\.(json|js|txt|log|db|sqlite\w*|lock|yml|toml|sh|conf|cfg|ips|diag|framework|component|driver|bundle|app|kext|zip|dmg|pkg|sock|tmp|py|md|xml|html|dat|bin|asar|node|dylib)$")
EDITIONS=set("beta nightly canary dev alpha preview snapshot insiders edge ce ee pro lite express origin for stable eap global intl cn teams professional readonly isolated next staging debug test trial free setapp mas enterprise community".split())
COMMON=HELP|set("cache caches data app apps settings config desktop mac macos client browser electron emulator storage network logs log temp tmp test main core server shared common default support local java python node web store files file media home user users update downloads documents music photos".split())
def maker(i):
    p=i.split("."); m=".".join(p[:2]); return ".".join(p[:3]) if m in HOSTS else m
def helperlike(s): return all(x in HELP or re.fullmatch(r"[0-9a-f]{6,}|\d+|v\d+",x) or any(x.endswith(h) or x.startswith(h) for h in("helper","updater","installer","launcher","agent","service","extension","daemon")) for x in s.split("."))
class E:
    def __init__(s,id,name,kind,d=None,path=None):
        d=d or {}; s.id=id; s.name=name; s.kind=kind; s.path=path or d.get("path"); s.d=d; m=maker(id)
        ids={i for i in d.get("ids",[])}|{id}; ids|={re.sub(r"^[0-9a-z]{10}\.","",i) for i in ids if re.match(r"^[0-9a-z]{10}\.\w+\.",i)}; s.own={i for i in ids if maker(i)==m or re.sub(r"^[0-9a-z]{10}\.","",i).startswith(m+".")}; s.borrowed=ids-s.own
        s.groups={g.lower() for g in d.get("groups",[])}; s.declared=set(d.get("declared",[])); s.names={norm(n) for n in d.get("names",[])+[name]}-{""}
        s.spoken=set(d.get("spoken",[])); s.words=set(d.get("words",[])); s.team=d.get("team"); s.packages=set(d.get("packages",[])); s.runs={x.lower() for x in d.get("runs",[])}; s.maker=m; s.first=s.last=None; s.also=[]
    def __repr__(s): return getattr(s,"shown",s.name)+("" if s.kind=="app" else f"({s.kind})")
    def ids(s): return s.own|{s.id}
class Judge:
    def __init__(j,f,off=()):
        j.f=f; j.off=set(off); j.H=f["home"]; j.now=f["at"]
        apps={}
        for d in f["programs"]:
            if d["id"] in apps: apps[d["id"]].also.append(d["path"]); a=apps[d["id"]]; b=E(d["id"],d["name"],"app",d); a.own|=b.own; a.words|=b.words; a.spoken|=b.spoken; a.declared|=b.declared; a.names|=b.names
            else: apps[d["id"]]=E(d["id"],d["name"],"app",d)
        j.apps=list(apps.values())
        # apps macOS knows of in other places; parts of one bundle belong together, and a bundle inside an app's folder is that app's
        outer={}
        for i,p in sorted(f["elsewhere"].items(),key=lambda x:len(x[1])):
            if i.startswith("com.apple."): continue
            top=p.split(".app/")[0]+(".app" if ".app/" in p else ""); outer.setdefault(top,[]).append(i)
        for top,ids in outer.items(): j.apps.append(E(min(ids,key=len),os.path.basename(top)[:-4],"elsewhere",{"ids":ids,"names":[]},top))
        j.ofsys={x.lower() for x in f["ofSystem"]}|{x.lower() for d in("/sbin","/bin") for x in os.listdir(d)}; j.sysmakers={maker(x) for x in j.ofsys if x.count(".")>1 and not x.startswith("com.apple")}; j.toolat=f["tools"]; j.tools=set(f["tools"])
        j.units=[]
        def flat(u,up,depth):
            u["up"]=up; u["depth"]=depth; u["name"]=os.path.basename(u["path"]); u["r"]=u["path"][len(j.H)+1:] if u["path"].startswith(j.H+"/") else u["path"]; u["c"]=core(u["name"]); j.units.append(u)
            for c in u.get("parts",[]): flat(c,u,depth+1)
        for u in f["units"]: flat(u,None,0)
        for u in j.units: u["temp"]="/var/folders/" in u["path"]; u["b"]=u["born"]+978307200 if u.get("born") else None; u["m"]=u["changed"]+978307200 if u.get("changed") else None
        j.now=j.now+978307200
        j.index(); j.join(); j.index(); j.find_ghosts(); j.learn(); j.resolve(); j.learn()
        j.memo={}
    def index(j):
        j.byown=collections.defaultdict(list); j.byborrow=collections.defaultdict(list); j.bymaker=collections.defaultdict(list)
        for p in j.apps:
            for i in p.own: j.byown[i].append(p)
            for i in p.borrowed: j.byborrow[i].append(p)
            j.bymaker[p.maker].append(p)
        j.df=collections.Counter(w for p in j.apps for w in p.words); j.dfs=collections.Counter(w for p in j.apps for w in p.spoken)
    def join(j):
        """An app outside the folders for apps is a part of one that is there when that one made the folder it lies in."""
        for e in [p for p in j.apps if p.kind=="elsewhere"]:
            for p in j.apps:
                if p.kind!="app" or p.maker!=e.maker or maker(e.id) in HOSTS: continue
                rest=e.id[len(p.id)+1:] if e.id.startswith(p.id+".") else None
                if rest and rest.split(".")[0] not in EDITIONS: base=[]; e_in=True
                else: e_in=False
                base=[u for u in j.units if u["isFolder"] and e.path.startswith(u["path"]+"/") and u["depth"]<3]
                if any(u["r"] in p.spoken or u["r"] in p.declared or norm(u["name"]) in p.names or any(x in u.get("signers",[]) for x in [(p.team or "")+"/"+p.id]) for u in base) or e.path.startswith(p.path+"/") or e_in:
                    p.own|=e.own; p.borrowed|=e.borrowed; p.names|=e.names; p.parts=getattr(p,"parts",[])+[e.path]; j.apps.remove(e); break
    REPORT=re.compile(r"^(.+?)[_\-](?:[0-9A-F]{8}-[0-9A-F\-]{27}\.plist|\d{4}-\d{2}-\d{2}[-_].*\.(?:ips|diag|crash|spin|hang)(?:\.synced)?|\d{4}-\d{2}-\d{2}-\d{6}.*)$")
    def report(j,u):
        """A crash report is named after the process it is about."""
        up=u["up"]["name"] if u["up"] is not None else os.path.basename(os.path.dirname(u["path"]))
        if up not in("DiagnosticReports","CrashReporter"): return None
        m=j.REPORT.match(u["name"]); return m.group(1).lower() if m else None
    def apple(j,u):
        n=u["name"].lower(); c=u["c"]
        return c.startswith(("com.apple.","is.workflow.","systemgroup.com.apple")) or c=="com.apple" or ".com.apple." in n or n.startswith(("com.apple.","apple"))
    # who is meant by an inner name
    def named(j,c):
        if c in j.byown: return [(p,W["own"],"oʻz nomi") for p in j.byown[c]]
        if c in j.byborrow:
            ps=j.byborrow[c]; return [(p,max(1,W["borrowed"]-math.log2(len(ps))),"qism nomi") for p in ps]
        parts=c.split(".")
        for n in range(len(parts)-1,1,-1):
            k=".".join(parts[:n]); rest=".".join(parts[n:])
            if k in j.byown and n>2 or k in j.byown and any(p.id==k for p in j.byown[k]):
                first=parts[n]
                if first in EDITIONS and not helperlike(first): return [(p,W["sibling"],"yaqin nom") for p in j.byown[k]]
                return [(p,W["helper"] if helperlike(rest) else W["part"],"yordamchi nomi" if helperlike(rest) else "nomining davomi") for p in j.byown[k]]
            if k in j.byborrow: return [(p,1,"qism nomi") for p in j.byborrow[k]]
        return []
    def always(j,u):
        d=os.path.dirname(u["path"]); return u["temp"] and "/C" == d[-2:] or os.path.basename(d) in("HTTPStorages","WebKit","Containers","Application Scripts","Saved Application State","Preferences","Cookies") 
    def find_ghosts(j):
        j.ghosts={}; j.seen=collections.defaultdict(set)
        for u in j.units:
            if u["depth"]==0 and j.always(u): j.seen[u["c"]].add(os.path.dirname(u["path"]))
        for c in [c for c in j.seen]:
            for d in list(j.seen):
                if d.startswith(c+"."): j.seen[c]|=j.seen[d]
        for u in j.units:
            u["ghost"]=None; c=u["c"]
            if u["depth"]>0 or j.apple(u): continue
            always=j.always(u)
            if always and re.fullmatch(r"[a-z0-9\-_]+(\.[a-z0-9\-_ ]+)+",c) and len(j.seen[c])>=2 or always and INNER.match(c) and c.split(".")[0] in TLD: pass
            elif not INNER.match(c) or BADEND.search(c) or c.split(".")[0] not in TLD: continue
            if c in j.ofsys or maker(c) in j.sysmakers: continue
            w=j.named(c)
            if w and w[0][1]>=W["part"]: continue
            if c in j.byborrow or c in j.ofsys: continue
            p=c.split(".")
            while len(p)>3 and helperlike(p[-1]): p.pop()
            while len(p)==3 and p[-1] in HELP and any(True for g in j.ghosts if g.startswith(".".join(p[:2])+".")): break
            k=".".join(p[:3]) if ".".join(p[:2]) not in HOSTS else ".".join(p[:4])
            if len(p)>2 and ".".join(p[:2]) in j.seen and p[0] not in TLD: k=".".join(p[:2])
            g=j.ghosts.get(k)
            if not g: g=j.ghosts[k]=E(k,p[-1] if p[-1] not in("app","desktop","mac","client","browser","macos","electron") and len(p[-1])>2 else p[1],"ghost"); g.units=[]; g.names={norm(x) for i,x in enumerate(p) if i>0 and len(x)>2 and x not in COMMON and not(i==1 and (".".join(p[:2]) in HOSTS or len(p)>2 and j.bymaker.get(".".join(p[:2]))))}; g.said=set()
            u["ghost"]=g; g.units.append(u)
        j.gid={u["c"]:g for g in j.ghosts.values() for u in g.units}
        living={n for p in j.apps for n in p.names}; j.gone=set(); sysn={os.path.basename(x)[:-4].lower() for x in __import__("glob").glob("/System/Applications/*.app")+__import__("glob").glob("/System/Applications/Utilities/*.app")}
        def each(u):
            yield u
            for c in u.get("parts",[]): yield from each(c)
        for u in j.units:
            if u["depth"]==0: j.gone|={x for x in u.get("gone",[]) if "%" not in x and os.path.basename(x)[:-4].lower() not in sysn}
        for x in j.f.get("lostTools",{}).values():
            m=re.match(r"(/Applications/.+?\.app)/",x)
            if m: j.gone.add(m.group(1))
        for g in j.ghosts.values():
            who=collections.Counter(a for u in g.units for a in u.get("agents",{}) if not a.lower().startswith("com.apple") and norm(a) not in living and norm(a) not in COMMON)
            for a,n in who.items():
                if n>=2 and n>=0.5*sum(who.values()): g.names.add(norm(a)); g.said.add(a)
            for u in g.units:
                for x in u.get("gone",[]):
                    if x in j.gone and norm(os.path.basename(x)[:-4]) not in living: g.names.add(norm(os.path.basename(x)[:-4])); g.said.add(os.path.basename(x)[:-4])
            for x in j.gone:
                if norm(os.path.basename(x)[:-4]) in g.names: g.said.add(os.path.basename(x)[:-4])
            if g.said: g.shown=sorted(g.said,key=len)[0]
        j.kit={g.id for g in j.ghosts.values() if g.id.startswith("unity.")}
    def sure(j,u):
        """The one program that certainly made it, by its own inner name or by what macOS keeps in writing."""
        if u.get("ghost"): g=u["ghost"]; return g.into if getattr(g,"into",None) else (g if g.kind=="ghost" else None)
        s={p for p,w,_ in j.proofs(u) if w>=W["package"]}
        return next(iter(s)) if len(s)==1 else None
    def proofs(j,u):
        if "proofs" in u: return u["proofs"]
        out={}
        def add(p,w,why):
            if p not in out or out[p][0]<w: out[p]=(w,why)
        if not j.apple(u):
            if INNER.match(u["c"]) or u["c"].count(".")==1 and u["c"] in j.byown:
                for p,w,y in j.named(u["c"]): add(p,w,y)
        n=u["name"].lower(); g=re.sub(r"^group\.","",n); rep=j.report(u)
        if rep:
            ps=[p for p in j.apps if rep in p.runs or rep==p.name.lower()]
            for p in ps: add(p,W["part"]-math.log2(len(ps)),"uning xatosi haqida hisobot")
        for p in j.apps:
            if n in p.groups or g in p.groups: add(p,W["group"],"umumiy papkasi, imzosida yozilgan")
            if u["r"] in p.declared: add(p,W["declared"],"oʻzi aytgan joy")
            for l in u.get("leadsTo",[]):
                if l.startswith("id:") and l[3:].lower() in p.own or p.path and l.startswith(p.path+"/"): add(p,W["launch"],"uni ishga tushiradi")
            if {m.lower() for m in u.get("masters",[])}&p.own: add(p,W["master"],"faqat unga xizmat qiladi")
            if p.packages and set(u.get("packages",[]))&p.packages: add(p,W["package"],"bitta oʻrnatishda kelgan")
            if p.team and any(s.startswith(p.team+"/") and s.split("/",1)[1].lower() in p.own for s in u.get("signers",[])): add(p,W["signer_id"],"ichida uning imzoli qismi")
        u["proofs"]=[(p,w,y) for p,(w,y) in out.items()]; return u["proofs"]
    # what a mark, an agent and a moment mean on this Mac: learned from what is certain
    def learn(j):
        j.mark=collections.defaultdict(collections.Counter); j.agent=collections.defaultdict(collections.Counter); births=[]
        for u in j.units:
            if u["depth"]>0 or j.apple(u): continue
            p=j.sure(u)
            if not p: continue
            tot=sum(u.get("marks",{}).values())
            for m,c in u.get("marks",{}).items():
                if c>=0.2*tot: j.mark[m][p]+=1
            for a in u.get("agents",{}):
                if not a.lower().startswith("com.apple"): j.agent[a][p]+=1
            for t in(u["b"],u["m"]):
                if t: p.first=min(p.first or t,t); p.last=max(p.last or 0,t)
            u["taught"]=p
            if u["b"]: births.append((u["b"],p,id(u)))
        j.when()
        seen=collections.defaultdict(lambda:[0,0]); 
        for u in j.units:
            if u.get("taught") and u["depth"]==0 and u.get("looked",0)>0 and not u["name"].endswith((".plist",".savedState")) and "/var/folders/" not in u["path"] and os.path.basename(os.path.dirname(u["path"])) not in("Containers","Application Scripts"):
                x=seen[u["taught"]]; x[1]+=1; x[0]+=bool(u.get("marks") or any(not a.lower().startswith("com.apple") for a in u.get("agents",{})))
        j.leaves={p:(a+.5)/(b+1) for p,(a,b) in seen.items()}
        j.births=sorted(births,key=lambda x:x[0]); j.N=len(j.apps)+sum(1 for g in j.ghosts.values() if g.kind=="ghost" and not getattr(g,"into",None))+2
    def sessions(j,u):
        """When something in it came to be or changed, as separate sittings."""
        if "sit" not in u:
            t=sorted(set(u.get("births",[]))|set(u.get("changes",[]))); out=[]
            for x in t:
                if out and x-out[-1][-1]<=20: out[-1].append(x)
                else: out.append([x])
            u["sit"]=out
        return u["sit"]
    def when(j):
        """Who was at work in which minute, and how often two things of one owner meet by being his, or by chance."""
        j.minute=collections.defaultdict(set)
        ts=[u for u in j.units if u["depth"]==0 and u.get("taught") and not j.apple(u)]
        for u in ts:
            for x in set(u.get("births",[]))|set(u.get("changes",[])): j.minute[x].add((u["taught"],id(u)))
        hit=tot=0; j.meet=collections.Counter(); all_=0
        for u in ts:
            for s in j.sessions(u)[:40]:
                ps=j.active(s,id(u)); p=u["taught"]; all_+=1
                tot+=1; hit+=p in ps
                for q in ps:
                    if q is not p: j.meet[q]+=1
        j.m=(hit+1)/(tot+2); j.all_=all_
    def active(j,s,me):
        return {p for x in s for d in(-1,0,1) for p,i in j.minute.get(x+d,()) if i!=me}
    def rhythm(j,u):
        """Worked together, stopped together."""
        got=collections.defaultdict(list); n=0
        for s in j.sessions(u)[:40]:
            ps=j.active(s,id(u))
            if not ps: continue
            n+=1; k=len(ps)
            if k>5: continue
            for p in ps: got[p].append(min(math.log2(j.m/((j.meet[p]+.5)/(j.all_+1))),math.log2(j.N/k)))
        out={}
        for p,w in got.items():
            w=sorted((x for x in w if x>0),reverse=True)
            b=sum(x*(0.6**i) for i,x in enumerate(w))+ (n-len(got[p]))*math.log2((1-j.m)/(1-(j.meet[p]+.5)/(j.all_+1)))*0.5
            if b>0: out[p]=(min(W["time"],b),len(w))
        return out
    def share(j,t,k,p,u=None):
        c=t.get(k)
        if not c: return None
        own=1 if u is not None and u.get("taught") is p else 0; any_=1 if u is not None and u.get("taught") in c else 0
        return (max(0,c.get(p,0)-own)+0.5/j.N)/(max(0,sum(c.values())-any_)+0.5)
    def near(j,b,w=15,me=None):
        import bisect
        ks=[x[0] for x in j.births] if not hasattr(j,"_k") or len(j._k)!=len(j.births) else j._k; j._k=ks
        return {p for _,p,i in j.births[bisect.bisect_left(ks,b-w):bisect.bisect_right(ks,b+w)] if i!=me}
    def weigh(j,u,off=()):
        """Every trace speaks for somebody; traces of one kind do not add up, different kinds do."""
        ev=collections.defaultdict(dict); off=j.off|set(off)
        def add(p,g,b,why):
            p=getattr(p,"into",None) or p
            if g in off: return
            o=ev[p].get(g)
            if o is None or b>o[0]: ev[p][g]=(b,why)
        if "proof" not in off:
            for p,w,y in j.proofs(u): add(p,"proof",w,y)
            g=u.get("ghost") or j.gid.get(u["c"])
            rep=j.report(u)
            if rep:
                for x in j.ghosts.values():
                    if rep in {y.lower() for y in getattr(x,"said",())} or norm(rep) in x.names and len(rep)>4: add(x,"proof",W["part"],"uning xatosi haqida hisobot")
            if g: add(g,"proof",W["own"],"oʻz nomi")
        if u.get("parts") and "inside" not in off:
            kids={}
            for c in u["parts"]:
                if j.apple(c) or not INNER.match(c["c"]): continue
                o=[p for p,w,_ in j.named(c["c"]) if w>=W["part"]] or [x for x in [j.gid.get(c["c"])] if x]
                for p in o: kids[getattr(p,"into",None) or p]=1/len(o)
            for p in kids: add(p,"inside",10-3*math.log2(len(kids)) if len(kids)<8 else 0,"ichida uning nomidagi papka")
        if u.get("parts") and "inside" not in off and len(u["parts"])<=120:
            # Parts that each on their own lead to the same one, and none that leads elsewhere.
            votes=collections.Counter()
            for c in u["parts"]:
                if j.apple(c): continue
                cs=j.weigh(c,off)
                if cs and cs[0][0]>=5 and len(cs[0][2])>=2 and (len(cs)<2 or cs[0][0]-cs[1][0]>=4): votes[cs[0][1]]+=1
            if len(votes)==1:
                p,n=votes.most_common(1)[0]
                if n>=3: add(p,"inside",9,f"ichidagi {n} ta narsa ham uniki")
        N=j.N; tot=sum(u.get("marks",{}).values())
        for m,c in u.get("marks",{}).items():
            for p in j.mark.get(m,{}):
                b=math.log2(max(j.share(j.mark,m,p,u)*N,1e-6))
                if b>0: add(p,"trace",min(W["trace"],b)*min(1,.35+c/tot),"macOS belgisi")
        for a in u.get("agents",{}):
            if a.lower().startswith("com.apple"): continue
            na=norm(a); same=[p for p in j.apps+list(j.ghosts.values()) if na in p.names]
            for p in same: add(p,"trace",W["trace"]-math.log2(len(same)),"yozgan dastur nomi")
            for p in j.agent.get(a,{}):
                b=math.log2(max(j.share(j.agent,a,p,u)*N,1e-6))
                if b>0: add(p,"trace",min(W["trace"],b),"yozgan dastur nomi")
        # A program whose own things carry its mark did not make one that carries none, or only the marks of others.
        if "trace" not in off and u.get("looked",0)>0 and not u["temp"] and not u["name"].endswith((".plist",".savedState")):
            bare=not u.get("marks") and not any(not a.lower().startswith("com.apple") for a in u.get("agents",{}))
            for p in list(ev)+[p for p in j.apps if norm(u["name"]) in p.names or u["r"] in p.spoken]:
                q=j.leaves.get(p)
                if q is None or q<.7 or "trace" in ev[p] or "proof" in ev[p]: continue
                ev[p]["trace"]=(math.log2((1-q+.05)/.5) if bare else -3,"macOS belgisi unga qarshi")
        nn=norm(re.sub(r"\.plist$","",u["name"])).strip("_")
        if len(nn)>2 and not u["temp"]:
            eq=[p for p in j.apps+list(j.ghosts.values()) if nn in p.names]
            for p in eq: add(p,"name",(W["name"]*(1 if u["depth"]==0 or norm(u["up"]["name"]) in p.names or p.maker.split(".")[-1]==norm(u["up"]["name"]) else .5) if len(nn)>4 and nn not in COMMON else 4)-math.log2(len(eq)),"bir xil nom")
            if not eq:
                # "AndroidStudio2025.3.1": the name and a version
                m=re.fullmatch(r"(.{4,}?)[ _\-]?v?\d+(\.\d+)+",re.sub(r"\.plist$","",u["name"]))
                if m:
                    ve=[p for p in j.apps if norm(m.group(1)) in p.names]
                    for p in ve: add(p,"name",W["name"]-math.log2(len(ve)),"nomi va versiyasi")
            if not eq and len(nn)>4:
                pt=[p for p in j.apps if any(len(x)>4 and (nn.startswith(x) or x.startswith(nn)) for x in p.names)]
                for p in pt: add(p,"name",W["namepart"]-math.log2(len(pt)),"oʻxshash nom")
                mk=[p for p in j.apps if p.maker.split(".")[-1]==nn]
                for p in mk: add(p,"name",W["namepart"]-math.log2(len(mk)),"ishlab chiqaruvchi nomi")
        r=u["r"]; k=j.dfs.get(r,0)
        if k:
            for p in j.apps:
                if r in p.spoken: add(p,"code",min(W["spoken"],math.log2(N/k)+2),"kodida shu joy yozilgan")
        k=j.df.get(u["name"],0)
        if k and len(u["name"])>4:
            for p in j.apps:
                if u["name"] in p.words: add(p,"code",min(W["word"],math.log2(N/k)-1),"kodida shu nom bor")
        for t in {s for s in u.get("signers",[]) if "/" not in s}:
            same=[p for p in j.apps if p.team==t]
            for p in same: add(p,"inside",W["team"]-math.log2(len(same)),"ichida shu muallif imzosi")
        so=u.get("speaksOf",[])
        for b in so:
            for p in j.apps:
                if p.path and (p.path==b or b.lower() in p.own): add(p,"inside",W["said"]-math.log2(len(so)),"ichida uning manzili yozilgan")
        for o in u.get("openBy",[]):
            for p in j.apps:
                if p.path and o.startswith(p.path+"/"): add(p,"open",W["open"],"hozir ochib turibdi")
        if "time" not in off:
            for p,(b,n) in j.rhythm(u).items(): add(p,"time",b,f"{n} marta u bilan bir vaqtda ishlagan" if n>1 else "u bilan bir vaqtda paydo boʻlgan")
        if INNER.match(u["c"]) and maker(u["c"]) not in HOSTS and "proof" not in off:
            same=j.bymaker.get(maker(u["c"]),[])
            for p in same: add(p,"maker",W["maker"]-math.log2(len(same)),"bitta ishlab chiqaruvchi")
        prior=-math.log2(N)-1
        return sorted(((prior+sum(x[0] for x in e.values()),p,e) for p,e in ev.items()),key=lambda x:-x[0])
    # an inner name nobody here goes by: a program that is gone, or a part of one that is not?
    def resolve(j):
        for g in list(j.ghosts.values()):
            S=collections.defaultdict(float); why=collections.defaultdict(list)
            def add(p,b,y): S[p]+=b; why[p].append(f"{y} {b:.0f}")
            names={u["name"] for u in g.units}|{u["c"] for u in g.units}
            for p in j.apps:
                hit=[j.df[n] for n in names if n in p.words]
                if hit: add(p,min(7,math.log2(len(j.apps)/min(hit))+2),"kod")
            same=j.bymaker.get(g.maker,[]) if g.maker not in HOSTS else []
            for p in same: add(p,5-math.log2(len(same)),"ishlab chiqaruvchi")
            tr=collections.defaultdict(list)
            real=[u for u in g.units if u.get("marks") or any(not a.lower().startswith("com.apple") for a in u.get("agents",{}))]
            for u in real:
                best={}
                for m in u.get("marks",{}):
                    for p in j.mark.get(m,{}):
                        if p is not g: best[p]=max(best.get(p,0),math.log2(max(1,j.share(j.mark,m,p)*j.N)))
                for a in u.get("agents",{}):
                    for p in j.apps:
                        if norm(a) in p.names: best[p]=9
                for p,b in best.items(): tr[p].append(b)
            for p,b in tr.items(): 
                if p.kind!="ghost" or norm(p.name) : add(p,min(9,sum(b)/len(real)),"belgi")
            for u in g.units:
                for l in u.get("leadsTo",[]):
                    for p in j.apps:
                        if p.path and l.startswith(p.path+"/") or l.startswith("id:") and l[3:].lower() in p.own: add(p,16,"ishga tushiradi")
                    o=[v for v in j.units if v["depth"]<2 and l.startswith(v["path"]+"/") and j.sure(v)]
                    if o and j.sure(o[0]) is not g and j.sure(o[0]).kind!="ghost": add(j.sure(o[0]),12,"uning papkasiga olib boradi")
                for t in {s for s in u.get("signers",[]) if "/" not in s}:
                    st=[p for p in j.apps if p.team==t]
                    for p in st: add(p,7-math.log2(len(st)),"imzo")
            moments=collections.defaultdict(set)
            for u in g.units:
                if u["b"]:
                    ps=j.near(u["b"],me=id(u))-{g}
                    if len(ps)<=3:
                        for p in ps: moments[p].add(int(u["b"]//600))
            for p,t in moments.items(): add(p,min(6,3*len(t)),"vaqt")
            g.scores=sorted(((b,p,why[p]) for p,b in S.items()),key=lambda x:-x[0]); g.into=None
            g.first=min((u["b"] for u in g.units if u["b"]),default=None); g.last=max((u["m"] for u in g.units if u["m"]),default=None)
            g.places={u["r"].rsplit("/",1)[0] for u in g.units}
            g.target=[l for u in g.units for l in u.get("leadsTo",[]) if l.startswith("/")]
            live=[x for x in g.scores if x[1].kind in("app","elsewhere")]
            # Something with settings, windows and a store of its own was an app itself, not a part of its neighbour.
            whole={os.path.basename(os.path.dirname(u["path"])) for u in g.units if u["c"] in g.ids()}
            g.isapp=len(whole&{"Preferences","Saved Application State","HTTPStorages","WebKit","Application Support","Caches","C"})>=2 and not helperlike(g.id.split(".")[-1]) or any(p.endswith("/Containers") for p in g.places)
            hard=live and any(y.startswith(("ishga","imzo","uning")) for y in live[0][2])
            if live and live[0][1].maker!=g.maker and not hard: live=[(min(x[0],9),x[1],x[2]) for x in live]
            if g.isapp and live and not hard: g.kind="unsure" if live[0][0]>=8 and live[0][1].maker==g.maker else g.kind; live=[]
            if g.kind=="unsure": pass
            elif live and live[0][0]>=10 and (len(live)==1 or live[0][0]-live[1][0]>=3): g.into=live[0][1]; g.kind="part"
            elif live and live[0][0]>=8: g.kind="unsure"
            elif g.id.startswith("unity.") or ".defaultcompany." in g.id: g.kind="alive"
            elif g.target and any(os.path.exists(t) for t in g.target): g.kind="alive"
            elif g.last and j.now-g.last<3*DAY: g.kind="fresh"
            else:
                strength=len({x for x in g.places})+(1 if g.said else 0)+(0 if any(norm(u["name"]) in g.names for u in j.units if u["depth"]==0 and not u.get("ghost") and not u["temp"]) else 0)
                own=[p for p in same if p.kind in("app","elsewhere")]
                if strength<2 or own and strength<3 and not any(x["isFolder"] and not x["temp"] for x in g.units): g.kind="weak"
            j._k=None
            if hasattr(j,"_k"): del j._k
        # two names of one gone program: one goes on where the other ends
        for g in j.ghosts.values():
            if g.kind!="weak" or g.into: continue
            o=[x for x in j.ghosts.values() if x is not g and x.maker==g.maker and g.maker not in HOSTS and x.kind in("ghost","weak") and g.id.startswith(x.id) and len(x.id)>len(x.maker)+4]
            if o: o[0].places|=g.places; o[0].kind="ghost" if len(o[0].places)>=2 else o[0].kind; g.into=o[0]; g.kind="ghostpart"
        # a gone program's own kit parts: a ghost whose traces all point to another ghost
        for g in j.ghosts.values():
            if g.kind not in("ghost","weak"): continue
            o=[x for x in g.scores if x[1].kind=="ghost" and x[1] is not g and x[0]+(4 if x[1].maker==g.maker and g.maker not in HOSTS else 0)>=8]
            if o and len(o[0][1].units)>=len(g.units) and not o[0][1].into: g.into=o[0][1]; g.kind="ghostpart"
        for g in j.ghosts.values():
            while g.into and getattr(g.into,"into",None): g.into=g.into.into
    def tool(j,u):
        """The place of a program run in the terminal that goes by this name and is no part of an app."""
        if not(u["r"].startswith(".") or u["r"].startswith(("Library/Application Support/","Library/Caches/","Library/Logs/","Library/Preferences/"))) or u["depth"]>0: return None
        n=re.sub(r"\.plist$|-nodejs$|-cli$","",u["name"].lower().lstrip(".")); t=j.toolat.get(n)
        return t if t and not any(p.path and t.startswith(p.path+"/") for p in j.apps if p.kind=="app") else None
    def verdict(j,u):
        if id(u) in j.memo: return j.memo[id(u)]
        s=j.weigh(u); up=u["up"]; res=None
        if j.apple(u) and u["depth"]==0: res=("macOS",s)
        else:
            if up is not None:
                pv,ps=j.verdict(up); strong=[x for x in s if "proof" in x[2] and x[2]["proof"][0]>=W["declared"]]
                if pv in("app","shared","leftover") and ps and not strong:
                    top=ps[0]; inherit="proof" in top[2] and top[2]["proof"][0]>=W["declared"]
                    if inherit or not s or s[0][0]<5: s=[(top[0],top[1],{"up":(W["inherit"],"uning papkasida")})]+[x for x in s if x[1] is not top[1] and False]
            top=[x for x in s if x[0]>=5 and ("proof" in x[2] or "up" in x[2] or sum(1 for y in x[2].values() if y[0]>=2)>=2 and any(y in x[2] and x[2][y][0]>=2 for y in("trace","inside","name","open")))]
            top=[x for x in top if top[0][0]-x[0]<14]
            if u.get("held") and (not top or top[0][1] is not u["held"]): j.memo[id(u)]=("shared",s); return j.memo[id(u)]
            if top:
                a=[x for x in top if x[1].kind in("app","elsewhere")]
                g=[x for x in top if x[1].kind=="ghost"]; q=[x for x in top if x[1].kind in("unsure","alive","fresh","weak")]
                holders=j.byborrow.get(u["c"],[])
                kind=lambda x: "proof" in x[2] and x[2]["proof"][0]>=W["part"] or "up" in x[2]
                base=re.sub(r"\.(plist|log|db)$","",u["name"]).lower()
                # A second one close behind: contested, so it stays.
                rival=len(s)>1 and not kind(s[0]) and s[1][0]>0 and s[0][0]-s[1][0]<5
                if q and top[0][1] is q[0][1]: res=("kept",s)
                elif j.persons(u): res=("person",s)
                elif top[0][1].kind=="ghost" and any(norm(base).strip("_") in p.names for p in j.apps) and u["depth"]==0: res=("shared",s)
                elif not kind(top[0]) and u["depth"]==0 and (base in j.ofsys or norm(base) in j.ofsys) and "name" not in top[0][2]: res=("macOS",s)
                elif rival: res=("shared",s)
                elif any(x==u["r"] or x.startswith(u["r"]+"/") for x in j.f.get("shell",[])): res=("shared",s)
                elif len(holders)>1 and not any("proof" in x[2] and x[2]["proof"][0]>=W["part"] for x in top[:1]): res=("shared",s)
                elif a and not ("proof" in top[0][2] and top[0][2]["proof"][0]>=W["part"]) and j.tool(u): res=("shared",s)
                elif a: res=("app" if len({x[1].id for x in a})==1 and not g else "shared",s)
                else: res=("leftover",s)
            else:
                b=re.sub(r"\.plist$","",u["name"]).lower()
                res=("macOS" if b in j.ofsys or u["c"] in j.ofsys or j.apple(u) else "tool" if b.lstrip(".") in j.tools else "unknown",s)
        j.memo[id(u)]=res
        sure=res[1] and "proof" in res[1][0][2] and res[1][0][2]["proof"][0]>=W["part"] and res[1][0][1].kind in("app","elsewhere","ghost")
        if res[0] in("app","leftover","unknown","shared") and u.get("parts") and not sure:
            mine={x[1] for x in res[1][:1]} if res[0]!="unknown" else set(); other=False
            j.memo[id(u)]=res
            for c in u["parts"]:
                v,cs=j.verdict(c)
                if v in("app","shared","leftover","mixed") and (v=="mixed" or "up" not in cs[0][2]) and (cs[0][1] not in mine or v=="mixed"): other=True
            # Going as a whole takes every part along: one that rather speaks for somebody else breaks the whole up.
            if not other and res[0] in("app","leftover") and "proof" not in res[1][0][2]:
                own=res[1][0][1]
                for c in u["parts"]:
                    cs=j.weigh(c); mine_=max((x[0] for x in cs if x[1] is own),default=-9); cn=norm(re.sub(r"\.(plist|log|db)$","",c["name"]))
                    for x in cs:
                        if x[1] is not own and x[1].kind in("app","elsewhere","unsure","alive") and x[1].maker!=own.maker and (cn in x[1].names and cn not in own.names or x[0]>max(mine_,0)): other=True; c["held"]=x[1]
            if other:
                for c in u["parts"]: j.forget(c)
                res=("mixed",res[1]); j.memo[id(u)]=res
        return res
    def persons(j,u):
        """Where a person keeps their own work no mark of a program makes it the program's."""
        t=u["r"].split("/")[0]
        return not u["path"].startswith("/") or u["r"]==u["path"] and not u["path"].startswith(("/Library","/private/var/folders","/Users/Shared","/usr/local","/opt")) or u["r"]!=u["path"] and not t.startswith(".") and t not in("Library","Applications")
    def forget(j,u):
        j.memo.pop(id(u),None)
        for c in u.get("parts",[]): j.forget(c)
    def claims(j,p):
        """What goes with p: whole units, and the parts of mixed ones."""
        out=[]
        def look(u):
            v,s=j.verdict(u)
            if v=="mixed": [look(c) for c in u["parts"]]
            elif v=="app" and s[0][1] is p: out.append((u,s))
        for u in j.units:
            if u["depth"]==0: look(u)
        return out
    def rows(j,top=True):
        for u in j.units:
            if top and u["depth"]>0: continue
            v,s=j.verdict(u); yield v,u,s
def line(j,v,u,s,n=3): return f"{v[:8]:8} {u['r'][:80]:80} "+" ; ".join(f"{p!r} {b:.0f} [{', '.join(x[1] for x in e.values())}]" for b,p,e in s[:n])[:240]
if __name__=="__main__":
    j=Judge(json.load(open("facts.json"))); c=collections.Counter(v for v,_,_ in j.rows()); print(c)
    if "ghosts" in sys.argv:
        import time
        d=lambda t: time.strftime("%Y-%m-%d",time.localtime(t)) if t else "-"
        for g in sorted(j.ghosts.values(),key=lambda g:(g.kind,g.id)): print(f"{g.kind:9} {g.id[:44]:44} {len(g.units):3} {d(g.first)} {d(g.last)} -> {g.into!r:.28} "," | ".join(f"{p!r} {b:.0f} {w}" for b,p,w in g.scores[:2])[:190])
    for v,u,s in j.rows():
        if v in sys.argv: print(line(j,v,u,s))
