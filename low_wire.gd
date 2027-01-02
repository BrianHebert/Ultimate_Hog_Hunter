extends Node

# Co-op for every map. Each hunter runs their own body, gun and truck and tells
# the others how they stand. The host owns the hogs, the gunmen and the job.
# A round that lands on a hog here is claimed from the host, who decides.
const RATE=.05
const HERD_RATE=.066
const MAP_RATE=.2
const LAG=.11
const STRIDE=17
const KINDS=["forager","pack","titan","hunter","pal","scout","gunman"]
const MODES=["idle","walk","graze","stalk","dash","break","windup","rush","stun","recover","fly"]
const SIMPLE=["origin","yaw","pitch","velocity","vertical","stride","height","air","flat","gun","kit","ads","raise","cycle","loading","flash","sway","left","right","shift","loose","goggles","flip","lost","swing","run","doing","lamp","rise","down"]
const REVIVE=3.
const TINTS=["ffd27a","7fe0c0","8fb8ff","ff9f8f"]
var g
var party
var mates={}             # id -> {figure, now, was, at, hp, ...}
var clock=0.
var send_in=0.
var herd_in=0.
var map_in=0.
var next_id=1
var by_id={}
var gone={}
var depth=0
var applying=false
var bomb_id=0
var ghosts={}
var helping=0.
var scores={}
var wiped=0.

func setup(game,owner):
 g=game
 party=owner

func L(): return g.lowland
func on(): return party.active
func boss(): return not party.active or party.hosting
func me(): return party.local_id if party.peer!=null else 1
func social(): return party.peer!=null and party.players.has(party.local_id) and (party.hosting or 1 in multiplayer.get_peers()) and not party.active and g.porch.yard!=null

func others():
 var out=[]
 for id in party.players:
  if id!=me() and (id in multiplayer.get_peers() or not party.hosting): out.append(id)
 return out

# To everybody else. Guests only know the host, so the host passes it on.
func spread(fn,args,safe=true,skip=0):
 if party.peer==null: return
 if party.hosting:
  for id in party.players:
   if id!=1 and id!=skip and id in multiplayer.get_peers(): (heard if safe else glimpsed).rpc_id(id,party.round_id,fn,args)
 else: (heard if safe else glimpsed).rpc_id(1,party.round_id,fn,args)

# To the host alone, or done right here when this is the host.
func ask(fn,args):
 if boss(): callv("do_"+fn,[me()]+args)
 else: asked.rpc_id(1,party.round_id,fn,args)

func to(id,fn,args):
 if id==me(): callv("on_"+fn,[1]+args)
 # Guests always go through the host's desk, also for something meant for the host himself.
 elif not party.hosting: ask("pass_on",[id,fn,args])
 elif id in multiplayer.get_peers(): heard.rpc_id(id,party.round_id,fn,args)

func do_pass_on(from,id,fn,args):
 if fn in ["revive","attach","toss"] and party.players.has(id):
  if id==1: callv("on_"+fn,[from]+args)
  else: heard.rpc_id(id,party.round_id,fn,args)

const PUBLIC=["keep","state","fired","bomb","boom","truck","truck_do","leave_seat"]
@rpc("any_peer","call_remote","reliable")
func heard(serial:int,fn:String,args:Array): take(serial,fn,args,true)
# No channel number here: a connection over the internet only has the standard ones.
@rpc("any_peer","call_remote","unreliable_ordered")
func glimpsed(serial:int,fn:String,args:Array): take(serial,fn,args,false)

func take(serial,fn,args,safe):
 var from=multiplayer.get_remote_sender_id()
 if party.peer==null or serial!=party.round_id: return
 if party.hosting:
  # Help meant for the host himself, the way copies from before 31 December send it.
  if fn in ["revive","attach","toss"] and party.players.has(from) and ready_here():
   callv("on_"+fn,[from]+args)
   return
  # Guests may only speak for themselves.
  if fn not in PUBLIC or not party.players.has(from): return
  spread("relayed",[from,fn,args],safe,from)
 elif from!=1: return
 if not ready_here(): return
 if fn=="relayed": callv("on_"+args[1],[args[0]]+args[2])
 else: callv("on_"+fn,[from]+args)

@rpc("any_peer","call_remote","reliable")
func asked(serial:int,fn:String,args:Array):
 var from=multiplayer.get_remote_sender_id()
 if not party.hosting or not party.active or serial!=party.round_id or not party.players.has(from) or not ready_here(): return
 if has_method("do_"+fn): callv("do_"+fn,[from]+args)

func ready_here(): return g.lowland.map!=null and (party.active or social())

# ---------------------------------------------------------------- start and end

func begin():
 clock=0.
 syringe()
 for id in party.players: scores[id]=0
 # Hunters line up next to each other instead of inside each other.
 var ids=party.players.keys()
 ids.sort()
 var i=ids.find(me())
 var M=g.lowland.map
 var spot=M.spawn_point(i)
 g.origin=spot[0]
 g.origin.y=g.lowland.height(g.origin)
 g.yaw=spot[1]
 M.start=g.origin
 M.start_yaw=g.yaw

# The world you are already in gets names for everything, so friends can hear about it.
func open_up():
 syringe()
 for e in L().actors:
  e.erase("nid")
  born(e,e.home)
 scores[1]=0

# Everybody is gone, you play on alone.
func close_up():
 for e in L().actors: e.erase("nid")
 if L().down>0.: L().down=minf(L().down,2.)

# Somebody came in while the others are already out there.
func welcome(id):
 scores[id]=0
 for e in L().actors:
  if not e.has("nid"): continue
  to(id,"spawned",[e.nid,[e.kind,e.p.x,e.p.z],{}])
  for name in e.parts: if e.parts[name].lost: to(id,"happened",["sever",e.nid,name,Vector3.UP])
  if e.dead: to(id,"happened",["kill",e.nid,Vector3.ZERO])
  # Say once more where it lies.
  e.still=0.
 var T=L().trucks
 for i in T.trucks.size():
  T.trucks[i].quiet=0
  for k in T.trucks[i].loose: to(id,"truck_do",[i,"lose_wheel",[k,Vector3.ZERO],1])

