extends "res://systems/system.gd"

# Tools, explosives and their first-person animations.

const RPG_TIME=1.3

const FRAG_FUSE=4.0

const FRAG_RELEASE=Vector3(.103,.042,-.68)

func make_tool():
 ctx.weapon=ctx.group(ctx.cam)
 var grip="302e2a"
 var steel="35454a"
 var olive="5e683a"
 if ctx.slot==2:
  ctx.rod(ctx.weapon,Vector3(0,-.13,0),Vector3(0,.028,0),.044,grip)
  ctx.shape(ctx.weapon,Vector3(0,.023,0),Vector3(.052,.016,.107),steel)
  ctx.shape(ctx.weapon,Vector3(0,.136,0),Vector3(.016,.213,.059),"bac9c7")
  ctx.shape(ctx.weapon,Vector3(-.009,.139,.008),Vector3(.004,.193,.03),"67767e")
  var tip=ctx.rod(ctx.weapon,Vector3(0,.241,0),Vector3(0,.333,-.024),.062,"dce5e2",3)
  tip.scale.x=.016
  for i in 8: ctx.shape(ctx.weapon,Vector3(0,.045+i*.012,.03),Vector3(.016,.006,.011),steel)
 else:
  ctx.rod(ctx.weapon,Vector3(0,0,.33),Vector3(0,0,-.62),.128,olive)
  for z in [.23,.085,-.206,-.47,-.6]:
   ctx.rod(ctx.weapon,Vector3(0,0,z),Vector3(0,0,z-.036),.145,steel)
  for i in 6:
   ctx.shape(ctx.weapon,Vector3(0,.064,-.21-i*.045),Vector3(.038,.014,.018),"d8b65d")
  ctx.shape(ctx.weapon,Vector3(0,-.104,-.053),Vector3(.048,.123,.073),grip)
  ctx.shape(ctx.weapon,Vector3(0,.09,-.42),Vector3(.017,.065,.026),steel)
  ctx.rod(ctx.weapon,Vector3(0,0,-.636),Vector3(0,0,-.638),.108,"10181e")
  ctx.flash=ctx.group(ctx.weapon)
  ctx.rod(ctx.flash,Vector3(0,0,-.386),Vector3(0,0,-.641),.063,"3f484a")
  for z in [-.412,-.516,-.604]:
   ctx.rod(ctx.flash,Vector3(0,0,z),Vector3(0,0,z-.016),.074,"a88748")
  ctx.rod(ctx.flash,Vector3(0,0,-.625),Vector3(0,0,-.789),.166,olive)
  ctx.rod(ctx.flash,Vector3(0,0,-.789),Vector3(0,0,-1.027),.166,"808550",3)
  ctx.rod(ctx.flash,Vector3(0,0,-.774),Vector3(0,0,-.8),.17,"cea542")
 for i in 2:
  var p=Vector3(.02,-.068,0) if ctx.slot==2 else (Vector3(.018,-.11,-.05) if i else Vector3(-.047,-.074,-.38))
  if ctx.slot==2 and not i: p=Vector3(-.39,-.129,-.14)
  var glove=ctx.appearance.view_hand(ctx.weapon,p,i)
  glove.name="Grip"+str(i)
  var elbow=Vector3(.173 if i else -.487,-.296,.256)
  var sleeve=ctx.shape(ctx.weapon,Vector3.ZERO,Vector3.ONE,ctx.colors[ctx.data.look[0]],2)
  sleeve.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  ctx.limb(sleeve,elbow,elbow.lerp(p,.47),.135)
  var wrist=ctx.shape(ctx.weapon,Vector3.ZERO,Vector3.ONE,ctx.colors[ctx.data.look[0]],2)
  wrist.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  ctx.limb(wrist,elbow.lerp(p,.47),p,.094)
  if ctx.slot==3 and i==0:
   ctx.shape(ctx.weapon,Vector3.ZERO,Vector3.ONE*.134,ctx.colors[ctx.data.look[0]],1).name="LauncherElbow"
   sleeve.name="LauncherSleeve"
   wrist.name="LauncherWrist"

