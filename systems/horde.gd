extends "res://systems/system.gd"

const START=Vector3(-91,0,232)
const NORTH_LZ=Vector3(-48,0,-300)
const SIZES=[0,8,11,14,17,19,21,24,28]
const RADIUS=15.
# Total cartridges on hand including the loaded magazine, in gun catalog order.
const CARRY=[105,42,150,100,60,25,32,36,225]
var call_times={}
var call_progress=0.
var wave=0
var wave_size=0
var dusk=0.
var delay=0.
var pending=0
var next_pack=0.
var serial=0
var destination=Vector3.ZERO
var countdown=-1.
var inside=0
var total=1
var result=""
var evacuated=[]
const TITANS=[0,0,0,0,0,1,1,1,1]
var titan_budget=0
var titans_left=0
var regular_packs=0
var refill_site={}
var depot=Vector3.ZERO
const REFILL_SECONDS=4.
var progress={}
var local_progress=0.
var compass_target=Vector3.ZERO
var straggler=0.

func reset():
 call_times.clear()
 call_progress=0.
 ctx.farm_run.reset()
 progress.clear()
 local_progress=0.
 wave=0
 dusk=0.
 wave_size=0
 delay=10.
 pending=0
 next_pack=0.
 serial=0
 destination=Vector3.ZERO
 countdown=-1.
 inside=0
 total=1
 result=""
 evacuated=[]
 titans_left=0
 refill_site.clear()
 depot=ground(Vector3(-115,0,219))
 ctx.stations.build()
 compass_target=Vector3.ZERO
 straggler=0.

func ammo_box(point):
 var box=ctx.group(ctx.world,point)
 ctx.shape(box,Vector3.UP*.57,Vector3(2.2,1.24,1.2),"48543e")
 ctx.shape(box,Vector3.UP*1.21,Vector3(2.32,.18,1.3),"283930")
 for side in [-1,1]:
  ctx.shape(box,Vector3(side*.83,.65,0),Vector3(.14,1.34,1.33),"c39352")
 for i in 3:
  var pos=Vector3((i-1)*.27,.45,.62)
  ctx.rod(box,pos,pos+Vector3.UP*.4,.15,"edbc62")
  ctx.rod(box,pos+Vector3.UP*.4,pos+Vector3.UP*.55,.15,"ef9845",3)

func players():
 var team=[]
 if not ctx.party.watching: team.append(ctx)
 for guest in ctx.party.guests.values(): team.append(guest)
 return team

func location(s):
 return ctx.truck.position if s.seat or s.gun_side or s.in_bed else s.origin

func ground(p):
 p.y=ctx.farm.surface(p)
 return p

func clear_spawn(p,radius,team):
 if ctx.farm.outside(p,radius+2.): return false
 if ctx.farm.spawn_blocked(p,radius) or ctx.vehicles.truck_blocked(p,radius): return false
 for hunter in team:
  if p.distance_to(location(hunter))<24.: return false
 for hog in ctx.hogs:
  if Vector2(p.x,p.z).distance_to(Vector2(hog.n.position.x,hog.n.position.z))<radius+hog.s*1.85: return false
 return true

func pack_positions(origin,count,titan,team,velocity=Vector3.ZERO,recovery=false):
 var radius=3. if titan else 2.
 var angle=randf()*TAU
 if wave>=4 and velocity.length()>4. and regular_packs%3==2:
  angle=atan2(-velocity.z,velocity.x)+randf_range(-.65,.65)
 for i in 24:
  var outward=Vector3.RIGHT.rotated(Vector3.UP,angle+i*2.4)
  var side=outward.cross(Vector3.UP)
  var center=origin+outward*(randf_range(26.,36.) if recovery else randf_range(48.,67.))
  var points=[]
  for j in count:
   var offset=side*((j%3-1)*4.1 if count>1 else 0.)+outward*floori(j/3.)*4.1
   var p=ground(center+offset)
   if not clear_spawn(p,radius,team): break
   # Overlapping padded samples cover the whole first eight metres.
   var clear=true
   for step in range(1,9):
    var ahead=ground(p-outward*step)
    if ctx.farm.spawn_blocked(ahead,radius) or ctx.vehicles.truck_blocked(ahead,radius):
     clear=false
     break
   if not clear: break
   if recovery:
    var toward=origin-p
    toward.y=0.
    if not ctx.herd.clear_approach(p,toward.normalized(),toward.length()-4.,.85,true): break
   points.append(p)
  if points.size()==count: return points
 return []

