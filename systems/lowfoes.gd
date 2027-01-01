extends "res://systems/system.gd"

# Armed people the map sends against you. Each one is the same body and the same
# pose code as a player, driven by a small brain: hold a corner, peek, shoot in
# bursts, change cover, get around the side, throw the odd grenade.
const SIGHT=52.
const POWER=.2
const LIMB_POWER=.7
const RANGES=[13.,14.,18.,20.,26.,32.,7.,8.,20.]
const DASH=19.
# What a burst goes for: chance, height as a share of the eyes, metres to the side.
const AIMS=[["body",.36,.64,0.],["arm",.30,.70,.3],["leg",.28,.27,.13],["head",.06,.97,0.]]
# Wear on a limb per hit, and what the hit costs in health.
const TEAR={"arm":1.7,"leg":1.9,"head":.3}
const HURTS={"body":1.,"arm":.42,"leg":.42,"head":1.5}
const MEMORY=8.          # seconds they keep firing at the spot where they lost you
var list=[]
var covers=[]
var grid:AStarGrid2D
var turn=0
var movers=0
var frag_wait=9.
var camped=[Vector3.ZERO,0.]
var push_in=false        # a wave: everybody closes in
var flow={}              # steps from every reachable cell to the way out

func land():
 return ctx.lowland

func start():
 list.clear()
 covers.clear()
 grid=null
 turn=0
 frag_wait=9.
 push_in=false
 flow={}

# ---------------------------------------------------------------- the map for feet

# area is the block of ground they may use, open(p) says where a foot may go.
func survey(area,open):
 grid=AStarGrid2D.new()
 grid.region=area
 grid.cell_size=Vector2.ONE
 grid.offset=Vector2(.5,.5)
 grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
 grid.update()
 for x in range(area.position.x,area.end.x):
  for z in range(area.position.y,area.end.y):
   var p=Vector3(x+.5,0,z+.5)
   if not open.call(p) or not clear(p,.42): grid.set_point_solid(Vector2i(x,z))
 covers.clear()
 for q in land().pads:
  if q[1]>3.4 or q[1]<.42: continue
  var at=Vector3(q[0].x,0,q[0].y)
  var spots=[]
  if q.size()==2:
   for i in 6: spots.append(Vector3.FORWARD.rotated(Vector3.UP,i*TAU/6.)*(q[1]+.55))
  else:
   var h=q[5]*q[3].basis.x.length()
   for d in [-1,1]:
    for k in maxi(1,int(h.y*2./1.6)): spots.append(q[3].basis.orthonormalized()*Vector3(d*(h.x+.55),0,(k+.5)/maxi(1,int(h.y*2./1.6))*h.y*2.-h.y))
    for k in maxi(1,int(h.x*2./1.6)): spots.append(q[3].basis.orthonormalized()*Vector3((k+.5)/maxi(1,int(h.x*2./1.6))*h.x*2.-h.x,0,d*(h.y+.55)))
  for s in spots:
   var p=at+s
   var c=cell(p)
   if not area.has_point(c) or grid.is_point_solid(c) or not clear(p,.36): continue
   if covers.any(func(r): return r[0].distance_squared_to(p)<.6): continue
   covers.append([p,s.normalized()])

# A closed roadblock closes the way for them as well.
func bar(pad,shut):
 var r=int(ceilf(pad[1]))+1
 var c=cell(Vector3(pad[0].x,0,pad[0].y))
 for x in range(c.x-r,c.x+r+1):
  for z in range(c.y-r,c.y+r+1):
   var q=Vector2i(x,z)
   if not grid.is_in_boundsv(q): continue
   var l=pad[2]*Vector3(x+.5,0,z+.5)
   if absf(l.x)>pad[5].x+.5 or absf(l.z)>pad[5].y+.75: continue
   grid.set_point_solid(q,shut or not clear(Vector3(x+.5,0,z+.5),.42))

# Walking distance to where this part of the level ends.
func lead(to):
 flow={}
 var from=open_cell(to)
 if from==null: return
 flow[from]=0
 var ring=[from]
 while ring:
  var next=[]
  for c in ring:
   for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
    var q=c+d
    if flow.has(q) or not grid.is_in_boundsv(q) or grid.is_point_solid(q): continue
    flow[q]=flow[c]+1
    next.append(q)
  ring=next

func steps(p):
 var c=open_cell(p)
 return flow.get(c,9999) if c!=null else 9999

