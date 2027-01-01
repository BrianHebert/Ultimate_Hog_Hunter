extends "res://systems/system.gd"

# Firing, traces, projectile travel, impacts and laser alignment.

const TRACER_LIFETIME=.025

func fire():
 if ctx.charge_kind!="" or (not ctx.practice and ctx.key(KEY_H) and ctx.repairs.can_rebuild()): return
 if ctx.feeding or ctx.party.busy(ctx.party.sim_id): return
 if ctx.gun_side:
  ctx.turrets.rotary_fire()
  return
 if ctx.carried>=0 or ctx.seat==1 or (ctx.seat==-1 and (ctx.chase or ctx.slot>=2)) or ctx.climb>0: return
 if ctx.puppet!=null: return
 if ctx.limbs.arms(ctx.lost)==0:
  ctx.limbs.headbutt()
  return
 if ctx.slot<2 and ctx.selected==6 and ctx.reload_time>0.:
  if ctx.twin_live and ctx.twin_stop<0.:
   ctx.twin_stop=clampf(1.-ctx.reload_time/ctx.guns[6][7],0.,1.)
   ctx.reload_time=maxf(ctx.cd,ctx.TWIN_CLOSE)
  return
 if ctx.slot<2 and ctx.selected==1 and ctx.reload_time>0. and ctx.ammo>0 and ctx.magnum_missing>0 and ctx.magnum_missing<6:
  if ctx.magnum_stop<0.:
   ctx.magnum_stop=clampf(1.-ctx.reload_time/ctx.handling.magnum_time(),0.,1.)
   ctx.reload_time=maxf(ctx.cd,ctx.MAGNUM_CLOSE)
  return
 if ctx.slot<2 and ctx.selected in [5,7] and ctx.reload_time>0. and ctx.ammo>0 and ctx.cd<=0.:
  ctx.reload_time=0.
  ctx.handling.hands(0.,0.)
 if ctx.cd>0 or ctx.reload_time>0 or ctx.gps or ctx.lift>.01 or ctx.switch_time>0: return
 if ctx.slot==2:
  ctx.utilities.slash()
  return
 if ctx.slot==3:
  ctx.utilities.deploy_charge("rocket")
  return
 if ctx.ammo<=0:
  ctx.handling.reload_start()
  return
 var g=ctx.guns[ctx.selected]
 var muzzle_x=0.
 if ctx.selected==6:
  ctx.handling.sync_twin()
  var barrel_bit=1 if ctx.twin_live&1 else 2
  muzzle_x=-.032 if barrel_bit==1 else .032
  ctx.twin_live&=~barrel_bit
  ctx.twin_spent|=barrel_bit
 ctx.ammo-=1
 if ctx.level_id==ctx.farm.LEVEL: ctx.cartridges[ctx.slot]-=1
 ctx.cd=g[4]
 if ctx.selected in [5,7]:
  ctx.weapon.set_meta("cycling",true)
  ctx.weapon.set_meta("spent",true)
 var spread=ctx.recoil.spread(.015 if ctx.ads<.8 else .0012,ctx.ads)*(1.-ctx.profile.kit()[0]*.29)
 ctx.recoil.warm(ctx.selected)
 # The scope overlay is centered on the camera. A rail laser must not
 # move the scoped firing line down by the sight-to-bore offset.
 var scoped=ctx.ads>.86 and ctx.profile.kit()[3]==2
 var axes=ctx.weapon.global_basis if ctx.profile.kit()[0] and not scoped else ctx.cam.global_basis
 var barrel_tip=ctx.weapon.to_global(Vector3(muzzle_x,.022 if ctx.selected==0 else .01,-ctx.barrel))
 var muzzle=barrel_tip if ctx.profile.kit()[0] and not scoped else ctx.cam.position
 var blocked=(ctx.profile.kit()[0] or ctx.seat==-1) and blocked_before(barrel_tip if ctx.profile.kit()[0] else muzzle)
 if blocked: burst(ctx.cam.position.lerp(muzzle,.48),"bb9761")
 var stray=ctx.limbs.shot_offset()
 for pellet in (0 if blocked else (8 if ctx.selected in [6,7] else 1)):
  var offset=Vector2(randf_range(-spread,spread),randf_range(-spread,spread))
  offset+=stray
  if pellet>0: offset+=Vector2.from_angle(pellet*TAU/7+randf_range(-.25,.25))*randf_range(.013,.041)
  var dir=(-axes.z+axes.x*offset.x+axes.y*offset.y).normalized()
  var n=ctx.shape(ctx.world,muzzle,Vector3(.014,.014,.42),"ffcf66")
  n.look_at(n.position+dir)
  ctx.rounds.append({"shooter":ctx.party.sim_id,"n":n,"v":dir*g[5],"age":0.,"damage":g[2],"cartridge":ctx.profile.cartridge_name(),"gun_id":ctx.selected,"from":ctx.cam.position})
 if ctx.party.sim_id==1: ctx.recoil.shot(ctx.selected,signf(muzzle_x))
 if ctx.selected==6: ctx.flash.position.x=muzzle_x
 ctx.flash.visible=not ctx.profile.kit()[2]
 ctx.party.report_shot(ctx.selected,ctx.profile.kit()[2]!=0,barrel_tip)
 if not ctx.profile.kit()[2]: ctx.herd.noise(44)