func launcher_reload():
 var left=ctx.weapon.get_node("Grip0")
 var grip=Vector3(-.047,-.074,-.38)
 left.position=grip
 left.rotation=Vector3(.23,0,0)
 ctx.flash.transform=Transform3D.IDENTITY
 ctx.flash.visible=ctx.rockets>0
 if ctx.cd<=0. or ctx.rockets<=0: ctx.rpg_loading=false
 if not ctx.rpg_loading:
  ctx.weapon.set_meta("load_phase",0.)
  return
 var t=clampf(1.-ctx.cd/RPG_TIME,0.,1.)
 var previous=ctx.weapon.get_meta("load_phase",0.)
 ctx.weapon.set_meta("load_phase",t)
 var turn=smoothstep(.055,.32,t)*(1.-smoothstep(.782,1.,t))
 var seat=smoothstep(.56,.753,t)
 ctx.weapon.position=ctx.weapon.position.lerp(Vector3(.205,-.094,-.418),turn)
 ctx.weapon.rotation=ctx.weapon.rotation.lerp(Vector3(-.074,.79,-.21),turn)
 ctx.weapon.position+=ctx.weapon.basis.z*.024*sin(PI*seat)
 # Animate around the tail so it aligns with the muzzle before insertion.
 var low=ctx.weapon.transform.affine_inverse()*Vector3(-.34,-.58,-.49)
 var alignment=smoothstep(.24,.565,t)
 var socket=Vector3(0,0,-.386)
 var tail=(low+Vector3(.025,.072,.18)).lerp(socket+Vector3.FORWARD*.281,alignment)+Vector3.BACK*.281*seat
 ctx.flash.visible=t>.236
 ctx.flash.rotation=Vector3(.29,-.38,.14)*(1.-alignment)
 ctx.flash.position=tail-ctx.flash.basis*socket
 var hold=ctx.flash.transform*Vector3(-.039,-.071,-.69)
 left.position=grip.lerp(low,smoothstep(.09,.235,t)).lerp(hold,smoothstep(.235,.325,t))
 left.position=left.position.lerp(grip,smoothstep(.754,.918,t))
 left.position.y-=.074*sin(PI*smoothstep(.754,.918,t))
 left.rotation.z=-.96*smoothstep(.1,.32,t)*(1.-smoothstep(.76,.93,t))
 if ctx.party.sim_id==1:
  if previous<.26 and t>=.26: ctx.sound.play("latch",1.14,-7.)
  if previous<.575 and t>=.575: ctx.sound.play("metal",1.12,-6.)
  if previous<.748 and t>=.748: ctx.sound.play("metal",.79,-2.)

func tool_pose(dt,walk):
 ctx.lift=move_toward(ctx.lift,float(ctx.gps),dt*4)
 ctx.weapon.visible=ctx.lift<.99
 var cut=sin(PI*ctx.swing/.43)
 var jolt=ctx.recoil.model()
 if ctx.slot==2:
  ctx.weapon.position=Vector3(.21-.27*cut,-.17+.084*cut,-.395-.23*cut)
  ctx.weapon.rotation=Vector3(-.55-cut*.67,.72,.38+cut*.8)
 else:
  ctx.weapon.position=Vector3(.224,-.166+.19*smoothstep(.87,1.44,-ctx.pitch),-.35+jolt.x+.205*ctx.handling.down_crouch())
  ctx.weapon.rotation=Vector3(.025+jolt.y,.032+jolt.w,jolt.z)
  launcher_reload()
 ctx.weapon.position+=Vector3(.011*sin(ctx.stride),.011*cos(ctx.stride*2),.005*sin(ctx.stride*2))*walk
 ctx.weapon.position.y+=-ctx.lift*.78-.41*smoothstep(0.,.22,ctx.switch_time)

 if ctx.slot==3:
  var hand=ctx.weapon.get_node("Grip0").position
  var pose=ctx.handling.support_arm(ctx.weapon.transform*hand)
  var local=ctx.weapon.transform.affine_inverse()
  ctx.weapon.get_node("LauncherElbow").position=local*pose[1]
  ctx.limb(ctx.weapon.get_node("LauncherSleeve"),local*pose[0],local*pose[1],.135)
  ctx.limb(ctx.weapon.get_node("LauncherWrist"),local*pose[1],hand,.094)