# Hogs that go to sleep far away, or carcasses that are cleared up.
func vanish(list):
 var ids=[]
 for e in list:
  if e.has("nid"): ids.append(e.nid)
  L().map.clean(e)
 if ids and party.active: spread("vanished",[ids])

func on_vanished(_from,ids):
 for nid in ids:
  gone[nid]=true
  var e=by_id.get(nid)
  if e: L().map.clean(e)

# How far the closest hunter is, seen from above, alive or not.
func nearest_flat(p):
 var best=INF
 for h in hunters(): best=minf(best,Vector2(h.p.x-p.x,h.p.z-p.z).length())
 return best

func clear():
 for id in mates.keys(): forget(id)
 by_id={}
 gone={}
 ghosts={}
 next_id=1
 depth=0
 applying=false
 helping=0.
 wiped=0.
 scores={}
 torn=[0.,0.,0.,0.,0.]

func forget(id):
 if not mates.has(id): return
 var m=mates[id]
 if m.figure: drop_figure(m.figure)
 if m.has("tag") and is_instance_valid(m.tag): m.tag.queue_free()
 for b in m.get("pieces",{}).values():
  if is_instance_valid(b): b.queue_free()
 mates.erase(id)

func drop_figure(e):
 for n in e.get("tools",[]):
  if is_instance_valid(n): n.queue_free()
 if is_instance_valid(e.root): e.root.queue_free()

# ---------------------------------------------------------------- what others see of me

func pack():
 var L0=L()
 var s=L0.body.state()
 var out=[]
 for key in SIMPLE: out.append(s.get(key))
 var parts=[]
 var i=0
 for name in s.parts:
  var row=s.parts[name]
  var rest=L0.arms.parts[name].rest
  if row[0].origin.distance_squared_to(rest)>.0000003 or not row[0].basis.is_equal_approx(Basis.IDENTITY) or not row[1]: parts.append([i,row[0],row[1]])
  i+=1
 var T=L0.trucks
 var extra={}
 for key in ["grab","seat","turn","bend","grip","u","tool","calm","prone","sled","swim"]:
  if s.has(key): extra[key]=s[key]
 if T.me and T.trucks.has(T.me):
  # Places on a moving truck travel in truck space.
  var t=T.trucks.find(T.me)
  var inv=T.me.root.global_transform.affine_inverse()
  extra.truck=[t,T.seat,T.gunner,T.bed,inv*s.origin]
  if extra.has("grab"): extra.grab=[inv*extra.grab[0],inv*extra.grab[1]]
  if extra.has("seat"): extra.seat=inv*extra.seat
  if T.gunner:
   var q=T.me.guns[T.gunner]
   extra.mount=[q.turn,q.tip,q.spin,q.belt,q.heat,q.locked]
 if L0.puppet:
  var rag={}
  for name in L0.puppet.parts:
   var p=L0.puppet.parts[name]
   if L0.rider(name) or not is_instance_valid(p.node) or p.lost: continue
   rag[name]=[p.node.global_position,p.node.global_basis.get_rotation_quaternion()]
  extra.rag=rag
 if L0.map.riding: extra.aboard=true
 var haul=L0.haul.extra()
 if haul: extra.haul=haul
 if L0.haul.pushing(): extra.push=true
 if L0.limbs.carry: extra.bit=L0.limbs.carry
 if L0.limbs.wind>0.: extra.wind=L0.limbs.wind
 if L0.limbs.carry and L0.limbs.work>0.: extra.fit=L0.limbs.work
 var bits={}
 for k in L0.limbs.loose:
  var b=L0.limbs.loose[k]
  if is_instance_valid(b): bits[k]=[b.global_position,b.global_basis.get_rotation_quaternion()]
 if bits: extra.bits=bits
 if L0.down>0.: extra.dead=true
 if L0.arms.loading>0.: extra.load=true
 if absf(L0.peek)>.02: extra.peek=snappedf(L0.peek,.02)
 extra.hp=int(ceilf(g.hp))
 extra.e=g.key(KEY_F) and L0.puppet==null
 extra.foot=not T.riding() and not T.bed and L0.puppet==null and L0.down<=0. and T.carried==null
 return [out,parts,extra]

func on_state(from,out,parts,extra):
 if not party.players.has(from): return
 if out.size()!=SIMPLE.size() or not out[0] is Vector3 or not out[0].is_finite(): return
 if not mates.has(from): mates[from]={"figure":null,"was":null,"now":null,"at":0.,"span":RATE,"hp":100,"flash":0.}
 var s={}
 for i in SIMPLE.size(): s[SIMPLE[i]]=out[i]
 s.diff=parts
 s.extra=extra
 var m=mates[from]
 m.was=m.now
 m.now=s
 m.span=clampf(clock-m.at,.03,.2)
 m.at=clock
 m.hp=extra.get("hp",100)

# Do something with the looks of another hunter on.
func dressed_as(id,what,lost=0):
 var p=party.players[id][1]
 var keep=[g.data.look,g.data.get("lowfit",{}),g.data.get("goggles",false),g.lost]
 g.data.look=p[3]
 g.data.lowfit={"top":p[5][0],"bottom":p[5][1],"top_color":p[5][2],"bottom_color":p[5][3]}
 g.data.goggles=p[4]
 g.lost=lost
 L().looks.refresh()
 var out=what.call()
 g.data.look=keep[0]
 g.data.lowfit=keep[1]
 g.data.goggles=keep[2]
 g.lost=keep[3]
 L().looks.refresh()
 return out

func build_mate(id,m):
 m.figure=dressed_as(id,func(): return L().looks.build(g.world))
 m.figure.kind="mate"
 m.worn=party.players[id][1].slice(3).duplicate(true)
 m.figure.person=true
 m.figure.peer=id
 m.figure.dead=false
 m.figure.marks=0
 m.lost=0
 if is_instance_valid(m.get("tag")): m.tag.queue_free()
 var tag=Label3D.new()
 tag.text=title(id)
 tag.font_size=44
 tag.pixel_size=.005
 tag.outline_size=10
 tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
 tag.modulate=Color(tint(id))
 tag.no_depth_test=party.active and L().map.versus==false
 g.world.add_child(tag)
 m.tag=tag

