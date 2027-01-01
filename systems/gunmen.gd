extends "res://systems/system.gd"

# AI hunters for City Run. Each one has a random outfit from the character
# customizer and a gun from the shared table. They carry the same fields as a
# player (origin, yaw, height, lost, wear...), so pvp.gd and limbs.gd treat them
# alike. Their hunter id is negative: -1 is list[0].
const HP=100.
# Share of a player's damage and limb wear that their bullets deal.
const POWER=.35
const LIMB_POWER=.5
const REWARD=60
const SIGHT=48.
const MELEE=20
const MAX_BODIES=10
# Distance each gun likes to fight at, in gun table order.
const RANGES=[13.,14.,18.,20.,26.,32.,7.,8.,20.]
const SPOTS=[
 [[-2,44],[5.8,36],[-6.4,24],[3,21],[27.5,30],[0,2],[14,-6],[30,6],[-6.4,30],[6.4,12],[18,37],[22,2],[-6.2,46.5]],
 [[46,-6],[57,4],[61.5,-10],[54,-20],[38.5,-29],[62,-34],[54,-41],[38.5,-54],[57.6,-50],[54.5,-66],[50,-6],[62,3],[39,-22.5],[52.5,-58],[62.3,-62.5],[62.3,-73],[56,-78]],
 [[52,-88],[61,-92],[56.5,-104.6],[62.5,-104.6],[72,-92],[82,-97],[86.5,-83],[96,-76.5],[103,-86],[92,-92],[100,-97],[107,-104],[79,-104.4]],
 [[116,-94],[126,-104],[115.8,-111],[115.8,-119.5],[122,-122],[127,-134],[137,-137],[141.5,-156],[121,-150],[126,-154],[116,-162],[122,-165],[127,-174],[116.4,-175]],
 [[111,-193.5],[133,-193.5],[122,-199],[118,-207],[127,-207],[108,-210],[135.5,-209],[122,-192.4]]]
# Balcony shooters by sector, as indices into city.BALCONIES. The last row holds
# the ones who step out with each wave.
const PERCHES=[[0,1,2],[3,4,5],[6,7,8],[9,10,11],[12,13]]
const WAVE_PERCHES=[[],[14],[15,16]]
# Final wave. Squads gather out of sight in the lanes and alleys along the last
# street and around its far corner, the way the hunters just came.
const WAVE=5
const PULSES=3
const PULSE_SIZE=8
const PULSE_EXTRA=2
const ENTRIES=[Rect2(132,-139,11,3),Rect2(132,-169,11,3),Rect2(102,-88,3,10),Rect2(134,-117,9,3),Rect2(99,-151,9,3),Rect2(99,-177,9,3),Rect2(116,-104,10,8)]
const SQUADS=4
# How far one dash between pieces of cover may go.
const DASH=18.
const FRAG_GRAVITY=14.
var list=[]
var bodies=[]
var turn=0
var send=0.
var template=[]
var frag_wait=0.
var camp={}
var movers=0

func populate():
 list.clear()
 bodies.clear()
 turn=0
 send=0.
 template=[]
 frag_wait=10.
 camp.clear()
 # Peers build the same crowd, so only movement has to be sent.
 var random=RandomNumberGenerator.new()
 random.seed=90210+ctx.party.round_id*7 if ctx.party.active else randi()
 var bag=[]
 var home={}
 for k in ["data","selected","weapon","slider","clip","support","laser","beam","spot","flash","barrel","optic"]: home[k]=ctx.get(k)
 for sector in SPOTS.size():
  for spot in SPOTS[sector]:
   if bag.is_empty():
    bag=range(ctx.guns.size())
    for i in range(bag.size()-1,0,-1):
     var j=random.randi_range(0,i)
     var swap=bag[i]
     bag[i]=bag[j]
     bag[j]=swap
   add(Vector3(spot[0],0,spot[1]),sector,bag.pop_back(),random)
  for k in PERCHES[sector]: post(k,sector,random)
 # Built up front so nothing hitches when a wave arrives.
 var crowd=PULSE_SIZE+PULSE_EXTRA*maxi(0,ctx.party.players.size()-1) if ctx.party.active else PULSE_SIZE
 for pulse in PULSES:
  for i in crowd:
   add(Vector3(137,0,-167),WAVE,random.randi_range(0,ctx.guns.size()-1),random)
   list.back().pulse=pulse
   list.back().asleep=true
  for k in WAVE_PERCHES[pulse]:
   post(k,WAVE,random)
   list.back().pulse=pulse
   list.back().asleep=true
 for k in home: ctx.set(k,home[k])

# A gunman who fights from a balcony. No shotguns up there.
func post(k,sector,random):
 add(Vector3(122,0,-150),sector,[0,2,3,4,5,8][random.randi_range(0,5)],random)
 var e=list.back()
 var ledge=ctx.city.ledges[k]
 e.perch=ledge[0]
 e.out=ledge[1]
 e.origin=ledge[0]
 e.home=ledge[0]
 e.last=ledge[0]+ledge[1]*12.
 e.cover=true
 e.yaw=atan2(-e.out.x,-e.out.z)
 e.rig.position=e.origin+Vector3.UP*.946

