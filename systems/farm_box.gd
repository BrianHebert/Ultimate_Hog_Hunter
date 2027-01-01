extends "res://systems/system.gd"

# One shared chest. The host owns the purchase, timer and final swap.
const PRICE=650
const SPIN=3.2
const OFFER=15.
const POOL=[1,2,2,3,4,4,5,7,7,8]
const SHOW=[2,7,1,5,8,3,4]
const PADS=[Vector2(-110,208),Vector2(174,166),Vector2(245,-72),Vector2(-11,0),Vector2(-176,-4),Vector2(-127,-170),Vector2(153,-228)]
const SIZE=Vector3(2.7,1.1,1.2)
const FLIGHT=3.5
const FALL=2.1
var rolls_left=randi_range(3,6)
var site=3
var destination=3
var flight=0.
var body
var at
var root
var lid
var stage
var lamp
var models={}
var shown=-1
var buyer=0
var result=-1
var left=0.
var offset=0
var slide=0.

func sign_text(parent,where,caption,size):
 var tag=Label3D.new()
 tag.text=caption
 tag.pixel_size=size
 tag.position=where
 tag.modulate=Color("ffe7a3")
 tag.outline_size=6
 parent.add_child(tag)
 return tag

func build():
 at=pad(site)
 root=ctx.group(ctx.world,at)
 body=ctx.farm.block(at+Vector3.UP*.55,SIZE)
 ctx.shape(root,Vector3(0,-.14,0),Vector3(2.66,.35,1.18),"263136")
 ctx.shape(root,Vector3(0,.16,0),Vector3(2.66,.28,1.18),"263136")
 for side in [-1,1]:
  for y in [.38,.6,.82]:
   ctx.shape(root,Vector3(0,y,.54*side),Vector3(2.6,.21,.1),"934d30" if y==.6 else "ac6539")
  ctx.shape(root,Vector3(side*1.25,.59,0),Vector3(.13,.72,1.1),"875032")
  ctx.shape(root,Vector3(0,.58,.605*side),Vector3(1.47,.42,.045),"1c3538")
  var plaque=sign_text(root,Vector3(0,.59,.635*side),"MYSTERY   /   650 PT",.004)
  if side<0: plaque.rotation.y=PI
 ctx.shape(root,Vector3(0,.91,0),Vector3(2.69,.09,1.19),"324347")
 var glow=StandardMaterial3D.new()
 glow.albedo_color=Color("62ffe7")
 glow.emission_enabled=true
 glow.emission=glow.albedo_color
 glow.emission_energy_multiplier=2.
 ctx.shape(root,Vector3(0,.96,0),Vector3(2.48,.02,1.),"ffcf66").material_override=glow
 lid=ctx.group(root,Vector3(0,.97,-.58))
 ctx.shape(lid,Vector3(0,.09,.58),Vector3(2.66,.18,1.18),"ae683b")
 for x in [-1.22,-.87,.87,1.22]:
  ctx.shape(root,Vector3(x,.56,0),Vector3(.104,.78,1.23),"243138")
  ctx.shape(lid,Vector3(x,.09,.58),Vector3(.11,.22,1.21),"344449")
  for y in [.35,.79]:
   ctx.shape(root,Vector3(x,y,.62),Vector3.ONE*.063,"ecb558",1)
 for x in [-.5,0.,.5]:
  sign_text(lid,Vector3(x,.19,.58),"?",.02).rotation.x=-PI*.5
  sign_text(lid,Vector3(x,-.008,.58),"?",.02).rotation.x=PI*.5
 var beacon=sign_text(root,Vector3.UP*2.95,"?",.028)
 beacon.billboard=BaseMaterial3D.BILLBOARD_ENABLED
 beacon.modulate=Color("7affe6")
 beacon.visibility_range_end=90.
 lamp=OmniLight3D.new()
 lamp.position=Vector3.UP*1.64
 lamp.light_color=Color("64f6de")
 lamp.light_volumetric_fog_energy=0.
 lamp.omni_range=3.3
 lamp.light_energy=.45
 root.add_child(lamp)
 stage=ctx.group(root)

func cache(gun,weapon):
 # Reuse the rack's meshes and materials. No model creation during a roll.
 var copy=weapon.duplicate(0)
 stage.add_child(copy)
 copy.position=Vector3(.12 if gun==1 else .38,0,0)
 copy.scale=Vector3.ONE*(2.7 if gun==1 else 1.45)
 copy.hide()
 models[gun]=copy

func nearby():
 return flight<=0. and ctx.stations.nearby(ctx,[at])==0

func ready():
 return not ctx.gps and not ctx.gun_side and ctx.puppet==null and ctx.charge_kind=="" and ctx.reload_time<=0. and ctx.switch_time<=0. and not ctx.party.busy(ctx.party.sim_id)

func close():
 buyer=0
 left=0.
 result=-1
 if rolls_left<=0: relocate()

func use(take):
 if not nearby(): return false
 if not ready(): return true
 if buyer==0:
  if take or rolls_left<=0 or ctx.farm_run.balance()<PRICE: return true
  var pool=POOL.filter(func(i): return i not in ctx.run_guns)
  rolls_left-=1
  ctx.spent_points+=PRICE
  buyer=ctx.party.sim_id
  result=pool.pick_random()
  offset=randi_range(0,SHOW.size()-1)
  left=SPIN+OFFER
 elif left<=OFFER and (take or buyer==ctx.party.sim_id):
  if take:
   if ctx.slot>=2 or result in ctx.run_guns: return true
   ctx.stations.equip(result,0)
  close()
 return true