# How far the foremost hunter still has to go.
func front():
 var best=9999
 for h in ctx.party.wire.hunters():
  if not h.down: best=mini(best,steps(h.p))
 return best

# Nobody takes up a place behind the hunters while they push forward.
func fair(p,line): return flow.is_empty() or push_in or line>=9999 or steps(p)<=line+2

# Has this hunter turned their back on p?
func blind(h,p):
 var to=(p-h.p)*Vector3(1,0,1)
 return Vector3(-sin(h.yaw),0,-cos(h.yaw)).dot(to.normalized())<.3

func watched(p,far):
 for h in ctx.party.wire.hunters():
  if h.p.distance_to(p)<far: return true
  if h.p.distance_to(p)<60. and seen(h.p+Vector3.UP*1.6,p+Vector3.UP*1.3): return true
 return false

# Before a squad wakes up, anybody standing too near, in plain view or behind the
# hunters is moved to a better place further on.
func settle(squad,bounds):
 var line=front()
 var spots=[]
 for c in covers:
  if bounds.has_point(Vector2(c[0].x,c[0].z)) and flow.has(cell(c[0])) and fair(c[0],line) and not watched(c[0],20.): spots.append(c[0])
 for e in list:
  if e.dead or e.squad!=squad: continue
  if e.perch: continue
  if fair(e.p,line) and not watched(e.p,16.): continue
  var best=null
  var score=INF
  for p in spots:
   var s=p.distance_to(e.p)
   for o in list:
    if not is_same(o,e) and not o.dead and o.squad==squad and o.p.distance_to(p)<4.: s+=40.
   if s<score:
    score=s
    best=p
  if best==null: continue
  e.p=Vector3(best.x,land().height(best),best.z)
  e.home[1]=best.x
  e.home[2]=best.z
  e.last=e.p
  e.goal=e.p
  e.root.position=e.p

func clear(p,r):
 var q=land().slide(p,r)
 return Vector2(q.x-p.x,q.z-p.z).length_squared()<.0004

func cell(p): return Vector2i(floori(p.x),floori(p.z))

func open_cell(p):
 var c=cell(p)
 for ring in 5:
  for x in range(-ring,ring+1):
   for z in range(-ring,ring+1):
    if maxi(absi(x),absi(z))!=ring: continue
    var q=c+Vector2i(x,z)
    if grid.is_in_boundsv(q) and not grid.is_point_solid(q): return q
 return null

func route(a,b):
 var from=open_cell(a)
 var to=open_cell(b)
 if from==null or to==null: return []
 var out=[]
 for q in grid.get_point_path(from,to,true): out.append(Vector3(q.x,0,q.y))
 if out.size()>1: out.pop_front()
 return out

func seen(a,b):
 return ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,land().SHOT)).is_empty()

# ---------------------------------------------------------------- arrivals

func outfit(r):
 var look=[]
 for count in [ctx.colors.size(),ctx.colors.size(),ctx.skins.size(),ctx.HAIR.size(),5,ctx.BEARDS.size(),ctx.GLOVES.size(),ctx.HAIR.size()]: look.append(r.randi_range(0,count-1))
 look[4]=r.randi_range(0,mini(ctx.CUTS.size(),6)-1)
 if r.randf()<.7: look[7]=look[3]
 var L=land().looks
 var dyes=L.palette().size()
 return [look,{"top":r.randi_range(0,L.TOPS.size()-2),"bottom":r.randi_range(0,L.BOTTOMS.size()-2),"top_color":r.randi_range(0,dyes-1),"bottom_color":r.randi_range(0,dyes-1)}]