# Move the existing replicated animal so wounds, rewards and wave totals survive.
func recover_hog(h,target):
 if ctx.party.active and not ctx.party.hosting: return false
 var team=players()
 var points=pack_positions(target,1,h.t==2,team,Vector3.ZERO,true)
 if points.is_empty(): points=pack_positions(target,1,h.t==2,team)
 if points.is_empty(): return false
 var p=points[0]
 h.n.position=p
 h.dir=atan2(p.x-target.x,p.z-target.z)
 h.n.rotation=Vector3(0,h.dir,0)
 h.tracking=false
 h.think=0.
 h.avoid=0.
 h.route=[]
 h.route_timer=0.
 h.pace=0.
 h.erase("progress_anchor")
 if compass_target!=Vector3.ZERO: compass_target=p
 return true

func begin(team):
 wave+=1
 ctx.farm_run.event=ctx.farm_run.upcoming
 var tier=mini(wave,8)
 titans_left=TITANS[wave] if wave<7 else 2+floori((wave-7)/4.)
 titan_budget=titans_left
 regular_packs=0
 delay=0.
 pending=SIZES[tier]+maxi(0,wave-8)*3+(team.size()-1)*(1+floori(tier/3.))
 wave_size=pending
 dusk=minf(1.,(wave-1)*.2)
 next_pack=0.
 straggler=0.
 compass_target=Vector3.ZERO

func unlocked():
 return ctx.crossings.completed==7

func request_pickup(hunter,id,held,dt):
 if not held or hunter.seat or hunter.in_bed or hunter.gps or hunter.puppet!=null or ctx.party.busy(id) or not at_pickup(hunter):
  call_times.erase(id)
  return
 call_times[id]=call_times.get(id,0.)+dt
 call_progress=maxf(call_progress,call_times[id])

func pickup_tick(dt):
 if destination==Vector3.ZERO:
  ctx.farm_run.banner="All jobs done   /   Optional pickup at north LZ"
  ctx.farm_run.banner_left=5.
  signal_site(ground(NORTH_LZ))
  ctx.party.relay("horde_site",[destination])
 call_progress=0.
 request_pickup(ctx,1,ctx.key(KEY_F),dt)
 for id in ctx.party.guests:
  request_pickup(ctx.party.guests[id],id,ctx.party.controls[id].mask&128,dt)
 if call_progress<2.: return
 countdown=30.
 delay=0.
 compass_target=Vector3.ZERO
 ctx.farm_run.set_job(-1)
 ctx.farm_run.event=8
 ctx.crossings.supply_team()
 if pending==0: next_pack=1.

func signal_site(p):
 var marker=ctx.group(ctx.world,p)
 destination=p
 var beacon=StandardMaterial3D.new()
 beacon.albedo_color=Color("70ffbc")
 beacon.emission_enabled=true
 beacon.emission=Color("70ffbc")
 beacon.emission_energy_multiplier=2.
 for i in 24:
  var point=ground(p+Vector3.RIGHT.rotated(Vector3.UP,i*TAU/24.)*RADIUS)
  ctx.rod(marker,point-p,point-p+Vector3.UP*1.6,.17,"70ffbc")
  ctx.rod(marker,point-p+Vector3.UP*1.25,point-p+Vector3.UP*1.78,.2,"70ffbc").material_override=beacon
 for side in [-1,1]:
  var pad=Vector3(side*3.,0,0)
  ctx.rod(marker,pad+Vector3.FORWARD*4.,pad+Vector3.BACK*4.,.24,"70ffbc").material_override=beacon
 ctx.rod(marker,Vector3.LEFT*3.,Vector3.RIGHT*3.,.24,"70ffbc").material_override=beacon

func refill_seconds():
 return 2. if ctx.crossings.earned(0) else REFILL_SECONDS

func issue_ammo(s,id=1):
 if ctx.farm_run.owns(1,id):
  s.grenades=maxi(s.grenades,3)
  s.mines=maxi(s.mines,2)
 s.cartridges=[CARRY[s.run_guns[0]],CARRY[s.run_guns[1]]]
 s.rockets=2

func stocked(s,id=1):
 if ctx.farm_run.owns(1,id) and (s.grenades<3 or s.mines<2): return false
 return s.cartridges==[CARRY[s.run_guns[0]],CARRY[s.run_guns[1]]] and s.rockets>=2

func refill(id,s,held,dt):
 if not held or s.reload_time>0. or s.charge_kind!="" or s.puppet!=null or ctx.party.busy(id) or stocked(s,id):
  progress.erase(id)
  return
 var site=ctx.stations.nearby(s,ctx.stations.crates)
 if site<0 or s.refills.get(site,0.)>ctx.elapsed:
  progress.erase(id)
  return
 if refill_site.get(id,-1)!=site: progress.erase(id)
 refill_site[id]=site
 progress[id]=progress.get(id,0.)+dt
 if progress[id]>=refill_seconds():
  issue_ammo(s,id)
  s.refills[site]=ctx.elapsed+ctx.stations.COOLDOWN
  progress.erase(id)