func slash():
 ctx.cd=.46
 ctx.swing=.43
 ctx.sound.play("boot2",1.65,-1)
 # Without arms this is a headbutt.
 var power=100 if ctx.limbs.arms(ctx.lost) else 45
 var best=null
 var nearest=2.55
 var forward=-ctx.cam.global_basis.z
 if ctx.pvp.stab(forward): return
 if ctx.practice:
  for j in 45:
   if ctx.targets.target_shot(ctx.cam.position+forward*(.13+.053*j),power,"",forward): break
  return
 for h in ctx.hogs+ctx.bodies:
  var delta=h.n.to_global(ctx.CENTER)-ctx.cam.position
  var dist=delta.length()
  if dist<nearest and forward.dot(delta.normalized())>.57 and not ctx.terrain.obstruct(ctx.cam.position+delta*.5,.3):
   nearest=dist
   best=h
 if best!=null:
  var local=best.n.to_local(ctx.cam.position)
  var q=Vector3(0,.58,0)+(local-Vector3(0,.58,0)).normalized()*.33
  for j in 34:
   var test=best.n.to_local(ctx.cam.position+forward*(.2+j*.071))
   var zone=ctx.anatomy.hit_zone(best,test)
   if zone!="":
    ctx.anatomy.injure(best,ctx.carcasses.rest_hit(best,test,zone),power,zone,forward)
    return
  ctx.anatomy.injure(best,q,power,"body",forward)

func deploy_charge(kind):
 if ctx.puppet!=null or ctx.limbs.arms(ctx.lost)==0: return
 if ctx.gps or ctx.switch_time>0 or ctx.utility_cd>0 or ctx.charge_kind!="": return
 if kind=="rocket":
  release_charge(kind)
  return
 if ctx.seat or ctx.climb>0 or ctx.gun_side or ctx.feeding or ctx.carried>=0 or ctx.reload_time>0 or ctx.party.busy(ctx.party.sim_id): return
 if kind=="frag" and ctx.grenades<=0:
  ctx.say("NO GRENADES")
  return
 if kind=="mine":
  var forward=-ctx.cam.global_basis.z
  ctx.charge_target=ctx.origin+Vector3(forward.x,0,forward.z).normalized()*1.35
  if ctx.mines<=0 or ctx.terrain.obstruct(ctx.charge_target,.49) or ctx.vehicles.truck_blocked(ctx.charge_target) or ctx.in_bed or ctx.vertical!=0:
   ctx.say("NO MINES" if not ctx.mines else "FIND OPEN GROUND")
   return
  ctx.charge_target=ctx.terrain.on_surface(ctx.charge_target)+Vector3.UP*.052
 ctx.charge_kind=kind
 ctx.charge_time=0.
 ctx.charge_released=false
 ctx.frag_age=0.

func release_charge(kind,drop=false):
 var p=ctx.cam.position
 var dir=-ctx.cam.global_basis.z
 var v=Vector3.ZERO
 var fuse=0.
 var n=ctx.group(ctx.world)
 var olive="59623c"
 if kind=="mine":
  p=ctx.charge_target
  if not ctx.mines or ctx.terrain.obstruct(p,.49) or ctx.vehicles.truck_blocked(p) or ctx.in_bed or ctx.vertical!=0:
   ctx.say("NO MINES" if not ctx.mines else "FIND OPEN GROUND")
   n.queue_free()
   return
  ctx.mines-=1
  ctx.mine_count+=1
  p.y=ctx.terrain.on_surface(p).y+.052
  charge_model(n,"mine")
  n.basis=mine_basis(p,ctx.origin)
  fuse=.85
  ctx.say("MINE PLACED   /   RED = ARMED",1.4)
 elif kind=="frag":
  if not ctx.grenades:
   ctx.say("NO GRENADES")
   n.queue_free()
   return
  ctx.grenades-=1
  charge_model(n,"frag")
  p=ctx.cam.to_global(frag_position(ctx.charge_time/ctx.FRAG_DURATION) if drop else FRAG_RELEASE)
  v=Vector3.ZERO if drop else dir*16+Vector3.UP*4+ctx.speed*.36
  fuse=maxf(0.,ctx.FRAG_PIN+FRAG_FUSE-ctx.frag_age)
 else:
  if not ctx.rockets:
   ctx.say("RPG EMPTY")
   n.queue_free()
   return
  ctx.rockets-=1
  ctx.rpg_loading=ctx.rockets>0
  ctx.cd=RPG_TIME
  ctx.flash.hide()
  if ctx.party.sim_id==1: ctx.recoil.shot(ctx.recoil.ROCKET)
  v=dir*48
  fuse=4.
  ctx.shape(n,Vector3.ZERO,Vector3(.135,.135,.47),olive,1)
  ctx.shape(n,Vector3.BACK*.28,Vector3(.122,.122,.37),"ffcf66",1)
  ctx.party.report_shot(-2,false,p)
  ctx.herd.noise(56)
 ctx.utility_cd=.54
 n.position=p
 if kind=="rocket": n.look_at(p+v)
 ctx.ordnance.append({"shooter":ctx.party.sim_id,"n":n,"v":v,"kind":kind,"fuse":fuse,"trail":0.})