# perch is [position, facing] for somebody who stays on a balcony.
func add(at,squad,gun,perch=null,team=1,dice=-1,car=null):
 # The dice travel with a newcomer, so everybody sees the same face.
 if dice<0: dice=randi()%1000000
 var r=RandomNumberGenerator.new()
 r.seed=dice
 var wear=outfit(r)
 var keep=[ctx.data.look,ctx.data.get("lowfit",{}),ctx.data.get("goggles",false),ctx.lost]
 ctx.data.look=wear[0]
 ctx.data.lowfit=wear[1]
 ctx.data.goggles=false
 ctx.lost=0
 land().looks.refresh()
 var e=land().looks.build(ctx.world)
 ctx.data.look=keep[0]
 ctx.data.lowfit=keep[1]
 ctx.data.goggles=keep[2]
 ctx.lost=keep[3]
 land().looks.refresh()
 var kit=[0,0,0,2 if gun==5 else (r.randi_range(0,1) if gun not in [6] else 0),0,0]
 at.y=land().height(at)
 if perch: at=perch[0]
 e.merge({"kind":"gunman","home":["gunman",at.x,at.z],"person":true,"hp":100.,"max":100.,"p":at,"yaw":r.randf()*TAU,"v":0.,"beat":0.,"dead":false,"age":0.,"bleed":0.,"mode":"idle","left":0.,"goal":at,"fear":0.,"alert":0.,"bite":0.,"jolt":0.,"push":Vector3.ZERO,"sink":0.,"tilt":Vector2.ZERO,"marks":0,"wave":0.,"lunge":0.,"drip":0.,"tick":0.,
  "squad":squad,"team":team,"gun_id":gun,"kit":kit,"perch":perch,"awake":true,"roused":false,"notice":0.,"sees":false,"last":at,"unseen":9.,"sure":0.,"ammo":ctx.guns[gun][3],"cd":0.,"reload":0.,"burst":0,"pause":r.randf_range(.4,1.2),"stay":0.,"path":[],"cover":false,"spot":null,"height":1.68,"pitch":0.,"stride":0.,"speed":Vector3.ZERO,"flank":r.randf()<.33,"holder":r.randf()<.35,"frags":1,"hurt_once":false,"think":r.randf()*2.,"flash":0.,"climb":0.,"step":0.,"swing":0.,"cycle":9.},true)
 for name in e.parts:
  var part=e.parts[name]
  part.hp=95. if name=="head" else (INF if name=="body" else 60.)
 if perch: e.yaw=atan2(-perch[1].x,-perch[1].z)
 if car!=null: e.car=car
 e.root.position=at
 land().actors.append(e)
 list.append(e)
 if not ctx.party.wire.applying: ctx.party.wire.born(e,["gunman",at.x,at.z],{"squad":squad,"gun":gun,"perch":perch,"seed":dice,"car":car})
 return e

func alive(squad=-1):
 var n=0
 for e in list: n+=int(not e.dead and (squad<0 or e.squad==squad))
 return n

func up(e): return not e.dead and e.awake

# Everybody they may shoot at: position, eye height, health and motion.
func hunters():
 return ctx.party.wire.hunters().filter(func(h): return not h.down and not h.limp)

# ---------------------------------------------------------------- brain

func tick(dt):
 turn+=1
 frag_wait-=dt
 movers=0
 for e in list.duplicate():
  if e.dead:
   if not is_instance_valid(e.root): list.erase(e)
  elif e.awake and e.roused and e.path.size()>0: movers+=1
 var h=hunters() if ctx.party.wire.boss() else []
 if h and camped[0].distance_squared_to(h[0].p)>9.: camped=[h[0].p,0.]
 camped[1]+=dt

func shooters():
 var n=0
 for e in list: n+=int(not e.dead and e.burst>0)
 return n

func step(e,dt):
 if not ctx.party.wire.boss():
  ctx.party.wire.follow(e,dt)
  return
 if not e.awake:
  e.root.hide()
  return
 e.root.show()
 var i=list.find(e)
 if e.has("fly"): return
 if (turn+i)%6==0: perceive(e,dt*6.)
 e.cd-=dt
 e.flash=maxf(0.,e.flash-dt)
 e.swing=maxf(0.,e.swing-dt)
 e.cycle+=dt/maxf(.05,ctx.guns[e.gun_id][4])
 e.climb*=exp(-dt*6.)
 if e.bleed>0.:
  e.hp-=e.bleed*dt
  e.drip-=dt
  if e.drip<=0.:
   e.drip=.4
   land().stain(e.p+Vector3(randf_range(-.2,.2),0,randf_range(-.2,.2)),randf_range(.15,.3))
  if e.hp<=0.:
   land().kill(e,Vector3.ZERO)
   return
 e.lost=lost(e)
 if e.roused: fight(e,dt)
 else: wander(e,dt)
 move(e,dt)
 # Far away bodies are posed less often. Nobody can tell.
 if e.p.distance_squared_to(ctx.cam.global_position)<900. or (turn+i)%3==0:
  land().body.pose(e,state(e),dt if e.p.distance_squared_to(ctx.cam.global_position)<900. else dt*3.)

func lost(e):
 var bits=0
 for i in 5:
  if e.parts[land().limbs.part_name(e,i)].lost: bits|=1<<i
 return bits

