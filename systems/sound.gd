extends "res://systems/system.gd"

# Everything you hear. All clips live in audio/sounds.bin (see audio/CREDITS.txt).
# hear(name,place) plays something in the world, own(name) something in your own
# hands or head. Voices, hooves, steps, engines and the surroundings are worked
# out here every frame from what is on screen, so guests hear what the host hears.
const FILE="res://audio/sounds.bin"
var clips={}             # name -> list of streams
var loops={}             # name -> endless stream
var last={}              # name -> clip used last time
var rest={}              # name -> clock when it may play again
var pool=[]              # voices with a place in the world
var flat=[]              # voices without one
var tails=[]             # echoes of explosions
var tail_next=0
var beds={}              # surroundings: name -> player
var plan=[]              # [time left, call]
var now=0.
var home                 # the voices hang under this node
var muffle               # lowpass over the whole world, for bad moments
var deaf=0.              # seconds of ringing ears left
var beat_in=0.
var puff_in=0.
var tired=0.
var bird_in=4.
var odd_in=9.
var was_air=false
var was_drop=0.
var was_deep=false
var pointed=null         # menu button under the mouse
var fly_in=5.
var fires=[]             # [player, place]
var map_seen=null
var gale=0.
var rng=RandomNumberGenerator.new()

# name: [decibels, metres of full loudness, metres until silence, bus, seconds between]
const HOW={
 "step":[-3.,2.6,34.,"Details",.0],"gear":[-3.,1.5,14.,"Details",0.],"land":[0.,3.,34.,"Details",0.],"body_fall":[0.,5.,50.,"Details",.05],
 "gun":[0.,17.,420.,"Reports",0.],"hush":[0.,5.,70.,"Reports",0.],"far":[2.,60.,420.,"Reports",0.],"blast":[7.,26.,420.,"Reports",0.],
 "hit":[0.,6.,75.,"Details",.022],"hit_flesh":[1.,7.,80.,"Details",.02],"ricochet":[0.,8.,70.,"Details",.12],"whiz":[2.,3.,12.,"Details",.05],
 "case":[0.,1.8,16.,"Details",.02],"gong":[4.,24.,320.,"Details",.03],
 "bone":[1.,6.,60.,"Details",.04],"tear":[2.,8.,75.,"Details",.05],"burst":[2.,10.,95.,"Details",.05],"gib":[0.,3.5,32.,"Details",.05],"drip":[0.,2.,14.,"Details",.04],
 "hog":[-1.,8.,75.,"Voices",.05],"hog_grunt":[0.,6.,45.,"Voices",.3],"hog_eat":[0.,5.,26.,"Voices",.4],"pack":[-1.,9.,90.,"Voices",.05],"bite":[2.,7.,55.,"Voices",.05],
 "titan":[-1.,15.,170.,"Voices",.05],"man":[1.,7.,75.,"Voices",.08],
 "hoof_small":[0.,3.,24.,"Details",.03],"hoof_mid":[-3.,4.5,40.,"Details",.025],"hoof_big":[-4.,11.,95.,"Details",.04],"hoof_hard":[0.,4.5,45.,"Details",.025],
 "ram":[3.,14.,120.,"Reports",.1],"tree_ram":[3.,16.,150.,"Reports",.1],
 "crash":[2.,14.,150.,"Reports",.08],"panel":[0.,8.,70.,"Details",.04],"glass":[1.,10.,90.,"Details",.09],"door":[0.,6.,50.,"Details",0.],"gate":[1.,8.,70.,"Details",0.],
 "wheel":[1.,9.,80.,"Details",.05],"flip":[2.,12.,100.,"Details",0.],"wrench":[0.,5.,45.,"Details",0.],"horn":[3.,26.,260.,"Details",.1],"starter":[1.,6.,60.,"Details",.2],
 "rocket_go":[2.,18.,300.,"Reports",0.],"mine":[1.,5.,45.,"Details",0.],"frag":[0.,5.,45.,"Details",.05],"swing":[0.,3.,20.,"Details",0.],"stab":[0.,5.,30.,"Details",0.],"punch":[0.,5.,35.,"Details",0.],
 "barrier":[3.,18.,170.,"Details",0.],"crate":[0.,8.,70.,"Details",0.],"chest":[0.,5.,28.,"Details",0.],"radio":[0.,6.,45.,"Details",0.],
 "bird":[0.,16.,110.,"Landscape",0.],"crow":[0.,24.,190.,"Landscape",0.],"frog":[0.,9.,60.,"Landscape",0.],"cricket":[0.,5.,36.,"Landscape",0.],"cow":[2.,50.,260.,"Landscape",0.],
 "creak":[0.,8.,60.,"Landscape",0.],"fly":[0.,3.,14.,"Landscape",0.],"church":[4.,70.,420.,"Landscape",0.],
 "ui":[0.,1.,1.,"Interface",.02],"cash":[0.,1.,1.,"Interface",.05],"wave":[0.,1.,1.,"Interface",0.],"clear":[0.,1.,1.,"Interface",0.],"job":[0.,1.,1.,"Interface",0.],"fail":[0.,1.,1.,"Interface",0.],"perk":[0.,1.,1.,"Interface",0.],
 "hitmark":[0.,1.,1.,"Interface",.05],"killmark":[0.,1.,1.,"Interface",.05],"heart":[0.,1.,1.,"Interface",0.],"ring":[0.,1.,1.,"Interface",.8]}
const PLAIN=[0.,5.,50.,"Details",0.]
# How far each kind may wander from its own pitch.
const DRIFT={"gun":.012,"hush":.015,"gong":.0,"ui":.0,"heart":0.,"wave":0.,"clear":0.,"job":0.,"fail":0.,"perk":0.,"horn":0.,"mine":0.,"killmark":0.,"hitmark":0.,"church":0.,"tail":.02}
# Working a gun sits well under firing it.
const HANDLING=["magout","magin","back","home","bolt","pump","shell","round","break","hulls","drum","brass","cover","belt","box","dry","draw","aim","switch","attach","hang","mat","cloth","pin","spoon","rpg","mine","door","wheel","wrench","ammo","pickup","patch","swing","knife"]