func burst(p,c):
 for i in 6:
  var n=ctx.shape(ctx.world,p,Vector3.ONE*randf_range(.027,.092),c)
  ctx.fx.append([n,.42,Vector3(randf_range(-2,2),randf_range(1,3),randf_range(-2,2))])

func trace_flight(a,b):
 if a.distance_squared_to(b)<.000001: return
 var streak=ctx.shape(ctx.world,(a+b)*.5,Vector3(.039,.039,a.distance_to(b)),"6dff65")
 streak.look_at(b,Vector3.UP if absf((b-a).normalized().y)<.99 else Vector3.RIGHT)
 streak.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 var mat=streak.mesh.material.duplicate()
 mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
 mat.albedo_color=Color("76ff70")
 streak.material_override=mat
 ctx.lights.bloom_card(streak,false)
 # Reuse the previous segment's light as the bullet travels. Replicated
 # flight segments follow this same path on the receiving clients.
 var pulse=null
 for k in range(ctx.tracer_segments.size()-1,-1,-1):
  var tail=ctx.tracer_segments[k]
  if tail.has("pulse") and tail.tip.distance_squared_to(a)<.0001:
   pulse=tail.pulse
   tail.erase("pulse")
   break
 if pulse==null:
  pulse=OmniLight3D.new()
  ctx.world.add_child(pulse)
  pulse.light_color=Color("61ff49")
  pulse.omni_range=5.5
  pulse.omni_attenuation=1.65
  pulse.light_volumetric_fog_energy=.32
 pulse.global_position=b
 pulse.light_energy=5.
 ctx.tracer_segments.append({"node":streak,"age":0.,"tip":b,"pulse":pulse})

# Hogs stop more of a round than people do, by kind: Forager, Pack Hunter, Titan.
const HOG_RESIST=[1.15,1.3,2.4]
const LIMB_RESIST=.5

# A round has gone into a body. True if it comes out the far side, weaker.
func pierce(b,resist,marks):
 var row=ctx.PIERCE.get(b.cartridge,[0.,0])
 var left=pow(row[0],resist)
 b.passed=b.get("passed",0)+1
 if b.passed>row[1] or b.damage*left<4.: return false
 b.damage*=left
 # Speed drops once this frame's path is done, which keeps that path straight.
 b.slow=b.get("slow",1.)*sqrt(left)
 b.through.append_array(marks)
 return true

func hunter_distance(hunter,previous,end,stop_sq):
 if hunter.is_empty(): return INF
 var at=maxf(0.,(hunter.point-previous).dot((end-previous).normalized()))
 return INF if at*at>stop_sq else at

