extends "res://systems/system.gd"

# Host owns the run. Each player spends their own share of the team's points.
const PERKS=[
 ["Second wind",450,"Heal 5 HP per kill"],
 ["Demolition",550,"Refills give 3 grenades and 2 mines"],
 ["Deadeye",650,"+50% headshot damage"],
 ["Trail legs",475,"Sprint 20% faster"],
 ["Cold steel",650,"Half minigun heat"],
 ["Thick hide",600,"Half bite damage"],
 ["Heavy hitter",850,"+30% gun damage"]]
const TITLES=["","Open season","Dust runners","The choir","Battering rams","Gold rush","Night riders","Last stand","Get out"]
const HINTS=["E at gun racks buys perks","Chain 5 kills for a team damage boost","Orange runners sprint around your flanks","Drop the gold howlers before they rally the pack","Blue bruisers shove hunters and hammer tires","Fight near the marked rack for double pay","Fast packs and a Titan in the dark","Mixed packs and two Titans","Keep the pickup clear until the timer ends"]
const PLAIN=0
const RUNNER=1
const HOWLER=2
const BRUISER=3
var loot
var salvage=-1
var cases=[]
var collected=0
var guards=0
var upcoming=1
var job=-1
var job_time=0.
var relay
var bonus=0
var banner=""
var banner_left=0.
var order=[]
var perks={}
var event=0
var bounty=0
var streak=0
var window=0.
var frenzy=0.
var lure=0.
var cooldown=0.
var beep=0.
var rally=0.
var warning=0.

func reset():
 if loot==null: loot=preload("res://systems/farm_loot.gd").new(ctx)
 loot.reset()
 clear_cases()
 guards=0
 upcoming=1
 job=-1
 relay=null
 job_time=0.
 bonus=0
 banner=""
 banner_left=0.
 perks={}
 order=[0,1,2,3,4,5,6,7,8]
 for pair in [2,4]:
  if randf()<.5:
   order[pair]=pair+1
   order[pair+1]=pair
 bounty=order.find(5)-1
 event=0
 streak=0
 window=0.
 frenzy=0.
 cooldown=0.
 beep=0.
 lure=0.
 warning=0.
 rally=0.

func balance():
 return ctx.earned+bonus-ctx.spent_points

func breather(wave):
 if wave<7: upcoming=order[wave+1]
 else:
  var pool=[2,3,4,5,6,7]
  pool.erase(event)
  upcoming=pool.pick_random()
 if upcoming==5: bounty=randi_range(0,6)
 if wave%2==1:
  var first=randi_range(0,6)
  set_job(first,(first+randi_range(1,6))%7)

func clear_cases():
 for box in cases:
  if is_instance_valid(box): box.queue_free()
 cases.clear()
 salvage=-1
 collected=0

func spawn_cases():
 var p=ctx.stations.racks[salvage]
 var glow=StandardMaterial3D.new()
 glow.emission_enabled=true
 glow.emission=HONEY
 glow.albedo_color=HONEY
 for i in 3:
  var spot=p
  for k in 60:
   var q=p+Vector3.RIGHT.rotated(Vector3.UP,TAU*(i/3.+(k%12-6)/42.))*(6.+floori(k/12.)*2.)
   if not ctx.farm.obstruct(q,1.25):
    spot=ctx.farm.anchor(q.x,q.z)
    break
  var box=ctx.group(ctx.world,spot)
  cases.append(box)
  ctx.shape(box,Vector3.UP*.36,Vector3(1.18,.72,.8),"ed972d")
  for x in [-.38,.38]:
   ctx.shape(box,Vector3(x,.37,0),Vector3(.12,.75,.83),"303937")
  for side in [-1,1]:
   ctx.rod(box,Vector3(0,1.45,0),Vector3(.34*side,1.8,0),.075,"ffbc32").material_override=glow

func finish_job(text):
 award(text,350)
 set_job(-1)

func target():
 var p=ctx.stations.racks[job]
 if salvage>=0 and ctx.origin.distance_squared_to(ctx.stations.racks[salvage])<ctx.origin.distance_squared_to(p):
  return ctx.stations.racks[salvage]
 return p