func perceive(e,dt):
 var best=INF
 var got=null
 var eye=e.p+Vector3.UP*(1.6 if e.cover and e.path.is_empty() else e.height-.08)
 for h in hunters():
  var d=eye.distance_to(h.p)
  if d>SIGHT or d>best: continue
  if not e.roused and d>7. and Vector3.FORWARD.rotated(Vector3.UP,e.yaw).dot((h.p-e.p).normalized())<.25: continue
  if not seen(eye,h.p+h.peek+Vector3.UP*maxf(.3,h.h-.2)): continue
  best=d
  got=h
 if got: e.prey=got.id
 e.sees=got!=null
 if got:
  e.last=got.p
  e.unseen=0.
  e.sure=minf(1.,e.sure+dt/2.5)
  if e.roused:
   for o in list:
    if up(o) and o.roused and not o.sees and o.unseen>1. and o.p.distance_squared_to(e.p)<500.:
     o.last=e.last
     o.unseen=1.
  else:
   e.notice+=dt*clampf(26./maxf(best,1.),.7,4.)
   if e.notice>=.5: rouse(e,e.last,.45)
 else:
  e.unseen+=dt
  e.sure=maxf(0.,e.sure-dt*.7)
  e.notice=maxf(0.,e.notice-dt*.4)

func rouse(e,at,delay,spread=true):
 if e.roused or e.dead or not e.awake: return
 e.roused=true
 e.last=at
 e.stay=0.
 e.pause=delay+randf()*.4
 if spread:
  for o in list:
   if up(o) and o.p.distance_to(e.p)<13.: rouse(o,at,delay+.5,false)

func hear(at,radius):
 for e in list:
  if not up(e) or e.p.distance_to(at)>radius*.62: continue
  # Your own shots give the hiding place away again.
  if e.roused and not e.sees:
   e.last=at
   e.unseen=minf(e.unseen,1.)
  rouse(e,at,.7,false)

func struck(e):
 rouse(e,closest(e.p),.25)
 if e.cover and e.path.is_empty() and e.burst<=0: e.pause=maxf(e.pause,.6)

func wander(e,dt):
 if e.perch or e.path.size(): return
 e.think-=dt
 if e.think>0.: return
 e.think=randf_range(2.5,6.)
 e.path=route(e.p,Vector3(e.home[1],0,e.home[2])+Vector3(randf_range(-4,4),0,randf_range(-4,4))).slice(0,9)

func arms(e): return ctx.limbs.arms(e.lost)
func legs(e): return ctx.limbs.legs(e.lost)
# Out of sight but not forgotten: a point just over the cover, or on the cover
# itself, that a round can reach from here. Null when there is nothing to pin.
func pin(e):
 if e.unseen>MEMORY or e.path.size() or arms(e)==0: return null
 var far=e.p.distance_to(e.last)
 if far>SIGHT or far<3. or (e.gun_id in [6,7] and far>16.): return null
 var eye=e.p+Vector3.UP*(1.5 if legs(e) else .5)
 var side=(e.last-eye).cross(Vector3.UP).normalized()
 # Now and then straight into whatever you hide behind.
 if randf()<.3:
  var to=e.last+Vector3.UP*randf_range(.5,1.1)+side*randf_range(-.5,.5)
  var hit=ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye,to,land().SHOT))
  if hit and hit.position.distance_to(e.last)<3.: return to
 for y in [1.3,1.55,1.85]:
  var to=e.last+Vector3.UP*y+side*randf_range(-.6,.6)
  if seen(eye,to): return to
 # A wall too tall to shoot over: keep the edge of it busy.
 for d in [1.1,-1.1,1.9,-1.9]:
  var to=e.last+Vector3.UP*1.+side*d
  if seen(eye,to): return to
 return null

# Picks the part of you this burst goes for and which side of you it is on.
func pick(e):
 var u=randf()
 for row in AIMS:
  u-=row[1]
  if u<=0.:
   e.aim=row
   break
 e.aim_side=1. if randf()<.5 else -1.

# That part, if it can be seen from here. Otherwise the middle of what shows.
func mark(e,goal,eye):
 if not e.has("aim"): pick(e)
 var right=Vector3(cos(goal.yaw),0,-sin(goal.yaw))
 var row=e.aim
 for side in [e.aim_side,-e.aim_side]:
  var p=goal.p+Vector3.UP*goal.h*row[2]+right*row[3]*side+goal.peek*clampf(row[2]*2.-1.,0.,1.)
  if seen(eye,p): return p
 for y in [.64,.8]:
  var p=goal.p+Vector3.UP*goal.h*y+goal.peek*(y*2.-1.)
  if seen(eye,p): return p
 # Only a head over the cover: they shoot at its lower edge, not between the eyes.
 return goal.p+Vector3.UP*goal.h*.84+goal.peek*.75