func outfit(random):
 var look=[]
 for count in [ctx.colors.size(),ctx.colors.size(),ctx.skins.size(),ctx.HAIR.size(),ctx.CUTS.size(),ctx.BEARDS.size(),ctx.GLOVES.size(),ctx.HAIR.size()]: look.append(random.randi_range(0,count-1))
 # Most people's beard matches their hair.
 if random.randf()<.7: look[7]=look[3]
 return look

func add(at,sector,gun,random):
 at=ctx.city.at(at.x,at.z)
 ctx.data=ctx.data.duplicate(true)
 ctx.data.look=outfit(random)
 ctx.data.goggles=false
 for row in ctx.data.kits: row.fill(0)
 ctx.data.kits[gun][3]=2 if gun==5 else random.randi_range(0,1)
 var rig=ctx.group(ctx.world,at+Vector3.UP*.946)
 ctx.appearance.dress_hunter(rig)
 rig.set_meta("goggles",false)
 ctx.selected=gun
 ctx.models.make_gun(rig,false)
 # party.pose expects two weapon slots.
 ctx.group(rig)
 list.append({"rig":rig,"sector":sector,"gun":gun,"home":at,"look":ctx.data.look,
  "hp":HP,"hurt":0.,"lost":0,"wear":[0.,0.,0.,0.,0.],"origin":at,"yaw":random.randf_range(-PI,PI),"pitch":0.,"height":1.68,"stride":0.,"swing":0.,"speed":Vector3.ZERO,"vertical":0.,
  "seat":0,"gun_side":0,"puppet":null,"ammo":ctx.guns[gun][3],"cd":0.,"reload":0.,"alert":false,"notice":0.,"seen":false,"target":0,"last":at,"unseen":0.,"sure":0.,
  "path":[],"think":random.randf(),"burst":0,"pause":random.randf_range(.4,1.2),"cover":false,"bloom":0.,"climb":0.,"shots":0,"goal":[],"push":Vector3.ZERO,
  "asleep":false,"pulse":-1,"flank":list.size()%3==2,"frags":1,"hurt_once":false,"blind":false,"dodge":null,
  "stay":0.,"spot":null,"holder":list.size()%3==0,"lane":random.randf_range(-1.,1.),"perch":null,"out":Vector3.ZERO,"step":0.,"hunter":0})

func left(sector):
 var n=0
 for e in list: n+=int(e.hp>0 and e.sector==sector)
 return n

# In play right now, rather than behind a roadblock or waiting for its wave.
func live(e):
 return e.hp>0 and not e.asleep and e.sector<=ctx.city.sector

func awake():
 var n=0
 for e in list: n+=int(live(e))
 return n

# Split one wave into squads and bring each in somewhere nobody is near or looking.
func release(pulse):
 var open=[]
 var far=[]
 for area in ENTRIES:
  var clear=true
  var nearest=INF
  var mid=ctx.city.at(area.get_center().x,area.get_center().y)+Vector3.UP*1.4
  for id in hunters():
   var s=ctx.pvp.state(id)
   if s==null or s.hp<=0: continue
   nearest=minf(nearest,s.origin.distance_to(mid))
   if s.origin.distance_to(mid)<22. or ctx.projectiles.obstacle_hit(s.origin+Vector3.UP*1.5,mid).is_empty(): clear=false
  if clear: open.append(area)
  far.append([nearest,area])
 open.shuffle()
 if open.is_empty():
  far.sort_custom(func(a,b): return a[0]>b[0])
  open=[far[0][1]]
 open=open.slice(0,SQUADS)
 var n=0
 for e in list:
  if e.pulse!=pulse or e.hp<=0: continue
  e.asleep=false
  e.alert=true
  e.unseen=9.
  e.last=nearest_hunter(e)
  if e.perch!=null:
   # Step out through the door.
   e.origin=e.perch-e.out*1.5
   continue
  var gate=open[n%open.size()]
  var c=ctx.city.open_cell(Vector3(randf_range(gate.position.x,gate.end.x),0,randf_range(gate.position.y,gate.end.y)))
  if c!=null: e.origin=ctx.city.at(c.x+.5,c.y+.5)
  # Squads leave one after another rather than as a column.
  e.stay=(n%open.size())*1.3+randf_range(0.,1.2)
  n+=1

func entry(id):
 return list[-id-1] if -id-1<list.size() else null

# Everyone the gunmen may fight.
func hunters():
 if not ctx.party.active: return [1]
 var ids=[]
 for id in ctx.party.players:
  if id==1 and ctx.party.watching: continue
  ids.append(id)
 return ids

# Host simulation