# Spawn with the host wave and team size even if the next world snapshot is late.
func health_scale(round_no,titan):
 return 1.+minf(.5 if titan else 1.,maxi(0,round_no-1)*.04)

func spawn_pack(points,titan,roles=[],round_no=-1,team_size=-1):
 if round_no<0: round_no=wave
 if team_size<0: team_size=total
 var first=serial
 for point in points:
  ctx.terrain.spawn(point.x,point.z,2 if titan else 1)
  var h=ctx.hogs.back()
  if not titan and not roles.is_empty(): ctx.farm_run.dress(h,roles[serial-first])
  if titan: h.life=3400+550*(team_size-1)
  h.life=roundi(h.life*health_scale(round_no,titan))
  h.pack=first
  h.lane=(serial-first)%3-1
  h.alert=15.
  h.net_id=serial
  serial+=1
  if ctx.party.active: ctx.party.herd.append(h)

func send_pack(team):
 var living=team.filter(func(s): return s.hp>0)
 if living.is_empty(): return
 var due=floori(float(titan_budget-titans_left)*wave_size/maxi(1,titan_budget))
 var titan=titans_left>0 and (wave_size-pending>=due or pending<=titans_left)
 if titan and pending>titans_left and ctx.hogs.any(func(h): return h.t==2): titan=false
 var space=5+team.size()*2+mini(6,floori(wave*.5))-ctx.hogs.size()
 if space<=0:
  next_pack=.2
  return
 var count=1 if titan else mini(space,mini(pending-titans_left,3+team.size()))
 var target=living.pick_random()
 var velocity=target.speed
 if target.seat or target.in_bed: velocity=-ctx.truck.basis.x*ctx.cruising
 var points=pack_positions(location(target),count,titan,team,velocity)
 if points.is_empty():
  next_pack=.35
  return
 if titan:
  titans_left-=1
  regular_packs=1
 else: regular_packs+=1
 var roles=[]
 for i in points.size(): roles.append(ctx.farm_run.role(i))
 ctx.party.relay("horde_pack",[points,titan,roles,wave,total])
 spawn_pack(points,titan,roles)
 pending-=count
 next_pack=7. if titan else maxf(2.45,5.6-wave*.32)
 if wave==7 and titan: next_pack=9.

func at_pickup(hunter):
 return hunter.hp>0 and location(hunter).distance_to(destination)<=RADIUS

func departure(dt,team):
 inside=0
 for hunter in team:
  if at_pickup(hunter): inside+=1
 countdown=maxf(0.,countdown-dt)
 if countdown>0.: return
 if inside==0:
  ctx.menu("PICKUP MISSED    /    $%d BANKED"%ctx.earned)
  return
 var bonus=500 if inside==team.size() else 150
 ctx.earned+=bonus
 ctx.data.cash+=bonus
 ctx.save()
 result="HARVEST FLATS    /    %d OF %d OUT    /    $%d BANKED"%[inside,team.size(),ctx.earned]
 if not ctx.party.watching and at_pickup(ctx): evacuated.append(1)
 for id in ctx.party.guests:
  if at_pickup(ctx.party.guests[id]): evacuated.append(id)
 ctx.party.relay("horde_result",[result,destination,evacuated])
 ctx.extraction.extract()

func tick(dt):
 ctx.farm_run.tick(dt)
 ctx.crossings.tick(dt)
 if unlocked() and countdown<0.: pickup_tick(dt)
 if wave>0 and wave<6 and countdown<0.:
  var cleared=1.-float(pending+ctx.hogs.size())/wave_size
  var target=(wave-1+(.72*cleared if delay<=0. else 1.))*.2
  dusk=move_toward(dusk,target,dt*(.011 if delay>0. else .005))
 refill(1,ctx,ctx.key(KEY_F),dt)
 local_progress=progress.get(1,0.)
 for id in ctx.party.guests:
  refill(id,ctx.party.guests[id],bool(ctx.party.controls[id].mask&128),dt)
 var team=players()
 total=team.size()
 if delay>0.:
  delay=maxf(0.,delay-dt)
  if delay>0.: return
  begin(team)
 if countdown>=0.:
  departure(dt,team)
  if ctx.mode!="hunt": return
  if pending==0:
   pending=3+total
 next_pack=maxf(0.,next_pack-dt)
 if pending>0 and next_pack<=0.:
  send_pack(team)
 if countdown>=0. or pending>0: return
 if ctx.hogs.size()<=2:
  straggler+=dt
  if straggler>6. and not ctx.hogs.is_empty(): compass_target=ctx.hogs[0].n.position
 if ctx.hogs.is_empty():
  ctx.farm_run.breather(wave)
  delay=16. if wave%3==0 else 12.
  if ctx.wrecked or not ctx.loose_wheels.is_empty() or team.any(func(h): return h.hp<40): delay+=7.
  for hunter in team:
   if hunter.hp>0: hunter.hp=100 if ctx.crossings.earned(5) else mini(100,hunter.hp+25)
  compass_target=Vector3.ZERO