# Shots. Same order as the armory, the minigun last.
const GUNS=["beretta","magnum","ak","scar","m14","hunter","double","pump","bison","rotary"]
const HANDS=["beretta","beretta","ak","scar","m14","hunter","hunter","hunter","ak"]

# ---------------------------------------------------------------- loading

func audio_bank():
 var f=FileAccess.open(FILE,FileAccess.READ)
 f.get_32()
 var head=JSON.parse_string(f.get_buffer(f.get_32()).get_string_from_utf8())
 var start=f.get_position()
 for id in head:
  var list=[]
  for r in head[id]:
   f.seek(start+int(r[1]))
   var raw=f.get_buffer(int(r[2]))
   var s
   if int(r[0])==0:
    s=AudioStreamWAV.new()
    s.format=AudioStreamWAV.FORMAT_16_BITS
    s.mix_rate=44100
    s.data=raw
   else:
    s=AudioStreamOggVorbis.load_from_buffer(raw)
    s.loop=int(r[0])==2
   list.append(s)
  if int(head[id][0][0])==2: loops[id]=list[0]
  else: clips[id]=list
 # The oldest modules still look their two motors up here.
 ctx.sounds["classic"]=loops.engine_drive
 ctx.sounds["rotors"]=loops.rotor

func setup_mix():
 rng.randomize()
 # Master <- World (everything that can be muffled) <- the groups. Menus go straight out.
 var limiter=AudioEffectLimiter.new()
 limiter.ceiling_db=-1.
 limiter.threshold_db=-3.
 AudioServer.add_bus_effect(0,limiter)
 for row in [["World","Master"],["Reports","World"],["Details","World"],["Voices","World"],["Landscape","World"],["Interface","Master"]]:
  if AudioServer.get_bus_index(row[0])>=0: continue
  var i=AudioServer.bus_count
  AudioServer.add_bus()
  AudioServer.set_bus_name(i,row[0])
  AudioServer.set_bus_send(i,row[1])
 muffle=AudioEffectLowPassFilter.new()
 muffle.cutoff_hz=20500.
 var world=AudioServer.get_bus_index("World")
 AudioServer.add_bus_effect(world,muffle)
 AudioServer.set_bus_effect_enabled(world,0,false)
 # Shots push the birds, the wind and small noises down for a moment.
 for row in [["Landscape",-26.,5.,320.],["Details",-14.,1.8,140.],["Voices",-12.,1.6,140.]]:
  var c=AudioEffectCompressor.new()
  c.sidechain="Reports"
  c.threshold=row[1]
  c.ratio=row[2]
  c.attack_us=1500.
  c.release_ms=row[3]
  AudioServer.add_bus_effect(AudioServer.get_bus_index(row[0]),c)
 volumes()

func build_field_audio():
 home=Node3D.new()
 ctx.add_child(home)
 for i in 44:
  var v=AudioStreamPlayer3D.new()
  v.attenuation_filter_db=-20.
  v.panning_strength=.9
  home.add_child(v)
  pool.append({"v":v,"until":0.,"worth":0.})
 for i in 22:
  var v=AudioStreamPlayer.new()
  home.add_child(v)
  flat.append({"v":v,"until":0.,"worth":0.})
 for i in 5:
  var v=AudioStreamPlayer.new()
  v.bus="Reports"
  home.add_child(v)
  tails.append(v)

func volumes():
 for row in [["Master","loud"],["Landscape","nature"]]:
  var x=float(ctx.data.get(row[1],1. if row[1]=="nature" else .8))
  var i=AudioServer.get_bus_index(row[0])
  AudioServer.set_bus_volume_db(i,linear_to_db(maxf(.0001,x*x*(1.25 if i==0 else .62))))
  AudioServer.set_bus_mute(i,x<=.005)

# ---------------------------------------------------------------- playing

func how(id):
 if HOW.has(id): return HOW[id]
 var short=id.get_slice("_",0)
 return HOW.get(short,PLAIN)

# A different take every time.
func take(id):
 var list=clips[id]
 var i=0
 if list.size()>1:
  i=rng.randi()%(list.size()-1)
  if i>=last.get(id,-1): i+=1
 last[id]=i
 return list[i]

func pitch(id,rate):
 var d=DRIFT.get(id,DRIFT.get(id.get_slice("_",0),.045))
 return clampf(rate*(1.+rng.randf_range(-d,d)),.2,4.)

func voice(list,worth):
 var best=null
 for row in list:
  if row.until<=now: return row
  if row.worth<=worth and (best==null or row.worth<best.worth or (row.worth==best.worth and row.until<best.until)): best=row
 return best

func listener():
 var cam=ctx.get_viewport().get_camera_3d()
 return cam.global_position if cam else null

func hear(id,p,db=0.,rate=1.,reach=1.):
 if not clips.has(id) or home==null: return null
 var ear=listener()
 if ear==null: return null
 var h=how(id)
 var d=ear.distance_to(p)
 if d>h[2]*reach or now<rest.get(id,-1.): return null
 if h[4]>0.: rest[id]=now+h[4]
 var level=h[0]+db
 var row=voice(pool,level-20.*log(maxf(1.,d/h[1]))/log(10.))
 if row==null: return null
 var v=row.v
 v.stop()
 v.stream=take(id)
 v.bus=h[3]
 v.unit_size=h[1]
 v.max_distance=h[2]*reach
 v.pitch_scale=pitch(id,rate)
 # Something solid in between takes the edge off.
 var hidden=d>2.5 and walled(ear,p)
 v.volume_db=level-(4.5 if hidden else 0.)
 v.max_db=v.volume_db
 v.attenuation_filter_cutoff_hz=1100. if hidden else lerpf(20500.,2600.,smoothstep(.06,.85,d/h[2]))
 v.global_position=p
 v.play()
 row.until=now+v.stream.get_length()/v.pitch_scale
 row.worth=level-20.*log(maxf(1.,d/h[1]))/log(10.)
 return v