func posted(e): return e.cover and e.path.is_empty()

func fight(e,dt):
 var h=hunters()
 var goal=null
 if e.sees:
  for q in h:
   if goal==null or q.id==e.get("prey",0): goal=q
 var where=goal.p if goal else e.last
 var gap=where-e.p
 var far=Vector2(gap.x,gap.z).length()
 var chest=where+Vector3.UP*(goal.h if goal else 1.68)*.68
 var blindly=goal==null and e.burst>0 and e.get("pin")!=null
 if blindly: chest=e.pin
 elif goal:
  if (turn+list.find(e))%6==0 or not e.has("mark"): e.mark=mark(e,goal,e.p+Vector3.UP*maxf(e.height-.2,.4))-goal.p
  chest=goal.p+e.mark
 var eye=e.p+Vector3.UP*(e.height-.2)
 var way=chest-eye
 if e.path.size() and not e.sees: way=e.path[0]-e.p
 e.yaw=rotate_toward(e.yaw,atan2(-way.x,-way.z),dt*7.)
 e.pitch=lerpf(e.pitch,atan2(chest.y-eye.y,maxf(.5,far)) if e.sees or blindly else 0.,1.-exp(-dt*9.))
 e.pause-=dt
 if e.path.is_empty(): e.stay-=dt
 if h.is_empty(): return
 if dodge(e): return
 if arms(e)==0 or (arms(e)==1 and e.ammo<=0):
  # Nothing left to shoot with: run in and swing or butt.
  e.burst=0
  if e.perch: return
  e.think-=dt
  if e.think<=0.:
   e.think=.6
   e.path=route(e.p,where)
   e.cover=false
  if goal and far<1.5 and absf(gap.y)<1.2 and e.cd<=0.:
   e.cd=1.1
   e.swing=.43
   ctx.party.wire.hurt(goal,14.,gap.normalized()*2.)
  return
 if e.reload>0.:
  e.reload-=dt
  if e.reload<=0.: e.ammo=ctx.guns[e.gun_id][3]
  return
 if e.ammo<=0:
  e.reload=ctx.guns[e.gun_id][7]+.4
  e.burst=0
  if not posted(e): take_cover(e,where,true,false)
  return
 if not e.hurt_once and (e.hp<45. or e.lost!=0):
  e.hurt_once=true
  e.burst=0
  e.pause=1.4
  if not posted(e): take_cover(e,where,true,false)
 if throw(e,where,far): return
 plan(e,where,far)
 if e.burst<=0:
  # Whoever has your back in view waits for their turn alone.
  if e.sees and e.pause<=0. and shooters()<(2 if goal and blind(goal,e.p) else (6 if push_in else 5)) and far<SIGHT:
   pick(e)
   e.erase("mark")
   e.burst=1 if e.gun_id in [1,5,6,7] else (randi_range(2,4) if e.gun_id in [0,4] else randi_range(4,8))
  elif not e.sees and e.pause<=0. and shooters()<4:
   e.pin=pin(e)
   if e.pin!=null: e.burst=1 if e.gun_id in [1,5,6,7] else (randi_range(2,4) if e.gun_id in [0,4] else randi_range(3,7))
   else: e.pause=.4
  return
 if goal==null and not blindly:
  # You just ducked: the rest of the burst goes where you were.
  e.pin=pin(e)
  if e.pin==null:
   e.burst=0
   e.pause=.5
  return
 if posted(e) and legs(e) and e.height<1.5: return
 var facing=Vector3.FORWARD.rotated(Vector3.UP,e.yaw)
 if e.cd<=0. and facing.dot(Vector3(way.x,0,way.z).normalized())>.985:
  shoot(e,goal if goal else {"v":Vector3.ZERO},chest)
  if goal==null: e.pin=pin(e)
  e.burst-=1
  if e.burst<=0 or e.ammo<=0: e.pause=(randf_range(.45,1.1) if goal else randf_range(.6,1.5))*(1.2 if posted(e) else 1.)*(1.25 if e.gun_id==5 else 1.)