func tick(dt):
 turn+=1
 var shooters=0
 for e in list: shooters+=int(e.hp>0 and e.burst>0)
 movers=0
 for e in list: movers+=int(e.alert and e.path.size()>0 and live(e))
 var limit=(2 if ctx.city.hold else 1)+hunters().size()
 frag_wait-=dt
 rest_bodies(dt)
 watch_camping(dt)
 for i in list.size():
  var e=list[i]
  if e.hp<=0: continue
  if not live(e):
   e.rig.hide()
   continue
  if e.perch!=null and ctx.limbs.legs(e.lost)==0:
   # Nobody up there can be left hidden behind the parapet for good.
   ctx.pvp.hurt(-i-1,999,e.hunter,e.origin+Vector3.UP)
   ctx.pvp.flush()
   continue
  if (turn+i)%6==0: perceive(e,dt*6.)
  e.hurt=maxf(0.,e.hurt-dt)
  e.cd-=dt
  e.swing=maxf(0.,e.swing-dt)
  e.bloom=move_toward(e.bloom,0.,dt*.12)
  if e.cd<=0.: e.climb*=exp(-dt*ctx.recoil.TABLE[e.gun].settle)
  if e.alert:
   var before=e.burst
   fight(i,e,dt,shooters<limit)
   if before==0 and e.burst>0: shooters+=1
  else: idle(e,dt)
  walk(e,dt)
  present(i,e,(turn+i)%(1 if e.origin.distance_squared_to(ctx.cam.global_position)<1200. else 4)==0)
 if ctx.party.active: broadcast(dt)

func perceive(e,dt):
 # Someone ducked behind cover still peeks over it.
 var eye=e.origin+Vector3.UP*(1.6 if posted(e) and ctx.limbs.legs(e.lost) else e.height-.08)
 var best=INF
 var found=0
 for id in hunters():
  var s=ctx.pvp.state(id)
  if s==null or s.hp<=0: continue
  var d=eye.distance_to(s.origin)
  if d>=best or d>SIGHT: continue
  if not e.alert:
   var to=(s.origin-e.origin).normalized()
   if d>7. and Vector3.FORWARD.rotated(Vector3.UP,e.yaw).dot(to)<.25: continue
  if ctx.projectiles.obstacle_hit(eye,s.origin+Vector3.UP*maxf(.3,s.height-.2)): continue
  best=d
  found=id
 e.seen=found!=0
 if found:
  e.target=found
  e.last=ctx.pvp.state(found).origin
  e.unseen=0.
  e.sure=minf(1.,e.sure+dt/2.5)
  # Call it out, so squad mates close in on the same spot.
  if e.alert:
   for other in list:
    if other.alert and not other.seen and other.unseen>1. and live(other) and other.origin.distance_squared_to(e.origin)<500.:
     other.last=e.last
     other.target=found
     other.unseen=1.
  if not e.alert:
   # Closer hunters are spotted sooner.
   e.notice+=dt*clampf(26./maxf(best,1.),.7,4.)
   if e.notice>=.5: rouse(e,e.last,.45)
 else:
  e.unseen+=dt
  e.sure=maxf(0.,e.sure-dt*.7)
  e.notice=maxf(0.,e.notice-dt*.4)

func rouse(e,at,delay,spread=true):
 if e.alert or e.hp<=0: return
 e.alert=true
 e.last=at
 e.think=0.
 e.stay=0.
 e.pause=delay+randf_range(0.,.4)
 if not spread: return
 for other in list:
  if live(other) and other.origin.distance_to(e.origin)<13.: rouse(other,at,delay+.5,false)

# Gunfire and blasts carry, but a suppressed gun makes no call here.
func hear(at,radius):
 for e in list:
  if live(e) and e.origin.distance_to(at)<radius*.62: rouse(e,at,.7,false)

func idle(e,_dt):
 if e.perch!=null: return
 if not e.path.is_empty(): return
 e.think-=_dt
 if e.think>0.: return
 e.think=randf_range(2.5,6.)
 e.path=ctx.city.route(e.origin,e.home+Vector3(randf_range(-4,4),0,randf_range(-4,4))).slice(0,9)

func can_shoot(e):
 var arms=ctx.limbs.arms(e.lost)
 return arms==2 or (arms==1 and e.ammo>0)