func set_job(i,other=-1):
 if job==i and salvage==other: return
 clear_cases()
 salvage=other
 if salvage>=0: spawn_cases()
 if is_instance_valid(relay): relay.queue_free()
 job=i
 job_time=0.
 if i<0: return
 var p=ctx.stations.racks[i]
 relay=ctx.group(ctx.world,p)
 var lamp=StandardMaterial3D.new()
 lamp.albedo_color=Color("45e5ca")
 lamp.emission_enabled=true
 lamp.emission=lamp.albedo_color
 lamp.emission_energy_multiplier=1.5
 ctx.rod(relay,Vector3.UP*2.,Vector3.UP*6.,.085,"304655")
 for y in [4.,4.8,5.6]:
  ctx.shape(relay,Vector3.UP*y,Vector3((6.6-y)*.68,.12,.12),"ffcf66").material_override=lamp
 for j in 24:
  var spot=p+Vector3.RIGHT.rotated(Vector3.UP,TAU*j/24.)*9.
  spot.y=ctx.farm.surface(spot)
  ctx.rod(relay,spot-p,spot-p+Vector3.UP*.5,.085,"ffcf66").material_override=lamp

func award(text,amount):
 bonus+=amount
 banner=text+"   +%d PT"%amount
 banner_left=3.

func relay_tick(dt):
 banner_left=maxf(0.,banner_left-dt)
 if job<0: return
 var team=ctx.horde.players()
 for hunter in team:
  if hunter.hp<=0 or ctx.herd.riding(hunter): continue
  for i in cases.size():
   if collected&(1<<i) or hunter.origin.distance_to(cases[i].position)>2.1: continue
   collected|=1<<i
   cases[i].hide()
   if collected==7:
    guards+=6
    finish_job("TIRE ARMOR   /   +6 GUARDS")
    return
 var staffed=false
 for hunter in team:
  if hunter.hp>0 and not ctx.herd.riding(hunter) and hunter.origin.distance_to(ctx.stations.racks[job])<9.:
   staffed=true
   break
 if not staffed: return
 job_time+=dt
 if job_time<5.: return
 for hunter in team:
  if hunter.hp>0:
   hunter.hp=mini(100,hunter.hp+30)
   hunter.cartridges=[ctx.horde.CARRY[hunter.run_guns[0]],ctx.horde.CARRY[hunter.run_guns[1]]]
 for gun in ctx.mounts.values():
  gun.heat=0.
  gun.locked=false
  gun.belt=ctx.BELT
  ctx.models.position_links(gun.box,gun.belt)
 finish_job("RELAY ONLINE   /   TEAM RESUPPLIED")

func owns(index,id=-1):
 if ctx.level_id!=ctx.farm.LEVEL: return false
 return index in perks.get(ctx.party.sim_id if id<0 else id,[])

func action():
 if ctx.level_id!=ctx.farm.LEVEL or ctx.hp<=0: return false
 if ctx.seat==1:
  if ctx.wrecked or ctx.overturned or beep>0.: return true
  beep=1.05
  if cooldown<=0.:
   lure=5.
   cooldown=18.
  sound_horn(ctx.truck.position)
  ctx.party.relay("farm_horn",[ctx.truck.position])
  return true
 var i=ctx.stations.nearby(ctx,ctx.stations.racks)
 if i<0: return ctx.stations.box.use(false)
 var id=ctx.party.sim_id
 var build=perks.get(id,[])
 if i in build or build.size()>=3 or ctx.gps or ctx.charge_kind!="": return true
 var price=PERKS[i][1]
 if balance()<price: return true
 ctx.spent_points+=price
 build.append(i)
 perks[id]=build
 return true

func sound_horn(p):
 ctx.sound.location_sound("horn",p,1.,-3.,130.,16.)

func snapshot():
 return [event,bounty,perks,streak,window,frenzy,lure,cooldown,rally,warning,job,job_time,bonus,banner,banner_left,salvage,collected,guards,upcoming,ctx.farm.broken,loot.snapshot(),ctx.stations.box.snapshot()]