func explosives(dt):
 for bomb in ctx.ordnance.duplicate():
  bomb.fuse-=dt
  var n=bomb.n
  var rocket=bomb.kind=="rocket"
  if bomb.kind=="frag" and bomb.fuse<=0.:
   detonate(bomb)
   continue
  var trigger=false
  if bomb.kind=="mine":
   if bomb.has("chain"):
    bomb.chain-=dt
    trigger=bomb.chain<=0.
   if bomb.fuse<=0:
    if bomb.fuse+dt>0: n.get_node("Lamp").material_override=ctx.primitive_mesh("ff3621",1).material
    if ctx.vehicles.truck_blocked(n.position,.06): trigger=true
    for guest in ctx.party.guests.values():
     if guest.hp>0 and guest.origin.distance_to(n.position)<.56: trigger=true
    var offset=ctx.origin-n.position
    if ctx.hp>0 and absf(offset.y)<.39 and Vector2(offset.x,offset.z).length()<.56: trigger=true
    if ctx.city.active():
     for e in ctx.gunmen.list:
      if ctx.gunmen.live(e) and e.origin.distance_to(n.position)<.7: trigger=true
    for h in ctx.hogs:
     if h.n.position.distance_to(n.position)<2.15:
      trigger=true
      break
  else:
   bomb.v.y-=(2.8 if rocket else 14.)*dt
   var steps=maxi(1,ceili(bomb.v.length()*dt/.15))
   for j in steps:
    var p=n.position+bomb.v*dt/steps
    if ctx.terrain.obstruct(p,.36) or ctx.vehicles.hits_truck(p) or (not ctx.practice and ctx.repairs.wheel_contact(p)>=0):
     if rocket: trigger=true
     else: bomb.v*=-.35
     break
    n.position=p
    if p.y<ctx.terrain.floor_at(p)+.087:
     n.position.y=ctx.terrain.floor_at(p)+.087
     if rocket: trigger=true
     else:
      bomb.v*=Vector3(.66,-.34,.66)
      if abs(bomb.v.y)<.8: bomb.v.y=0
     break
    if rocket:
     if ctx.pvp.trace(p-bomb.v*dt/steps,p,bomb.get("shooter",1),.07): trigger=true
     if ctx.practice and ctx.targets.target_zone(p)>=0: trigger=true
     for h in ctx.hogs+ctx.bodies:
      if h.n.to_global(ctx.CENTER).distance_to(p)<.716*h.s:
       trigger=true
       break
    if trigger: break
   if rocket:
    bomb.trail-=dt
    if bomb.trail<=0:
     bomb.trail=.036
     ctx.fx.append([ctx.shape(ctx.world,n.position,Vector3.ONE*.22,"858278",1),.34,Vector3.UP*1.52])
   else: n.rotate_x(dt*bomb.v.length())
   trigger=trigger or bomb.fuse<=0
  if trigger: detonate(bomb)

func hit_mine(p):
 for bomb in ctx.ordnance:
  if bomb.kind!="mine": continue
  var d=p-bomb.n.position
  if d.y>=-.075 and d.y<=.128 and d.x*d.x+d.z*d.z<=.0676:
   detonate(bomb)
   return true
 return false

func detonate(bomb):
 if bomb not in ctx.ordnance: return
 ctx.ordnance.erase(bomb)
 if bomb.kind=="mine": ctx.mine_count-=1
 explode(bomb.n.position,bomb.kind,bomb.get("shooter",1))
 bomb.n.queue_free()

