"""Is a living process a reason to keep its files? Only when somebody still stands behind it. Looks, stops nothing."""
import subprocess,os,re,sys,collections
def run(*a): return subprocess.run(a,capture_output=True,text=True,errors="replace").stdout
def processes():
    ps={}
    for l in run("ps","-axo","pid=,ppid=,uid=,etime=,args=").splitlines():
        p,pp,u,e,a=l.split(None,4); ps[int(p)]=dict(pp=int(pp),uid=int(u),up=e,args=a,files=[],net=[])
    pid=None; cur=None
    for l in run("lsof","-nP","-w","-u",str(os.getuid()),"-F","pftnaskT").splitlines():
        k,v=l[0],l[1:]
        if k=="p": pid=int(v); cur=None
        elif k=="f": cur={"fd":v}; ps.get(pid,{}).setdefault("files",[]).append(cur)
        elif cur is not None: cur.setdefault(k,v) if k!="T" else cur.setdefault("T",[]).append(v)
    return ps
def words(args):
    """A command line has lost its quotes: a path with a space is joined on as long as that leads somewhere."""
    t=args.split(" "); out=[]; i=0
    while i<len(t):
        w=re.sub(r"^--?[\w\-]+=","",t[i])
        if w.startswith("/"):
            best=w; j=i; cand=w
            while j+1<len(t) and j-i<8:
                j+=1; cand+=" "+t[j]
                if os.path.lexists(cand): best=cand; i=j
            out.append(best)
        i+=1
    return out
def ground(p,d,launch,sysdirs=("/System","/usr/","/bin","/sbin","/Library/Apple","/dev")):
    """What it stands on: its program, the folder it works in, the files it was told to use. Each is there, or gone."""
    f=d["files"]; g={}
    exe=next((x["n"] for x in f if x["fd"]=="txt"),None); cwd=next((x["n"] for x in f if x["fd"]=="cwd"),None)
    if exe and not exe.startswith(sysdirs): g["program"]=(exe,os.path.exists(exe))
    if cwd and cwd not in("/",os.path.expanduser("~")): g["folder"]=(cwd,os.path.isdir(cwd))
    for w in words(d["args"])[1:]:
        if len(w)>4 and not w.startswith(sysdirs+("/tmp/","/private/tmp","/var/folders","/private/var/folders")) and not re.search(r"\.(sock|pid|lock)$",w): g["told "+w]=(w,os.path.lexists(w))
    return g
def judge(ps):
    launch={}
    for l in run("launchctl","list").splitlines()[1:]:
        q=l.split("\t"); 
        if q[0].isdigit(): launch[int(q[0])]=q[2]
    out=[]
    for p,d in ps.items():
        if d["uid"]!=os.getuid() or not d["files"]: continue
        a=p; chain=[]
        while a in ps and a!=1 and len(chain)<30: chain.append(a); a=ps[a]["pp"]
        top=chain[-1]; label=launch.get(top) or next((launch[c] for c in chain if c in launch),None)
        g=ground(p,d,launch); lost=[k for k,(w,ok) in g.items() if not ok]; stands=[k for k,(w,ok) in g.items() if ok]
        busy=any("ST=ESTABLISHED" in x.get("T",[]) for x in d["files"]); serves=any("ST=LISTEN" in x.get("T",[]) for x in d["files"])
        gone=[x for x in d["files"] if x.get("t")=="REG" and x.get("k")=="0" and x.get("s","0").isdigit() and not x.get("n","").startswith(("/private/var/folders","/dev","/System"))]
        trash=[x for x in d["files"] if "/.Trash/" in x.get("n","") and x.get("a") in("w","u")]
        out.append(dict(pid=p,alone=len(chain)==1 and (label is None or label.startswith('application.')) ,args=d["args"],up=d["up"],label=label,lost=lost,stands=stands,busy=busy,serves=serves,gone=gone,trash=trash,ground=g,top=ps[top]["args"]))
    return out
if __name__=="__main__":
    r=judge(processes()); print(len(r),"processes")
    for x in r:
        orphan=("folder" in x["lost"] or "program" in x["lost"] or any(k.startswith("told") for k in x["lost"])) 
        if orphan: print("\nGROUND GONE" , x["pid"],"up",x["up"],"|",x["label"],"|",x["args"][:80],"\n   lost:",[x["ground"][k][0] for k in x["lost"]][:4],"\n   stands on:",[x["ground"][k][0] for k in x["stands"]][:3],"| connected" if x["busy"] else "| nobody connected","| holds erased files" if x["gone"] else "","| writes into the Trash" if x["trash"] else "")
    print("\nwrite into the Trash:",{(x["label"] or x["args"][:40]) for x in r if x["trash"]})