func receive(s):
 event=s[0]
 bounty=s[1]
 perks=s[2]
 streak=s[3]
 window=s[4]
 frenzy=s[5]
 lure=s[6]
 cooldown=s[7]
 rally=s[8]
 warning=s[9]
 set_job(s[10],s[15])
 collected=s[16]
 guards=s[17]
 upcoming=s[18]
 for i in 2:
  if s[19]&(1<<i) and not (ctx.farm.broken&(1<<i)):
   ctx.farm.hit_loft(Vector3(0,3,-ctx.farm.CREST+i*8.-4.),1.,signf(ctx.truck.basis.x.z*ctx.cruising))
 for i in cases.size(): cases[i].visible=not (collected&(1<<i))
 job_time=s[11]
 bonus=s[12]
 banner=s[13]
 banner_left=s[14]
 loot.receive(s[20])
 ctx.stations.box.receive(s[21])

func role(index):
 match event:
  2: return RUNNER if index%3==0 else PLAIN
  3: return HOWLER if index==0 else PLAIN
  4: return BRUISER if index==0 else PLAIN
  5: return RUNNER if index==1 else PLAIN
  6: return RUNNER if index%2==0 else HOWLER if index==1 else PLAIN
  7,8: return [BRUISER,RUNNER,HOWLER,PLAIN][index%4]
 return PLAIN

func dress(h,kind):
 h.special=kind
 if kind==PLAIN: return
 h.life=[210,125,165,320][kind]
 var crest=ctx.group(h.n)
 h.badge=crest
 var mat=StandardMaterial3D.new()
 mat.albedo_color=Color(["ffffff","ff6429","ffd04c","48b8ff"][kind])
 mat.emission_enabled=true
 mat.emission=mat.albedo_color
 mat.emission_energy_multiplier=.45
 for side in [-1,1]:
  for j in (3 if kind==RUNNER else 2):
   var mark=ctx.rod(crest,Vector3(.38*side,.7,-.35+.19*j),Vector3(.23*side,1.08,-.53+.19*j),.09 if kind==RUNNER else .145,"493732")
   mark.material_override=mat
  if kind==BRUISER:
   ctx.shape(crest,Vector3(.29*side,.87,-.48),Vector3(.32,.33,.37),"354d68",1)
  if kind==HOWLER:
   ctx.rod(crest,Vector3(.12*side,1.,-.25),Vector3(.25*side,1.46,-.42),.13,"ffcf66",3).material_override=mat

func tick(dt):
 ctx.stations.box.tick(dt)
 loot.tick(dt)
 relay_tick(dt)
 window=maxf(0.,window-dt)
 if window<=0.: streak=0
 frenzy=maxf(0.,frenzy-dt)
 lure=maxf(0.,lure-dt)
 cooldown=maxf(0.,cooldown-dt)
 beep=maxf(0.,beep-dt)
 rally=maxf(0.,rally-dt)
 warning=0.
 if ctx.wrecked or not ctx.herd.occupied_truck(): lure=0.
 for h in ctx.hogs:
  if h.get("special",0)!=HOWLER or h.has("drag_time") or h.has("flight_velocity"): continue
  # Do not spend the warning while the pack is still beyond the next field.
  if not h.has("call_in"):
   var close=false
   for player in ctx.horde.players():
    if player.hp>0 and ctx.horde.location(player).distance_squared_to(h.n.position)<32.*32.:
     close=true
     break
   if not close: continue
   h.call_in=4.
  h.call_in-=dt
  if h.call_in<=0.:
   h.call_in=10.
   rally=4.
   ctx.sound.animal_call(h.n.position,.72,1.)
   ctx.party.relay("farm_howl",[h.n.position])
  elif h.call_in<2.5:
   warning=h.call_in if warning<=0. else minf(warning,h.call_in)