func explode(p,kind,shooter=0):
 if kind!="wreck": ctx.party.relay("blast",[p,kind])
 var radius={"wreck":12.,"rocket":9.,"mine":6.,"frag":7.5}[kind]
 var power={"wreck":640.,"rocket":690.,"mine":475.,"frag":360.}[kind]
 var distance=ctx.origin.distance_to(p)
 var wreck=kind=="wreck"
 ctx.sound.location_sound("rocket" if wreck else kind,p,.73 if wreck else 1.,-5.,235.,16.)
 ctx.sound.location_sound("blast",p,.61 if wreck else .76,-13.,160.,14.)
 if wreck: ctx.sound.location_sound("mechanism",p,.48,-8.,90.,10.)
 if distance<35.: ctx.field_duck=1.
 if not ctx.party.active or ctx.party.hosting:
  ctx.herd.noise(78)
  if ctx.practice: ctx.targets.target_blast(p,radius,power)
  elif kind!="wreck" and is_instance_valid(ctx.truck): ctx.repairs.truck_blast(p,radius,power)
 var light=OmniLight3D.new()
 ctx.world.add_child(light)
 light.position=p+Vector3.UP*.53
 light.light_color=Color("ffa633")
 light.omni_range=15
 light.light_energy=9
 var tw=light.create_tween()
 tw.tween_property(light,"light_energy",0.,.38)
 tw.tween_callback(light.queue_free)
 for i in 24:
  var smoky=i>10
  var c=["ffcf66","ed6823","ffae34"][i%3] if not smoky else ["534e48","807569","393735"][i%3]
  var n=ctx.shape(ctx.world,p,Vector3.ONE*randf_range(.35,1.6),c,1)
  var v=Vector3(randf_range(-1,1),randf_range(.2,1.45),randf_range(-1,1)).normalized()
  ctx.fx.append([n,randf_range(.53,1.1) if smoky else randf_range(.11,.31),v*(6 if smoky else 14)])
 if ctx.party.active and not ctx.party.hosting: return
 for peer_id in ctx.party.guests:
  var guest=ctx.party.guests[peer_id]
  if guest.hp<=0: continue
  var delta=guest.origin-p
  var impulse=1.-delta.length()/radius
  if impulse>0:
   ctx.party.eject(guest)
   if kind!="wreck":
    guest.hp-=roundi((39. if kind=="mine" else 56.)*impulse)
    guest.hurt=.44
    ctx.limbs.blast(peer_id,p,impulse)
    ctx.pvp.report(shooter,peer_id,guest.origin+Vector3.UP,guest.hp<=0)
   if not ctx.party.care.has(peer_id):
    guest.speed+=delta.normalized()*impulse*15.
    guest.vertical=impulse*12.
 if ctx.hp>0 and distance<radius:
  var strength=1.-distance/radius
  if kind!="wreck":
   ctx.hp-=roundi((39. if kind=="mine" else 56.)*strength)
   ctx.hurt=.44
   ctx.limbs.blast(1,p,strength)
   ctx.pvp.report(shooter,1,ctx.origin+Vector3.UP,ctx.hp<=0)
  if not ctx.party.care.has(1): ctx.ragdoll.throw_player(p,kind,strength)
 if ctx.city.active() and kind!="wreck": ctx.gunmen.blast(p,radius,{"rocket":190.,"mine":170.,"frag":170.}[kind],shooter)
 for piece in ctx.debris:
  var delta=piece.global_position-p
  if delta.length()<radius:
   piece.sleeping=false
   piece.linear_velocity=(piece.linear_velocity+(delta.normalized()+Vector3.UP*.63)*7*(1.-delta.length()/radius)).limit_length(11.)
 for h in ctx.hogs+ctx.bodies:
  var q=h.n.to_local(p)
  var center=Vector3(0,.58,0)
  var d=(center-q).length()*h.s
  if d<radius:
   var point=center+(q-center).normalized()*.28
   ctx.anatomy.injure(h,point,power*(1.-d/radius),"blast",(h.n.to_global(center)-p).normalized(),"",-1,shooter)
 for b in ctx.ordnance:
  if b.kind=="mine" and b.n.position.distance_to(p)<radius*.62:
   if not b.has("chain"): b.chain=.16
 ctx.pvp.flush()

func mine_basis(p,feet):
 var x=Vector3(.16,0,0)
 var z=Vector3(0,0,.16)
 var normal=Vector3(ctx.terrain.floor_at(p-x)-ctx.terrain.floor_at(p+x),.32,ctx.terrain.floor_at(p-z)-ctx.terrain.floor_at(p+z)).normalized()
 var front=Vector3(p.x-feet.x,0,p.z-feet.z)
 if front.length_squared()<.001: front=Vector3.FORWARD
 return Basis.looking_at(front.slide(normal).normalized(),normal)