func dodge(e):
 if e.perch: return false
 for b in land().kit.bombs:
  if b.kind!="frag" or e.get("saw",null)==b.n or b.n.position.distance_squared_to(e.p)>36.: continue
  e.saw=b.n
  if randf()<.25: continue
  var away=(e.p-b.n.position)*Vector3(1,0,1)
  e.burst=0
  e.stay=1.8
  e.cover=false
  e.path=route(e.p,e.p+(away.normalized() if away.length()>.1 else Vector3.BACK)*7.)
  return true
 return false

func throw(e,where,far):
 if frag_wait>0. or e.frags<=0 or arms(e)<2 or far<8. or far>24. or e.burst>0 or e.perch: return false
 if camped[1]<5. and (e.unseen<1.5 or e.unseen>7.): return false
 for o in list:
  if up(o) and o.p.distance_squared_to(where)<30.: return false
 var from=e.p+Vector3.UP*(e.height+.1)
 var time=clampf(far/13.,.8,1.7)
 var to=where+Vector3(randf_range(-1.6,1.6),.1,randf_range(-1.6,1.6))
 var v=(to-from)/time+Vector3.UP*7.*time
 if not seen(from,from+v*.16): return false
 e.frags-=1
 e.swing=.43
 e.pause=1.1
 frag_wait=10.
 land().kit.launch("frag",from,v,time+1.3)
 ctx.sound.hear("spoon",from,6.)
 return true

func plan(e,where,far):
 if e.perch:
  if e.stay<=0.:
   e.stay=randf_range(3.5,8.)
   e.step=randf_range(-1.1,1.1)
  return
 if e.path.size(): return
 if e.sees and posted(e) and e.stay>.5 and randf()<.03 and seen(e.p+Vector3.UP*.75,where+Vector3.UP*1.4): e.stay=.4
 if e.stay>0.: return
 if movers>=maxi(3,alive()/3) and (e.cover or not e.sees):
  e.stay=randf_range(.5,1.3)
  return
 var gone=e.unseen>(2.5 if push_in else 6.)
 if gone and push_in: e.last=closest(e.p)
 if e.holder and not push_in and posted(e):
  e.stay=randf_range(6.,10.)
  if gone or Vector2(e.p.x-e.home[1],e.p.z-e.home[2]).length()<16.: return
 if e.sees and posted(e) and far<RANGES[e.gun_id]*1.5 and far>6. and randf()<.6:
  e.stay=randf_range(5.,9.)
  return
 var press=gone or (push_in and far>RANGES[e.gun_id]*1.4)
 e.stay=randf_range(1.5,4.) if press else randf_range(6.,12.)
 take_cover(e,e.last if gone else where,false,press)
 if e.path.size(): movers+=1

# The best piece of cover for this gun, on this side of the street.
func take_cover(e,where,hide,press):
 e.cover=false
 e.spot=null
 if e.perch:
  e.cover=true
  return
 var want=RANGES[e.gun_id]*(.8 if press else 1.)
 var now=e.p.distance_to(where)
 var toward=((where-e.p)*Vector3(1,0,1)).normalized()
 var rows=[]
 var line=front()
 for c in covers:
  var p=c[0]
  var walk=p.distance_to(e.p)
  if walk>(DASH if not hide else 12.): continue
  var r=p.distance_to(where)
  if r<6. or (press and r>now-2.5): continue
  var away=(p-where).normalized()
  if c[1].dot(away)<.5 or not fair(p,line): continue
  if e.holder and not push_in and Vector2(p.x-e.home[1],p.z-e.home[2]).length()>14.: continue
  var score=randf()*3.-(walk*.9 if hide else absf(r-want)*.45+walk*.2)
  if e.flank and not hide: score+=(1.-absf(away.dot(-toward)))*9.
  for o in list:
   if is_same(o,e) or not up(o): continue
   var near=p.distance_squared_to(o.spot if o.spot!=null else o.p)
   if near<3.: score-=50.
   elif near<20.: score-=2.5
  if score>-40.: rows.append([score,p])
 rows.sort_custom(func(a,b): return a[0]>b[0])
 for row in rows.slice(0,5):
  var p=row[1]
  if seen(p+Vector3.UP*.6,where+Vector3.UP*1.4): continue
  if not hide and not press and not seen(p+Vector3.UP*1.6,where+Vector3.UP*1.4): continue
  var path=route(e.p,p)
  if path.size()>40 or (path.is_empty() and p.distance_to(e.p)>1.5): continue
  path.append(p)
  e.path=path
  e.cover=true
  e.spot=p
  return
 if press:
  e.path=route(e.p,where).slice(0,12)
  if e.p.distance_to(where)<2.5: e.last=closest(e.p)
 elif not hide:
  # No prop will do, so sidestep over open ground.
  e.path=route(e.p,e.p+toward.rotated(Vector3.UP,randf_range(-1.6,1.6))*randf_range(3.,8.)*signf(now-want+.01)).slice(0,10)

