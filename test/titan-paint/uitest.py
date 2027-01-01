import re,subprocess
R='paint/addon2/PilotBots.TitanPaint/scripts/vscripts/autorun/'
prep=lambda s:re.sub(r'\bwait 0(\.\d)?\b','::Tick()',re.sub(r'\bthread ',' ',s))
ui=prep(open(R+'ui_titanpaint.nut').read()); sv=prep(open(R+'sv_titanpaint.nut').read())
BASE=r'''
::UIE_CLICK<-1
::UIE_GET_FOCUS<-2
::log<-[]
::ok<-function(c,m){ if(!c) throw "FAIL "+m; print("ok "+m+"\n") }
::printt<-function(...){ local t=""; for(local i=0;i<vargc;i++) t+=vargv[i]+" "; ::log.append(t) }
class Elem { s=null; par=null; loadoutID=null; lock=false; function IsLocked(){return lock} function GetParentMenu(){return par} cls=null; id=0; kids=null; h=null; img=null; text=null; vis=true; sel=false; foc=false; on=true
 constructor(c,i){cls=c;id=i;h={};kids={};s={}} function GetScriptID(){return id.tostring()} function GetChild(n){ if(!(n in kids)) kids[n]<-Elem(n,0); return kids[n]}
 function SetImage(i){img=i} function SetText(t){text=t} function Show(){vis=true} function Hide(){vis=false} function SetNew(b){} function SetLocked(b){} function SetEnabled(b){on=b} function SetSelected(b){sel=b}
 function SetFocused(){foc=true} function EnableKeyBindingIcons(){} function AddEventHandler(e,f){h[e]<-f} function SetParentMenu(m){par=m} }
class Menu { e=null; loadoutIDBeingEdited=2; constructor(l){e=l} }
::Mk<-function(l){ local r=[]; foreach(p in l) r.append(Elem(p[0],p[1])); return Menu(r) }
::LEVEL<-"mp_lobby"
::SET<-"titan_atlas"
::GetActiveLevel<-function(){return LEVEL}
::UI_GetCustomTitanLoadout<-function(i){return {setFile=SET}}
::UI_GetPresetTitanLoadouts<-function(){return [0,1,2]}
::WaitEndFrame<-function(){ if(EOF!=null) EOF() }
::EOF<-null
::uiGlobal<-{loadoutBeingEdited=null,menus={},activeMenu=null,footerData=null,signalDummy=null}
::uiGlobal.menus.EditTitanLoadoutMenu<-Mk(@HAS@)
foreach(n in ["EditTitanLoadoutsMenu","TitanLoadoutsMenu"]) uiGlobal.menus[n]<-Mk([["TitanChassisImage",0],["SelectLoadoutButtonClass",0],["SelectLoadoutButtonClass",1],["SelectLoadoutButtonClass",4]])
::GetMenu<-function(n){return uiGlobal.menus[n]}
::GetElementsByClassname<-function(m,c){local r=[];foreach(x in m.e) if(x.cls==c) r.append(x);return r}
::AddSubmenu<-function(n,f){ local l=[["TitanPaintPortrait",0],["TitanPaintName",0],["TitanPaintInUse",0],["PCFooterButtonClass",0],["GamepadFooterButtonClass",0]]; for(local i=0;i<12;i++) l.append(["TitanPaintSelectClass",i]); uiGlobal.menus[n]<-Mk(l) }
::AddEventHandlerToButtonClass<-function(m,c,e,f){foreach(b in GetElementsByClassname(m,c)) { b.AddEventHandler(e,f); b.SetParentMenu(m) } }
::OpenSubmenu<-function(m,p){uiGlobal.activeMenu=m}
::CloseSubmenu<-function(){uiGlobal.activeMenu=GetMenu("EditTitanLoadoutMenu")}
::PCBackButton_Activate<-function(b){CloseSubmenu()}
::cmds<-[]
::ClientCommand<-function(c){ if(c.find("pm_titan_rebuild ")==0) CV=c.slice(17); else cmds.append(c) }
::CV<-"2.5"
::GetConVarString<-function(n){return CV}
::GetConVarFloat<-function(n){return CV.tofloat()}
::MOUSE_WHEEL_UP<-1
::MOUSE_WHEEL_DOWN<-2
::keys<-{}
::RegisterButtonPressedCallback<-function(k,f){ if(k in keys) throw "twice"; keys[k]<-f }
::DeregisterButtonPressedCallback<-function(k,f){ if(keys[k]!=f) throw "other"; delete keys[k] }
::ticks<-0
::AT<-0
::IMG<-function(c){return "../ui/menu/pilotbots_paint/chip_"+(c<0?"none":TitanPaintUI.names[c])}
::IX<-function(n){ foreach(i,x in TitanPaintUI.names) if(x==n) return i; throw "no "+n }
::CH<-function(c){ return c==0?-1:TitanPaintUI.order[c-1] }
::PS<-function(n){ local i=IX(n); foreach(a,b in TitanPaintUI.order) if(b==i) return a+1; throw "not in menu "+n }
::PICK<-null
::UpdateFooters<-function(f){uiGlobal.footerData=f}
::Tick<-function(){ ticks++; if(ticks==1) TEST(); if(ticks==2) uiGlobal.footerData={}; if(ticks==3) { keys[MOUSE_WHEEL_DOWN](0); keys[MOUSE_WHEEL_DOWN](0); ok(CV==(AT+2).tostring()&&B("TitanPaintSelectClass",0).kids.DecalNormal.img==IMG(CH((AT+2)*3)),"wheel: two rows down, slider follows"); CV=(TitanPaintUI.rows-0.4).tostring() }
 if(ticks==4) { ok(TitanPaintUI.row==TitanPaintUI.rows&&(TitanPaintUI.rows+4)*3==TitanPaintUI.names.len()+1&&B("TitanPaintSelectClass",11).kids.DecalNormal.img=="../ui/menu/pilotbots_paint/chip_urban","slider at the end: last paint on the last button"); keys[MOUSE_WHEEL_DOWN](0); ok(TitanPaintUI.row==TitanPaintUI.rows,"wheel stops at the end"); ok(!B("TitanPaintSelectClass",3+PS("purple")%3).sel,"the paint in use is out of view"); ok(uiGlobal.footerData==TitanPaintUI.footer,"footer put back"); CLICK("PCFooterButtonClass",0,UIE_CLICK) } }
::B<-function(c,i){ foreach(x in GetElementsByClassname(TitanPaintUI.menu,c)) if(x.id==i) return x }
::CLICK<-function(c,i,e){ local b=B(c,i); b.h[e](b) }
::sig<-0
::WaitSignal<-function(o,n){ sig++; if(sig>1) throw "end of thread"; uiGlobal.activeMenu=GetMenu("EditTitanLoadoutMenu") }
::BTN<-function(){ sig=0; try { TitanPaintUI_ButtonThink() } catch(e) { if(e!="end of thread") throw e }; return GetMenu("EditTitanLoadoutMenu").e[0] }
::TEST<-function(){ AT=TitanPaintUI.row; local k=3+PS("purple")%3; ok(AT==PS("purple")/3-1&&B("TitanPaintSelectClass",k).sel&&B("TitanPaintSelectClass",k).foc&&!B("TitanPaintSelectClass",0).sel,"saved purple of loadout 2 selected"); ok(B("TitanPaintPortrait",0).img=="../ui/menu/pilotbots_paint/atlas_purple"&&B("TitanPaintInUse",0).vis,"portrait purple, in use")
 local o=(k+1)%12; CLICK("TitanPaintSelectClass",o,UIE_GET_FOCUS); ok(B("TitanPaintName",0).text==TitanPaintUI.titles[CH(AT*3+o)]&&!B("TitanPaintInUse",0).vis,"hover shows the paint under the mouse, not in use") }
'''
uiq=ui.replace(' TitanPaintUI_ButtonThink()\n\tprintt',' printt'); assert uiq!=ui
open('paint/ui.nut','w').write(BASE.replace('@HAS@','[["TitanPaintClass",20],["TitanChassisImage",0]]')+uiq+r'''
ok(log.top().find("menu ready")!=null,"init: "+log.top())
TitanPaintUI_Saved(2,3)
TitanPaintUI_Saved(4,99)
ok(!(4 in TitanPaintUI.colors),"bad saved color ignored")
local b=BTN()
ok(b.on&&b.text=="Titan paint","lobby + Atlas: button on")
b.h[UIE_CLICK](b)
ok(uiGlobal.activeMenu==GetMenu("EditTitanLoadoutMenu"),"back closes, loop ends")
ok(CV=="2.5"&&keys.len()==0,"setting given back, wheel released")
OpenSubmenu(TitanPaintUI.menu,false)
TitanPaintUI.row=1
CLICK("TitanPaintSelectClass",3,UIE_CLICK)
ok(cmds.len()==1&&cmds.top()=="TitanPaintSet 2 "+CH(6)&&uiGlobal.activeMenu!=TitanPaintUI.menu,"pick a paint for loadout 2 sends and closes")
TitanPaintUI_Saved(2,1)
ok(TitanPaintUI.colors[2]==CH(6),"a pick of this session is kept")
cmds.clear()
TitanPaintUI_Server()
TitanPaintUI_Saved(2,1)
TitanPaintUI_Saved(3,7)
TitanPaintUI_Synced()
ok(cmds.len()==1&&cmds[0]=="TitanPaintSet 2 "+CH(6)&&TitanPaintUI.colors[3]==7,"another server gets the paint it doesn't have")
SET="titan_ogre"
b=BTN()
ok(b.on,"Ogre loadout: button on")
ticks=10
TitanPaintUI.colors[2]=34
Tick=function(){ uiGlobal.activeMenu=null }
b.h[UIE_CLICK](b)
ok(B("TitanPaintPortrait",0).img=="../ui/menu/pilotbots_paint/ogre_urban"&&TitanPaintUI.row==TitanPaintUI.rows,"Ogre portrait, opens at the paint in use")
SET="other"
b=BTN()
ok(!b.on&&b.text.find("not for")!=null,"unknown Titan: button off")
b.h[UIE_CLICK](b)
ok(uiGlobal.activeMenu!=TitanPaintUI.menu,"unknown Titan: click does nothing")
SET="titan_atlas"
LEVEL="mp_fracture"
b=BTN()
ok(!b.on&&b.text.find("lobby only")!=null,"in a match: button off")
b.h[UIE_CLICK](b)
ok(uiGlobal.activeMenu!=TitanPaintUI.menu,"in a match: click does nothing")
// the big Titan of the loadout menus
local P="../ui/menu/pilotbots_paint/"
local red=CH(5)
TitanPaintUI.colors={[0]=red,[1]=-1,[2]=CH(9)}
local pic=function(n){ return GetElementsByClassname(GetMenu(n),"TitanChassisImage")[0] }
local edit=pic("EditTitanLoadoutMenu")
edit.img="stock"
BTN()
ok(edit.img==P+"atlas_"+TitanPaintUI.names[CH(9)],"edit menu: the Titan of loadout 2 in its paint")
SET="titan_stryder"
edit.img="stock"
BTN()
ok(edit.img==P+"stryder_"+TitanPaintUI.names[CH(9)],"another chassis picked: that one in the same paint")
SET="other"
edit.img="stock"
BTN()
ok(edit.img=="stock","unknown Titan: stock picture")
SET="titan_ogre"
GetMenu("EditTitanLoadoutMenu").loadoutIDBeingEdited=1
BTN()
ok(edit.img=="stock","paint removed: stock picture")
GetMenu("EditTitanLoadoutMenu").loadoutIDBeingEdited=7
BTN()
ok(edit.img=="stock","never painted: stock picture")
local foc=function(n,i,want,why):(pic){ local p=pic(n); p.img="stock"; local b=GetElementsByClassname(GetMenu(n),"SelectLoadoutButtonClass")[i]; b.h[UIE_GET_FOCUS](b); ok(p.img==want,why+": "+p.img) }
foreach(n in ["EditTitanLoadoutsMenu","TitanLoadoutsMenu"])
{
 local bs=GetElementsByClassname(GetMenu(n),"SelectLoadoutButtonClass")
 bs[0].loadoutID=0; bs[1].loadoutID=1; bs[2].loadoutID=0
}
local l=GetElementsByClassname(GetMenu("EditTitanLoadoutsMenu"),"SelectLoadoutButtonClass")
l[0].s.isCustom<-true
l[1].s.isCustom<-true
l[2].s.isCustom<-false
foc("EditTitanLoadoutsMenu",0,P+"ogre_"+TitanPaintUI.names[red],"lobby list, painted loadout")
foc("EditTitanLoadoutsMenu",1,"stock","lobby list, loadout without paint")
foc("EditTitanLoadoutsMenu",2,"stock","lobby list, preset with the same number")
l[0].lock=true
foc("EditTitanLoadoutsMenu",0,"stock","locked loadout")
l[0].lock=false
foc("TitanLoadoutsMenu",0,"stock","match list, preset")
foc("TitanLoadoutsMenu",2,P+"ogre_"+TitanPaintUI.names[red],"match list, painted loadout")
EOF=function(){ EOF=null; TitanPaintUI.listButton=null }
foc("EditTitanLoadoutsMenu",0,"stock","focus gone before the end of the frame")
local L=GetMenu("EditTitanLoadoutsMenu")
GetMenu("EditTitanLoadoutMenu").loadoutIDBeingEdited=2
uiGlobal.loadoutBeingEdited={}
uiGlobal.activeMenu=GetMenu("EditTitanLoadoutMenu")
TitanPaintUI_MenuChanged()
pic("EditTitanLoadoutsMenu").img="stock"
uiGlobal.activeMenu=L
TitanPaintUI_MenuChanged()
ok(pic("EditTitanLoadoutsMenu").img==P+"ogre_"+TitanPaintUI.names[CH(9)],"back in the list: the loadout just edited")
foc("EditTitanLoadoutsMenu",1,"stock","then another one gets the focus")
TitanPaintUI_MenuChanged()
ok(pic("EditTitanLoadoutsMenu").img=="stock","and keeps it")
uiGlobal.activeMenu=null
TitanPaintUI_MenuChanged()
ok(TitanPaintUI.listButton==null,"all menus closed")
''')
open('paint/ui2.nut','w').write(BASE.replace('@HAS@','[]')+uiq+'ok(log.top().find("another mod")!=null,"menu replaced by another mod: no error")\n')
S=r'''
::ok<-function(c,m){ if(!c) throw "FAIL "+m; print("ok "+m+"\n") }
::MAP<-"@MAP@"
::GetMapName<-function(){return MAP}
::GAMETYPE<-"at"
::FIRETEAM<-"fireteam"
::PilotBotsLog<-function(t){ if(t.find("ERROR")!=null) throw t }
::disk<-"0:2,3:99 Ana Maria\n4 Bad\n"
::PilotBotsDataLoad<-function(n){return disk}
::PilotBotsDataSave<-function(n,t){disk=t}
::cb<-{}
::AddClientCommandCallback<-function(n,f){cb[n]<-f.bindenv(this)}
::IsValid<-function(p){return p!=null&&!("dead" in p&&p.dead)}
::ents<-[]
class Ent{ nm=null; own=null; dead=false; kv=null; constructor(){kv={spawnflags=0}} function SetOrigin(o){} function SetName(n){nm=n} function SetOwner(o){own=o} function Kill(){dead=true} }
::Vector<-function(x,y,z){return 0}
::CreateEntity<-function(c){ local e=Ent(); ents.append(e); return e }
::DispatchSpawn<-function(e,b){}
::live<-function(){ local r=[]; foreach(e in ents) if(!e.dead) r.append(e); return r }
::told<-function(){ local l=live(); if(l.len()!=1) throw "markers "+l.len(); return l[0].nm }
class Soul{ s=null; constructor(){s={}} }
class T{ dead=false; s=null; soul=null; pet=null; isT=false; constructor(){s={inGracePeriod=false}} function IsBot(){return false} function GetPlayerName(){return "Ana Maria"} function IsTitan(){return isT} function GetPetTitan(){return pet} function GetTitanSoul(){return soul} }
::GetPlayerArray<-function(){return []}
::Tick<-function(){ throw "end of thread" }
try { dofile("paint/sv.nut") } catch(e) { if(e!="end of thread") throw e }
local p=T()
local G=getroottable()
local set=function(a,b):(p,G){ cb.TitanPaintSet.acall([G,p,a,b]) }
'''
L=r'''
ok(TitanPaint.choices.len()==1&&TitanPaint.choices["Ana Maria"].len()==1,"bad saved values dropped")
foreach(x in ["99","abc","-2"]) set("1",x)
set("-1","1")
set("64","1")
cb.TitanPaintSet.acall([G,p,"1"])
ok(TitanPaint_Pairs("Ana Maria")=="0:2","bad values ignored")
set("1","4")
ok(disk.find("1:4")!=null&&disk.find("0:2")!=null,"lobby: black for loadout 1 saved: "+strip(disk))
set("0","-1")
ok(disk=="1:4 Ana Maria\n","none removes it")
cb.TitanPaintGet.acall([G,p])
TitanPaint_Update(p)
ok(told()=="titanpaint|-1|1:4"&&live()[0].own==p&&live()[0].kv.spawnflags==3,"marker with the saved paints")
TitanPaint_Update(p)
ok(ents.len()==1,"same text: marker kept")
p.dead=true
TitanPaint_RemoveOldMarks()
ok(live().len()==0&&TitanPaint.marks.len()==0,"player gone: marker gone")
'''
V=r'''
set("0","5")
ok(TitanPaint_Pairs("Ana Maria")=="0:2","match: changing refused")
set("3","7")
ok(TitanPaint.choices["Ana Maria"][3]==7,"match: a paint the server didn't have is taken")
set=null
TitanPaint.choices["Ana Maria"]={[0]=2,[1]=4}
TitanPaint_Update(p)
ok(told()=="titanpaint|-1|0:2,1:4","no loadout yet: no paint")
p.s.titanLoadoutIndex<-0
p.s.titanLoadoutCustom<-true
TitanPaint_Update(p)
ok(told()=="titanpaint|2|0:2,1:4","next Titan green")
local t=T()
t.soul=Soul()
p.pet=t
TitanPaint_Update(p)
p.s.titanLoadoutIndex=1
TitanPaint_Update(p)
ok(told()=="titanpaint|2|0:2,1:4","other loadout picked with the Titan out: stays green")
p.pet=null
p.isT=true
p.soul=t.soul
TitanPaint_Update(p)
ok(told()=="titanpaint|2|0:2,1:4","embarking: stays green")
p.isT=false
p.soul=null
TitanPaint_Update(p)
ok(told()=="titanpaint|4|0:2,1:4","Titan gone: the next one is black")
p.s.titanLoadoutCustom=false
TitanPaint_Update(p)
ok(told()=="titanpaint|-1|0:2,1:4","preset loadout: no paint")
p.s.titanLoadoutCustom=true
p.isT=true
p.soul=Soul()
p.s.inGracePeriod=true
TitanPaint_Update(p)
p.s.titanLoadoutIndex=0
TitanPaint_Update(p)
ok(told()=="titanpaint|2|0:2,1:4","spawned in a Titan: follows the loadout during the first seconds")
class Bot extends T { nm=null; ix=0; playerClassData=null; constructor(n,i,w){s={inGracePeriod=false};nm=n;ix=i;playerClassData={titan={playerSetFile="titan_ogre",primaryWeapon=w,offhandWeapons={[0]={weapon="rockets",mods=[]},[1]={weapon="vortex",mods=[]}}}}} function IsBot(){return true} function GetPlayerName(){return nm} function GetEntIndex(){return ix} }
::bots<-[Bot("Pilot Kilo",5,"arc"),Bot("Pilot Hawk",6,"arc")]
::GetPlayerArray<-function(){return bots}
local n=ents.len()
TitanPaint_UpdateBots()
local a=TitanPaint_BotColor(bots[0])
local text="titanpaintbots|5:"+a+",6:"+TitanPaint_BotColor(bots[1])
ok(ents.top().nm==text&&a>=0&&a<TitanPaint.names.len(),"bots in one marker: "+text)
TitanPaint_UpdateBots()
ok(ents.len()==n+1,"bots unchanged: marker kept")
bots[0].playerClassData.titan.primaryWeapon="rail"
ok(TitanPaint_BotColor(bots[0])!=a,"other loadout, other paint")
local seen={}
for(local i=0;i<4000;i++) seen[TitanPaint_BotColor(Bot("Pilot "+i,1,"arc"))]<-1
ok(seen.len()==TitanPaint.names.len(),"bots use every paint")
bots.clear()
TitanPaint_UpdateBots()
ok(ents.top().dead&&TitanPaint.botMark==null,"no bots: no marker")
'''
open('paint/sv.nut','w').write(sv); open('paint/svl.nut','w').write(S.replace('@MAP@','mp_lobby')+L); open('paint/svm.nut','w').write(S.replace('@MAP@','mp_fracture')+V)
C=r'''
::ok<-function(c,m){ if(!c) throw "FAIL "+m; print("ok "+m+"\n") }
::printt<-function(...){}
::IsValid<-function(e){return e!=null}
class E{ kind=0; nm=null; boss=null; par=null; mdl="x"; ix=0; cmds=null function GetEntIndex(){return ix}
 constructor(k,n=null){kind=k;nm=n;cmds=[]} function IsPlayer(){return kind==1} function IsNPC(){return kind==2} function GetBossPlayer(){return boss} function GetParent(){return par} function GetPlayerName(){return nm} function GetModelName(){return mdl} function ClientCommand(c){cmds.append(c)} }
::me<-E(1,"Ana Maria")
::GetLocalClientPlayer<-function(){return me}
::GetLocalViewPlayer<-function(){return me}
class M{ nm=null; own=null; constructor(n,o){nm=n;own=o} function GetName(){return nm} function GetOwner(){return own} }
::bob<-E(1,"Bob")
::refs<-[M("LoadoutCrateMarker0",null),M("titanpaint|7|",null),M("titanpaint|3|0:2,1:4",me),M("titanpaint|1|0:9",bob),M("titanpaintbots|7:3,9:12",null)]
::kilo<-E(1,"Pilot Zulu")
kilo.ix=9
::GetPlayerArray<-function(){return [me,bob,kilo]}
::GetClientEntArrayBySignifier<-function(c){return refs}
::n<-0
::Tick<-function(){ n++; if(n>3) throw "end of thread" }
try { dofile("paint/cl_real.nut") } catch(e) { if(e!="end of thread") throw e }
ok(me.cmds.len()==5&&me.cmds[0]=="TitanPaintGet"&&me.cmds[2]=="script_ui TitanPaintUI_Saved(0,2)"&&me.cmds[3]=="script_ui TitanPaintUI_Saved(1,4)"&&me.cmds[4]=="script_ui TitanPaintUI_Synced()","asks the server, passes the own saved paints to the menu once")
local F=VMTCallback_TitanPaintFrame
ok(F(me)==4&&TitanPaintCl.colors.len()==3&&F(kilo)==13,"own Titan purple, bot from the shared marker, other markers ignored")
ok(F(bob)==2&&F(E(1,"Pilot Kilo"))==0,"friend red, bot stock")
local t=E(2)
t.boss=me
local h=E(0)
h.par=t
ok(F(t)==4&&F(h)==4,"own auto Titan and its hatch")
ok(F(E(2))==0&&F(E(0))==0,"Titan without owner, loose prop")
local arms=E(0)
arms.mdl="models/weapons/arms/AtlasPOV.mdl"
ok(F(arms)==4,"arms in first person")
arms.mdl="models/weapons/arms/ogrepov.mdl"
TitanPaintCl.cache={}
ok(F(arms)==4&&VMTCallback_TitanPaintBase(arms)==1&&VMTCallback_TitanPaintBase(E(0))==0,"Ogre arms; grey armor only under a paint")
ok(F(null)==0&&!TitanPaintCl.failed,"no entity: no paint")
ok(F(5)==0&&TitanPaintCl.failed&&F(bob)==0,"an error turns it off")
'''
open('paint/cl_real.nut','w').write(prep(open(R+'cl_titanpaint.nut').read())); open('paint/clt.nut','w').write(C)
for f in ('ui','ui2','svl','svm','clt'):
    r=subprocess.run(['./sq.exe','paint/%s.nut'%f],capture_output=True,text=True,timeout=20); o=r.stdout+r.stderr
    print('==',f); print('\n'.join(l for l in o.splitlines() if l.startswith('ok') or 'FAIL' in l or l.startswith('Error') or (l.startswith('AN ERROR') and 'end of thread' not in l) or 'error' in l.lower() and 'end of thread' not in l and 'AN ERROR' not in l))
