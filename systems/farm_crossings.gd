extends "res://systems/system.gd"

# One shared job per stop. The host commits each reward before advancing.
const JOBS=[
 ["RANCH POWER","Take fuel can","Fuel generator","2s ammo refills all run"],
 ["WINDMILL","Release mill brake","Guard hopper on foot","Sell flour for 600 PT each"],
 ["HAY YARD","Drive over bales or collect on foot","","Pad the tires against 8 bites"],
 ["BARN WORKSHOP","Take tool kit","Restore workshop press","Truck body repairs twice as fast"],
 ["SILO EXPORT","Open grain valves","","Ammo, explosives + turret belts"],
 ["ORCHARD","Gather apple crates","","+50 HP and healing at breaks"],
 ["RESCUE RADIO","Raise antenna","Guard radio on foot","Team resupply now + at the LZ"]]
const SITES=[
 [["fuel",-110,223],["generator",-120,199]],
 [["brake",184,167],["hopper",194,165]],
 [["hay",221,-83],["hay",242,-61],["hay",198,-98]],
 [["tools",-23,-4],["press",11,-11]],
 [["valve",-180,-17],["valve",-189,-17]],
 [["fruit",-149,-199],["fruit",-129,-210],["fruit",-119,-188]],
 [["antenna",140,-233],["radio",149,-239]]]
const TIMES=[[.6,2.],[1.4,5.],[.85,.85,.85],[.6,2.5],[2.,2.],[.9,.9,.9],[2.,7.]]
var rows=[]
var completed=0
var secured=0
var claimed=-1
# Preview follows each hunter. Only a real interaction commits the team.
var site:
 get: return choice(ctx)

func choice(s):
 if claimed>=0: return claimed
 if rows.is_empty(): return 0
 var pos=ctx.horde.location(s)
 var best=INF
 var index=0
 for i in rows.size():
  if earned(i): continue
  var d=pos.distance_squared_to(rows[i].targets[0])
  if d<best:
   best=d
   index=i
 return index
var phase=0
var progress=[0.,0.,0.]
var carrier=0
var marker
var art

func reset():
 rows.clear()
 completed=0
 secured=0
 clear_stage()

func clear_stage():
 claimed=-1
 phase=0
 carrier=0
 progress=[0.,0.,0.]

func build():
 art=preload("res://systems/farm_job_art.gd").new(ctx)
 marker=ctx.group(ctx.world,Vector3.ZERO)
 var gold=StandardMaterial3D.new()
 gold.emission_enabled=true
 gold.emission=Color("ffab24")
 gold.albedo_color=gold.emission
 for side in [-1,1]:
  var arrow=ctx.rod(marker,Vector3.ZERO,Vector3(side*.32,.3,0),.11,"ffab24")
  arrow.material_override=gold
  arrow.cast_shadow=0
 marker.hide()
 for specs in SITES:
  var row={"targets":[],"props":[],"cargo":null}
  for spec in specs:
   var at=ctx.farm.anchor(spec[1],spec[2])
   var prop=art.build(at,spec[0])
   row.targets.append(at)
   row.props.append(prop)
   if prop.part!=null: row.cargo=prop.part
  rows.append(row)
 refresh()

func active():
 return completed<rows.size()

func needed():
 return active() and phase<2

func earned(i):
 return (secured & (1<<i))!=0

func grouped(index=-1):
 return (site if index<0 else index) in [2,4,5]

func guarding():
 return phase==1 and site in [1,6]

func nearest(s):
 var selected=choice(s)
 if not grouped(selected): return mini(phase,1)
 var best=INF
 var found=0
 var pos=ctx.horde.location(s)
 for i in rows[selected].targets.size():
  if progress[i]>=1.: continue
  var d=pos.distance_squared_to(rows[selected].targets[i])
  if d<best:
   best=d
   found=i
 return found

func target():
 return rows[site].targets[nearest(ctx)]

func can_work(s,id):
 if not needed() or (carrier and carrier!=id): return false
 if s.hp<=0 or s.seat or s.in_bed or s.climb or s.carried>=0 or s.puppet!=null or s.gps or s.charge_kind!="" or ctx.party.busy(id): return false
 return s.origin.distance_to(rows[choice(s)].targets[nearest(s)])<(5. if guarding() else 2.65)

func tick(dt):
 if not active(): return
 if carrier:
  var s=ctx if carrier==1 else ctx.party.guests.get(carrier)
  if s==null or s.hp<=0 or ctx.party.busy(carrier) or (carrier==1 and ctx.party.watching):
   clear_stage()
   refresh()
 if needed():
  if not ctx.party.watching: interact(ctx,1,ctx.key(KEY_E),dt)
  for id in ctx.party.guests:
   interact(ctx.party.guests[id],id,ctx.party.controls[id].mask&128,dt)
 if phase==2:
  completed+=1
  clear_stage()
  refresh()