func walled(a,b):
 if not is_instance_valid(ctx.world) or not ctx.lowland.active(): return false
 var way=(b-a).normalized()
 return not ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a+way*.4,b-way*.7,ctx.lowland.SHOT)).is_empty()

func own(id,db=0.,rate=1.):
 if not clips.has(id) or home==null: return null
 var h=how(id)
 if now<rest.get(id,-1.): return null
 if h[4]>0.: rest[id]=now+h[4]
 var row=voice(flat,h[0]+db+4.)
 if row==null: return null
 var v=row.v
 v.stop()
 v.stream=take(id)
 v.bus=h[3]
 v.volume_db=h[0]+db-(6.5 if id.get_slice("_",0) in HANDLING else 0.)
 v.pitch_scale=pitch(id,rate)
 v.play()
 row.until=now+v.stream.get_length()/v.pitch_scale
 row.worth=h[0]+db+4.
 return v

func later(t,call_it): plan.append([t,call_it])

# Endless sound tied to a node. It goes when the node goes.
func attach(id,node,size=6.,far=80.,bus="Details",db=0.):
 var v=AudioStreamPlayer3D.new()
 v.stream=loops[id]
 v.unit_size=size
 v.max_distance=far
 v.bus=bus
 v.volume_db=db
 v.max_db=minf(6.,db+3.)
 v.attenuation_filter_cutoff_hz=7000.
 v.attenuation_filter_db=-18.
 node.add_child(v)
 v.play(rng.randf()*loops[id].get_length()*.9)
 return v

# ---------------------------------------------------------------- where we are

func map(): return ctx.lowland.map if ctx.lowland.active() else null

func place():
 var m=map()
 if m==null: return "forest"
 match m.title:
  "CITY RUN": return "city"
  "GETAWAY": return "open"
  "THE YARD": return "yard"
  "HARVEST FLATS","TRAINING RANGE","BASICS HOG HUNTING": return "open"
 return "forest"

# What a foot, a hoof, a wheel or a bullet meets at p.
func surface(p):
 var m=map()
 if m==null: return "grass"
 if m.wet(p+Vector3.UP*.05)>0.: return "water"
 if m.hub or m.home:
  if m.indoors(p): return "wood"
  if absf(p.x-18.)<6.4 and absf(p.z-2.2)<5.: return "stone"
 if m.deck(p)>m.height(p)+.12: return "wood"
 if place()=="city":
  return "water" if m.kind(p)==3 else "stone"
 if place()=="yard": return "stone"
 if m.trail(p)<m.track_width(): return "dirt" if sin(p.x*.31+p.z*.23)<.35 else "gravel"
 if place()=="forest" and sin(p.x*.17+1.3)*cos(p.z*.21)+.35*sin(p.x*.53-p.z*.41)>.28: return "leaves"
 return "grass"

const WOOD=["cabin","bench","fence","stump","fallen","dock","canoe","stand","lookout","crate","logpile","logs","sawbuck","sign","table","ranger","pole","box","barn","farmhouse","shack","gunrack","chest","fruitbox","bridge","wfence","counter","cover","trough","pine","birch","dead","apple","armchair","maptable","workbench","wardrobe","bookcase","lodge","garage","pumpkin"]
const STEEL=["barrel","heli","car","tram","barrier","dumpster","streetlamp","hydrant","mailbox","scaffold","pipe","gate","balcony","forklift","crane","silo","windmill","mast","tractor","genset","fuelcan","toolkit","machine","valve","hopper","relay","radio","beacon","lantern","gunwall","target","bull","ammo"]
const SOFT=["tent","hay","bales","corn","wheat","sunflower","cabbage","bush","reeds","tuft","rug","scarecrow"]
func stuff(id):
 for row in [["wood",WOOD],["metal",STEEL],["dirt",SOFT]]:
  for k in row[1]:
   if id.begins_with(k): return row[0]
 return "glass" if id=="greenhouse" else "stone"

# A round, or a thrown thing, stops on the world.
func struck(p,collider,power=60.):
 var kind=""
 if collider and collider.has_meta("stuff"): kind=collider.get_meta("stuff")
 elif collider and collider.get_parent() is MeshInstance3D: kind=stuff(collider.get_parent().get_meta("id",""))
 elif p.y-ctx.lowland.height(p)>.25: kind="wood" if place()!="city" and place()!="yard" else "stone"
 else: kind={"grass":"dirt","leaves":"dirt","gravel":"dirt"}.get(surface(p),surface(p))
 hear("hit_"+kind,p,clampf((power-60.)*.02,-3.,2.))
 if kind in ["stone","metal"] and rng.randf()<.22: hear("ricochet",p)

# ---------------------------------------------------------------- guns

# Somebody fires. own = in our own hands.
func report_layer(gun,quiet,point,mine,_radius=0.):
 var i=gun if gun>=0 else 9
 var id=("hush_" if quiet else "gun_")+GUNS[i]
 if mine:
  own(id,-2. if i==9 else 0.)
  tired=minf(tired+.0,9.)
  return
 var ear=listener()
 if ear==null: return
 var d=ear.distance_to(point)
 var delay=d/343.
 if quiet:
  hear(id,point)
  return
 # Far away it is quieter, duller and late. No echo.
 var fire=func(): hear(id,point,-5.*smoothstep(35.,130.,d))
 if delay>.05: later(delay,fire)
 else: fire.call()

# The valley, the street or the containers answer an explosion. Shots have no echo.
func echo(size,db=0.):
 var id="tail_%s_%s"%[place(),size]
 if not clips.has(id): return
 var v=tails[tail_next]
 tail_next=(tail_next+1)%tails.size()
 v.stream=take(id)
 v.volume_db=db-(4. if inside() else 0.)
 v.pitch_scale=rng.randf_range(.97,1.03)
 v.play()

func blast(p,radius,wreck=false):
 var ear=listener()
 if ear==null: return
 var d=ear.distance_to(p)
 var id="blast_truck" if wreck else ("blast_big" if radius>8. else "blast_small")
 later(d/343.,func():
  hear(id,p)
  echo("x",-2.-14.*smoothstep(10.,170.,d)))
 if d<radius*1.15 and not ctx.lowland.trucks.riding():
  deaf=maxf(deaf,3.2*(1.-d/(radius*1.6)))
  own("ring_ears",-4.-10.*d/radius)

