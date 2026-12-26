"""The MySQL story, played small: a worktree starts a server, the worktree goes, the server writes errors for weeks. Only this script's own process and folders are touched."""
import subprocess,os,shutil,time,sys,tempfile,re
import roots
DATA=re.compile(r"(^|/)(ibdata\d*|ib_logfile\d+|#innodb_redo|#ib_redo\d+|undo_\d+|mysql\.ibd|PG_VERSION|pg_wal|WiredTiger(\.wt)?|dump\.rdb|appendonly\.aof|.*\.(ibd|frm|MYD|MYI|wt|sqlite|sqlite3|db|realm))($|/)")
def writes(x,ps):
    return {f["n"]:f for f in ps[x["pid"]]["files"] if f.get("t")=="REG" and f.get("a") in("w","u")}
def size(f):
    try: return os.stat(f["n"]).st_size
    except OSError: return int(f.get("s",0) or 0)
def look(only=None,wait=6):
    a=roots.processes(); t=time.time(); A={(p,f["n"]):size(f) for p,d in a.items() for f in d["files"] if f.get("t")=="REG" and f.get("a") in("w","u")}
    time.sleep(wait); b=roots.processes(); dt=time.time()-t; out=[]
    js=roots.judge(b); held={}
    # An orphan: what it stood on is gone, whoever started it is gone, nothing starts it again, nobody talks to it.
    orphan=lambda x: bool(x["lost"]) and x["alone"] and not x["busy"]
    for x in js:
        if not orphan(x):
            for n in writes(x,b): held[n]=x["pid"]
    for x in js:
        if only and x["pid"]!=only: continue
        lost=[x["ground"][k][0] for k in x["lost"]]
        for n,f in writes(x,b).items():
            was=A.get((x["pid"],n)); now=size(f)
            if was is None: continue
            rate=(now-was)/dt*86400
            kind="data" if DATA.search(n) else "log"
            erased=f.get("k")=="0"
            verdict="keep: a database's data" if kind=="data" else "keep: somebody stands behind it" if not orphan(x) else "keep: another program writes into it too" if n in held else "rubbish, after its process is stopped"
            if rate>5e8 or lost: out.append((x["pid"],n,rate,now,lost,erased,verdict))
    return out
if __name__=="__main__":
    base=tempfile.mkdtemp(prefix="story-",dir=None); tree=base+"/shop-wt"; var=base+"/var"; os.makedirs(tree); os.makedirs(var+"/data")
    open(tree+"/my.cnf","w").write("[mysqld]\n"); open(var+"/data/ibdata1","w").write("x")
    code="import sys,time\nl=open(sys.argv[2],'a',buffering=1); d=open(sys.argv[3],'a')\nwhile time.time()<%f:\n l.write('ERROR table is gone\\n'*2000); time.sleep(.02)"%(time.time()+60)
    # started by a session that ends, as an agent's shell does
    shell=subprocess.run(["/bin/sh","-c",'"$@" >/dev/null 2>&1 </dev/null & echo $!',"sh",sys.executable,"-c",code,"--defaults-file="+tree+"/my.cnf",var+"/server.err",var+"/data/ibdata1"],cwd=tree,capture_output=True,text=True); pid=int(shell.stdout)
    try:
        time.sleep(.5); print("1. worktree is there:"); [print("   ",os.path.basename(n),f"{r/1e9:.0f} GB a day",v) for _,n,r,s,l,e,v in look(pid,3)]
        shutil.rmtree(tree); print("2. worktree is gone:"); [print("   ",os.path.basename(n),f"{r/1e9:.0f} GB a day","|",v,"| lost:",[os.path.basename(y) for y in l]) for _,n,r,s,l,e,v in look(pid,3)]
        os.remove(var+"/server.err"); print("3. log erased too early, still held and growing:"); [print("   ",n.split("/")[-1],f"{s/1e6:.0f} MB not freed",f"erased={e}") for _,n,r,s,l,e,v in look(pid,3) if "server.err" in n]
    finally: os.kill(pid,9); shutil.rmtree(base)
    print("4. this Mac now, growing over 0.5 GB a day or with lost ground:"); [print("   ",os.path.basename(n),f"{r/1e9:.2f} GB a day | {v} | lost {len(l)}") for _,n,r,s,l,e,v in look(None,20)]