func fight(i,e,dt,free):
 var s=ctx.pvp.state(e.target) if e.target else null
 var where=s.origin if s!=null and e.seen else e.last
 var delta=where-e.origin
 var dist=Vector2(delta.x,delta.z).length()
 var chest=where+Vector3.UP*((s.height if s!=null else 1.68)*.68)
 var eye=e.origin+Vector3.UP*(e.height-.2)
 # Watch the path while running, otherwise the target.
 var heading=chest-eye
 if e.path.size() and not e.seen and not (e.burst>0 and e.blind): heading=e.path[0]-e.origin
 e.yaw=rotate_toward(e.yaw,atan2(-heading.x,-heading.z),dt*7.)
 e.pitch=lerpf(e.pitch,atan2(chest.y-eye.y,maxf(.5,dist)) if e.seen else 0.,1.-exp(-dt*9.))
 e.think-=dt
 e.pause-=dt
 if e.path.is_empty(): e.stay-=dt
 if evade(e): return
 if not can_shoot(e):
  # Out of options, so run in and swing.
  e.burst=0
  if not e.has("brawl"):
   e.brawl=true
   e.think=0.
  if e.perch!=null: return
  if e.think<=0.:
   e.think=.6
   e.path=ctx.city.route(e.origin,where)
  if e.seen and dist<1.45 and absf(delta.y)<1.2 and e.cd<=0. and s!=null and s.hp>0:
   e.cd=1.1
   e.swing=.43
   ctx.pvp.hurt(e.target,MELEE,-i-1,chest)
   ctx.pvp.flush()
   ctx.sound.location_sound("boot2",e.origin+Vector3.UP,1.4,-6.,22.)
  return
 if e.reload>0.:
  e.reload-=dt
  if ctx.limbs.arms(e.lost)<2: e.reload=0.
  elif e.reload<=0.: e.ammo=ctx.guns[e.gun][3]
  return
 if e.ammo<=0:
  e.reload=ctx.guns[e.gun][7]+.4
  e.burst=0
  e.think=0.
  ctx.sound.location_sound("metal",e.origin+Vector3.UP,.86,-10.,20.)
  if not posted(e): move_up(e,where,true)
  return
 if not e.hurt_once and (e.hp<HP*.45 or e.lost!=0):
  # Hit badly. Break off to cover once before rejoining.
  e.hurt_once=true
  e.burst=0
  e.pause=1.4
  if not posted(e): move_up(e,where,true)
 if throw_frag(i,e,where,dist): return
 plan(e,where,dist)
 if e.burst<=0:
  if e.seen and e.pause<=0. and free and dist<SIGHT:
   e.burst=1 if e.gun in [1,5,6,7] else (2 if e.gun in [0,4] else randi_range(3,6))
   e.blind=false
  elif not e.seen and e.gun in [2,3,8] and e.target and e.unseen<2.4 and e.pause<=0. and free and dist>5.:
   # Keep a hunter pinned behind the cover they just used.
   e.burst=randi_range(3,5)
   e.blind=true
  return
 if e.blind: heading=chest-eye
 elif not e.seen:
  e.burst=0
  e.pause=.5
  return
 var facing=Vector3.FORWARD.rotated(Vector3.UP,e.yaw)
 # Come up over the cover before firing.
 if posted(e) and ctx.limbs.legs(e.lost) and e.height<1.5: return
 if e.cd<=0. and facing.dot(Vector3(heading.x,0,heading.z).normalized())>.985:
  shoot(i,e,Vector3.ZERO if e.blind else s.speed,chest)
  e.burst-=1
  if e.burst<=0 or e.ammo<=0: e.pause=randf_range(1.,2.)*(1.3 if posted(e) else 1.)*(1.25 if e.gun==5 else 1.)

# Notes who has stayed put, as those are the ones worth a grenade.
func watch_camping(dt):
 for id in hunters():
  var s=ctx.pvp.state(id)
  if s==null or s.hp<=0:
   camp.erase(id)
   continue
  if not camp.has(id) or camp[id][0].distance_squared_to(s.origin)>9.: camp[id]=[s.origin,0.]
  camp[id][1]+=dt

# Run from a live grenade. Some freeze up.
func evade(e):
 if e.perch!=null: return false
 for bomb in ctx.ordnance:
  if bomb.kind!="frag" or is_same(e.dodge,bomb.n) or bomb.n.position.distance_squared_to(e.origin)>36.: continue
  e.dodge=bomb.n
  if randf()<.25: continue
  var away=e.origin-bomb.n.position
  away.y=0.
  e.burst=0
  e.stay=1.8
  e.cover=false
  e.spot=null
  e.path=ctx.city.route(e.origin,e.origin+(away.normalized() if away.length()>.1 else Vector3.BACK)*7.)
  return true
 return false

func throw_frag(i,e,where,dist):
 if frag_wait>0. or e.frags<=0 or not e.target or ctx.limbs.arms(e.lost)<2 or dist<8. or dist>24. or e.burst>0: return false
 var dug_in=camp.has(e.target) and camp[e.target][1]>5.
 if not dug_in and (e.unseen<1.5 or e.unseen>7.): return false
 for other in list:
  if live(other) and other.origin.distance_squared_to(where)<30.: return false
 var from=e.origin+Vector3.UP*(e.height+.1)
 var time=clampf(dist/13.,.8,1.7)
 var to=where+Vector3(randf_range(-1.6,1.6),.1,randf_range(-1.6,1.6))
 var v=(to-from)/time+Vector3.UP*.5*FRAG_GRAVITY*time
 # Skip throws that would clip the cover right in front.
 if not ctx.projectiles.obstacle_hit(from,from+v*.16).is_empty(): return false
 e.frags-=1
 e.swing=.43
 e.pause=1.1
 e.dodge=null
 frag_wait=10. if ctx.city.hold else 9.
 var n=ctx.group(ctx.world,from)
 ctx.utilities.charge_model(n,"frag")
 ctx.ordnance.append({"shooter":-i-1,"n":n,"v":v,"kind":"frag","fuse":time+1.3,"trail":0.})
 ctx.sound.location_sound("metal",from,1.5,-4.,30.)
 return true

func nearest_hunter(e):
 var best=e.last
 var distance=INF
 for id in hunters():
  var s=ctx.pvp.state(id)
  if s!=null and s.hp>0 and s.origin.distance_to(e.origin)<distance:
   distance=s.origin.distance_to(e.origin)
   best=s.origin
 return best

# Settled in at a piece of cover.
func posted(e):
 return e.cover and e.path.is_empty()