func ballistics(dt):
 var batch=not ctx.practice and ctx.rounds.size()>1 and is_instance_valid(ctx.truck)
 var panel_cache=[]
 if batch: ctx.damage_rig.batching=true
 for i in range(ctx.tracer_segments.size()-1,-1,-1):
  var trail=ctx.tracer_segments[i]
  trail.age+=dt
  if trail.age>=TRACER_LIFETIME:
   if trail.has("pulse"): trail.pulse.queue_free()
   trail.node.queue_free()
   ctx.tracer_segments.remove_at(i)
  else:
   trail.node.material_override.albedo_color.a=1.-smoothstep(.006,TRACER_LIFETIME,trail.age)
   trail.node.get_child(0).material_override.set_shader_parameter("fade",trail.node.material_override.albedo_color.a)
 for b in ctx.rounds.duplicate():
  var previous=b.n.position
  # Everyone this round already went through, so nobody is hit twice.
  if not b.has("through"): b.through=[]
  b.age+=dt
  var correction=Vector3.UP*4.905*dt if b.has("mounted") else Vector3.ZERO
  b.v.y-=9.81*dt
  var targets=[]
  var end=b.n.position+(b.v+correction)*dt
  var skull_hits={}
  for h in ctx.hogs+ctx.bodies:
   var center=h.n.to_global(ctx.CENTER)
   if center.distance_squared_to(Geometry3D.get_closest_point_to_segment(center,b.n.position,end))<4.:
    targets.append(h)
    if h.t==0 and h.has("neck") and not h.head_lost and b.cartridge in [".338 Lapua","12 ga Buckshot"]:
     var fraction=ctx.anatomy.fallen_head_contact(h,previous,end)
     if fraction<=1.: skull_hits[h.n]=fraction
  if not ctx.debris.is_empty():
   var from=b.n.position
   var query=PhysicsRayQueryParameters3D.create(from,end,4)
   var result=ctx.get_world_3d().direct_space_state.intersect_ray(query)
   if not result.is_empty():
    var loose=result.collider
    loose.sleeping=false
    loose.linear_velocity=(loose.linear_velocity+b.v.normalized()*minf(7.,b.damage*.05)).limit_length(10.)
    loose.angular_velocity+=Vector3(4,-3,8)
  var contact=ctx.targets.range_trace(b.n.position,end,b.through) if ctx.practice else {}
  var wall=obstacle_hit(previous,end)
  var stop_sq=previous.distance_squared_to(wall.position) if wall else INF
  # Start the first step at the eye so a barrel poking past a hunter still hits.
  var hunter=ctx.pvp.trace(b.get("from",previous),end,b.get("shooter",1),0.,b.through)
  var hunter_at=hunter_distance(hunter,previous,end,stop_sq)
  b.erase("from")
  var steps=ceili(b.v.length()*dt/.073)
  for i in steps:
   b.n.position+=(b.v+correction)*dt/steps
   var p=b.n.position
   # Stop at the actual surface before the next sample can enter the soil.
   var progress=float(i+1)/steps
   for node in skull_hits:
    if skull_hits[node]<=progress:
     progress=skull_hits[node]
     p=previous.lerp(end,progress)
   var hit=false
   if ctx.mine_count>0 and ctx.utilities.hit_mine(p):
    hit=true
   elif not contact.is_empty() and (i+1)>=contact.fraction*steps:
    contact.actor.contact=contact.node
    ctx.targets.apply_range_hit(contact.actor,contact.zone,contact.point,b.damage,b.cartridge,b.v.normalized(),b.get("shooter",1))
    hit=not pierce(b,1. if contact.zone<2 else LIMB_RESIST,[contact.actor.rig])
    if not hit: contact=ctx.targets.range_trace(previous,end,b.through)
   elif previous.distance_to(p)>=hunter_at:
    # A gunman who drops here leaves a body on the same rig.
    var marks=[hunter.id]
    if hunter.id<0: marks.append(ctx.gunmen.entry(hunter.id).rig)
    ctx.pvp.shoot(hunter,b)
    hit=not pierce(b,LIMB_RESIST if hunter.zone in ["arm","leg"] else 1.,marks)
    if not hit:
     hunter=ctx.pvp.trace(previous,end,b.get("shooter",1),0.,b.through)
     hunter_at=hunter_distance(hunter,previous,end,stop_sq)
   elif p.y<ctx.terrain.floor_at(p) or (ctx.terrain.obstruct(p,.317) if at_range() else previous.distance_squared_to(p)>=stop_sq) or (not ctx.practice and ctx.repairs.truck_shot(p,b,panel_cache)):
    hit=true
    burst(p,"bb9761")
   elif b.age>2: hit=true
   else:
    for h in targets:
     if h.n.global_position.distance_squared_to(p)>10 or h.n in b.through: continue
     var q=h.n.to_local(p)
     var zone="head" if skull_hits.get(h.n,INF)<=progress else ctx.anatomy.hit_zone(h,q)
     if zone!="":
      ctx.anatomy.injure(h,ctx.carcasses.rest_hit(h,q,zone),b.damage,zone,b.v.normalized(),b.cartridge,b.get("gun_id",-1),b.get("shooter",1))
      hit=not pierce(b,HOG_RESIST[h.t]*(LIMB_RESIST if zone=="leg" else 1.),[h.n])
      break
   if hit:
    b.n.queue_free()
    ctx.rounds.erase(b)
    break
  if b.has("slow"):
   b.v*=b.slow
   b.erase("slow")
  if b.get("green",false):
   trace_flight(previous,b.n.position)
   if ctx.party.active and ctx.party.hosting: ctx.party.tracer.rpc(ctx.party.round_id,previous,b.n.position)
 if batch: ctx.damage_rig.flush()
 ctx.pvp.flush()
 for f in ctx.fx.duplicate():
  if f.size()==4: f[0].rotate_object_local(f[3],dt*17.)
  f[1]-=dt
  f[2].y-=dt*9
  f[0].position+=f[2]*dt
  if f[1]<.13: f[0].scale*=pow(.0001,dt)
  if f[1]<0:
   ctx.fx.erase(f)
   f[0].queue_free()