func title(id):
 var ids=party.players.keys()
 ids.sort()
 return "HOST" if id==1 else "HUNTER %d"%(ids.find(id)+1)

func tint(id):
 var ids=party.players.keys()
 ids.sort()
 return TINTS[maxi(0,ids.find(id))%4]

func show_mates(dt):
 for id in mates.keys():
  if not party.players.has(id): forget(id); continue
  var m=mates[id]
  if m.now==null: continue
  if m.figure==null or not is_instance_valid(m.figure.root): build_mate(id,m)
  # Somebody changed clothes: the body we already have gets the new ones.
  var wears=party.players[id][1].slice(3)
  if m.worn!=wears:
   m.worn=wears.duplicate(true)
   dressed_as(id,func(): L().looks.dress(m.figure),m.lost)
  var u=clampf((clock-m.at)/m.span,0.,1.25)
  var a=m.was if m.was else m.now
  var b=m.now
  var s=b.duplicate()
  var near=a.origin.distance_to(b.origin)<5.
  if near:
   s.origin=a.origin.lerp(b.origin,u)
   s.velocity=a.velocity.lerp(b.velocity,minf(u,1.))
   s.stride=lerpf(a.stride,b.stride,u)
   s.height=lerpf(a.height,b.height,minf(u,1.))
   s.ads=lerpf(a.ads,b.ads,minf(u,1.))
  s.yaw=lerp_angle(a.yaw,b.yaw,minf(u,1.))
  s.pitch=lerpf(a.pitch,b.pitch,minf(u,1.))
  m.flash=maxf(0.,m.flash-dt)
  s.flash=maxf(s.flash,m.flash)
  var q=L().arms.SPEC[s.gun]
  var k=s.kit
  var scope=k[3] and s.gun!=5
  s.reload=q.kind
  s.line=q.optic.y+.047 if scope else q.eye[0]
  s.deep=(-.33-q.optic.z if k[3]==1 else -.25-q.optic.z) if scope else q.eye[1]
  if q.left==null: s.deep=minf(s.deep,-.4)
  s.parts={}
  var x=s.extra
  for key in ["turn","bend","grip","u","calm","peek","prone","swim"]:
   if x.has(key): s[key]=x[key]
  m.truck=null
  if x.has("truck") and x.truck[0]>=0 and x.truck[0]<L().trucks.trucks.size():
   var t=L().trucks.trucks[x.truck[0]]
   m.truck=t
   var there=t.root.global_transform
   s.origin=there*x.truck[4]
   if x.has("grab"): s.grab=[there*x.grab[0],there*x.grab[1]]
   if x.has("seat"): s.seat=there*x.seat
   if x.truck[2] and t.guns.has(x.truck[2]) and x.has("mount"):
    var gun=t.guns[x.truck[2]]
    gun.turn=x.mount[0]
    gun.tip=x.mount[1]
    gun.spin=x.mount[2]
    gun.belt=x.mount[3]
    gun.heat=x.mount[4]
    gun.locked=x.mount[5]
    gun.manned=clock+.4
    L().trucks.aim_mount(gun)
  else:
   if x.has("grab"): s.grab=x.grab
   if x.has("seat"): s.seat=x.seat
  if x.has("tool"): s.tool=x.tool
  if x.has("haul"): L().haul.mate_pose(s,x.haul)
  m.view=s
  var e=m.figure
  e.root.visible=not x.has("aboard")
  m.tag.visible=e.root.visible and (id!=me())
  if s.lost!=m.lost: maim(e,s.lost,m,id,s)
  if x.has("rag"): limp_pose(e,x.rag)
  elif e.root.visible:
   if m.get("ragged",false):
    # Back on their feet: every joint returns to where it hangs.
    for name in e.parts:
     var p=e.parts[name]
     p.node.transform=Transform3D(Basis.IDENTITY,p.rest)
    if e.has("mem"): e.erase("mem")
   L().body.pose(e,s,dt)
   if e.has("gun"):
    # Moving gun parts come over by number.
    var names=e.gun.parts.keys()
    names.erase("gun")
    for name in names:
     if name not in ["mag","mag2","iron","iron2","round"]: e.gun.parts[name].node.position=e.gun.parts[name].rest
    for row in s.diff:
     if row[0]<names.size():
      e.gun.parts[names[row[0]]].node.transform=row[1]
      e.gun.parts[names[row[0]]].node.visible=row[2]
  m.ragged=x.has("rag")
  if e.has("gun") and is_instance_valid(e.gun.root):
   e.gun.flash.visible=s.flash>0.
   e.gun.glow.light_energy=s.flash*70.
   if e.gun.has("lamp"): e.gun.lamp.visible=s.lamp and not x.has("rag")
   if x.has("rag"): e.gun.root.hide()
  m.tag.global_position=s.origin+Vector3.UP*(2.15 if not x.has("rag") else 1.1)
  m.tag.scale=Vector3.ONE*clampf(m.tag.global_position.distance_to(g.cam.global_position)/7.,.3,3.)
  m.tag.text=title(id)+("   DOWN" if x.has("dead") else "")

func limp_pose(e,rag):
 e.root.global_transform=Transform3D.IDENTITY
 for name in e.parts:
  if not rag.has(name) or e.parts[name].lost: continue
  e.parts[name].node.global_transform=Transform3D(Basis(rag[name][1]),rag[name][0])

# Their lost limbs, shown on their figure with the wound closed over.
func maim(e,lost,m,id,s):
 if not m.has("pieces"): m.pieces={}
 for i in 5:
  var bit=1<<i
  if lost&bit and not m.lost&bit:
   # It flies off here too, not just on their own screen.
   var was=m.lost
   m.pieces[i]=dressed_as(id,func(): return L().limbs.cut_loose(i,s.origin,s.yaw,m.get("blow",Vector3.ZERO)*1.5),was)
   g.sound.hear("hit_flesh",s.origin+Vector3.UP,2.)
  elif m.lost&bit and not lost&bit:
   if is_instance_valid(m.pieces.get(i)): m.pieces[i].queue_free()
   m.pieces.erase(i)
 if lost==0: L().wash(e)
 var keep=g.lost
 var shown=L().body.shown
 g.lost=lost
 L().limbs.show(e)
 g.lost=keep
 m.lost=lost