func score(h,shooter,base):
 if h.has("badge"): h.badge.hide()
 var bonus=0
 if event==5 and h.n.position.distance_to(ctx.stations.racks[bounty])<42.: bonus=base
 if ctx.party.active and not ctx.party.hosting: return base+bonus
 if loot.payday>0.: self.bonus+=base+bonus
 loot.drop(h.n.position)
 if owns(0,shooter):
  var hunter=ctx if shooter==ctx.party.sim_id else ctx.party.guests.get(shooter)
  if hunter!=null and hunter.hp>0: hunter.hp=mini(100,hunter.hp+5)
 if frenzy<=0.:
  streak+=1
  window=4.
  if streak>=5:
   streak=0
   window=0.
   frenzy=7.
 return base+bonus

func rack_prompt(i):
 var build=perks.get(ctx.party.local_id,[])
 var perk=PERKS[i]
 var action="E   %d PT"%perk[1]
 if i in build: action="EQUIPPED"
 elif build.size()>=3: action="SLOTS FULL"
 elif balance()<perk[1]: action="NEED %d MORE PT"%(perk[1]-balance())
 var tint=ctx.MINT if i in build else ctx.GOLD
 ctx.rect(344,534,592,52,ctx.INK)
 ctx.center(554,"%s    /    %s    •    %d OF 3"%[perk[0].to_upper(),action,build.size()],15,tint)
 ctx.center(576,perk[2],15,ctx.WHITE)

const PANEL=Color("14231fee")
const PAPER=Color("fff1d7")
const HONEY=Color("ffbd6f")
const MOSS=Color("9be3bf")

func label(x,y,text,size=16,tint=PAPER,width=-1,align=0,heavy=false):
 ctx.field_menu.label(x,y,text,size,tint,width,align,heavy)

func strip(x,y,w,h,tint):
 ctx.rect(x,y,w,h,PANEL)
 ctx.rect(x,y,3,h,tint)

func drive_prompt():
 var driver=ctx.seat==1
 var controls="SPACE   Drift      L   Lights" if driver else ("Driver seated" if ctx.party.occupied("cab",1) else "E   Take wheel")
 strip(420,653,440,42,MOSS)
 label(430,680,controls+"      V   View      F   Exit",16,PAPER,420,1)

func vehicle_status(health):
 var y=625 if ctx.seat==1 or ctx.chase else 543
 strip(986,y,270,71,HONEY)
 var speed=Vector2(ctx.cruising,ctx.slide_speed).length()
 label(1002,y+31,"%02d"%roundi(speed*3.6),26,PAPER,-1,0,true)
 label(1044,y+30,"KM/H",13,MOSS)
 label(1094,y+30,"DRIFT" if absf(ctx.slide_speed)>3. else "BODY",14,HONEY)
 label(1172,y+30,"%d%%"%ceili(health*100),16,PAPER,66,2)
 ctx.rect(1002,y+46,235,7,Color("40504a"))
 ctx.rect(1002,y+46,235*health,7,MOSS if health>.3 else ctx.RED)

func vitals():
 strip(24,632,215,64,MOSS)
 ctx.rect(41,651,17,5,MOSS)
 ctx.rect(47,645,5,17,MOSS)
 label(68,663,str(maxi(0,ctx.hp)),24,PAPER,-1,0,true)
 label(118,660,"%d PT"%balance(),17,HONEY,105,2)
 ctx.rect(42,676,181,6,Color("40504a"))
 ctx.rect(42,676,181*clampf(ctx.hp/100.,0.,1.),6,MOSS if ctx.hp>30 else ctx.RED)
 if ctx.seat==1 or (ctx.seat and ctx.chase) or ctx.gun_side or ctx.feeding or ctx.gps or ctx.carried>=0 or ctx.repairs.working(): return
 strip(990,625,266,71,HONEY)
 var gun=ctx.slot<2
 var title=ctx.guns[ctx.run_guns[ctx.slot]][0] if gun else ("Knife" if ctx.slot==2 else "RPG")
 label(1006,654,title.to_upper(),18,PAPER,154)
 var reserve=ctx.cartridges[ctx.slot]-ctx.ammo if gun else 0
 var amount="%d / %d"%[ctx.ammo,reserve] if gun else ("—" if ctx.slot==2 else str(ctx.rockets))
 label(1148,655,amount,22,HONEY,92,2,true)
 label(1006,682,"G   FRAG  %d       B   MINE  %d"%[ctx.grenades,ctx.mines],14,MOSS)
 for j in 4: ctx.rect(1191+j*13,674,9,5,HONEY if ctx.slot==j else Color("63756a"))
 var prompt=""
 if ctx.reload_time>0 or (ctx.slot==3 and ctx.rpg_loading and ctx.cd>0.): prompt="RELOADING"
 elif gun and ctx.ammo==0: prompt="FIND AN AMMO CRATE" if reserve<=0 else "R   RELOAD"
 if prompt!="" and ctx.stations.nearby(ctx,ctx.stations.racks)<0: ctx.center(459,prompt,16,HONEY)