# Hold a position while it works, and move from cover to cover when it does not.
func plan(e,where,dist):
 if e.perch!=null:
  if e.stay<=0.:
   e.stay=randf_range(3.5,8.)
   e.step=randf_range(-1.2,1.2)
  return
 if not e.path.is_empty(): return
 # Leave cover early once a hunter has worked around it.
 if e.seen and posted(e) and e.stay>.5 and randf()<.04:
  if ctx.projectiles.obstacle_hit(e.origin+Vector3.UP*.75,where+Vector3.UP*1.4).is_empty(): e.stay=.5
 if e.stay>0.: return
 var wave=ctx.city.hold
 if wave and not e.seen and e.unseen>2.5 and e.origin.distance_to(e.last)>50.:
  # Still far down the street and out of sight, so just hurry up.
  e.last=nearest_hunter(e)
  e.cover=false
  e.spot=null
  e.path=ctx.city.route(e.origin,e.last).slice(0,randi_range(8,16))
  e.stay=randf_range(0.,.6)
  return
 # Only part of the group moves at once. The rest keep their guns up.
 if movers>=maxi(3,awake()/(2 if wave else 3)) and (e.cover or not e.seen):
  e.stay=randf_range(.5,1.3)
  return
 var lost_them=e.unseen>(2.5 if wave else 6.)
 if lost_them and wave: e.last=nearest_hunter(e)
 if e.holder and not wave and posted(e):
  # Anchors keep their corner and let the others push.
  e.stay=randf_range(6.,10.)
  if lost_them or e.origin.distance_to(e.home)<16.: return
 if e.seen and posted(e) and dist<RANGES[e.gun]*1.5 and dist>6. and randf()<.6:
  e.stay=randf_range(5.,9.)
  return
 # A wave has to take the plaza, so anyone still far out keeps working closer.
 var press=lost_them or (wave and dist>RANGES[e.gun]*1.4)
 e.stay=randf_range(1.5,4.) if press else (randf_range(6.,10.) if wave else randf_range(8.,14.))
 move_up(e,e.last if lost_them else where,false,press)
 if e.path.size(): movers+=1

# Pick a path to cover. press asks for ground closer to where.
func move_up(e,where,hide,press=false):
 e.cover=false
 e.spot=null
 if e.perch!=null:
  e.cover=true
  return
 var path=take_cover(e,where,hide,press)
 if path.is_empty() and not press: path=find_spot(e,where,hide)
 if path.is_empty() and press:
  # No cover on the way, so dash part of the distance.
  path=ctx.city.route(e.origin,where).slice(0,12)
  if e.origin.distance_to(where)<2.5: e.last=nearest_hunter(e)
 e.path=path

# Props that stand between this gunman and the hunter, best first.
func take_cover(e,where,hide,press):
 var want=RANGES[e.gun]*(.8 if press else 1.)
 var now=e.origin.distance_to(where)
 var toward=(where-e.origin)
 toward.y=0.
 toward=toward.normalized()
 var across=toward.cross(Vector3.UP)
 var rows=[]
 for c in ctx.city.covers:
  var p=c[0]
  var step=p.distance_to(e.origin)
  if step>(DASH if not hide else 12.): continue
  var r=p.distance_to(where)
  if r<6. or (press and r>now-2.5): continue
  var away=(p-where).normalized()
  if c[1].dot(away)<.5: continue
  if e.holder and not ctx.city.hold and p.distance_to(e.home)>14.: continue
  var score=randf()*3.
  score-=step*.9 if hide else absf(r-want)*.45+step*.2
  # Everyone favors their own side of the street.
  score+=clampf((p-e.origin).dot(across)*.35,-3.,3.)*e.lane
  if e.flank and not hide: score+=(1.-absf(away.dot(-toward)))*9.
  for other in list:
   if is_same(other,e) or not live(other): continue
   var gap=p.distance_squared_to(other.spot if other.spot!=null else other.origin)
   if gap<3.: score-=50.
   elif gap<20.: score-=2.5
  if score>-40.: rows.append([score,p])
 rows.sort_custom(func(a,b): return a[0]>b[0])
 for row in rows.slice(0,5):
  var p=row[1]
  if ctx.projectiles.obstacle_hit(p+Vector3.UP*.7,where+Vector3.UP*1.4).is_empty(): continue
  if not hide and not press and not ctx.projectiles.obstacle_hit(p+Vector3.UP*1.6,where+Vector3.UP*1.4).is_empty(): continue
  var path=ctx.city.route(e.origin,p)
  if path.size()>40: continue
  if path.is_empty() and Vector2(p.x-e.origin.x,p.z-e.origin.z).length()>1.5: continue
  # Finish tight against the prop, not at the middle of the grid cell.
  if path.size() and path.back().distance_to(p)>1.6: continue
  path.append(p)
  e.cover=true
  e.spot=p
  return path
 return []