# Everyone the host's animals and gunmen may go after.
func hunters():
 var out=[local_view()]
 if not party.active: return out
 for id in mates:
  var m=mates[id]
  if not m.has("view"): continue
  var x=m.view.extra
  out.append({"id":id,"p":m.view.origin,"v":m.view.velocity,"h":m.view.height,"yaw":m.view.yaw,"peek":Vector3(cos(m.view.yaw),0,-sin(m.view.yaw))*L().LEAN*x.get("peek",0.),"down":x.has("dead") or x.has("aboard"),"limp":x.has("rag"),"cab":x.has("truck") and x.truck[1]!=0,"bed":x.has("truck") and (x.truck[3] or x.truck[2]!=0),"truck":m.truck,"foot":x.get("foot",false),"use":x.get("e",false),"aboard":x.has("aboard"),"seat":x.truck[1] if x.has("truck") else 0})
 return out

func local_view():
 var L0=L()
 var T=L0.trucks
 return {"id":me(),"p":g.origin,"v":g.speed,"h":g.height,"yaw":g.yaw,"peek":L0.peek_off(),"down":L0.down>0. or L0.map.riding,"limp":L0.puppet!=null,"cab":T.in_cab(),"bed":T.bed or T.gunner!=0,"truck":T.me,"foot":L0.down<=0. and L0.puppet==null and not T.riding() and not T.bed and T.carried==null and not L0.map.riding,"use":g.key(KEY_F),"aboard":L0.map.riding,"seat":T.seat}

# Whoever is closest. Animals stick with a choice for a moment.
func prey(e):
 if not party.active:
  var h=local_view()
  if L().map.sheltered(h.p): h.down=true
  return h
 var list=hunters()
 var best=null
 var far=INF
 for h in list:
  if h.down or L().map.sheltered(h.p): continue
  var d=h.p.distance_squared_to(e.p)*(.6 if e.get("prey",0)==h.id else 1.)
  if d<far:
   far=d
   best=h
 if best==null:
  best=list[0]
  best.down=true
 e.prey=best.id
 return best

func nearest(p):
 var best=INF
 for h in hunters():
  if not h.down: best=minf(best,h.p.distance_to(p))
 return best

func hurt(h,amount,force):
 if h.id==me(): L().wound(amount,force)
 else: to(h.id,"harmed",[amount,force])

func throw(h,away,up,out,amount):
 if h.id==me():
  L().fling(away,up,out)
  L().wound(amount,Vector3.ZERO)
 else: to(h.id,"thrown",[away,up,out,amount])

func on_harmed(_from,amount,force): L().wound(amount,force)
func on_thrown(_from,away,up,out,amount):
 L().fling(away,up,out)
 L().wound(amount,Vector3.ZERO)

# ---------------------------------------------------------------- hogs and gunmen

func born(e,row,more={}):
 if not party.active or not party.hosting: return
 e.nid=next_id
 next_id+=1
 by_id[e.nid]=e
 spread("spawned",[e.nid,row,more])

func on_spawned(_from,nid,row,more):
 if gone.has(nid) or by_id.has(nid): return
 applying=true
 var e
 if row[0]=="gunman": e=L().foes.add(Vector3(row[1],0,row[2]),more.squad,more.gun,more.perch,1,more.seed,more.get("car"))
 else:
  e=L().add(row)
  if more.has("special"): L().map.run.dress(e,more.special)
 applying=false
 if e==null: return
 e.nid=nid
 e.net=[e.p,e.p,e.yaw,e.yaw,clock,.07]
 by_id[nid]=e

func send_herd():
 var data=PackedFloat32Array()
 for e in L().actors:
  if e.dead or not e.has("nid"): continue
  var f=e.get("fly",{})
  var row=[e.nid,e.p.x,e.p.y,e.p.z,e.yaw,e.v,MODES.find("fly" if f else e.mode),0.,0.,0.,0.,0.,0.,0.,0.,0.,e.get("dir",0.)]
  if f:
   row[1]=f.at.x
   row[2]=f.at.y
   row[3]=f.at.z
   row[7]=f.spin
   row[8]=f.side
   row[9]=f.yaw
  elif e.kind=="gunman":
   row[7]=e.pitch
   row[8]=e.height
   row[9]=e.stride
   row[10]=e.get("motion",Vector3.ZERO).x
   row[11]=e.get("motion",Vector3.ZERO).z
   row[12]=e.reload
   row[13]=float(e.burst>0 or (e.sees and e.path.is_empty()))
   row[14]=float(e.awake)
   row[15]=e.swing
  else:
   row[7]=e.lunge
   row[8]=e.fear
   row[9]=e.alert
   row[10]=e.jolt
   row[11]=e.left
  data.append_array(row)
  # Small packets get through where one big one would be lost whole.
  if data.size()>=STRIDE*14:
   spread("herd",[data],false)
   data=PackedFloat32Array()
 if data.size(): spread("herd",[data],false)

