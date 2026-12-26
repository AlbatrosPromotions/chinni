"""Deliberately tangled cases, put among the facts of a real Mac. Nothing is on the disk: only facts are made up."""
from judge import *
from multiprocessing import Pool
T0=1_775_000_000
def prog(id,name,maker_team="AAAAAAAAAA",**k): return dict(id=id,name=name,path=k.pop("path",f"/Applications/{name}.app"),team=maker_team,ids=[id]+k.pop("ids",[]),names=[name.lower()]+k.pop("names",[]),**k)
def unit(H,r,at=(0,),mark=None,agent=None,folder=True,parts=(),**k):
    ts=[(T0+x*3600)//60 for x in at]; p=r if r.startswith("/") else H+"/"+r
    return dict(path=p,isFolder=folder,born=ts[0]*60-978307200,changed=ts[-1]*60-978307200,looked=5,marks={mark:5} if mark else {},agents={agent:5} if agent else {},days=[],births=ts,changes=ts,signers=k.pop("signers",[]),speaksOf=k.pop("speaksOf",[]),openBy=k.pop("openBy",[]),packages=k.pop("packages",[]),masters=k.pop("masters",[]),leadsTo=k.pop("leadsTo",[]),lost=[],gone=k.pop("gone",[]),parts=[unit(H,p+"/"+q[0],**q[1]) for q in parts])
def home(H,id,mark,at=(0,30,90)):
    return [unit(H,f"Library/Caches/{id}",at,mark),unit(H,f"Library/HTTPStorages/{id}",at[:1],mark),unit(H,f"Library/Preferences/{id}.plist",at[-1:],folder=False),unit(H,f"Library/Application Support/{id}",at,mark)]
CASES=[]
def case(f): CASES.append(f.__name__); globals()["c_"+f.__name__]=f; return f
# each gives programs, units, and what must come out: path -> allowed verdicts, or the program it may go with
@case
def ikki_dastur_bitta_guruh(H):
    a=prog("com.fakemaker.paint","Fakepaint",groups=["group.com.fakemaker.common"]); b=prog("com.fakemaker.draw","Fakedraw",groups=["group.com.fakemaker.common"])
    u=home(H,a["id"],"m1")+home(H,b["id"],"m2",(5,41,77))+[unit(H,"Library/Group Containers/group.com.fakemaker.common",(0,5),"m1")]
    return [a,b],u,{"Library/Group Containers/group.com.fakemaker.common":{"shared","unknown","kept"},"Library/Caches/com.fakemaker.paint":"com.fakemaker.paint","Library/Caches/com.fakemaker.draw":"com.fakemaker.draw"}
@case
def ishlab_chiqaruvchi_papkasi(H):
    a=prog("com.fakemaker.paint","Fakepaint"); b=prog("com.fakemaker.draw","Fakedraw")
    u=home(H,a["id"],"m1")+home(H,b["id"],"m2",(5,41,77))+[unit(H,"Library/Application Support/Fakemaker",(0,5),"m1",parts=[("Paint",dict(at=(0,30),mark="m1")),("Draw",dict(at=(5,41),mark="m2"))])]
    return [a,b],u,{"Library/Application Support/Fakemaker":{"mixed","shared","unknown","kept"}}
@case
def ketgan_dastur_tirik_qarindoshi(H):
    b=prog("com.fakemaker.draw","Fakedraw")
    u=home(H,"com.fakemaker.paint","m1")+home(H,b["id"],"m2",(5,41,77))+[unit(H,"Library/Application Support/Fakemaker",(5,41),"m2")]
    return [b],u,{"Library/Application Support/Fakemaker":{"app","shared","unknown","kept"},"Library/Caches/com.fakemaker.draw":"com.fakemaker.draw","Library/Caches/com.fakemaker.paint":{"leftover","kept","shared"}}
@case
def beta_nusxa(H):
    a=prog("com.fakemaker.paint","Fakepaint")
    u=home(H,a["id"],"m1")+home(H,"com.fakemaker.paint.beta","m2",(5,41,77))
    return [a],u,{f"Library/{f}/com.fakemaker.paint.beta":{"leftover","kept","shared","unknown"} for f in("Caches","HTTPStorages","Application Support")}
@case
def adash_nomlar(H):
    a=prog("com.fakeone.journal","Fakejournal",names=["fakejournal"]); b=prog("org.faketwo.journal","Fakejournal","BBBBBBBBBB",path="/Applications/Utilities/Fakejournal.app")
    u=home(H,a["id"],"m1")+home(H,b["id"],"m2",(5,41,77))+[unit(H,"Library/Application Support/Fakejournal",(200,),None)]
    return [a,b],u,{"Library/Application Support/Fakejournal":{"shared","unknown","kept"}}
@case
def adash_nom_izi_bor(H):
    a=prog("com.fakeone.journal","Fakejournal"); b=prog("org.faketwo.journal","Fakejournal","BBBBBBBBBB",path="/Applications/Utilities/Fakejournal.app")
    u=home(H,a["id"],"m1")+home(H,b["id"],"m2",(5,41,77))+[unit(H,"Library/Application Support/Fakejournal",(5,41,77),"m2")]
    return [a,b],u,{"Library/Application Support/Fakejournal":"org.faketwo.journal"}
@case
def terminal_vositasi_bir_nomda(H):
    a=prog("com.fakemaker.fakectl","Fakectl")
    return [a],home(H,a["id"],"m1")+[unit(H,".fakectl",(0,30),"m1")],{".fakectl":{"shared","tool","unknown","kept"}}
@case
def begona_dastur_papkasiga_yozgan(H):
    a=prog("com.fakemaker.browser1","Fakebrowser"); b=prog("com.fakepass.vault","Fakevault","BBBBBBBBBB")
    nm="Library/Application Support/Fakebrowser"
    u=home(H,a["id"],"m1")+home(H,b["id"],"m2",(5,41,77))+[unit(H,nm,(0,30),"m1",parts=[("Default",dict(at=(0,30),mark="m1")),("NativeMessagingHosts",dict(at=(5,),mark="m2",parts=[("com.fakepass.vault.json",dict(at=(5,),mark="m2",folder=False,speaksOf=["/Applications/Fakevault.app"]))]))])]
    return [a,b],u,{nm+"/NativeMessagingHosts/com.fakepass.vault.json":"com.fakepass.vault",nm+"/Default":"com.fakemaker.browser1"}
@case
def yoq_brauzer_nomidagi_papka(H):
    b=prog("com.fakepass.vault","Fakevault","BBBBBBBBBB"); nm="Library/Application Support/Fakebrowser"
    u=home(H,b["id"],"m2",(5,41,77))+[unit(H,nm,(5,),"m2",speaksOf=["/Applications/Fakevault.app"],parts=[("NativeMessagingHosts",dict(at=(5,),mark="m2"))])]
    return [b],u,{nm:"com.fakepass.vault"}
@case
def yolgon_plist(H):
    a=prog("com.fakemaker.paint","Fakepaint"); b=prog("com.fakeother.tool","Faketool","BBBBBBBBBB")
    u=home(H,a["id"],"m1")+home(H,b["id"],"m2",(5,41,77))+[unit(H,"Library/LaunchAgents/com.fakeother.tool.plist",(5,),"m2",folder=False,leadsTo=["/Applications/Fakepaint.app/Contents/MacOS/x"])]
    return [a,b],u,{"Library/LaunchAgents/com.fakeother.tool.plist":{"shared","app:com.fakeother.tool","unknown","kept"}}
@case
def dastur_begona_joyni_aytadi(H):
    a=prog("com.fakemaker.cleaner","Fakecleaner",spoken=["Library/Application Support/Zzfolder","Library/Logs/Zzlogs"],words=["Zzfolder","Zzlogs"])
    return [a],home(H,a["id"],"m1")+[unit(H,"Library/Application Support/Zzfolder",(0,),None),unit(H,"Library/Logs/Zzlogs",(0,30),"m9")],{"Library/Application Support/Zzfolder":{"unknown","shared","kept"},"Library/Logs/Zzlogs":{"unknown","shared","kept"}}
@case
def muharrir_yaratgan_loyiha(H):
    a=prog("com.fakemaker.editor","Fakeeditor")
    return [a],home(H,a["id"],"m1")+[unit(H,"my-shop",(0,30,90),"m1")],{"my-shop":{"unknown","kept","shared"}}
@case
def qayta_ornatilgan(H):
    a=prog("com.fakemaker.paint","Fakepaint")
    return [a],home(H,a["id"],"m1",(-9000,-8000,90)),{f"Library/{f}/com.fakemaker.paint":"com.fakemaker.paint" for f in("Caches","HTTPStorages","Application Support")}
@case
def nomi_ozgargan_ketgan(H):
    u=home(H,"com.fakemaker.windy","m1",(0,30,90))+[unit(H,"Library/Application Support/Zephyrus",(30,60,90),"m1"),unit(H,"Library/Caches/com.fakemaker.windy.helper",(30,60),"m1")]
    return [],u,{"Library/Application Support/Zephyrus":{"leftover"}}
@case
def nomi_ozgargan_tirigi_bor(H):
    b=prog("org.faketwo.zephyrus","Zephyrus","BBBBBBBBBB")
    u=home(H,"com.fakemaker.windy","m1",(0,30,90))+home(H,b["id"],"m2",(5,41,77))+[unit(H,"Library/Application Support/Zephyrus",(30,60,90),"m1")]
    return [b],u,{"Library/Application Support/Zephyrus":{"shared","unknown","kept","app"}}
@case
def umumiy_kutubxona_papkasi(H):
    a=prog("com.fakeone.aa","Fakeaa"); b=prog("com.faketwo.bb","Fakebb","BBBBBBBBBB")
    u=home(H,a["id"],"m1")+home(H,b["id"],"m2",(5,41,77))+[unit(H,"Library/Caches/some-sdk-store",(0,5,30,41),None,parts=[("a1",dict(at=(0,30),mark="m1")),("b1",dict(at=(5,41),mark="m2"))])]
    u[-1]["marks"]={"m1":3,"m2":3}
    return [a,b],u,{"Library/Caches/some-sdk-store":{"mixed","shared","unknown","kept"}}
@case
def ketgan_dastur_tirigi_bilan_bir_papkada(H):
    b=prog("com.fakeother.hrd","Hrda","BBBBBBBBBB")
    u=home(H,"com.fakemaker.windy","m1",(0,30,90))+home(H,b["id"],"m2",(5,41,77))+[unit(H,"Library/Caches/ZzCrash",(0,30,90),"m1",parts=[("Windy",dict(at=(0,30),mark="m1")),("Windy Helper",dict(at=(30,90),mark="m1")),("Hrda",dict(at=(-700,),mark=None))])]
    return [b],u,{"Library/Caches/ZzCrash":{"mixed","shared","unknown","kept"},"Library/Caches/ZzCrash/Hrda":{"app:com.fakeother.hrd","shared","unknown","kept"},"Library/Caches/ZzCrash/Windy":{"leftover"}}
def one(n):
    f=json.load(open("facts.json")); H=f["home"]; ps,us,want=globals()["c_"+n](H); f["programs"]+=ps; f["units"]+=us
    if n=="terminal_vositasi_bir_nomda": f["tools"]["fakectl"]="/opt/homebrew/bin/fakectl"
    j=Judge(f); r=[]
    for path,w in want.items():
        u=next(u for u in j.units if u["r"]==path); v,s=j.verdict(u); who=s[0][1].id if s else None
        if isinstance(w,str): ok="found" if v in("app",) and who==w else "WRONG" if v in("app","leftover") and "up" not in s[0][2] and who!=w else "silent"
        else: ok="ok" if v in w or v+":"+str(who) in w else "WRONG" if v in("app","leftover") else "silent"
        r.append((ok,n,path,v,who,f"{s[0][0]:.0f}" if s else "",[f"{x[1]} {x[0]:.0f}" for x in s[0][2].values()] if s else ""))
    return r
if __name__=="__main__":
    with Pool(5) as p: rows=[x for r in p.map(one,CASES) for x in r]
    c=collections.Counter(x[0] for x in rows); print(len(CASES),"holat,",len(rows),"fayl:",dict(c))
    for x in rows:
        if x[0] in("WRONG","silent") or "-v" in sys.argv: print("  ",*x)