# One hand sound of the gun being worked. part is magout, magin, back or home.
func gun_part(part,gun,db=0.): own(part+"_"+HANDS[gun],db)

# ---------------------------------------------------------------- the player

func footstep(low,run):
 if ctx.data.steps<=0.: return
 var L=ctx.lowland
 var ground="metal" if L.active() and L.trucks.bed else surface(ctx.origin)
 var db=linear_to_db(ctx.data.steps)+1.+(-11. if low else (2. if run else -2.))
 own("step_"+ground,db,1. if run else .96)
 if run or rng.randf()<.35: own("gear",db+(1. if run else -5.))

func inside():
 var L=ctx.lowland
 if not L.active(): return false
 return (L.trucks.seat!=0 and not L.trucks.chase) or (L.map and L.map.indoors(ctx.origin))

func body_noise(dt):
 var L=ctx.lowland
 if not L.active() or L.map==null: return
 var walking=not L.trucks.riding() and L.puppet==null and L.down<=0. and L.map.climbing<=0. and not L.map.riding
 # Jumps and landings.
 var air=walking and ctx.vertical!=0. and not L.trucks.bed and (not L.standing() if L.step.ready() else (not L.standing() if L.step.ready() else (not L.standing() if L.step.ready() else (not L.standing() if L.step.ready() else (not L.standing() if L.step.ready() else (not L.standing() if L.step.ready() else (not L.standing() if L.step.ready() else (not L.standing() if L.step.ready() else (not L.standing() if L.step.ready() else (not L.standing() if L.step.ready() else (not L.standing() if L.step.ready() else (not L.standing() if L.step.ready() else (not L.standing() if L.step.ready() else ctx.origin.y>maxf(L.height(ctx.origin),L.map.deck(ctx.origin))+.06)))))))))))))
 if air:
  was_drop=minf(was_drop,ctx.vertical)
  if not was_air and ctx.vertical>1.: own("cloth",2.)
 elif was_air and walking:
  if was_drop<-2.:
   own("land",clampf((-was_drop-5.)*1.2,-6.,3.))
   own("step_"+surface(ctx.origin),0.)
  was_drop=0.
 was_air=air
 # Into deep water.
 var deep=walking and L.map.wet(ctx.origin)>.45
 if deep and not was_deep: own("splash",-3.)
 was_deep=deep
 # Out of breath after a long run.
 tired=clampf(tired+(dt if L.running else -dt*.8),0.,11.)
 puff_in-=dt
 if puff_in<=0. and tired>6. and walking:
  puff_in=1.05
  own("pant",lerpf(-7.,0.,(tired-6.)/5.))
 # The heart when it is close.
 beat_in-=dt
 var weak=ctx.hp<32. or L.down>0.
 if weak and beat_in<=0. and not L.map.hub and ctx.mode=="hunt":
  beat_in=.95 if L.down>0. else lerpf(.62,.95,clampf(ctx.hp/32.,0.,1.))
  own("heart",lerpf(2.,-7.,clampf(ctx.hp/32.,0.,1.)))

# Your own voice, not on every scratch.
func hurt_self():
 if now<rest.get("self",0.): return
 rest["self"]=now+.8
 own("man_hurt",-3.)

# Somebody else's round on its way past.
func passing(s,a,b):
 if s.has("heard") or s.age<.02: return
 var ear=listener()
 if ear==null: return
 var near=Geometry3D.get_closest_point_to_segment(ear,a,b)
 var d=near.distance_to(ear)
 if d>3.4 or near.distance_to(b)<.05: return
 s.heard=true
 hear("whiz",near,0.,1.25-.12*d)

func door(t,side,shut):
 var p=t.root.global_transform*Vector3(side*1.2,1.1,-.6)
 hear("door_open",p)
 later(shut,func(): if is_instance_valid(t.root): hear("door_shut",t.root.global_transform*Vector3(side*1.2,1.1,-.6)))

# ---------------------------------------------------------------- animals and people

const HERD={"forager":"hoof_small","pack":"hoof_mid","titan":"hoof_big"}
# Where in one stride the four feet land: a walk is even, a gallop is a tumble.
const WALK=[0.,.25,.5,.75]
const GALLOP=[0.,.12,.3,.46]

func step_by(e,phase,running,previous):
 if previous==null or absf(phase-previous)>2.: return 0
 var n=0
 for x in (GALLOP if running else WALK): n+=int(floorf(phase-x)!=floorf(previous-x))
 return n

func speaks(e): return not e.dead and not e.parts.head.lost

func creatures(dt):
 var L=ctx.lowland
 var ear=listener()
 if ear==null: return
 for e in L.actors:
  if e.dead: continue
  var far=e.p.distance_to(ear)
  if e.kind=="gunman": people(e,far,dt)
  elif e.person:
   var step=int(e.beat/PI)
   if e.has("ear_step") and step!=e.ear_step and far<24. and ctx.data.steps>0.: hear("step_"+surface(e.p),e.p,-4.+linear_to_db(ctx.data.steps))
   e.ear_step=step
  elif far<190.: beastly(e,far,dt)

