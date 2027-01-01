extends "res://systems/system.gd"

# Landmark, crate X/Z, rack offset, gun, price, GPS label.
const SITES=[
 ["Ranch",-115,219,5,1,450,".44"],
 ["Mill",179,158,-5,7,850,"PUMP"],
 ["Hay yard",229,-72,5,2,1100,"AK-47"],
 ["Barn",-23,0,5,4,1450,"M14"],
 ["Silos",-181,-12,5,3,1900,"SCAR-H"],
 ["Orchard",-142,-180,5,5,2200,"RIFLE"],
 ["Tower",148,-220,5,8,2900,"LMG"]]
const COOLDOWN=65.
var crates=[]
var racks=[]
var box

func build():
 crates.clear()
 racks.clear()
 box=preload("res://systems/farm_box.gd").new(ctx)
 box.build()
 var saved=ctx.party.capture()
 for site in SITES:
  var p=ctx.farm.anchor(site[1],site[2])
  crates.append(p)
  ctx.horde.ammo_box(p)
  ctx.farm.block(p+Vector3.UP*.59,Vector3(2.2,1.35,1.2))
  var q=ctx.farm.anchor(site[1]+site[3],site[2])
  racks.append(q)
  var rack=ctx.group(ctx.world,q)
  ctx.shape(rack,Vector3.UP*1.45,Vector3(2.3,1.26,.18),"574438")
  ctx.farm.block(q+Vector3.UP,Vector3(2.3,2.2,.28))
  for side in [-1,1]:
   ctx.shape(rack,Vector3(1.1*side,.9,0),Vector3(.15,2.65,.24),"382d29")
  ctx.shape(rack,Vector3.UP*2.12,Vector3(2.53,.11,.68),"ffcf66")
  ctx.selected=site[4]
  ctx.models.make_gun(rack,false)
  ctx.weapon.position=Vector3(.18,1.72,.26)
  ctx.weapon.rotation.y=PI*.5
  ctx.weapon.scale=Vector3.ONE*(2.35 if site[4]==1 else 1.18)
  box.cache(site[4],ctx.weapon)
  var lamp=OmniLight3D.new()
  lamp.position=Vector3(0,1.98,.95)
  lamp.light_color=Color("ffd594")
  lamp.light_energy=.75
  lamp.omni_range=3.8
  lamp.light_volumetric_fog_energy=0.
  lamp.distance_fade_enabled=true
  lamp.distance_fade_begin=40.
  lamp.distance_fade_length=12.
  rack.add_child(lamp)
  var signpost=Label3D.new()
  signpost.text="%s   /   %d PT"%[site[6],site[5]]
  signpost.position=Vector3(0,.994,.14)
  signpost.pixel_size=.0052
  rack.add_child(signpost)
  ctx.shape(rack,Vector3(0,2.48,0),Vector3(2.52,.56,.17),"314439")
  var title=Label3D.new()
  title.position=Vector3(0,2.48,.095)
  title.pixel_size=.007
  title.text="%02d   %s"%[racks.size(),site[0].to_upper()]
  title.modulate=Color("ffcf75")
  rack.add_child(title)
 ctx.party.restore(saved)

func nearby(s,points):
 if ctx.level_id!=ctx.farm.LEVEL or s.seat or s.in_bed or s.climb or s.carried>=0 or s.hp<=0: return -1
 var nearest=-1
 var best=2.7
 for i in points.size():
  var distance=s.origin.distance_to(points[i])
  if distance<best:
   best=distance
   nearest=i
 return nearest

func available(i):
 return maxi(0,ceili(ctx.refills.get(i,0.)-ctx.elapsed))

func use():
 if ctx.level_id==ctx.farm.LEVEL and box.use(true): return true
 var i=nearby(ctx,racks)
 if i<0: return nearby(ctx,crates)>=0
 var site=SITES[i]
 if ctx.slot>=2 or ctx.reload_time>0. or ctx.charge_kind!="" or ctx.gps or ctx.switch_time>0.: return true
 var gun=site[4]
 if gun in ctx.run_guns:
  if gun==ctx.run_guns[ctx.slot]: ctx.farm_run.loot.tune(ctx.party.sim_id,gun)
  return true
 if ctx.farm_run.balance()<site[5]: return true
 equip(gun,site[5])
 return true

func equip(gun,price):
 ctx.spent_points+=price
 ctx.run_guns[ctx.slot]=gun
 ctx.cartridges[ctx.slot]=ctx.horde.CARRY[gun]
 ctx.magnum_empty[ctx.slot]=0
 ctx.selected=gun
 ctx.ammo=ctx.profile.cap()
 ctx.cd=0.
 ctx.handling.change_slot(ctx.slot,true)
 return true

func chart(mid,scale):
 ctx.txt(mid.x-186,mid.y+182,"●  AMMO + GUN      /      GREY = REFILL COOLDOWN",13,ctx.GOLD)
 for i in SITES.size():
  var pos=mid+Vector2(crates[i].x,crates[i].z)*scale
  var tint=ctx.GOLD if available(i)==0 else Color("b9aca2")
  ctx.ui.draw_circle(pos,5,tint)
  var active=ctx.crossings.claimed==i or (ctx.crossings.claimed<0 and not ctx.crossings.earned(i))
  if active: tint=ctx.MINT
  var x=pos.x+9 if pos.x<mid.x+100 else pos.x-86
  ctx.rect(x-2,pos.y-15,81,29,ctx.INK)
  ctx.txt(x,pos.y-3,"%02d %s"%[i+1,SITES[i][0].to_upper()],10,tint)
  ctx.txt(x,pos.y+10,"%s  %d"%[SITES[i][6],SITES[i][5]],10,ctx.WHITE)

func hud():
 box.hud()
 var i=nearby(ctx,racks)
 if i<0: return
 ctx.farm_run.rack_prompt(i)
 var site=SITES[i]
 var prompt="E   BUY   %s   /   %d PT"%[ctx.guns[site[4]][0],site[5]]
 if site[4] in ctx.run_guns:
  var loot=ctx.farm_run.loot
  var rank=loot.rank(ctx.party.local_id,site[4])
  prompt="SWITCH TO "+site[6]+" TO TUNE"
  if rank>=loot.COST.size(): prompt=site[6]+"   /   MAX TUNE   +70% DAMAGE"
  elif ctx.slot<2 and ctx.run_guns[ctx.slot]==site[4]:
   prompt="E   TUNE %d   /   +35%% DAMAGE   /   %d PT"%[rank+1,loot.COST[rank]]
 elif ctx.slot>=2: prompt="SELECT SLOT 1 OR 2"
 elif ctx.farm_run.balance()<site[5]: prompt="%s   /   NEED %d MORE PT"%[site[6],site[5]-ctx.farm_run.balance()]
 else: prompt+="   /   REPLACE SLOT %d"%(ctx.slot+1)
 ctx.rect(360,492,560,38,ctx.INK)
 ctx.center(518,prompt,16,ctx.GOLD)
