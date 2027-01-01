extends "res://systems/system.gd"

# One contested pickup at a time. Only the host rolls, collects and awards it.
const NAMES=["Belt rush","Payday","Field kit","Hot lead"]
const COLORS=["ffb54c","ffe064","68ffc0","ff7855"]
const COST=[1000,2000]
var upgrades={}
var remaining=5
var kind=-1
var point=Vector3.ZERO
var life=0.
var payday=0.
var hot=0.
var marker
var label

func reset():
 upgrades={}
 remaining=randi_range(4,6)
 kind=-1
 life=0.
 payday=0.
 hot=0.
 if is_instance_valid(marker): marker.queue_free()
 marker=null

func rank(id,gun):
 return upgrades.get(id,{}).get(gun,0)

func tune(id,gun):
 var tier=rank(id,gun)
 if tier>=COST.size() or ctx.farm_run.balance()<COST[tier]: return
 ctx.spent_points+=COST[tier]
 if not upgrades.has(id): upgrades[id]={}
 upgrades[id][gun]=tier+1

func drop(at):
 if life>0.: return
 remaining-=1
 if remaining>0: return
 remaining=randi_range(7,11)
 kind=(kind+randi_range(1,3))%4 if kind>=0 else randi_range(0,3)
 point=ctx.farm.anchor(at.x,at.z)
 life=17.
 display()

func display():
 if life<=0.:
  if is_instance_valid(marker): marker.hide()
  return
 if not is_instance_valid(marker) or marker.get_meta("kind")!=kind:
  if is_instance_valid(marker): marker.queue_free()
  marker=ctx.group(ctx.world,point)
  marker.set_meta("kind",kind)
  var mat=StandardMaterial3D.new()
  mat.albedo_color=Color(COLORS[kind])
  mat.emission_enabled=true
  mat.emission=mat.albedo_color
  mat.emission_energy_multiplier=2.
  for i in 8:
   var a=Vector3.RIGHT.rotated(Vector3.UP,TAU*i/8.)
   var b=a.rotated(Vector3.UP,PI/4.)
   ctx.rod(marker,a*.74+Vector3.UP*.16,b*.74+Vector3.UP*.16,.07,"ffcf66").material_override=mat
  ctx.shape(marker,Vector3.UP*1.14,Vector3(.86,.64,.56),"263536")
  for side in [-1,1]:
   ctx.shape(marker,Vector3(.26*side,1.14,0),Vector3(.09,.68,.6),"ffcf66").material_override=mat
  ctx.rod(marker,Vector3.UP*1.5,Vector3.UP*3.2,.065,"ffcf66").material_override=mat
  label=Label3D.new()
  label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
  label.position.y=3.6
  label.modulate=mat.albedo_color
  label.font_size=46
  label.outline_size=10
  label.pixel_size=.009
  marker.add_child(label)
 marker.show()
 marker.position=point
 marker.rotation.y=ctx.elapsed*2.
 label.text=NAMES[kind].to_upper()+"   %ds"%ceili(life)

func tick(dt):
 payday=maxf(0.,payday-dt)
 hot=maxf(0.,hot-dt)
 if life<=0.: return
 life=maxf(0.,life-dt)
 if life>0.:
  for hunter in ctx.horde.players():
   if hunter.hp<=0: continue
   var range_m=3.8 if ctx.herd.riding(hunter) else 2.15
   if ctx.horde.location(hunter).distance_squared_to(point)>range_m*range_m: continue
   life=0.
   match kind:
    0: ctx.crossings.supply_team()
    1: payday=24.
    2:
     for ally in ctx.horde.players():
      if ally.hp>0: ally.hp=mini(100,ally.hp+45)
     ctx.farm_run.guards+=3
    3: hot=16.
   ctx.farm_run.banner=["Team ammo + turret belts","Double points   /   24s","Team +45 HP and 3 tire guards","Double shot damage   /   16s"][kind]
   ctx.farm_run.banner_left=3.
   break
 display()

func snapshot():
 return [upgrades,kind,point,life,payday,hot]

func receive(s):
 upgrades=s[0]
 kind=s[1]
 point=s[2]
 life=s[3]
 payday=s[4]
 hot=s[5]
 display()

func hud():
 var run=ctx.farm_run
 var y=148
 for buff in [[hot,"2x DAMAGE"],[payday,"2x POINTS"]]:
  if buff[0]<=0.: continue
  run.strip(24,y,213,30,ctx.MINT)
  run.label(39,y+21,"%s    %ds"%[buff[1],ceili(buff[0])],15,ctx.MINT)
  y+=34
 if life>0.:
  var tint=Color(COLORS[kind])
  run.strip(24,y,288,32,tint)
  run.label(39,y+22,"%s    %dm    %ds"%[NAMES[kind].to_upper(),roundi(point.distance_to(ctx.origin)),ceili(life)],15,tint)