func interact(s,id,held,dt):
 if not needed(): return
 var selected=choice(s)
 var driving=selected==2 and s.seat==1 and s.hp>0 and not ctx.wrecked
 var index=nearest(s)
 var row=rows[selected]
 if driving:
  if ctx.horde.location(s).distance_to(row.targets[index])>3.6: return
 elif not (held or guarding()) or not can_work(s,id): return
 claimed=selected
 progress[index]=1. if driving else minf(1.,progress[index]+dt/TIMES[site][index])
 if progress[index]>=1.:
  ctx.sound.location_sound("metal",row.targets[index],.88,-4.,54.)
  if grouped():
   if progress.count(1.)==row.targets.size(): phase=2
  else:
   phase+=1
   if row.cargo!=null: carrier=id if phase==1 else 0
  if phase==2: reward()
 refresh()

func supply_team():
 for hunter in ctx.horde.players():
  if hunter.hp<=0: continue
  ctx.horde.issue_ammo(hunter)
  hunter.grenades=maxi(hunter.grenades,3)
  hunter.mines=maxi(hunter.mines,2)
 for gun in ctx.mounts.values():
  gun.heat=0.
  gun.locked=false
  gun.belt=ctx.BELT
  ctx.models.position_links(gun.box,gun.belt)

func reward():
 secured|=1<<claimed
 var run=ctx.farm_run
 run.banner=JOBS[site][0]+"   /   "+["FAST REFILLS","","8 TIRE GUARDS","FAST REPAIRS","RESUPPLIED","+50 HP","RESUPPLIED"][site]
 run.banner_left=4.
 match site:
  1: run.award("FLOUR SOLD",600)
  2: run.guards+=8
  4,6: supply_team()
  5:
   for hunter in ctx.horde.players():
    if hunter.hp>0: hunter.hp=mini(100,hunter.hp+50)

func refresh():
 for i in rows.size():
  var row=rows[i]
  for j in row.props.size():
   var t=1. if earned(i) else progress[j] if i==claimed else 0.
   art.pose(row.props[j],t,not earned(i) and (claimed<0 or i==claimed) and (grouped(i) or j==phase))
  if row.cargo!=null:
   row.cargo.visible=not earned(i)
   if i!=claimed or not carrier: row.cargo.transform=Transform3D(Basis.IDENTITY,row.targets[0]+Vector3.UP*1.18)

func carry_view():
 if rows.is_empty(): return
 marker.visible=needed()
 if marker.visible:
  var point=target()
  if site==4: point+=Vector3.BACK*.85
  marker.position=point+Vector3.UP*(2.38+.12*sin(Time.get_ticks_msec()*.005))
  marker.rotation.y=ctx.cam.rotation.y
 if not carrier or site>=rows.size(): return
 var part=rows[site].cargo
 if carrier==ctx.party.local_id:
  part.visible=not ctx.seat and not ctx.gps and not ctx.gun_side
  part.global_transform=ctx.cam.global_transform*Transform3D(Basis(Vector3.UP,.6).scaled(Vector3.ONE*.55),Vector3(-.42,-.49,-.83))
 else:
  var pos=ctx.party.guests[carrier].origin if ctx.party.hosting and ctx.party.guests.has(carrier) else ctx.party.avatars[carrier].position if ctx.party.avatars.has(carrier) else target()
  part.position=pos+Vector3(.52,1.08,0)

func snapshot():
 return [completed,phase,progress.duplicate(),carrier,secured,claimed]

func receive(state):
 if secured==state[4] and claimed==state[5] and completed==state[0] and phase==state[1] and progress==state[2] and carrier==state[3]: return
 completed=state[0]
 secured=state[4]
 claimed=state[5]
 phase=state[1]
 progress=state[2].duplicate()
 carrier=state[3]
 refresh()

func hud():
 if not needed(): return
 var run=ctx.farm_run
 var text=JOBS[site][phase+1].to_upper()
 if site==2:
  if ctx.seat: text="DRIVE OVER HAY BALES"
  elif can_work(ctx,ctx.party.local_id): text="COLLECT HAY BALE"
 if grouped(): text+="   %d/%d"%[progress.count(1.),rows[site].targets.size()]
 if carrier and carrier!=ctx.party.local_id: text="TEAMMATE CARRYING "+("FUEL" if site==0 else "TOOLS")
 elif can_work(ctx,ctx.party.local_id) and not guarding(): text="HOLD E   /   "+text
 elif guarding(): text+="   /   STAY WITHIN 5m"
 run.strip(397,63,486,32,ctx.GOLD)
 run.label(404,85,text,15,ctx.WHITE,470,1)
 var work=progress[nearest(ctx)]
 if work>0.: ctx.rect(400,91,480*work,4,ctx.GOLD)
 ctx.horde.label_at(target(),JOBS[site][0])