func on_herd(_from,data):
 for i in range(0,data.size(),STRIDE):
  var e=by_id.get(int(data[i]))
  if e==null or e.dead: continue
  var n=e.net
  var p=Vector3(data[i+1],data[i+2],data[i+3])
  n[0]=e.p if e.p.distance_to(p)<6. else p
  n[1]=p
  n[2]=e.yaw
  n[3]=data[i+4]
  n[5]=clampf(clock-n[4],.04,.2)
  n[4]=clock
  e.v=data[i+5]
  var mode=MODES[clampi(int(data[i+6]),0,MODES.size()-1)]
  if mode=="fly":
   if not e.has("fly"): e.fly={"v":Vector3.ZERO}
   e.fly.at=p
   e.fly.spin=data[i+7]
   e.fly.side=data[i+8]
   e.fly.yaw=data[i+9]
  else:
   e.erase("fly")
   if e.kind!="gunman":
    if mode=="windup" and e.mode!="windup": e.puff=0.
    if mode=="stun" and e.mode!="stun": L().daze(e)
    if mode=="rush" and e.mode!="rush": L().flare(e,0.)
    e.mode=mode
    e.lunge=data[i+7]
    e.fear=data[i+8]
    e.alert=data[i+9]
    e.jolt=maxf(e.jolt,data[i+10])
    e.left=data[i+11]
    e.dir=data[i+16]
   else:
    e.pitch=data[i+7]
    e.height=data[i+8]
    e.next_stride=data[i+9]
    e.motion=Vector3(data[i+10],0,data[i+11])
    e.speed=e.motion
    e.reload=data[i+12]
    e.sees=data[i+13]>.5
    e.path=[]
    e.awake=data[i+14]>.5
    e.swing=data[i+15]

# A guest's hogs only glide between what the host said.
func follow(e,dt):
 var n=e.net if e.has("net") else [e.p,e.p,e.yaw,e.yaw,clock,.07]
 var u=clampf((clock-n[4])/n[5],0.,1.3)
 e.p=n[0].lerp(n[1],u)
 e.yaw=lerp_angle(n[2],n[3],minf(u,1.))
 var L0=L()
 if e.kind=="gunman":
  if not e.awake:
   e.root.hide()
   return
  if e.has("car"):
   e.flash=maxf(0.,e.flash-dt)
   return
  e.root.show()
  e.root.position=e.p
  e.flash=maxf(0.,e.flash-dt)
  e.stride=lerpf(e.stride,e.get("next_stride",e.stride),1.-exp(-dt*14.))
  e.lost=L0.foes.lost(e)
  L0.body.pose(e,L0.foes.state(e),dt)
  return
 if e.has("fly"):
  L0.tumble_pose(e)
  return
 e.beat+=e.v*dt*(4.4 if e.person else [3.9,3.3,1.75][["forager","pack","titan"].find(e.kind)])
 if e.kind=="titan" and e.mode=="windup":
  e.left=maxf(0.,e.left-dt)
  e.puff-=dt
  if e.puff<=0.:
   e.puff=.105
   L0.snort(e)
 if e.kind=="titan" and e.mode=="stun": e.left=maxf(0.,e.left-dt)
 e.lunge=maxf(0.,e.lunge-dt)
 L0.animate(e,dt)

# The host repeats what it did to an animal, so every screen loses the same leg.
func echo(what,e,args):
 if not party.active or not party.hosting or not e.has("nid"): return
 spread("happened",[what,e.nid]+args)

func on_happened(_from,what,nid,a=null,b=null,c=null,d=null,f=null):
 var e=by_id.get(nid)
 if e==null: return
 applying=true
 match what:
  "sever":
   if e.parts.has(a) and not e.parts[a].lost: L().sever(e,a,b)
  "kill":
   gone[nid]=true
   L().kill(e,a)
  "hit": L().mark_hit(e,a,b,c,d,f)
  "dress": L().map.run.dress(e,a)
 applying=false

func claim(h,s,dir,power):
 asked.rpc_id(1,party.round_id,"claim",[h.e.get("nid",0),h.name,h.local,h.n,dir,power,h.at])

func do_claim(from,nid,name,local,n,dir,power,at):
 var e=by_id.get(nid)
 if e==null or not e.parts.has(name) or not is_finite(power) or power>3000.: return
 var part=e.parts[name]
 if not is_instance_valid(part.mesh): return
 L().strike({"e":e,"name":name,"local":local,"at":part.mesh.global_transform*local,"n":n},{"power":power,"by":from,"final":true},dir)

func do_run_over(from,nid,damage,way,fast):
 var e=by_id.get(nid)
 if e and not e.dead: L().run_over(e,minf(damage,900.),way,fast)

func do_map(from,what,a): L().map.asked(from,what,a)

func on_town(_from,what,a): if L().map.home: L().map.town.heard(what,a); L().map.knot.heard(what,a); L().map.frost.heard(what,a)
func do_skip_time(_from):
 if L().map.home: L().map.skip_time()
func do_noise(_from,p,radius): L().startle(minf(radius,90.),p)

func pay(amount,text=""):
 if boss() and party.active: spread("paid",[amount,text])
 on_paid(1,amount,text)

func on_paid(_from,amount,text=""):
 g.earned+=amount
 g.data.cash+=amount
 g.profile.save()
 L().map.paid(amount)
 if amount>0: g.say(text if text!="" else "+$%d"%amount,1.1)

func tell(text,time=3.):
 if party.active and party.hosting: spread("told",[text,time])
 g.sound.own("radio")
 g.say(text,time)

func on_told(_from,text,time):
 g.sound.own("radio")
 g.say(text,time)

func on_carcass(_from,nid,row,tip=Vector2.ZERO): L().haul.heard(nid,row,tip)
func on_crushed(_from,nid,amount):
 var e=by_id.get(nid)
 if e: L().haul.squash(e,amount)
func on_dropped(_from,nid): L().haul.thrown_by_friend(nid)
func do_heave(from,nid,way):
 var e=by_id.get(nid)
 if e and way is Vector3 and way.is_finite() and L().haul.crew(e).any(func(q): return q[0]==from): L().haul.launch(e,way)

func on_sold(_from,nid): L().map.gone_for(nid)

func on_gift(_from,kind,amount): L().map.run.take_gift(kind,amount)

# ---------------------------------------------------------------- shots, bombs, blasts

func shot(gun,quiet,p,rays):
 if party.active: spread("fired",[gun,quiet,p,rays],false)

func on_fired(from,gun,quiet,p,rays):
 var m=mates.get(from)
 if m: m.flash=.06
 g.sound.report_layer(gun,quiet,p,false,110.)
 for v in rays.slice(0,8):
  var s={"p":p,"v":v,"age":0.,"power":0.,"row":[1.,0],"passed":0,"through":[],"ghost":true}
  if gun<0 and randi()%3==0: s.streak=L().trucks.tracer()
  L().shots.append(s)
 if party.hosting: L().startle(13. if quiet else (40. if gun<0 else 34.),p)