func beastly(e,far,dt):
 var k=e.kind
 if not e.has("ear"): e.ear={"mode":e.mode,"fear":e.fear,"alert":e.alert,"lunge":e.lunge,"talk":rng.randf_range(.5,7.),"beat":null,"sore":0.,"fly":false}
 var m=e.ear
 var mouth=e.p+Vector3.UP*(1.5 if k=="titan" else .6)
 m.sore-=dt
 m.talk-=dt
 # Feet.
 var phase=e.beat/TAU
 var running=e.v>{"forager":3.6,"pack":4.6,"titan":7.}[k]
 if not e.has("fly") and far<95. and e.v>.25 and ctx.data.steps>0. and step_by(e,phase,running,m.beat)>0:
  var g=surface(e.p)
  var db=linear_to_db(ctx.data.steps)+3.+(1. if running else -5.)
  if g in ["stone","wood"] and k!="titan": hear("hoof_hard",e.p,db-(5. if k=="forager" else 0.),1.15 if k=="forager" else .95)
  else: hear(HERD[k],e.p,db)
  if g=="water": hear("step_water",e.p,db)
 m.beat=phase
 if e.has("fly"):
  if not m.fly and speaks(e): hear(k_voice(k,"hurt"),mouth)
  m.fly=true
  return
 if m.fly:
  m.fly=false
  hear("body_fall",e.p,2.)
 if not speaks(e):
  m.mode=e.mode
  return
 match k:
  "forager":
   if e.fear>0. and m.fear<=0. and m.sore<=0.: talk(m,"hog_alarm",mouth,rng.randf_range(0.,.18),1.2)
   elif m.talk<=0.:
    var calm=e.fear<=0.
    if calm: hear("hog_eat" if e.v<.1 and rng.randf()<.5 else "hog_grunt",mouth)
    else: hear("hog_grunt",mouth,2.,1.1)
    m.talk=rng.randf_range(4.,13.) if calm else rng.randf_range(.7,1.6)
  "pack":
   if e.alert>0. and m.alert<=0.: talk(m,"pack_bark",mouth,rng.randf_range(0.,.35),1.)
   elif e.mode=="dash" and m.mode!="dash": talk(m,"pack_bark",mouth,0.,.8)
   elif m.talk<=0.:
    if e.alert>0.: hear("pack_growl",mouth)
    else: hear("hog_grunt",mouth,0.,.84)
    m.talk=rng.randf_range(1.6,3.4) if e.alert>0. else rng.randf_range(5.,14.)
   if e.lunge>0. and m.lunge<=0.: hear("bite",mouth)
  "titan":
   if e.alert>0. and m.alert<=0.: talk(m,"titan_roar",mouth,.1,2.4)
   elif e.mode!=m.mode:
    match e.mode:
     "windup": hear("titan_snort",mouth,2.)
     "rush": talk(m,"titan_roar",mouth,0.,1.6)
     "stun": later(.35,func(): if speaks(e): hear("titan_daze",mouth))
     "fly": pass
   elif e.mode=="stun" and m.talk<=0.:
    hear("titan_daze",mouth)
    m.talk=1.2
   elif m.talk<=0.:
    hear("titan_grunt",mouth,0. if e.alert>0. else -3.)
    m.talk=rng.randf_range(2.6,5.) if e.alert>0. else rng.randf_range(6.,13.)
   if e.lunge>0. and m.lunge<=0.: hear("ram",e.p)
 m.mode=e.mode
 m.fear=e.fear
 m.alert=e.alert
 m.lunge=e.lunge

func talk(m,id,p,delay,hush):
 m.talk=maxf(m.talk,hush+delay)
 m.sore=maxf(m.sore,.25)
 if delay>0.: later(delay,func(): hear(id,p))
 else: hear(id,p)

func k_voice(k,what):
 return {"forager":"hog_","pack":"pack_","titan":"titan_"}.get(k,"man_")+what

# A round goes in. Everybody's screen comes through here once per hit.
func wounded(e,p,power,name=""):
 hear("hit_flesh",p,clampf((power-60.)*.015,-3.,3.))
 if e==null or e.dead or not e.parts.has("head") or e.parts.head.lost: return
 if e.person and name=="head": return
 if e.get("ouch",-9.)>now: return
 e.ouch=now+rng.randf_range(.35,.8)*(1.8 if e.kind=="titan" else 1.)
 if rng.randf()<(.55 if name in ["head","body"] else .8): hear(k_voice(e.kind,"hurt"),p)
 if e.has("ear"): e.ear.talk=maxf(e.ear.talk,1.)

func died(e):
 var p=e.p+Vector3.UP*.6
 if not e.parts.head.lost: hear(k_voice(e.kind,"die"),p,1.)
 var heavy=e.kind=="titan"
 later(.75 if heavy else .42,func():
  hear("body_fall",p-Vector3.UP*.5,5. if heavy else 0.,.72 if heavy else (.95 if e.person else 1.1))
  if heavy: hear("hoof_big",p,1.,.8))

func people(e,far,dt):
 if not e.awake: return
 if not e.has("ear"): e.ear={"beat":null,"sees":e.sees,"talk":0.,"reload":e.reload,"swing":e.swing}
 var m=e.ear
 m.talk-=dt
 var step=ctx.limbs.beat(e.stride,e.get("lost",0))
 if m.beat!=null and step!=m.beat and far<34. and ctx.data.steps>0.:
  hear("step_"+surface(e.p),e.p,linear_to_db(ctx.data.steps)+4.)
  if far<14.: hear("gear",e.p,0.)
 m.beat=step
 if e.sees and not m.sees and m.talk<=0. and speaks(e):
  hear("man_notice",e.p+Vector3.UP*1.6)
  m.talk=rng.randf_range(6.,11.)
 m.sees=e.sees
 # Working the magazine, and a fist or a throw.
 if e.reload>0. and m.reload<=0.:
  var h=HANDS[e.gun_id]
  var at=e.p+Vector3.UP*1.3
  hear("magout_"+h,at,1.)
  later(maxf(.4,e.reload*.55),func(): if not e.dead: hear("magin_"+h,at,2.))
  later(maxf(.7,e.reload*.85),func(): if not e.dead: hear("home_"+h,at,2.))
 m.reload=e.reload
 if e.swing>0. and m.swing<=0.: hear("swing",e.p+Vector3.UP*1.3)
 m.swing=e.swing