func charge_model(n,kind):
 if kind=="mine":
  ctx.shape(n,Vector3.ZERO,Vector3(.48,.11,.48),"59623c",2)
  ctx.shape(n,Vector3.UP*.066,Vector3(.37,.034,.37),"242c26",2)
  ctx.shape(n,Vector3.UP*.099,Vector3.ONE*.068,"ffcf66",1).name="Lamp"
  for j in 8:
   var edge=Vector3.RIGHT.rotated(Vector3.UP,j*PI/4.)*.209
   ctx.shape(n,edge+Vector3.UP*.054,Vector3(.026,.017,.026),"ac9e70",2)
 else:
  ctx.shape(n,Vector3.ZERO,Vector3(.145,.188,.145),"59623c",1)
  ctx.shape(n,Vector3.UP*.084,Vector3(.062,.058,.074),"222e34")
  ctx.shape(n,Vector3.ZERO,Vector3(.15,.03,.15),"dea847",2)
  for d in [-1,1]:
   ctx.shape(n,Vector3.UP*.045*d,Vector3(.128,.009,.128),"3f492b",2)
  ctx.shape(n,Vector3(.021,.114,0),Vector3(.106,.013,.038),"677279")
  ctx.shape(n,Vector3(.076,.045,0),Vector3(.014,.151,.036),"677279").rotation.z=.14

func clear_charge():
 ctx.charge_kind=""
 if not is_instance_valid(ctx.charge_view): return
 for child in ctx.charge_view.get_meta("restore"):
  if is_instance_valid(child): child.show()
 ctx.charge_view.hide()
 ctx.charge_view.queue_free()
 ctx.charge_view=null

func build_charge_view():
 var restore=[]
 for child in ctx.cam.get_children():
  if child.visible:
   restore.append(child)
   child.hide()
 ctx.charge_view=ctx.group(ctx.cam)
 ctx.charge_view.set_meta("restore",restore)
 var prop=ctx.group(ctx.charge_view)
 prop.name="Item"
 charge_model(prop,ctx.charge_kind)
 if ctx.charge_kind=="frag":
  var pin=ctx.group(ctx.charge_view)
  pin.name="Pin"
  ctx.rod(pin,Vector3(.032,0,0),Vector3(.112,0,0),.007,"c4c9bd")
  for i in 12:
   ctx.rod(pin,Vector3.RIGHT.rotated(Vector3.BACK,i*TAU/12.)*.033,Vector3.RIGHT.rotated(Vector3.BACK,(i+1)*TAU/12.)*.033,.007,"e3debd")
 for j in 2:
  ctx.appearance.view_hand(ctx.charge_view,Vector3.ZERO,j).name="Hand"+str(j)
  ctx.shape(ctx.charge_view,Vector3.ZERO,Vector3.ONE,ctx.colors[ctx.data.look[0]],2).name="Upper"+str(j)
  ctx.shape(ctx.charge_view,Vector3.ZERO,Vector3.ONE,ctx.colors[ctx.data.look[0]],2).name="Lower"+str(j)

func charge_arm(j,p,rotation):
 for tag in ["Hand","Upper","Lower"]: ctx.charge_view.get_node(tag+str(j)).visible=not ctx.limbs.missing(ctx.lost,j)
 var hand=ctx.charge_view.get_node("Hand"+str(j))
 hand.position=p
 hand.rotation=rotation
 var d=j*2.-1.
 var shoulder=Vector3(.255*d,-.32,.095)
 var elbow=shoulder.lerp(p,.47)+Vector3((.097+.034*smoothstep(.06,.4,-p.z))*d,-.127,.028)
 ctx.limb(ctx.charge_view.get_node("Upper"+str(j)),shoulder,elbow,.136)
 ctx.limb(ctx.charge_view.get_node("Lower"+str(j)),elbow,p,.094)

func frag_position(t):
 var pos=Vector3(.23,-.53,-.29).lerp(Vector3(.074,-.084,-.425),smoothstep(0.,.22,t))
 pos=pos.lerp(Vector3(.283,.048,-.32),smoothstep(.575,.647,t))
 return pos.lerp(FRAG_RELEASE,smoothstep(.647,.737,t))