func foe_shot(gun,p,rays):
 if party.active: spread("foe_fired",[gun,p,rays],false)

func on_foe_fired(_from,gun,p,rays):
 g.sound.report_layer(gun,false,p,false,110.)
 for v in rays: L().foes.bullet(p,v,gun,{})

func bomb(b):
 if not party.active or applying: return
 bomb_id+=1
 b.nid="%d-%d"%[me(),bomb_id]
 spread("bomb",[b.nid,b.kind,b.n.position,b.v,b.fuse])

func on_bomb(_from,nid,kind,p,v,fuse):
 applying=true
 var b=L().kit.launch(kind,p,v,fuse)
 if kind=="mine": b.lamp=L().piece("mine_off",b.n)
 applying=false
 b.ghost=true
 b.nid=nid
 ghosts[nid]=b

func boom(b,p):
 if party.active and not b.get("ghost",false): spread("boom",[b.get("nid",""),b.kind,p])

func on_boom(_from,nid,kind,p):
 if ghosts.has(nid):
  var b=ghosts[nid]
  ghosts.erase(nid)
  L().kit.bombs.erase(b)
  if is_instance_valid(b.n): b.n.queue_free()
 var row=L().kit.BLAST.get(kind)
 if row: L().trucks.explode(p,row[0],row[1])

# ---------------------------------------------------------------- hunter on hunter

# A round counts on another hunter exactly as it does on a gunman.
const SHARE={"body":1.,"head":2.1,"arm":.42,"leg":.42}
const HOLDS=[60.,60.,60.,60.,95.]      # what a limb takes before it comes off
var torn=[0.,0.,0.,0.,0.]

func hit_hunter(h,s,dir,power):
 mates[h.e.peer].blow=dir
 if party.hosting: do_hit_mate(me(),h.e.peer,h.name,h.local,h.n,dir,power)
 else: asked.rpc_id(1,party.round_id,"hit_mate",[h.e.peer,h.name,h.local,h.n,dir,power])

func do_hit_mate(from,id,name,local,n,dir,power):
 if not L().map.pvp or power>900. or id==from: return
 spread("shot_hunter",[from,id,name,local,n,dir,power])
 on_shot_hunter(1,from,id,name,local,n,dir,power)

func on_shot_hunter(_from,by,id,name,local,n,dir,power):
 if id==me(): shot_me(by,name,local,n,dir,power)
 elif by!=me() and mates.has(id) and mates[id].figure:
  mates[id].blow=dir
  L().mark_hit(mates[id].figure,name,local,n,dir,power)

func shot_me(by,name,local,n,dir,power):
 var L0=L()
 if not L0.map.pvp: return
 var body=L0.puppet if L0.puppet else L0.shade
 if not body.parts.has(name) or body.parts[name].lost: return
 var limb=-1
 for i in 5:
  var top=L0.limbs.part_name(body,i)
  if name==top or body.parts[name].parent==top: limb=i
 if L0.puppet:
  L0.mark_hit(body,name,local,n,dir,power)
  if limb>=0:
   # Lying there does not keep them on.
   torn[limb]+=power
   if torn[limb]>=HOLDS[limb]:
    torn[limb]=0.
    L0.limbs.tear(limb,dir)
  return
 if L0.down>0.: return
 L0.spray(g.origin+Vector3.UP*(g.height*.7),n*1.2-dir*.4,7)
 g.sound.own("hit_flesh")
 if limb>=0:
  torn[limb]+=power
  if torn[limb]>=HOLDS[limb]:
   torn[limb]=0.
   L0.limbs.remove(limb)
 if L0.down<=0.: L0.wound(power*SHARE["body" if limb<0 else ("head" if limb==4 else ("arm" if limb<2 else "leg"))],dir*Vector3(1,0,1)*2.)
 if L0.down>0.:
  torn=[0.,0.,0.,0.,0.]
  ask("beaten",[by])

func do_beaten(from,by):
 if by==from: return
 if not L().map.versus:
  tell("%s SHOT %s"%[title(by),title(from)],2.5)
  return
 if scores.has(by): scores[by]+=1
 spread("tally",[scores])
 L().map.scored(by,scores.get(by,0))

func on_tally(_from,list): scores=list

# ---------------------------------------------------------------- going down and getting up

# How long a fallen hunter stays down.
func down_time():
 return 1e9 if waits() else 3.2

# Down means down until somebody comes with the serum.
func waits(): return party.active and not L().map.versus and (L().map.rescue or not L().map.respawns)
func on_again(_from):
 if L().down>0.: L().down=.01

func fallen():
 var n=0
 var all=0
 for h in hunters():
  if h.aboard: continue
  all+=1
  n+=int(h.down)
 return all>0 and n==all

var patient_id=null

# The chest of somebody you could bring back from here, or null.
func patient():
 patient_id=null
 var L0=L()
 if not party.active or not waits() or L0.down>0. or L0.haul.hold or not local_view().foot or L0.limbs.arms()==0: return null
 var near=2.3
 var out=null
 for id in mates:
  var m=mates[id]
  if not m.has("view") or not m.view.extra.has("dead") or m.figure==null or not is_instance_valid(m.figure.parts.body.node): continue
  # The serum only works on somebody who is all there.
  if m.view.lost!=0: continue
  var d=m.view.origin.distance_to(g.origin)
  if d<near:
   near=d
   patient_id=id
   out=m.figure.parts.body.node.global_transform*m.figure.parts.body.box.get_center()
 return out

# What a dead friend next to you still misses, in words.
func broken():
 if not party.active or not waits() or L().down>0.: return ""
 for id in mates:
  var m=mates[id]
  if not m.has("view") or not m.view.extra.has("dead") or m.view.lost==0 or m.view.origin.distance_to(g.origin)>2.4: continue
  var out=[]
  for i in 5: if m.view.lost&(1<<i): out.append(g.limbs.NAMES[i])
  return ", ".join(out)
 return ""