func company(dt):
 var ear=listener()
 var W=ctx.party.wire
 if ear==null: return
 for id in W.mates:
  var m=W.mates[id]
  if not m.has("view") or m.figure==null or not is_instance_valid(m.figure.root): continue
  var s=m.view
  if not m.has("ear"): m.ear={"beat":null,"reload":false,"dead":false,"swing":0.}
  var q=m.ear
  var far=s.origin.distance_to(ear)
  var step=ctx.limbs.beat(s.stride,s.lost)
  if q.beat!=null and step!=q.beat and absi(step-q.beat)<3 and far<34. and ctx.data.steps>0. and not s.extra.has("truck"):
   hear("step_"+surface(s.origin),s.origin,linear_to_db(ctx.data.steps)+3.+(-9. if s.height<1.3 else 0.))
   if far<12.: hear("gear",s.origin,-2.)
  q.beat=step
  # Their reload: out, in, home, spread over the time that gun takes.
  var busy=s.extra.has("load")
  if busy and not q.reload:
   var hand="_"+HANDS[s.gun]
   var time=ctx.guns[s.gun][7]
   for row in [[.15,"magout"],[.55,"magin"],[.85,"home"]]:
    later(time*row[0],func(): if m.has("view"): hear(row[1]+hand,m.view.origin+Vector3.UP*1.3))
  q.reload=busy
  var dead=s.extra.has("dead")
  if dead and not q.dead:
   hear("man_hurt",s.origin+Vector3.UP)
   later(.4,func(): hear("body_fall",s.origin))
  q.dead=dead

# ---------------------------------------------------------------- trucks

const GEARS=[0.,5.2,9.6,14.6,24.]

func motor_of(t):
 if t.has("noise") and is_instance_valid(t.noise.idle): return t.noise
 var n={"on":false,"rev":0.,"load":0.,"gear":0,"near":0.}
 var nose=Vector3(0,1.,-1.8)
 for row in [["idle","engine_idle",7.,90.],["drive","engine_drive",9.,150.],["high","engine_high",9.,170.],["dirt","roll_dirt",5.,70.],["road","roll_road",5.,70.],["skid","skid",7.,100.]]:
  var v=attach(row[1],t.root,row[2],row[3],"Details",-80.)
  v.max_db=3.
  v.position=nose if row[0] in ["idle","drive","high"] else Vector3(0,.3,.4)
  n[row[0]]=v
 t.noise=n
 return n

func fade(v,to,dt,quick=9.):
 v.volume_db=linear_to_db(maxf(.0001,lerpf(db_to_linear(v.volume_db),to,1.-exp(-dt*quick))))
 var on=v.volume_db>-62.
 if v.stream_paused==on: v.stream_paused=not on

func trucks(dt):
 var L=ctx.lowland
 var T=L.trucks
 for t in T.trucks:
  if t.asleep or not is_instance_valid(t.root): continue
  var n=motor_of(t)
  var mine=T.me==t and T.seat==1
  var on=not t.wrecked and (mine or (t.k.kind!="wagon" and not t.has("out")) or (ctx.party.active and ctx.party.wire.taken(t,1)))
  if on!=n.on:
   n.on=on
   if on: hear("starter",t.root.global_position+Vector3.UP,-3.)
   n.rev=0.
   n.since=now
  var fast=Vector2(t.speed,t.slip).length()
  var gas=0.
  if mine: gas=absf(float(ctx.key(KEY_W))-float(ctx.key(KEY_S)))
  elif on: gas=float(absf(t.speed)>n.get("was",0.)+.01 or fast>6.)
  n.was=absf(t.speed)
  var warm=smoothstep(.35,1.1,now-n.get("since",now)) if on else 0.
  # An automatic box: revs climb, drop at each change, and slip lets them run away.
  while n.gear<3 and absf(t.speed)>GEARS[n.gear+1]: n.gear+=1
  while n.gear>0 and absf(t.speed)<GEARS[n.gear]*.82: n.gear-=1
  var through=clampf((absf(t.speed)-GEARS[n.gear]*.6)/(GEARS[n.gear+1]-GEARS[n.gear]*.6),0.,1.)
  var want=clampf(through*.85+gas*.14+minf(.35,absf(t.slip)*.05*gas)+(.35*gas if t.air else 0.),0.,1.1)
  n.rev=lerpf(n.rev,want if on else 0.,1.-exp(-dt*(7. if want>n.rev else 4.5)))
  n.load=lerpf(n.load,gas if on else 0.,1.-exp(-dt*8.))
  var r=n.rev
  var cab=.5 if mine and not T.chase else 1.
  fade(n.idle,warm*cab*.8*(1.-smoothstep(.1,.5,r)),dt)
  fade(n.drive,warm*cab*smoothstep(.05,.4,r)*(1.-.5*smoothstep(.6,1.,r))*lerpf(.6,1.35,n.load),dt)
  fade(n.high,warm*cab*smoothstep(.45,1.,r)*lerpf(.35,1.,n.load),dt)
  n.idle.pitch_scale=.94+r*.9
  n.drive.pitch_scale=.72+r*.72
  n.high.pitch_scale=.62+r*.52
  for v in [n.idle,n.drive,n.high]: v.attenuation_filter_cutoff_hz=1500. if cab<1. else 7000.
  # Tires.
  var ground=surface(t.root.position)
  var hard=ground in ["stone","wood"]
  var touching=float(t.air==null and not t.over and not t.wrecked)
  var roll=smoothstep(.6,15.,fast)*touching*(.7 if cab<1. else 1.)
  fade(n.road,roll*float(hard),dt)
  fade(n.dirt,roll*float(not hard),dt)
  n.road.pitch_scale=.8+fast*.022
  n.dirt.pitch_scale=.8+fast*.02
  var slide=smoothstep(2.2,8.,absf(t.slip))*touching
  fade(n.skid,slide*(.7 if hard else 0.),dt,14.)
  n.skid.pitch_scale=.85+minf(.3,absf(t.slip)*.02)
  if not hard and slide>.1: fade(n.dirt,maxf(roll,slide*1.2),dt,14.)
  guns(t,dt)
 for f in T.fires:
  if is_instance_valid(f[0]) and not f[0].has_meta("loud"):
   f[0].set_meta("loud",true)
   attach("fire",f[0],6.,60.,"Details",4.)