# Open ground, for when no prop will do. Sample for cover at this gun's favorite range.
func find_spot(e,where,hide):
 var want=RANGES[e.gun]
 var best=null
 var top=-INF
 var watched=ctx.pvp.state(e.target) if e.target else null
 for k in 12:
  var p=e.origin+Vector3.FORWARD.rotated(Vector3.UP,randf()*TAU)*randf_range(2.,11.)
  if k<3: p=e.origin+(where-e.origin).limit_length(11.)*randf_range(.4,1.)*signf(e.origin.distance_to(where)-want)+Vector3(randf_range(-4,4),0,randf_range(-4,4))
  if k>=9:
   # Flankers also look for ground off to the side of where the hunter faces.
   if not e.flank or watched==null or hide: break
   p=where+Vector3.FORWARD.rotated(Vector3.UP,watched.yaw+(1. if k%2 else -1.)*randf_range(1.2,2.6))*want*randf_range(.6,1.)
  var c=ctx.city.open_cell(p)
  if c==null: continue
  p=ctx.city.at(c.x+.5,c.y+.5)
  var low=not ctx.projectiles.obstacle_hit(p+Vector3.UP*.75,where+Vector3.UP*1.4).is_empty()
  var high=ctx.projectiles.obstacle_hit(p+Vector3.UP*1.6,where+Vector3.UP*1.4).is_empty()
  var score=-absf(p.distance_to(where)-want)*.6-p.distance_to(e.origin)*.15+randf()*2.
  if low: score+=7.
  if high!=hide: score+=5.
  if e.flank and watched!=null and not hide and Vector3.FORWARD.rotated(Vector3.UP,watched.yaw).dot((p-where).normalized())<.35: score+=6.
  for other in list:
   if not is_same(other,e) and other.hp>0 and other.origin.distance_squared_to(p)<6.: score-=6.
  if score>top:
   top=score
   best=p
   e.cover=low and high
 if best==null: return []
 var path=ctx.city.route(e.origin,best)
 return path if path.size()<(44 if e.flank else 24) else []

func pace(e):
 var speed=4.4 if e.alert else 1.5
 if ctx.city.hold and not e.seen: speed=5.3
 if e.alert and e.seen and not can_shoot(e): speed=5.2
 match ctx.limbs.legs(e.lost):
  1: return speed*.75*(.35+sin(PI*ctx.limbs.flight(e.stride)))
  0: return 1.05*(.75+.3*cos(e.stride*2.))
 return speed

func walk(e,dt):
 if e.perch!=null:
  pace_ledge(e,dt)
  return
 var wish=Vector3.ZERO
 while e.path.size() and Vector2(e.path[0].x-e.origin.x,e.path[0].z-e.origin.z).length()<.45: e.path.pop_front()
 var brawl=e.alert and not can_shoot(e)
 if e.path.size():
  wish=Vector3(e.path[0].x-e.origin.x,0,e.path[0].z-e.origin.z).normalized()
  if brawl and e.seen and e.origin.distance_to(e.last)<1.: wish=Vector3.ZERO
 for other in list:
  if is_same(other,e) or not live(other): continue
  var gap=e.origin-other.origin
  if gap.length_squared()<1. and gap.length_squared()>.0001: wish+=gap.normalized()*.6
 e.speed=e.speed.move_toward(wish.limit_length(1.)*pace(e),dt*30.)
 var before=e.origin
 var p=e.origin+(e.speed+e.push)*dt
 e.push=e.push.move_toward(Vector3.ZERO,dt*16.)
 e.origin=ctx.city.slide(e.origin,p,dt)
 # Follow slopes and ramps, and fall off anything taller.
 var floor_y=ctx.city.height(e.origin+Vector3.UP*.05)
 e.origin.y=floor_y if floor_y>=e.origin.y-.12 else maxf(floor_y,e.origin.y-dt*7.)
 if not e.alert and e.speed.length()>.3: e.yaw=rotate_toward(e.yaw,atan2(-e.speed.x,-e.speed.z),dt*4.)
 # Give up on a step that is blocked by another body or a tight corner.
 if e.path.size() and e.speed.length()>1. and e.origin.distance_to(before)<e.speed.length()*dt*.15:
  e.path.pop_front()
 var moving=Vector2(e.origin.x-before.x,e.origin.z-before.z).length()/maxf(dt,.0001)
 match ctx.limbs.legs(e.lost):
  2: e.stride+=dt*ctx.appearance.stride_rate(moving)
  1:
   var u=fposmod(e.stride/TAU,1.)
   var step=dt*TAU/ctx.limbs.HOP_TIME
   e.stride+=step if e.speed.length()>.3 else (minf(step,(1.-u)*TAU) if u>.02 else 0.)
  0: e.stride+=dt*5.7*minf(1.3,moving/1.05)
 stance(e,dt)

# Balcony shooters only shuffle along their ledge.
func pace_ledge(e,dt):
 var before=e.origin
 var goal=e.perch+e.out.cross(Vector3.UP)*e.step
 e.origin=e.origin.move_toward(goal,dt*1.6)
 e.speed=(e.origin-before)/maxf(dt,.0001)
 e.push=Vector3.ZERO
 e.stride+=dt*ctx.appearance.stride_rate(e.speed.length()) if e.speed.length()>.1 else 0.
 stance(e,dt)

func stance(e,dt):
 # Duck behind low cover between bursts and while reloading.
 var duck=e.alert and posted(e) and (e.perch==null or can_shoot(e)) and (e.reload>.3 or e.pause>.35)
 var tall=ctx.limbs.CRAWL_EYE if ctx.limbs.legs(e.lost)==0 else (1.03 if duck else 1.68)
 e.height=lerpf(e.height,tall,1.-exp(-dt*9.))