func pace(e):
 var v=4.4 if e.roused else 1.5
 if push_in and not e.sees: v=5.3
 match legs(e):
  1: return v*.75*(.35+sin(PI*ctx.limbs.flight(e.stride)))
  0: return 1.05*(.75+.3*cos(e.stride*2.))
 return v

func move(e,dt):
 var before=e.p
 if e.perch:
  if legs(e)==0:
   land().kill(e,Vector3.ZERO)
   return
  var goal=e.perch[0]+e.perch[1].cross(Vector3.UP)*e.step
  e.p=e.p.move_toward(goal,dt*1.6)
 else:
  var wish=Vector3.ZERO
  while e.path.size() and Vector2(e.path[0].x-e.p.x,e.path[0].z-e.p.z).length()<.45: e.path.pop_front()
  if e.path.size(): wish=((e.path[0]-e.p)*Vector3(1,0,1)).normalized()
  for o in list:
   if is_same(o,e) or not up(o): continue
   var d=(e.p-o.p)*Vector3(1,0,1)
   if d.length_squared()<1. and d.length_squared()>.0001: wish+=d.normalized()*.6
  e.speed=e.speed.move_toward(wish.limit_length(1.)*pace(e),dt*30.)
  e.push=e.push.move_toward(Vector3.ZERO,dt*16.)
  e.p=land().slide(e.p+(e.speed+e.push)*dt,.36)
  e.p.y=land().height(e.p)
  if e.path.size() and e.speed.length()>1. and e.p.distance_to(before)<e.speed.length()*dt*.15: e.path.pop_front()
  if not e.roused and e.speed.length()>.3: e.yaw=rotate_toward(e.yaw,atan2(-e.speed.x,-e.speed.z),dt*4.)
 e.motion=(e.p-before)*Vector3(1,0,1)/maxf(dt,.0001)
 var fast=e.motion.length()
 match legs(e):
  2: e.stride+=dt*fast*1.9
  1:
   var u=fposmod(e.stride/TAU,1.)
   var hop=dt*TAU/ctx.limbs.HOP_TIME
   e.stride+=hop if e.speed.length()>.3 else (minf(hop,(1.-u)*TAU) if u>.02 else 0.)
  0: e.stride+=dt*5.7*minf(1.3,fast/1.05)
 var duck=e.roused and posted(e) and (e.reload>.3 or e.pause>.35)
 e.height=lerpf(e.height,ctx.limbs.CRAWL_EYE if legs(e)==0 else (1.03 if duck else 1.68),1.-exp(-dt*9.))
 e.v=fast
 e.root.position=e.p

func shoot(e,goal,chest):
 var g=ctx.guns[e.gun_id]
 e.cd=g[4]*(1.35 if e.gun_id in [0,4] else 1.)
 e.ammo-=1
 e.flash=.05
 e.cycle=0.
 var tip=e.gun.root.global_transform*e.gun.muzzle if e.has("gun") and is_instance_valid(e.gun.root) else e.p+Vector3.UP*1.4
 var eye=e.p+Vector3.UP*(e.height-.24)
 if not seen(eye,tip): tip=eye
 var time=tip.distance_to(chest)/g[5]
 var dir=(chest+goal.v*time*.8+Vector3.UP*4.905*time*time-tip).normalized()
 var right=dir.cross(Vector3.UP).normalized()
 var over=right.cross(dir)
 var cone=lerpf(.088,.046,e.sure)+goal.v.length()*.0028+(.035 if e.speed.length()>1. else 0.)+(.012 if e.perch else 0.)
 if e.gun_id==5: cone*=.6
 if arms(e)==1: cone+=.09
 if goal.has("p") and blind(goal,e.p): cone+=.03
 if e.has("cone"): cone=e.cone
 var miss=Vector2.from_angle(randf()*TAU)*sqrt(randf())*cone+Vector2(0,e.climb)
 e.climb=minf(.022,e.climb+.005)
 var rays=[]
 for i in (8 if e.gun_id in [6,7] else 1):
  var o=miss
  if i: o+=Vector2.from_angle(i*TAU/7.)*randf_range(.013,.041)
  var v=(dir+right*o.x+over*o.y).normalized()*g[5]
  rays.append(v)
  bullet(tip,v,e.gun_id,e)
 ctx.party.wire.foe_shot(e.gun_id,tip,rays)
 ctx.sound.report_layer(e.gun_id,false,tip,false,110.)