func snapshot():
 return [wave,delay,pending,destination,countdown,inside,total,compass_target,progress.duplicate(),dusk,ctx.crossings.snapshot(),call_progress]

func receive(state):
 wave=state[0]
 delay=state[1]
 pending=state[2]
 destination=state[3]
 countdown=state[4]
 inside=state[5]
 total=state[6]
 compass_target=state[7]
 dusk=state[9]
 ctx.crossings.receive(state[10])
 call_progress=state[11]
 local_progress=state[8].get(ctx.party.local_id,0.)

func label_at(p,title):
 var relative=ctx.cam.to_local(p)
 var x=clampf(640.+atan2(relative.x,-relative.z)*400.,441.,839.)
 if ctx.cam.is_position_behind(p) or not ctx.cam.is_position_in_frustum(p):
  title=("◀ " if x<640 else "▶ ")+title
 else: x=clampf(ctx.cam.unproject_position(p).x,441.,839.)
 ctx.rect(x-115,99,230,30,ctx.INK)
 ctx.txt(x-105,120,"%s   %dm"%[title,roundi(ctx.origin.distance_to(p))],15,ctx.MINT)

func hud():
 ctx.farm_run.hud()
 if ctx.gps: return
 if countdown>=0.: label_at(destination,"HOLD LZ" if at_pickup(ctx) else "HELI LZ")
 elif unlocked() and (at_pickup(ctx) or compass_target==Vector3.ZERO):
  label_at(destination,"OPTIONAL LZ")
  if at_pickup(ctx):
   ctx.farm_run.strip(397,63,486,32,ctx.GOLD)
   ctx.center(85,"EXIT TRUCK TO CALL" if ctx.seat or ctx.in_bed else "HOLD F   /   CALL TEAM PICKUP    2s",16,ctx.WHITE)
   ctx.rect(400,91,480*minf(1.,call_progress*.5),4,ctx.GOLD)
 elif ctx.crossings.active() and (ctx.crossings.needed() or delay>0.) and (compass_target==Vector3.ZERO or ctx.crossings.can_work(ctx,ctx.party.local_id)): ctx.crossings.hud()
 elif compass_target!=Vector3.ZERO: label_at(compass_target,"LAST PACK")
 elif ctx.farm_run.event==5 and delay<=0.: label_at(ctx.stations.racks[ctx.farm_run.bounty],"DOUBLE PAY")
 elif ctx.farm_run.job>=0 and ctx.origin.distance_to(ctx.farm_run.target())>10. and (ctx.slot>=2 or ctx.cartridges[ctx.slot]>ctx.ammo): label_at(ctx.farm_run.target(),"RELAY" if ctx.farm_run.target()==ctx.stations.racks[ctx.farm_run.job] else "SALVAGE")
 elif delay>0. or (ctx.slot<2 and ctx.cartridges[ctx.slot]<=ctx.ammo):
  var best=INF
  var nearest=Vector3.ZERO
  for i in ctx.stations.crates.size():
   var dist=ctx.origin.distance_to(ctx.stations.crates[i])
   if dist<best and ctx.stations.available(i)==0:
    best=dist
    nearest=ctx.stations.crates[i]
  if best<INF and not ctx.gps: label_at(nearest,"AMMO")
 if not ctx.gps: ctx.stations.hud()
 var site=ctx.stations.nearby(ctx,ctx.stations.crates)
 if site>=0 and not ctx.gps:
  var prompt="HOLD F    REFILL WEAPONS + RPG    %ds"%int(refill_seconds())
  if ctx.stations.available(site)>0: prompt="NEXT REFILL    %ds"%ctx.stations.available(site)
  elif ctx.reload_time>0.: prompt="FINISH RELOADING"
  elif stocked(ctx,ctx.party.local_id): prompt="AMMO FULL"
  elif local_progress>0.:
   prompt="RESUPPLYING    %.1fs"%(maxf(0.,refill_seconds()-local_progress))
   ctx.rect(439,530,402,6,ctx.INK)
   ctx.rect(439,530,402*local_progress/refill_seconds(),6,ctx.MINT)
  ctx.rect(439,492,402,38,ctx.INK)
  ctx.center(518,prompt,17,ctx.GOLD)