func care(dt):
 var chest=patient()
 var id=patient_id
 L().map.helping=chest!=null and L().limbs.reach()==null
 for n in serum:
  if is_instance_valid(n) and (helping<=0. or L().body.back>0.): n.hide()
 if chest==null or not g.key(KEY_F) or (L().limbs.reach()!=null and helping==0.):
  if helping>0.: L().arms.raise=1.
  helping=0.
  return
 if helping==0.:
  g.sound.own("cloth",3.)
  # Both hands are needed: whatever you hold is set down next to you.
  if L().limbs.carry: L().limbs.throw(Vector3(cos(g.yaw),0,-sin(g.yaw))*1.1)
 var was=helping
 helping+=dt
 if was<1.2 and helping>=1.2: g.sound.own("stab",-4.)
 if helping>=REVIVE:
  helping=0.
  L().arms.raise=1.
  to(id,"revive",[])
  g.sound.own("patch")
  g.say("%s IS BACK"%title(id),2.)

func on_attach(_from,i): L().limbs.attached(i)
func on_toss(_from,i,at,v): L().limbs.tossed(i,at,v)

# The serum: a fat glass syringe. Over the chest, in, and the plunger goes down.
func syringe():
 var lib=L().lib
 if lib.has("syringe"): return
 var tube=func(list,y0,y1,r0,r1,c):
  for k in 8:
   var a=TAU*k/8.
   var b=TAU*(k+1)/8.
   var q=[Vector3(cos(a)*r0,y0,sin(a)*r0),Vector3(cos(b)*r0,y0,sin(b)*r0),Vector3(cos(b)*r1,y1,sin(b)*r1),Vector3(cos(a)*r1,y1,sin(a)*r1)]
   for t in [[q[0],q[2],q[1]],[q[0],q[3],q[2]],[Vector3(0,y0,0),q[0],q[1]],[Vector3(0,y1,0),q[2],q[3]]]: list.append([t[0],t[1],t[2],c])
 var body=[]
 tube.call(body,0.,.13,.0035,.0035,Color("d7dde0"))
 tube.call(body,.13,.15,.012,.02,Color("d7dde0"))
 tube.call(body,.15,.29,.03,.03,Color("59e08a"))
 tube.call(body,.29,.31,.052,.052,Color("e9ecee"))
 var plunger=[]
 tube.call(plunger,.31,.42,.01,.01,Color("e9ecee"))
 tube.call(plunger,.42,.435,.034,.034,Color("ffb45c"))
 lib.syringe=[{"mesh":L().faces(body)}]
 lib.plunger=[{"mesh":L().faces(plunger)}]

# Needle point down, at this moment of the injection.
func needle(chest):
 var u=helping/REVIVE
 var up=1.-smoothstep(.22,.4,u)
 var at=Transform3D(Basis(Vector3.RIGHT.rotated(Vector3.UP,g.yaw),.25),chest+Vector3.UP*(.02+.38*up))
 return [at,at*Transform3D(Basis.IDENTITY,Vector3(0,-.1*smoothstep(.45,.9,u),0))]

func serum_pose(s):
 var chest=patient()
 if chest==null: return
 syringe()
 var n=needle(chest)
 s.bend=1.
 s.grab=[n[0]*Vector3(0,.3,0),chest+Vector3(-cos(g.yaw),0,sin(g.yaw))*.16+Vector3.UP*.1]
 s.tool=["syringe",[n[0],true],[n[1],true,"plunger"]]

var serum=[]
func serum_hands():
 var chest=patient()
 if chest==null: return
 syringe()
 var n=needle(chest)
 var inv=g.cam.global_transform.affine_inverse()
 # As far down as your arms go.
 var to=inv*n[0].origin
 var pull=to.limit_length(.8)-to
 for k in 2:
  if serum.size()<=k or not is_instance_valid(serum[k]):
   var m=MeshInstance3D.new()
   m.material_override=L().skin
   g.world.add_child(m)
   if serum.size()<=k: serum.append(m)
   else: serum[k]=m
  serum[k].mesh=L().lib[["syringe","plunger"][k]][0].mesh
  serum[k].global_transform=n[k].translated(g.cam.global_basis*pull)
  serum[k].show()
 L().arms.grab(inv*(serum[0].global_transform*Vector3(.0,.31,0)),inv*chest+pull+Vector3(-.17,.06,0),Vector3(.3,-.44,.02))

func on_revive(_from):
 var L0=L()
 if L0.down<=0. or g.lost!=0: return
 var at=g.origin
 L0.clear_puppet()
 L0.limbs.clear()
 L0.down=0.
 var spot=L0.slide(at,.4)
 g.origin=Vector3(spot.x,L0.height(spot),spot.z)
 g.hp=50.
 g.height=.7
 L0.body.rise=1.
 g.say("BACK IN THE HUNT",2.)

# ---------------------------------------------------------------- trucks

# Whoever drives moves the truck. Nobody at the wheel means the host does.
func drives(t):
 if not party.active: return true
 if L().trucks.me==t and L().trucks.seat==1: return true
 for id in mates:
  var m=mates[id]
  if m.get("truck")==t and m.now and m.now.extra.has("truck") and m.now.extra.truck[1]==1: return false
 # Jumped out at speed: whoever drove sees it through until it stands still.
 var k=t.get("keeper",0)
 if k==me(): return true
 if k and mates.has(k): return false
 return party.hosting

func keep(t):
 if not party.active or party.hosting: return
 t.keeper=me()
 t.keep_still=0.
 spread("keep",[L().trucks.trucks.find(t),t.keeper])

func on_keep(_from,i,id):
 var T=L().trucks
 if i<0 or i>=T.trucks.size(): return
 T.trucks[i].keeper=id
 if id==0: T.trucks[i].awake=1.

# The last driver lets go once it has come to rest.
func mind_kept(dt):
 for t in L().trucks.trucks:
  # What others said about it before you drove it is old news.
  if party.active and drives(t): t.erase("net")
  if t.get("keeper",0)!=me() or not party.active: continue
  var still=t.air==null and absf(t.speed)+absf(t.slip)<.15 and not t.core.crest_air
  t.keep_still=t.get("keep_still",0.)+dt if still else 0.
  if t.keep_still<.8: continue
  t.keeper=0
  spread("keep",[L().trucks.trucks.find(t),0])