func guns(t,dt):
 for d in t.guns:
  var g=t.guns[d]
  if g.spin<.4 and not g.has("whir"): continue
  if not g.has("whir") or not is_instance_valid(g.whir): g.whir=attach("motor",g.e.root,5.,55.,"Details",-80.)
  var u=clampf(g.spin/29.,0.,1.)
  fade(g.whir,u*.8,dt,16.)
  g.whir.pitch_scale=.35+.85*u

# ---------------------------------------------------------------- the surroundings

# [bed, loudness by day, loudness by night]
const AIR={
 "BRISTLE RIDGE":[["bed_forest",1.,.8],["bed_birds",.9,0.],["bed_night",0.,1.]],
 "NIGHT RIDGE":[["bed_forest",.8,.7],["bed_birds",0.,0.],["bed_night",.9,1.]],
 "HARVEST FLATS":[["bed_field",1.,.8],["bed_birds",.55,0.],["bed_night",0.,1.1]],
  "GETAWAY":[["bed_field",.9,.8],["bed_birds",.35,0.],["bed_wind",.4,.6],["bed_night",0.,1.]],
 "CITY RUN":[["bed_city",1.1,1.],["bed_wind",.55,.6],["bed_night",0.,.2]],
 "THE YARD":[["bed_yard",1.2,1.1],["bed_wind",.7,.7],["bed_night",0.,.25]],
 "BASICS HOG HUNTING":[["bed_field",.9,.8],["bed_birds",.6,0.],["bed_night",0.,.9]],
 "TRAINING RANGE":[["bed_field",.9,.8],["bed_birds",.6,0.],["bed_night",0.,.9]],
 "TEST MEADOW":[["bed_forest",.8,.7],["bed_birds",.8,0.],["bed_night",0.,1.]],
 "HOG COUNTRY":[["bed_forest",.9,.8],["bed_birds",.8,0.],["bed_night",0.,1.]],
 "HIGH PORCH":[["bed_forest",.8,.8],["bed_birds",.7,0.],["bed_night",0.,.9]]}

func bed(id,to,dt,quick=1.5):
 if not beds.has(id):
  if to<=0.: return
  var v=AudioStreamPlayer.new()
  v.stream=loops[id]
  v.bus="Landscape"
  v.volume_db=-80.
  home.add_child(v)
  v.play(rng.randf()*loops[id].get_length()*.9)
  beds[id]=v
 fade(beds[id],to,dt,quick)

func surroundings(dt):
 var m=map()
 var want={}
 if m and ctx.mode in ["hunt","menu"]:
  var night=clampf(m.sky(),0.,1.)
  var indoor=m.indoors(ctx.origin)
  var shut=.3 if inside() and not indoor else (.35 if indoor else 1.)
  gale=.8+.2*sin(now*.13)+.12*sin(now*.31+1.)
  for row in AIR.get(m.title,AIR["TEST MEADOW"]):
   want[row[0]]=lerpf(row[1],row[2],night)*shut*(gale if row[0] in ["bed_forest","bed_field","bed_wind"] else 1.)
  # High places and fast rides are windy.
  if ctx.origin.y-0.>9. and not m.hub: want["bed_wind"]=maxf(want.get("bed_wind",0.),.8)
  if m.home and m.frost!=null and m.frost.blow>0.:
   var b=m.frost.blow*lerpf(1.,.4,m.frost.roof)
   want["bed_wind"]=maxf(want.get("bed_wind",0.),2.*b)
   want["rush_air"]=1.1*b
  if m.home and m.frost!=null and m.frost.seated(): want["rush_air"]=maxf(want.get("rush_air",0.),clampf(m.frost.ride.v.length()/18.,0.,1.2))
  var L=ctx.lowland
  if L.trucks.me and L.trucks.riding() and L.trucks.me.has("root"):
   want["rush_air"]=smoothstep(5.,20.,absf(L.trucks.me.speed))*(.5 if inside() else 1.1)
  if L.puppet and is_instance_valid(L.puppet.root): want["rush_air"]=.5
  if m.get("riding") and m.riding: want["rotor_in"]=1.4
  if m!=map_seen: arrive(m)
  one_shots(m,night,dt,indoor)
 for id in beds: bed(id,want.get(id,0.),dt)
 for id in want:
  if not beds.has(id): bed(id,want[id],dt)
 for row in fires:
  if is_instance_valid(row): fade(row,1.,dt)

# New map: give its fires and ponds a voice.
func arrive(m):
 map_seen=m
 fires=[]
 for n in ctx.world.find_children("*","MeshInstance3D",true,false):
  if n.get_meta("id","")=="flame": fires.append(attach("fire",n,3.2,34.,"Landscape",-20.))
 if m.title in ["TEST MEADOW","HIGH PORCH","HOG COUNTRY","BRISTLE RIDGE","NIGHT RIDGE"] and fires.is_empty() and is_instance_valid(ctx.lowland.flame): fires.append(attach("fire",ctx.lowland.flame,3.2,34.,"Landscape",-20.))
 for w in m.water:
  var n=Node3D.new()
  ctx.world.add_child(n)
  n.position=Vector3(w[0].x,w[2],w[0].z)
  fires.append(attach("water",n,maxf(3.,w[1]*.4),w[1]+34.,"Landscape",-20.))