func shoot(i,e,motion,chest):
 var g=ctx.guns[e.gun]
 e.cd=g[4]*(1.35 if e.gun in [0,4] else 1.)
 e.ammo-=1
 e.shots+=1
 var forward=Vector3.FORWARD.rotated(Vector3.UP,e.yaw)
 var side=-1. if ctx.limbs.missing(e.lost,1) else 1.
 var muzzle=e.origin+Vector3.UP*(e.height-.24)+forward*.7+forward.cross(Vector3.UP)*.13*side
 if ctx.projectiles.obstacle_hit(e.origin+Vector3.UP*(e.height-.24),muzzle): return
 # Lead the target and hold over for drop.
 var time=muzzle.distance_to(chest)/g[5]
 var aim=chest+motion*time*.8+Vector3.UP*4.905*time*time
 var dir=(aim-muzzle).normalized()
 var right=dir.cross(Vector3.UP).normalized()
 var up=right.cross(dir)
 # Aim settles while they keep eyes on someone and suffers against movement.
 var cone=lerpf(.078,.037,e.sure)+(.012 if e.perch!=null else 0.)+motion.length()*.0028+(.035 if e.speed.length()>1. else 0.)+(.03 if e.blind else 0.)
 if e.gun==5: cone*=.6
 if ctx.limbs.arms(e.lost)==1:
  cone+=ctx.limbs.BLOOM+e.bloom
  e.bloom=minf(ctx.limbs.BLOOM_MAX,e.bloom+ctx.limbs.BLOOM_SHOT)
 var miss=Vector2.from_angle(randf()*TAU)*sqrt(randf())*cone
 # Gunmen fight most of their own recoil. What is left walks a burst off line.
 var jolt=ctx.recoil.TABLE[e.gun]
 miss+=Vector2(deg_to_rad(randf_range(-jolt.left,jolt.right))*.4*signf(e.climb),e.climb)
 e.climb=minf(.05,e.climb+deg_to_rad(jolt.up)*.3)
 for pellet in (8 if e.gun in [6,7] else 1):
  var offset=miss
  if pellet: offset+=Vector2.from_angle(pellet*TAU/7.)*randf_range(.013,.041)
  var way=(dir+right*offset.x+up*offset.y).normalized()
  var n=ctx.shape(ctx.world,muzzle,Vector3(.03,.03,.7),"ffcf66")
  n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  n.look_at(muzzle+way)
  ctx.rounds.append({"shooter":-i-1,"n":n,"v":way*g[5],"age":0.,"damage":g[2],"cartridge":g[9],"gun_id":e.gun,"green":pellet==0 and e.shots%3==0})
 ctx.party.sound_at(e.gun,false,muzzle,false)
 if ctx.party.active: ctx.party.shot.rpc(ctx.party.round_id,-i-1,e.gun,false,muzzle,0.)

# Damage

func struck(id,shooter):
 var e=entry(id)
 var s=ctx.pvp.state(shooter) if shooter>0 else null
 # Under fire, get back down.
 if posted(e) and e.burst<=0: e.pause=maxf(e.pause,.7)
 e.hunter=shooter
 rouse(e,s.origin if s!=null else e.origin,.25)

func blast(p,radius,power,shooter):
 for i in list.size():
  var e=list[i]
  if not live(e): continue
  var delta=e.origin+Vector3.UP*.8-p
  var ratio=1.-delta.length()/radius
  if ratio<=0.: continue
  ctx.limbs.blast(-i-1,p,ratio)
  # Losing the last limb zeroes health. Leave the kill itself to pvp.hurt.
  var spent=e.hp<=0
  if spent: e.hp=1
  ctx.pvp.hurt(-i-1,HP if spent else maxf(1.,power*ratio),shooter,e.origin+Vector3.UP)
  e.push+=Vector3(delta.x,0,delta.z).normalized()*ratio*9.
 ctx.pvp.flush()

# Called by pvp.hurt when a gunman runs out of health.
func fell(id,shooter):
 var e=entry(id)
 e.hp=0
 var dir=e.push
 var s=ctx.pvp.state(shooter) if shooter>0 else null
 if s!=null: dir=e.origin-s.origin
 dir.y=0.
 dir=dir.normalized() if dir.length_squared()>.001 else Vector3.BACK
 # No pay for one they blew up themselves.
 if shooter<=0: pass
 elif ctx.party.active and ctx.party.sim_id!=1: ctx.party.bank.cash+=REWARD
 else:
  ctx.data.cash+=REWARD
  ctx.profile.save()
 if shooter>0: ctx.earned+=REWARD
 present(-id-1,e,true)
 collapse(-id-1,dir)
 ctx.party.relay("city_down",[-id-1,dir])