func taken(t,seat):
 for id in mates:
  var m=mates[id]
  if m.now and m.now.extra.has("truck") and m.get("truck")==t:
   if seat in [-1,1] and m.now.extra.truck[1]==seat: return true
   if seat in [-2,2] and m.now.extra.truck[2]*2==seat: return true
 return false

func send_trucks():
 var T=L().trucks
 for i in T.trucks.size():
  var t=T.trucks[i]
  if not drives(t): continue
  var busy=absf(t.speed)+absf(t.slip)+absf(t.spin)>.02 or t.air!=null
  t.quiet=0 if busy else t.get("quiet",0)+1
  if t.quiet>20 and t.quiet%20: continue
  spread("truck",[i,t.root.global_transform,t.heading,t.speed,t.slip,t.spin,t.steer,t.drift,t.lean,t.gate,t.lights,t.over,t.air!=null],false)

func on_truck(_from,i,at,heading,speed,slip,spin,steer,drift,lean,gate,lights,over,air):
 var T=L().trucks
 if i<0 or i>=T.trucks.size(): return
 var t=T.trucks[i]
 if drives(t): return
 t.net=[t.root.global_transform,at,t.heading,heading,clock,clampf(clock-t.get("net_at",clock-.05),.03,.2)]
 t.net_at=clock
 t.speed=speed
 t.slip=slip
 t.spin=spin
 t.steer=steer
 t.drift=drift
 t.lean=lean
 t.gate=gate
 t.lights=lights
 t.over=over
 t.flying=air

func follow_truck(t,dt):
 if not t.has("net"): return
 if t.air:
  # The other end rolls it now.
  t.air.queue_free()
  t.air=null
 var n=t.net
 var u=clampf((clock-n[4])/n[5],0.,1.3)
 var was=t.heading
 t.root.global_transform=n[0].interpolate_with(n[1],u)
 t.heading=lerp_angle(n[2],n[3],minf(u,1.))
 var T=L().trucks
 if T.me==t and T.seat: g.yaw+=angle_difference(was,t.heading)
 for i in 4:
  if t.loose.has(i): continue
  t.wheels[i].rotation.y=-t.steer*.38 if i<2 else 0.
  t.wheels[i].get_child(0).rotation.x+=t.speed*dt/.47*(1. if i%2==0 else -1.)

# Damage happens once, on the screen that caused it, and is repeated elsewhere
# with the same dice.
func mirror(t,fn,args):
 if not party.active or depth>0: return false
 var T=L().trucks
 var i=T.trucks.find(t)
 var dice=randi()
 spread("truck_do",[i,fn,args,dice])
 roll(t,fn,args,dice)
 return true

func roll(t,fn,args,dice):
 var T=L().trucks
 depth+=1
 T.rng.seed=dice
 T.callv(fn,[t]+args)
 depth-=1

func on_truck_do(_from,i,fn,args,dice):
 var T=L().trucks
 if i<0 or i>=T.trucks.size() or fn not in ["hit","shot_at","lose_wheel","bite","rammed","rebuild","set_gate","fit_wheel","flip","belt_full","shatter","wake","rest","recall"]: return
 roll(T.trucks[i],fn,args,dice)

# ---------------------------------------------------------------- every frame

func tick(dt):
 clock+=dt
 if party.peer==null: return
 if not (party.active and not party.loading) and not social(): return
 if g.lowland.map==null: return
 if social() and g.porch.intro>0.: return
 send_in-=dt
 if send_in<=0.:
  send_in=RATE
  spread("state",pack(),false)
  if party.active: send_trucks()
  mind_kept(RATE)
 show_mates(dt)
 if social(): return
 care(dt)
 if not party.hosting: return
 herd_in-=dt
 if herd_in<=0.:
  herd_in=HERD_RATE
  send_herd()
 map_in-=dt
 if map_in<=0.:
  map_in=MAP_RATE
  spread("map",[L().map.snapshot(),g.earned],false)
 # Nobody left to help anybody.
 wiped=wiped+dt if fallen() and waits() else 0.
 if wiped>3.: L().map.lost_all()

func on_map(_from,state,earned):
 L().map.receive(state)
 g.earned=earned

func hud():
 if not party.active or L().map==null: return
 var y=130 if L().map.home else 112 if L().map.title!="HARVEST FLATS" else 520
 var ids=party.players.keys()
 ids.sort()
 for id in ids:
  if id==me() and not L().map.versus: continue
  var hp=mates[id].hp if mates.has(id) else (int(g.hp) if id==me() else 100)
  var down=mates.has(id) and mates[id].now and mates[id].now.extra.has("dead")
  g.rect(25,y,200,24,g.INK)
  g.txt(36,y+17,title(id)+(" (YOU)" if id==me() else ""),13,Color(tint(id)))
  if L().map.versus: g.txt(170,y+17,"%d"%scores.get(id,0),14,g.WHITE,44,HORIZONTAL_ALIGNMENT_RIGHT)
  elif down: g.txt(140,y+17,"DOWN",13,g.RED,74,HORIZONTAL_ALIGNMENT_RIGHT)
  else:
   g.rect(140,y+9,74,6,Color("423f3b"))
   g.rect(140,y+9,.74*clampf(hp,0,100),6,g.MINT if hp>30 else g.RED)
  y+=27
 for id in mates:
  var m=mates[id]
  if m.has("view") and m.view.extra.has("dead"): L().map.point_at(m.view.origin+Vector3.UP*1.4,"HELP",g.RED)
 if L().down>0. and waits():
  g.rect(440,560,400,52,g.INK)
  g.center(592,"YOU ARE DOWN   /   A FRIEND CAN BRING YOU BACK",15,g.GOLD)
 elif L().map.helping:
  L().trucks.hint("HOLD F   INJECT THE SERUM")
  if helping>0.: g.rect(415,536,450*helping/REVIVE,4,g.MINT)