# Birds, crows, frogs and far away things, each from somewhere.
func one_shots(m,night,dt,indoor):
 if indoor: night=night
 var calm=now-rest.get("scare",-99.)
 bird_in-=dt
 odd_in-=dt
 var ear=listener()
 if ear==null: return
 var town=place() in ["city","yard"]
 var spot=func(a,b,up): return ear+Vector3.FORWARD.rotated(Vector3.UP,rng.randf()*TAU)*rng.randf_range(a,b)+Vector3.UP*up
 if bird_in<=0.:
  bird_in=rng.randf_range(3.5,11.)*(2.5 if town else 1.)
  if calm>6.:
   if night<.5: hear("bird",spot.call(9.,34.,rng.randf_range(3.,8.)),-3. if town else 0.)
   elif not town: hear("cricket",spot.call(3.,14.,-1.4))
 if odd_in<=0.:
  odd_in=rng.randf_range(14.,34.)
  if calm<8.: return
  match place():
   "city":
    if rng.randf()<.5: own_far("car_pass",-2.)
    elif rng.randf()<.5: hear("crow",spot.call(25.,60.,14.))
    else: hear("church",ear+Vector3(90,20,-60),-8.)
   "yard":
    if rng.randf()<.6: hear("creak",spot.call(10.,24.,6.),2.,.6)
    else: own_far("car_pass",-4.)
   "open":
    if m.title=="HARVEST FLATS" and rng.randf()<.45: hear("cow",spot.call(60.,120.,1.),-2.)
    elif night<.5: hear("crow",spot.call(25.,70.,10.))
   _:
    if m.water.size() and rng.randf()<.6:
     var w=m.water[0]
     hear("frog",Vector3(w[0].x,w[2],w[0].z)+Vector3.FORWARD.rotated(Vector3.UP,rng.randf()*TAU)*w[1]*.8)
    elif night<.6 and rng.randf()<.6: hear("crow",spot.call(25.,70.,12.))
    else: hear("creak",spot.call(6.,18.,5.),-2.,.8)

# A tick when the mouse comes onto another button.
func pointing():
 var under=null
 if Input.mouse_mode==Input.MOUSE_MODE_VISIBLE:
  var at=ctx.get_viewport().get_mouse_position()
  for b in ctx.buttons:
   if b[0].has_point(at):
    under=b[1]
    break
 if under!=null and under!=pointed: own("ui_move")
 pointed=under

# Flies find what has been lying about.
func flies(dt):
 fly_in-=dt
 if fly_in>0.: return
 fly_in=rng.randf_range(2.5,7.)
 for e in ctx.lowland.actors:
  if e.dead and e.age>8. and e.p.distance_to(ctx.origin)<9.:
   hear("fly",e.p+Vector3.UP*.6)
   return

func own_far(id,db):
 var v=own(id,db)
 if v: v.bus="Landscape"

# ---------------------------------------------------------------- every frame

func field_mix(dt):
 now+=dt if ctx.mode!="pause" else 0.
 if home!=null: pointing()
 if home==null: return
 var hush=ctx.mode=="pause"
 for row in pool:
  if row.v.stream_paused!=hush: row.v.stream_paused=hush
 if hush:
  still(true)
  return
 still(false)
 for row in plan.duplicate():
  row[0]-=dt
  if row[0]<=0.:
   plan.erase(row)
   if ctx.lowland.active(): row[1].call()
 var L=ctx.lowland
 if L.active() and L.map and is_instance_valid(ctx.world):
  body_noise(dt)
  creatures(dt)
  company(dt)
  trucks(dt)
  pieces()
  flies(dt)
 surroundings(dt)
 # Close blasts and lying in the dirt take the highs away.
 deaf=maxf(0.,deaf-dt)
 var dull=maxf(clampf(deaf/2.5,0.,1.),.62 if L.active() and L.map and L.down>0. and not L.map.hub else 0.)
 if dull<=0. and L.active() and L.map and not L.map.hub and ctx.mode=="hunt" and ctx.hp<25.: dull=.3*(1.-ctx.hp/25.)
 var aim=20500.*pow(.028,dull)
 muffle.cutoff_hz=lerpf(muffle.cutoff_hz,aim,1.-exp(-dt*(14. if aim<muffle.cutoff_hz else 2.5)))
 var i=AudioServer.get_bus_index("World")
 var on=muffle.cutoff_hz<17500.
 if AudioServer.is_bus_effect_enabled(i,0)!=on: AudioServer.set_bus_effect_enabled(i,0,on)

var stopped=false
func still(value):
 if stopped==value: return
 stopped=value
 if not is_instance_valid(ctx.world): return
 for v in ctx.world.find_children("*","AudioStreamPlayer3D",true,false): v.stream_paused=value
 for id in beds: beds[id].stream_paused=value

# Loose pieces tell when they come down: meat, wheels and sheet metal.
func pieces():
 for row in ctx.lowland.gibs:
  var b=row[0]
  if not is_instance_valid(b) or b.freeze: continue
  var v=b.linear_velocity.length()
  var was=b.get_meta("rush",0.)
  if was>2.6 and v<was*.72 and b.get_meta("hush",0.)<now:
   b.set_meta("hush",now+.28)
   var kind=b.get_meta("made","gib")
   var db=clampf((was-6.)*1.1,-6.,3.)
   if kind=="gib": hear("gib_land",b.global_position,db)
   elif kind=="wheel": hear("wheel_drop",b.global_position,db)
   else: hear("panel",b.global_position,db)
  b.set_meta("rush",maxf(v,was*.8) if v<was else v)

# Leaving a map: nothing may ring on.
func hush_all():
 plan.clear()
 map_seen=null
 fires=[]
 deaf=0.
 tired=0.
 for row in pool:
  row.v.stop()
  row.until=0.

# ---------------------------------------------------------------- names the oldest modules use

func field_cue(id,_rate=1.,db=0.,_pan=0.):
 own({"latch":"switch","panel":"door_shut","mechanism":"attach_on"}.get(id,"switch"),db+8.)
func play(id,_rate=1.,db=0.,_pan=0.):
 own({"metal":"attach_on","latch":"switch","panel":"mat","snap":"punch","shot":"gun_ak"}.get(id,"cloth"),db)
func location_sound(id,p,_rate=1.,db=0.,_radius=0.,_near=0.):
 hear({"metal":"hit_metal","latch":"switch","panel":"crash_small","mechanism":"crash_small","snap":"hit_flesh","rocket":"blast_big","blast":"blast_big","horn":"horn","boar":"hog_grunt","growl":"pack_growl"}.get(id,"hoof_mid"),p,db)
func impact_sound(p,_rate,db): hear("hit_flesh",p,db)
func cab_sound(_inside): own("door_shut")
func animal_call(p,_rate,db): hear("hog_grunt",p,db)
func hog_steps(_h,_previous,_dt): pass
func hoof_attack(p,_t,_kind,_remote=false): hear("ram",p)