func closest(p):
 var best=ctx.origin
 var far=INF
 for h in hunters():
  if h.p.distance_to(p)<far:
   far=h.p.distance_to(p)
   best=h.p
 return best

func bullet(p,v,gun,e):
 var g=ctx.guns[gun]
 var s={"p":p,"v":v,"age":0.,"power":g[2]*land().arms.PUNCH,"row":ctx.PIERCE[g[9]],"passed":0,"through":[],"foe":e}
 s.streak=land().trucks.tracer()
 s.streak.scale=Vector3(.6,.6,.35)
 land().shots.append(s)

# One of their rounds reached the player's own body.
func hit_player(h,s,dir):
 var L=land()
 var name=h.name
 L.spray(h.at,h.n*1.2-dir*.4,7)
 ctx.sound.own("hit_flesh")
 var limb=-1
 for i in 5:
  var top=L.limbs.part_name(L.shade,i)
  if name==top or L.shade.parts[name].parent==top: limb=i
 var kind="body" if limb<0 else ("head" if limb==4 else ("arm" if limb<2 else "leg"))
 var force=s.power*POWER
 if limb>=0:
  ctx.wear[limb]+=s.power*LIMB_POWER*TEAR[kind]
  if ctx.wear[limb]>=ctx.limbs.LIMITS[limb]:
   ctx.wear[limb]=0.
   L.limbs.remove(limb)
 L.wound(force*HURTS[kind],dir*Vector3(1,0,1)*1.2)

# The gun leaves the hands of whoever drops.
func fell(e):
 if not e.has("gun") or not is_instance_valid(e.gun.root): return
 var b=RigidBody3D.new()
 b.collision_layer=land().BODIES
 b.collision_mask=1
 b.mass=3.
 var c=CollisionShape3D.new()
 c.shape=BoxShape3D.new()
 c.shape.size=Vector3(.07,.14,.6)
 b.add_child(c)
 ctx.world.add_child(b)
 b.global_transform=e.gun.root.global_transform.orthonormalized()
 e.gun.flash.hide()
 e.gun.glow.light_energy=0.
 e.gun.root.reparent(b)
 b.linear_velocity=e.speed*.5+Vector3.UP*1.5
 b.angular_velocity=land().random_unit()*4.
 land().gibs.append([b,18.])

# ---------------------------------------------------------------- what the pose code reads

func state(e):
 var q=land().arms.SPEC[e.gun_id]
 var scope=e.kit[3] and e.gun_id!=5
 var line=q.optic.y+.047 if scope else q.eye[0]
 var deep=(-.33-q.optic.z if e.kit[3]==1 else -.25-q.optic.z) if scope else q.eye[1]
 if q.left==null: deep=minf(deep,-.4)
 var left=[Vector3.ZERO,0.]
 var parts={}
 if e.reload>0. and q.has("grab"):
  var u=1.-e.reload/(ctx.guns[e.gun_id][7]+.4)
  var away=smoothstep(.25,.4,u)*(1.-smoothstep(.5,.68,u))
  left=[q.grab.lerp(Vector3(-.12,-.5,.12),away),smoothstep(.05,.2,u)*(1.-smoothstep(.78,.94,u))]
 var kick=e.flash/.05
 return {"origin":e.p,"yaw":e.yaw,"pitch":e.pitch,"velocity":e.get("motion",Vector3.ZERO),"vertical":0.,"stride":e.stride,"height":e.height,"air":false,"flat":e.perch!=null,
  "gun":e.gun_id,"kit":e.kit,"ads":1. if e.burst>0 or (e.sees and e.path.is_empty()) else 0.,"raise":0.,"cycle":e.cycle,"loading":-1. if e.reload<=0. else 1.-e.reload/(ctx.guns[e.gun_id][7]+.4),"reload":q.kind,"flash":e.flash,
  "sway":[Vector3(0,.004,.03)*kick,Vector3(.05,0,0)*kick],"line":line,"deep":deep,"left":left,"right":[Vector3.ZERO,0.],"shift":Vector3.ZERO,"parts":parts,"loose":[],"goggles":0.,"flip":0.,"lost":e.lost,"swing":e.swing,"run":e.speed.length()>4.,"doing":"","lamp":false,"rise":0.,"down":0.}