# The arena uses physics bodies for cover. The Test Range uses its bounds.
func at_range():
 return ctx.practice and ctx.box_map()==null

func obstacle_hit(a,b):
 if at_range(): return {}
 return ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1<<18))

func blocked_before(point):
 if obstacle_hit(ctx.cam.position,point): return true
 for i in range(1,9):
  var p=ctx.cam.position.lerp(point,i/8.)
  if p.y<ctx.terrain.floor_at(p) or (at_range() and ctx.terrain.obstruct(p,.317)) or ctx.vehicles.hits_truck(p): return true
 return false

func aim_laser():
 if ctx.party.sim_id!=1: return
 ctx.beam.visible=ctx.reload_time<=0 and ctx.lift<.01
 ctx.spot.hide()
 if not ctx.beam.visible or not ctx.weapon.visible: return
 var start=ctx.laser.global_position
 if blocked_before(start):
  ctx.beam.hide()
  return
 var dir=-ctx.laser.global_basis.z.normalized()
 var distance=100.
 if ctx.practice:
  distance=ctx.targets.target_distance(start,dir,distance)
 if is_instance_valid(ctx.truck):
  var local=ctx.truck.to_local(start)
  var end=ctx.truck.to_local(start+dir*distance)
  for box in ctx.vehicles.truck_panels():
   var hit=box.intersects_segment(local,end)
   if hit!=null: distance=minf(distance,local.distance_to(hit))
 var wall=obstacle_hit(start,start+dir*distance)
 if wall: distance=start.distance_to(wall.position)
 for h in ctx.hogs+ctx.bodies:
  var off=h.n.to_local(start)
  var ray=h.n.global_basis.inverse()*dir
  for i in 2:
   var radii=Vector3(.38,.4,.71) if not i else Vector3(.32,.33,.37)
   var v=ray/radii
   var a=(off-(Vector3(0,.58,0) if not i else Vector3(0,.65,-.58)))/radii
   var t=-a.dot(v)/v.length_squared()
   var d=1-(a+v*t).length_squared()
   if d>=0 and t>0: distance=minf(distance,t-sqrt(d/v.length_squared()))
 var t=0.
 while t<distance:
  var p=start+dir*t
  var clearance=p.y-ctx.terrain.floor_at(p)
  if clearance<.006:
   distance=t
   break
  t+=clampf(clearance*.45,.008,1.)
 if distance<.02:
  ctx.beam.hide()
  return
 var compensation=1./ctx.weapon.scale.x
 ctx.beam.position=Vector3.FORWARD*distance*.5*compensation
 ctx.beam.scale=Vector3(1,distance,1)*compensation
 ctx.beam.mesh.bottom_radius=.00135
 ctx.beam.mesh.top_radius=.00135+.00072*distance
 ctx.spot.visible=distance<100
 ctx.spot.position=Vector3.FORWARD*(distance-.009)*compensation
 ctx.spot.scale=Vector3.ONE*compensation*clampf(.019+distance*.008,.022,.36)