func hud():
 var build=perks.get(ctx.party.local_id,[])
 var h=ctx.horde
 var w=h.wave
 var rest=h.delay>0.
 var title=TITLES[event].to_upper() if event else "HARVEST FLATS"
 if rest and w>0: title="NEXT  /  "+TITLES[upcoming].to_upper()
 if h.countdown>=0.: title="HELICOPTER"
 strip(24,22,288,81,HONEY)
 label(41,46,"WAVE  %02d"%w if w else "HARVEST FLATS",14,MOSS)
 var status="%d LEFT"%(ctx.hogs.size()+h.pending)
 if rest: status="NEXT  %ds"%ceili(h.delay)
 elif h.countdown>=0.: status= "%d / %d IN   %ds"%[h.inside,h.total,ceili(h.countdown)]
 label(157,46,status,14,HONEY,139,2)
 label(40,79,title,21 if rest else 27,PAPER,258,0,true)
 for i in 7: ctx.rect(41+i*37,90,34,4,HONEY if ctx.crossings.earned(i) else Color("4b5d53"))
 if not ctx.gps:
  vitals()
  loot.hud()
 if ctx.gps:
  strip(958,155,298,426,HONEY)
  label(970,185,"FARM JOBS     /     TEAM REWARDS",16,HONEY)
  var rewards=["2s ammo refills","+600 PT each","Block 8 tire bites","5s truck repairs","Full team resupply","+50 HP and healing at breaks","Resupply now + at pickup"]
  for i in rewards.size():
   var state="DONE" if ctx.crossings.earned(i) else "ACTIVE" if ctx.crossings.claimed==i else "OPEN"
   var tint=MOSS if state=="DONE" else HONEY if state=="ACTIVE" else PAPER
   label(970,215+i*49,"%02d   %s    /    %s"%[i+1,ctx.stations.SITES[i][0].to_upper(),state],14,tint)
   label(970,234+i*49,rewards[i],14,tint)
  label(970,564,"7 jobs unlock optional pickup",13,HONEY)
  strip(24,155,340,426,MOSS)
  label(41,185,"FIELD SHOPS     /     %d OF 3 PERKS"%build.size(),16,MOSS)
  for i in PERKS.size():
   var site=ctx.stations.SITES[i]
   var y=215+i*49
   label(41,y,"%02d   %s"%[i+1,site[0].to_upper()],14,HONEY)
   label(169,y,"%s   %d PT"%[site[6],site[5]],14,PAPER)
   label(41,y+19,"%s   /   %s"%[PERKS[i][0],"EQUIPPED" if i in build else "%d PT"%PERKS[i][1]],14,MOSS if i in build else PAPER)
  label(41,564,"F Buy / Tune    E Perk    Hold F Refill",13,HONEY)
  return
 var message=HINTS[event] if not rest or event==0 else HINTS[upcoming] if upcoming!=8 else "Helicopter inbound   /   Get ready to move"
 if rest and upcoming==5: message="Next double pay zone   /   "+ctx.stations.SITES[bounty][0]
 if rest and upcoming==6: message="Nightfall   /   Check lights before the Titan arrives"
 if event==5 and not rest: message="Double pay within 42 m of "+ctx.stations.SITES[bounty][0]
 if h.countdown<0. and ctx.seat==1:
  var pos=ctx.truck.position
  var gap=absf(pos.z)-ctx.farm.CREST
  var approach=ctx.truck.basis.x.z*ctx.cruising*signf(pos.z)*signf(gap)
  if absf(pos.x)<9. and absf(gap)>8. and absf(gap)<40. and approach>0.:
   message="CANAL   /   Accelerate or take the east bridge" if approach<ctx.farm.APPROACH_HINT else "CANAL   /   Hold your line   •   Titans can follow"
 if warning>0.: message="HOWLER   /   Stop the gold crest   %.1fs"%warning
 if rally>0.: message="PACK RALLY   /   Faster hogs for %ds"%ceili(rally)
 if job>=0 and h.countdown<0.:
  var distance=ctx.origin.distance_to(ctx.stations.racks[job])
  strip(954,83,302,30,HONEY)
  label(970,104,"PICK ONE   /   TEAM +350 PT" if salvage>=0 else "TEAM +350 PT",15,HONEY)
  strip(954,115,302,64,MOSS)
  label(970,139,"RELAY   /   "+ctx.stations.SITES[job][0].to_upper(),16,MOSS)
  label(1164,139,"%dm"%int(distance),15,PAPER,76,2)
  label(970,162,"Hold on foot 5s   /   +30 HP & ammo",14)
  ctx.rect(958,175,298*minf(job_time/5.,1.),4,MOSS)
  if salvage>=0:
   strip(954,185,302,64,HONEY)
   label(970,209,"SALVAGE   /   "+ctx.stations.SITES[salvage][0].to_upper(),16,HONEY)
   label(1164,209,"%dm"%int(ctx.origin.distance_to(ctx.stations.racks[salvage])),15,PAPER,76,2)
   label(970,232,"Walk to 3 cases   /   Block 6 tire bites",14)
   for i in 3: ctx.rect(958+i*100,245,97,4,HONEY if collected&(1<<i) else Color("49544a"))
 if guards>0 and ctx.seat!=0:
  strip(986,549,270,29,HONEY)
  label(998,570,"TIRE ARMOR    × %d"%guards,16,HONEY)
 if banner_left>0. and warning<=0. and rally<=0.: message=banner
 if ctx.crossings.active() and warning<=0. and rally<=0. and banner_left<=0.:
  if ctx.crossings.claimed>=0 or rest or ctx.crossings.can_work(ctx,ctx.party.local_id):
   message="M   Jobs   /   "+ctx.crossings.JOBS[ctx.crossings.site][3]
 if h.unlocked() and (rest or h.at_pickup(ctx) or w==0): message="Pickup available   /   Call at north LZ or keep fighting"
 if h.countdown>=0.: message="Stay in the circle when the helicopter arrives"
 if not ctx.gun_side and not ctx.feeding and not ctx.gps:
  strip(397,23,486,34,MOSS)
  label(403,46,message,15,ctx.RED if h.countdown<0. and (warning>0. or rally>0.) else PAPER,474,1)
 if frenzy>0. or streak>0:
  strip(24,107,288,36,MOSS)
  label(40,131,"OVERDRIVE   +50%% DMG   %ds"%ceili(frenzy) if frenzy>0. else "TEAM CHAIN     %d / 5"%streak,16,MOSS)
  ctx.rect(27,139,285*(frenzy/7. if frenzy>0. else window/4.),4,MOSS)
 if ctx.seat==1 or lure>0.:
  var horn_status="E   HONK TO DRAW PACKS" if cooldown<=0. else "E   HORN   /   LURE IN %ds"%ceili(cooldown)
  if lure>0.: horn_status="PACKS ON TRUCK   /   %ds"%ceili(lure)
  var y=502 if ctx.seat==-1 and not ctx.chase else 581
  strip(986,y,270,30,HONEY)
  label(995,y+21,horn_status,15,HONEY,254,1)