func charge_tick(dt):
 var authoritative=not ctx.party.active or ctx.party.hosting
 var mine=ctx.charge_kind=="mine"
 var duration=ctx.MINE_DURATION if mine else ctx.FRAG_DURATION
 var release=.66 if mine else .737
 if authoritative:
  var next=ctx.charge_time+dt
  if not mine and not ctx.charge_released:
   # Freeze the hand pose only. The host keeps counting down the live fuse.
   if ctx.charge_time<=ctx.FRAG_HOLD and ctx.key(KEY_G): next=minf(next,ctx.FRAG_HOLD)
   var to_release=duration*release-ctx.charge_time
   var step=dt if next<duration*release else minf(dt,to_release)
   ctx.frag_age+=step
   if ctx.frag_age>=ctx.FRAG_PIN+FRAG_FUSE:
    ctx.charge_time=minf(next,ctx.charge_time+step)
    release_charge("frag",true)
    clear_charge()
    return
  ctx.charge_time=next
 var t=clampf(ctx.charge_time/duration,0.,1.)
 if ctx.party.sim_id==1:
  if not is_instance_valid(ctx.charge_view): build_charge_view()
  var last=ctx.charge_view.get_meta("phase",0.)
  ctx.charge_view.set_meta("phase",t)
  var item=ctx.charge_view.get_node("Item")
  item.visible=t<release
  ctx.cam.fov=lerpf(ctx.cam.fov,76.,smoothstep(0.,.16,t))
  if mine:
   var lean=smoothstep(.08,.61,t)*(1.-smoothstep(.716,1.,t))
   var target=ctx.charge_target-ctx.origin
   var forward=Vector3(target.x,0,target.z).normalized()
   var eye=ctx.origin+forward*.71+Vector3.UP*.81
   ctx.cam.position=ctx.cam.position.lerp(eye,lean)
   ctx.cam.basis=ctx.cam.basis.slerp(Basis.looking_at(ctx.charge_target-eye,Vector3.UP),lean)
   var place=ctx.cam.global_transform.affine_inverse()*Transform3D(mine_basis(ctx.charge_target,ctx.origin),ctx.charge_target)
   var arrive=smoothstep(.29,release,t)
   var lift=smoothstep(0.,.27,t)
   var start=Transform3D(Basis(Vector3.RIGHT,.51),Vector3(0,lerpf(-.68,-.193,lift),-.57))
   item.transform=start.interpolate_with(place,arrive)
   var withdraw=smoothstep(.67,.91,t)
   for j in 2:
    var d=j*2.-1.
    var palm=item.transform*Vector3(.237*d,.008,0.)
    palm+=Vector3(.077*d,.044,.01)*sin(PI*withdraw)
    charge_arm(j,palm.lerp(Vector3(.31*d,-.55,-.23),withdraw),Vector3(.34,0,0))
   if last<release and t>=release: ctx.sound.play("panel",1.18,-5)
  else:
   var draw=smoothstep(.575,.647,t)
   var throw_arm=smoothstep(.647,release,t)
   var pull=smoothstep(.302,.448,t)
   var rest=Vector3(.074,-.084,-.425)
   item.position=frag_position(t)
   item.rotation.z=-.18-.64*draw+.56*throw_arm
   var pin=ctx.charge_view.get_node("Pin")
   var start=Transform3D(Basis(Vector3.BACK,-.18),rest)*Vector3(-.078,.091,0.)
   pin.position=(item.transform*Vector3(-.078,.091,0.)).lerp(start+Vector3(-.205,.041,.065),pull)
   pin.position+=Vector3(-.21,-.61,.04)*smoothstep(.46,.568,t)
   pin.visible=t<.568
   var grab=smoothstep(.115,.304,t)
   var left=Vector3(-.31,-.45,-.32).lerp(pin.position+Vector3(-.051,-.026,.012),grab)
   charge_arm(0,left,Vector3(.24,.12,-1.08*grab))
   var right=item.transform*Vector3(.056,-.045,.023)
   right=right.lerp(Vector3(-.058,-.088,-.6),smoothstep(release,.823,t))
   right=right.lerp(Vector3(.18,-.55,-.24),smoothstep(.823,1.,t))
   charge_arm(1,right,Vector3(.26+1.03*throw_arm,-.32,.39*draw))
   if last<.448 and t>=.448: ctx.sound.play("metal",1.63,-4)
   if last<release and t>=release: ctx.sound.play("latch",1.55,-5)
 if not authoritative: return
 if t>=release and not ctx.charge_released:
  ctx.charge_released=true
  release_charge(ctx.charge_kind)
 if t>=1.: clear_charge()