func pad(index):
 var p=PADS[index]
 return ctx.farm.anchor(p.x,p.y)

func clear_pad(index):
 var p=pad(index)
 if ctx.vehicles.truck_blocked(p,2.): return false
 for hunter in ctx.horde.players():
  if ctx.horde.location(hunter).distance_to(p)<3.: return false
 for hog in ctx.hogs:
  if hog.n.position.distance_to(p)<3.+hog.s: return false
 return true

func relocate():
 var choices=[]
 for i in PADS.size():
  if i!=site and clear_pad(i): choices.append(i)
 if choices.is_empty(): return
 depart(choices.pick_random())
 rolls_left=randi_range(3,6)

func depart(index):
 destination=index
 if flight>0.: return
 flight=FLIGHT
 ctx.farm.index_footprint(body.position,SIZE,true)
 body.get_child(0).disabled=true
 ctx.herd.refresh_box_path(at)
 ctx.sound.location_sound("mechanism",at,.58,-4.,75.)

func land(index):
 if flight<=0.: depart(index)
 flight=0.
 site=index
 destination=index
 at=pad(site)
 root.position=at
 root.rotation=Vector3.ZERO
 body.position=at+Vector3.UP*.55
 body.get_child(0).disabled=false
 ctx.farm.index_footprint(body.position,SIZE)
 ctx.herd.refresh_box_path(at)
 preload("res://systems/farm_box_impact.gd").new(ctx).play(at)

func tick(dt):
 if flight>0.:
  if flight<=dt:
   if clear_pad(destination): land(destination)
   else:
    var before=destination
    relocate()
    flight=FALL if before!=destination else .35
  else: flight-=dt
 elif rolls_left<=0 and not buyer: relocate()
 if buyer:
  left-=dt
  if left<=0.: close()
 animate(dt)

func animate(dt):
 if flight>0.:
  if ctx.party.active and not ctx.party.hosting: flight=maxf(.001,flight-dt)
  if flight>FALL:
   var t=clampf((FLIGHT-flight-.35)/(FLIGHT-FALL-.35),0.,1.)
   root.position=at+Vector3.UP*88.*t*t
   root.rotation.y=t*TAU
  else:
   var t=1.-flight/FALL
   root.position=pad(destination)+Vector3.UP*88.*(1.-t*t)
   root.rotation.y=-TAU*(1.-t)
   root.rotation.z=.32*sin(t*TAU)
 if not buyer and slide<=0.: return
 var elapsed=SPIN+OFFER-left
 slide=move_toward(slide,1. if buyer else 0.,dt*2.6)
 var t=smoothstep(0.,1.,slide)
 lid.rotation.x=-t*1.82
 lamp.light_energy=.45+2.6*t
 stage.position.y=.78+1.18*t+.064*sin(ctx.elapsed*3.)
 stage.rotation.y=sin(ctx.elapsed*1.6)*.19
 var next=-1
 if buyer and slide>.45:
  var fraction=clampf((elapsed-.18)/(SPIN-.18),0.,1.)
  var step=floori(17.*(1.-pow(1.-fraction,1.65)))
  next=result if left<=OFFER else SHOW[(offset+step)%SHOW.size()]
 if next==shown: return
 if shown>=0: models[shown].hide()
 shown=next
 if shown>=0:
  models[shown].show()
  ctx.sound.location_sound("metal",at,1.24 if left>OFFER else .78,-18. if left>OFFER else -5.,16.)

func snapshot():
 return [buyer,left,offset,result if left<=OFFER else -1,site,destination,flight]

func receive(s):
 if s[6]>0.:
  depart(s[5])
  flight=s[6]
 elif flight>0. or site!=s[4]: land(s[4])
 buyer=s[0]
 left=s[1]
 offset=s[2]
 result=s[3]

func hud():
 if not nearby(): return
 var text="E   ROLL   /   %d PT"%PRICE if ctx.farm_run.balance()>=PRICE else "NEED %d MORE PT"%(PRICE-ctx.farm_run.balance())
 var sub="MYSTERY BOX   /   Anyone can take the prize"
 if not buyer and rolls_left<=0: text="WAITING FOR CLEAR LANDING SITE"
 if buyer:
  if left>OFFER:
   text="ROLLING..."
   sub="MYSTERY BOX"
  else:
   sub="%s    /    %ds"%[ctx.guns[result][0].to_upper(),ceili(left)]
   text="F   TAKE   /   REPLACE SLOT %d"%(ctx.slot+1) if ctx.slot<2 else "SELECT SLOT 1 OR 2"
   if result in ctx.run_guns: text="ALREADY EQUIPPED"
   if buyer==ctx.party.local_id: text+="    /    E   PASS"
   else: sub="UP FOR GRABS   /   "+sub
 ctx.farm_run.strip(357,484,566,64,ctx.MINT)
 ctx.center(510,sub,17,ctx.MINT)
 ctx.center(535,text,17,ctx.WHITE)