# Hand the body to the Test Range ragdoll, so it can still be shot apart.
func collapse(i,dir):
 var e=list[i]
 e.hp=0
 var rig=e.rig
 if not is_instance_valid(rig) or e.has("down"): return
 e.down=true
 var gun=rig.get_child(22)
 if gun.visible:
  var loose=ctx.ragdoll.physics_body(gun.global_position,Vector3(.08,.14,.7),2.5)
  loose.basis=gun.global_basis
  gun.reparent(loose,true)
  ctx.carcasses.fling(loose,dir,1.6)
 var holder=rig.get_child(0).get_node_or_null("Stumps")
 if holder!=null:
  holder.top_level=false
  holder.global_transform=rig.global_transform
  for k in [2,3]: holder.get_child(k).hide()
 var groups=[[0,1,11,12,18,19],[2,3,4,5],[8],[9,10],[15],[16,17],[6],[13],[20],[21],[7],[14]]
 var joints=[Vector3.ZERO,Vector3(0,.463,0)]
 for j in 2:
  var shoulder=Vector3(.274*(j*2-1),.356,0)
  joints.append(shoulder)
  joints.append(rig.get_child(8+j*7).position*2.-shoulder)
 for j in 2: joints.append(Vector3(.125*(j*2-1),-.1,0))
 for j in 2: joints.append(rig.get_child(6+j*7).position*2.-joints[6+j])
 for j in 2: joints.append(rig.get_child(20+j).position*2.-joints[8+j])
 var gone=[false,ctx.limbs.missing(e.lost,4)]
 for j in 2:
  for k in 2: gone.append(ctx.limbs.missing(e.lost,j))
 gone.append_array([false,false])
 for k in 2:
  for j in 2: gone.append(ctx.limbs.missing(e.lost,2+j))
 var zones=[]
 for k in groups.size():
  var parts=[]
  # Bald and clean-shaven looks leave an empty mesh that cannot be wounded.
  for index in groups[k]: if rig.get_child(index).mesh.get_surface_count(): parts.append(rig.get_child(index))
  zones.append({"parts":parts,"joint":joints[k],"damage":0.,"gone":gone[k]})
 var actor={"rig":rig,"zones":zones,"parts":rig.get_children(),"motion":"dead","age":0.}
 ctx.range_actors.append(actor)
 ctx.targets.collapse_target(actor,dir)
 actor.awake=2.6
 bodies.append(actor)
 # Deaths arrive in the same order everywhere, which keeps hit indices aligned.
 if bodies.size()>MAX_BODIES:
  var old=bodies.pop_front()
  ctx.range_actors.erase(old)
  old.rig.queue_free()

# Jointed bodies are costly and rarely fall asleep by themselves. Pin each one
# where it came to rest. targets.apply_range_hit wakes it when it is shot again.
func rest_bodies(dt):
 var busy=0
 for actor in bodies: busy+=int(actor.awake>0.)
 for actor in bodies:
  if actor.awake<=0.: continue
  # A pile-up settles faster to keep the frame rate steady.
  actor.awake-=dt*(1. if busy<4 else 1.8)
  if actor.awake<=0.: hold_body(actor,true)

func hold_body(actor,still):
 for zone in actor.zones:
  if zone.has("body") and is_instance_valid(zone.body): zone.body.freeze=still

func wake_body(actor):
 if not actor.has("awake"): return
 if actor.awake<=0.: hold_body(actor,false)
 actor.awake=maxf(actor.awake,1.5)

# Presentation and network

func present(i,e,due):
 if not due or e.has("down"): return
 if template.is_empty(): template=ctx.party.pack(ctx)
 var s=template.duplicate()
 for row in [[0,e.origin],[1,e.yaw],[2,e.pitch],[3,e.height],[4,e.speed],[5,0],[6,maxf(e.hp,1.)],[7,3],[8,0.],[9,0.],[12,e.stride],[13,false],[17,e.swing],[23,0],[24,0.],[25,false],[26,0],[27,0],[28,0.],[30,-1],[41,""],[45,false],[46,false],[47,1.],[52,e.lost]]: s[row[0]]=row[1]
 ctx.party.pose(-i-1,s,1.,e.rig)

func broadcast(dt):
 send-=dt
 if send>0.: return
 send=.05
 var values=PackedFloat32Array()
 for i in list.size():
  var e=list[i]
  if not live(e): continue
  values.append_array(PackedFloat32Array([i,e.origin.x,e.origin.z,e.yaw,e.pitch,e.height,e.stride,e.speed.length(),e.swing,e.lost]))
 ctx.party.gunmen_state.rpc(ctx.party.round_id,values,ctx.city.clock)

func receive(values):
 for k in range(0,values.size(),10):
  var i=int(values[k])
  if i<list.size() and list[i].hp>0:
   list[i].goal=values.slice(k,k+10)
   list[i].asleep=false

func client_tick(dt):
 turn+=1
 rest_bodies(dt)
 var t=1.-exp(-dt*16.)
 for i in list.size():
  var e=list[i]
  if e.hp<=0: continue
  if not live(e):
   e.rig.hide()
   continue
  var g=e.goal
  if g.size():
   var at=ctx.city.at(g[1],g[2]) if e.perch==null else Vector3(g[1],e.perch.y,g[2])
   e.origin=at if e.origin.distance_squared_to(at)>16. else e.origin.lerp(at,t)
   e.yaw=lerp_angle(e.yaw,g[3],t)
   e.pitch=lerpf(e.pitch,g[4],t)
   e.height=lerpf(e.height,g[5],t)
   e.stride=lerpf(e.stride,g[6],t)
   e.speed=Vector3.FORWARD.rotated(Vector3.UP,g[3])*g[7]
   e.swing=g[8]
   e.lost=int(g[9])
  present(i,e,(turn+i)%(1 if e.origin.distance_squared_to(ctx.cam.global_position)<1200. else 4)==0)
