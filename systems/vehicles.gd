extends "res://systems/system.gd"

# Truck construction, driving, collisions, seats, bed and tumble.

var truck_rest=0.
var landing_roll=false
var grip_time=0.
var handoff_left=0.
var skid_dust=[]
# The driving itself lives in truck_physics.gd and is the same on every map.
const Physics=preload("res://systems/truck_physics.gd")
const CREST_GRAVITY=Physics.GRAVITY
const DROOP=Physics.DROOP
const PATCHES=Physics.PATCHES
var core=Physics.new()
var drift:
 get: return core.drift
 set(v): core.drift=v
var steering_yaw:
 get: return core.steering_yaw
 set(v): core.steering_yaw=v
var wheel_mask:
 get: return core.wheel_mask
 set(v): core.wheel_mask=v
var crest_velocity:
 get: return core.crest_velocity
 set(v): core.crest_velocity=v
var crest_air:
 get: return core.crest_air
 set(v): core.crest_air=v
var air_spin:
 get: return core.air_spin
 set(v): core.air_spin=v
var supported:
 get: return core.supported
 set(v): core.supported=v
var floods_enabled=true
var flood_pair

func build_floodlights():
 floods_enabled=true
 flood_pair=ctx.group(ctx.truck)
 flood_pair.hide()
 for side in [-1,1]:
  var housing=ctx.group(ctx.truck,Vector3(-3.02,1.11,.63*side))
  ctx.shape(housing,Vector3.ZERO,Vector3(.21,.26,.45),"252b30")
  ctx.shape(housing,Vector3(-.108,0,0),Vector3(.025,.2,.38),"788381")
  var lens=housing.position+Vector3.LEFT*.128
  ctx.shape(flood_pair,lens,Vector3(.022,.19,.36),"ffcf66")
  var beam=SpotLight3D.new()
  flood_pair.add_child(beam)
  beam.position=lens+Vector3.LEFT*.15
  beam.basis=Basis.looking_at(Vector3(-1.,-.067,side*.115),Vector3.UP)
  beam.spot_range=85.
  beam.spot_angle=29.
  beam.spot_attenuation=1.23
  beam.spot_angle_attenuation=1.8
  beam.light_energy=42.
  beam.light_color=Color("fff0d2")
  beam.light_specular=.14
  beam.light_volumetric_fog_energy=.27
  beam.shadow_enabled=true
  beam.shadow_bias=.2
  beam.shadow_normal_bias=1.6

func update_floodlights():
 if not is_instance_valid(flood_pair): return
 var driven=ctx.seat==1 or ctx.party.occupied("cab",1)
 flood_pair.visible=driven and floods_enabled and not ctx.wrecked

func tumble_box(center,size):
 var collider=CollisionShape3D.new()
 collider.shape=BoxShape3D.new()
 collider.shape.size=size
 collider.position=center-ctx.TRUCK_CENTER
 ctx.tumble_truck.add_child(collider)

func launch_truck(contact,dir,closing,landing_motion=null):
 landing_roll=landing_motion!=null
 grip_time=0.
 supported=4
 crest_air=false
 crest_velocity=0.
 var rb=preload("res://systems/roll_contacts.gd").new()
 rb.center=ctx.TRUCK_CENTER
 ctx.tumble_truck=rb
 rb.mass=1800.
 rb.collision_layer=0
 rb.collision_mask=1
 rb.max_contacts_reported=8
 # Swept box contacts can clamp the entire velocity on a grazing tire hit.
 # Keep CCD for high-speed impacts and uncontrolled rolls.
 var rolling_entry=landing_roll and ctx.truck.basis.y.y>.7 and landing_motion.length()<.58*Engine.physics_ticks_per_second
 rb.continuous_cd=not rolling_entry
 rb.angular_damp=.36
 rb.linear_damp=.12
 rb.gravity_scale=1.85
 rb.physics_material_override=PhysicsMaterial.new()
 rb.physics_material_override.friction=.18 if rolling_entry else .79
 rb.physics_material_override.bounce=.12
 ctx.world.add_child(rb)
 rb.global_transform=ctx.truck.global_transform.translated_local(ctx.TRUCK_CENTER)
 rb.add_collision_exception_with(ctx.truck.get_node("TruckCollision"))
 var crush=ctx.damage_rig.front_loss
 tumble_box(Vector3(.23+crush*.5,.75,0),Vector3(6.48-crush,.62,2.56))
 tumble_box(Vector3(-.79,1.63,0),Vector3(1.49,1.27 if not ctx.wrecked else .56,2.42))
 tumble_box(Vector3(-2.23,1.17,0),Vector3(1.51,.45,2.46))
 for side in [-1,1]:
  tumble_box(Vector3(1.73,1.26,side*1.21),Vector3(3.46,.56,.16))
 for i in 4:
  if not ctx.loose_wheels.has(i):
   if rolling_entry:
    # Rounded contact avoids catching the leading edge on terrain triangles.
    var tire=CollisionShape3D.new()
    tire.shape=SphereShape3D.new()
    tire.shape.radius=.465
    tire.position=PATCHES[i]+Vector3.UP*.471-ctx.TRUCK_CENTER
    rb.add_child(tire)
   else:
    tumble_box(ctx.truck.to_local(ctx.wheels[i].global_position),Vector3(.76,.93,.39))
 rb.linear_velocity=Vector3(-ctx.cruising,0,ctx.slide_speed).rotated(Vector3.UP,ctx.heading)
 rb.angular_velocity=Vector3.UP*ctx.spin_rate
 rb.inertia=Vector3(6500,9100,10500)
 if landing_motion!=null:
  # Start at first contact. Let the solver supply the reaction and torque.
  rb.linear_velocity=landing_motion
  rb.angular_velocity+=air_spin+Vector3.UP*steering_yaw
  steering_yaw=0.
  rb.gravity_scale=CREST_GRAVITY/float(ProjectSettings.get_setting("physics/3d/default_gravity"))
 else:
  var impulse=(dir*closing*.67+Vector3.UP*clampf(closing*.61,8.,13.))*rb.mass
  rb.linear_velocity+=impulse/rb.mass
  var torque=(contact-ctx.TRUCK_CENTER).cross(ctx.truck.basis.inverse()*impulse)
  rb.angular_velocity+=ctx.truck.basis*(torque/rb.inertia)
 rb.prior_linear=rb.linear_velocity
 rb.prior_spin=rb.angular_velocity
 air_spin=Vector3.ZERO
 ctx.truck_air=true
 for guest in ctx.party.guests.values():
  if guest.in_bed or guest.climb>0:
   ctx.party.eject(guest)
   guest.speed=dir*13.
   guest.vertical=12.
 truck_rest=0.
 ctx.cruising=0.
 ctx.slide_speed=0.
 ctx.spin_rate=0.
 if ctx.seat and ctx.entry_time>0.: ctx.cab.cancel_entry()
 if not ctx.seat and (ctx.in_bed or ctx.gun_side or ctx.feeding):
  var side=signf(ctx.truck.to_local(ctx.origin).z)
  var away=(dir+ctx.truck.basis.z*side*.8).normalized()
  ctx.ragdoll.throw_player(ctx.origin-away,"bed",1.)

# Hand an upright landing back to the springs while the tires are rolling.
# Require terrain at actual attached tire patches, not just a bumper contact.
func regain_grip(rb,dt):
 var pose=ctx.truck.transform
 var mask=0
 var count=0
 if pose.basis.y.y>.69 and rb.angular_velocity.length()<2.5 and rb.get_contact_count()>0:
  for i in PATCHES.size():
   if ctx.loose_wheels.has(i): continue
   var wheel=pose*PATCHES[i]
   var gap=wheel.y-ctx.terrain.floor_at(wheel)
   if gap>=-.19 and gap<=DROOP+.065:
    count+=1
    mask|=1<<i
 grip_time=grip_time+dt if count>=2 else 0.
 if grip_time<(.045 if count>=3 else .09): return false
 wheel_mask=mask
 supported=count
 crest_air=false
 crest_velocity=rb.linear_velocity.y
 steering_yaw=rb.angular_velocity.y
 air_spin=rb.angular_velocity.slide(Vector3.UP)
 handoff_left=.12
 return true

func follow_truck_tumble(dt):
 var rb=ctx.tumble_truck
 # Keep even a long downhill roll within reach of the playable area.
 for axis_id in [0,2]:
  var limit=(ctx.farm.WIDTH if axis_id==0 else ctx.farm.LIMIT)-4. if ctx.level_id==ctx.farm.LEVEL else 87.
  if absf(rb.position[axis_id])>limit:
   rb.position[axis_id]=clampf(rb.position[axis_id],-limit,limit)
   if rb.linear_velocity[axis_id]*rb.position[axis_id]>0.:
    rb.linear_velocity[axis_id]*=-.31
 ctx.truck.global_transform=rb.global_transform.translated_local(-ctx.TRUCK_CENTER)
 var axis=ctx.truck.basis.x
 if absf(axis.y)<.98:
  var angle=atan2(-axis.z,axis.x)
  if ctx.seat: ctx.yaw+=angle-ctx.heading
  ctx.heading=angle
 for event in rb.impacts:
  if ctx.wrecked: break
  var point=event[0]
  var power=clampf((event[2]-2.)*.072,.05,.85)
  # Tires absorb most of an upright touchdown.
  if point.y<.25 and event[1].y>.65: power*=.23
  if power<.045: continue
  ctx.damage_rig.hit(ctx,point,event[1],power)
  ctx.sound.impact_sound(ctx.truck.to_global(point),.85,-3.)
 rb.impacts.clear()
 var rolling=false
 if landing_roll:
  var local_motion=rb.linear_velocity.rotated(Vector3.UP,-ctx.heading)
  ctx.cruising=-local_motion.x
  ctx.slide_speed=local_motion.z
  rolling=regain_grip(rb,dt)
 var slow=rb.get_contact_count()>0 and rb.linear_velocity.length()<.85 and rb.angular_velocity.length()<.6
 truck_rest=truck_rest+dt if slow else 0.
 if not rolling and not rb.sleeping and truck_rest<.35: return
 if not rolling:
  ctx.cruising=0.
  ctx.slide_speed=0.
 ctx.truck_air=false
 ctx.overturned=ctx.truck.basis.y.y<.55
 if not rolling and not ctx.overturned: ctx.truck.transform=truck_pose(ctx.truck.position,ctx.heading)
 rb.queue_free()
 ctx.tumble_truck=null
 ctx.sound.play("metal",.63,-4.)

func titan_ram(p,next,forward):
 if not is_instance_valid(ctx.truck) or p.distance_squared_to(ctx.truck.position)>64.: return false
 if ctx.truck_air or ctx.overturned: return false
 # Sweep the head across the current frame, including the nose and shoulders.
 var start=ctx.truck.to_local(p+Vector3.UP*.94)
 var end=ctx.truck.to_local(next+forward*2.14+Vector3.UP*.94)
 var contact=null
 var best=INF
 for panel in truck_panels():
  var hit=panel.grow(.23).intersects_segment(start,end)
  if hit==null: continue
  var d=start.distance_squared_to(hit)
  if d>=best: continue
  best=d
  contact=hit.clamp(panel.position,panel.end)
 if contact==null: return false
 var dir=forward.slide(Vector3.UP).normalized().rotated(Vector3.UP,-ctx.heading)
 var closing=clampf(ctx.TITAN_SPEED-Vector3(-ctx.cruising,0.,ctx.slide_speed).dot(dir),8.,30.)
 if not ctx.wrecked: ctx.damage_rig.hit(ctx,contact,dir,closing*.036)
 ctx.impact_rate+=Vector2(-contact.z,contact.x)*2.6
 launch_truck(contact,forward.slide(Vector3.UP).normalized(),closing)
 ctx.sound.play("metal",.49,-1.)
 return true

func build_skid_dust():
 skid_dust.clear()
 var puff=SphereMesh.new()
 puff.radial_segments=6
 puff.rings=3
 var mat=StandardMaterial3D.new()
 mat.albedo_color=Color("b39772")
 mat.vertex_color_use_as_albedo=true
 mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
 puff.material=mat
 var fade=Gradient.new()
 fade.colors=PackedColorArray([Color(1,1,1,.48),Color(1,1,1,0)])
 for side in [-1,1]:
  var dust=CPUParticles3D.new()
  dust.emitting=false
  dust.local_coords=false
  dust.amount=16
  dust.lifetime=.52
  dust.mesh=puff
  dust.color_ramp=fade
  dust.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  dust.direction=Vector3(.6,.45,side*.35)
  dust.gravity=Vector3(0,.65,0)
  dust.initial_velocity_min=1.
  dust.initial_velocity_max=2.6
  dust.scale_amount_min=.35
  dust.scale_amount_max=.88
  ctx.truck.add_child(dust)
  dust.position=Vector3(2.3,.16,side*1.087)
  skid_dust.append(dust)

func update_skids():
 var sliding=absf(ctx.slide_speed)>3. and not (ctx.truck_air or crest_air or ctx.overturned or ctx.wrecked)
 for i in skid_dust.size():
  skid_dust[i].emitting=sliding and not ctx.loose_wheels.has(i+2)

func create_classic():
 air_spin=Vector3.ZERO
 supported=4
 wheel_mask=15
 steering_yaw=0.
 drift=0.
 crest_velocity=0.
 crest_air=false
 ctx.truck_air=false
 ctx.overturned=false
 if is_instance_valid(ctx.tumble_truck): ctx.tumble_truck.queue_free()
 ctx.tumble_truck=null
 ctx.closing_time=0.
 ctx.exhaust_cloud.clear()
 ctx.puff_wait=0.
 ctx.wrecked=false
 ctx.settle=0.
 ctx.repair_time=0.
 ctx.repairs.workers.clear()
 ctx.seat=0
 ctx.cruising=0.
 ctx.slide_speed=0.
 ctx.spin_rate=0.
 ctx.impact_spring=Vector2.ZERO
 ctx.impact_rate=Vector2.ZERO
 ctx.impact_cd=0.
 ctx.turn_input=0.
 ctx.gate_open=false
 ctx.climb=0.
 ctx.in_bed=false
 ctx.chase=false
 ctx.truck=ctx.group(ctx.world)
 build_skid_dust()
 ctx.truck_body=preload("res://Classic.tscn").instantiate()
 ctx.truck.add_child(ctx.truck_body)
 ctx.gate=ctx.group(ctx.truck_body,Vector3(3.42,1.011,0))
 var solid=ctx.truck_body.get_node("TruckCollision")
 solid.collision_layer=1
 var door=solid.get_node("Tailgate")
 door.shape=door.shape.duplicate()
 ctx.wheels.clear()
 for x in [-1.94,2.22]:
  for d in [-1,1]:
   ctx.wheels.append(ctx.group(ctx.truck_body,Vector3(x,.471,d*1.087)))
 for part in ctx.truck_body.get_children():
  if not part is MeshInstance3D: continue
  if part.has_meta("gate") and part.position.x>3.38: part.reparent(ctx.gate,true)
  elif part.has_meta("wheel") and not (part.mesh is BoxMesh and part.scale.x>.20):
   var idx=(2 if part.get_meta("wheel")>0 else 0)+(1 if part.position.z>0 else 0)
   part.reparent(ctx.wheels[idx],true)
 # Bake lateral stretch into the collision shapes instead of scaling the physics body.
 solid.reparent(ctx.truck,true)
 for collider in solid.get_children():
  collider.position.z*=ctx.SPAN
  collider.shape=collider.shape.duplicate()
  collider.shape.size.z*=ctx.SPAN
 ctx.truck_body.scale.z=ctx.SPAN
 ctx.damage_rig=preload("res://crush.gd").new()
 ctx.cab.build_cab_doors()
 ctx.mounts.clear()
 ctx.gun_side=0
 ctx.rotary_wait=0.
 if ctx.armored:
  ctx.turrets.outfitting()
  ctx.turrets.make_gunner()
 ctx.damage_rig.setup(ctx.truck_body,ctx.gate)
 build_floodlights()
 ctx.cab.hinge_panels()
 ctx.repairs.init_wheels()
 for d in [-1,1]:
  var row=ctx.group(ctx.truck,Vector3(-.621,ctx.SEAT_TOP,d*.576))
  row.name="Seat"+str(d)
  ctx.shape(row,Vector3(.025,-.169,0),Vector3(.42,.22,.49),"292c2b")
  ctx.shape(row,Vector3(-.042,-.06,0),Vector3(.565,.12,.65),"694b38")
  ctx.shape(row,Vector3(.252,.303,0),Vector3(.125,.715,.62),"76533d").rotation.z=-.095
  ctx.shape(row,Vector3(.289,.743,0),Vector3(.129,.192,.39),"815f46")
 ctx.shape(ctx.truck,Vector3(-1.32,1.331,0),Vector3(.41,.25,2.27),"362f2d")
 preload("res://systems/dash_gps.gd").new().mount(ctx)
 ctx.steering=ctx.group(ctx.truck,Vector3(-1.066,1.532,.576))
 for j in 12:
  var a=TAU*j/12
  var b=a+TAU/12
  ctx.rod(ctx.steering,Vector3(0,.179*cos(a),.179*sin(a)),Vector3(0,.179*cos(b),.179*sin(b)),.029,"1a1c21")
  if j%4==0: ctx.rod(ctx.steering,Vector3.ZERO,Vector3(0,.179*cos(a),.179*sin(a)),.025,"303238")
 ctx.rod(ctx.truck,ctx.steering.position+Vector3(-.24,-.114,0),ctx.steering.position,.068,"332e28")
 ctx.rod(ctx.steering,Vector3.ZERO,Vector3(.044,0,0),.102,"363c40")
 ctx.shape(ctx.steering,Vector3(0,.179,0),Vector3(.036,.036,.036),"f3aa42")
 ctx.heading=-PI*.5
 ctx.truck.transform=truck_pose(Vector3(4,0,-3),ctx.heading)
 ctx.engine=AudioStreamPlayer3D.new()
 ctx.engine.unit_size=6.
 ctx.engine.max_distance=94.
 ctx.engine.panning_strength=.64
 ctx.engine.attenuation_filter_cutoff_hz=4700.
 ctx.engine.position=Vector3(-1.38,1.,0)
 ctx.truck.add_child(ctx.engine)
 if not ctx.sounds.has("classic"):
  var pcm=PackedByteArray()
  pcm.resize(44100)
  for j in 22050:
   var a=TAU*j/22050.
   var pulse=44*a+.11*sin(3*a)+.042*sin(17*a)
   var sig=(sin(pulse)+.48*sin(2*pulse)+.29*sin(3*pulse)+.12*sin(227*a)+.085*sin(306*a+.56*sin(7*a)))*(.76+.15*sin(11*a)+.062*sin(5*a))
   pcm.encode_s16(j*2,int(12500*sig))
  var loop=AudioStreamWAV.new()
  loop.format=AudioStreamWAV.FORMAT_16_BITS
  loop.mix_rate=22050
  loop.data=pcm
  loop.loop_mode=AudioStreamWAV.LOOP_FORWARD
  loop.loop_end=22050
  ctx.sounds["classic"]=loop
 ctx.engine.stream=ctx.sounds.classic
 ctx.engine.bus="Landscape"
 ctx.engine.volume_db=-18

func truck_pose(p,angle):
 var axis=Basis(Vector3.UP,angle)
 var front=p-axis.x*1.94
 var back=p+axis.x*2.22
 var heights=[]
 for axle in [front,back]:
  for side in [-1,1]:
   var wheel=axle+axis.z*(1.39*side)
   heights.append(ctx.terrain.floor_at(wheel))
 var slope=(heights[2]+heights[3]-heights[0]-heights[1])/8.32
 var bank=(heights[1]+heights[3]-heights[0]-heights[2])/5.56
 var up=(Vector3.UP-axis.x*slope-axis.z*bank).normalized()
 var right=axis.z.cross(up)*-1.
 var basis=Basis(right.normalized(),up,right.normalized().cross(up))
 p.y=(heights[0]+heights[1]+heights[2]+heights[3])*.25-.14*slope+.045-ctx.settle
 return Transform3D(basis,p)

func deck_point(p):
 if ctx.overturned or ctx.truck_air:
  var flat=(p-ctx.truck.to_global(ctx.TRUCK_CENTER)).rotated(Vector3.UP,-ctx.heading)
  return flat+ctx.TRUCK_CENTER
 var up=ctx.truck.basis.y
 p.y+=(ctx.DECK-ctx.truck.to_local(p).y)/up.y
 return ctx.truck.to_local(p)

func truck_panels():
 var boxes=[
  AABB(Vector3(-3+ctx.damage_rig.front_loss,.54,-1.29),Vector3(1.71-ctx.damage_rig.front_loss, .86,2.58)),

  AABB(Vector3(-.26,1.35,-1.21),Vector3(.28,.82,2.42)),
  AABB(Vector3(-1.51,1.32,-1.21),Vector3(.165,.83,.14)),
  AABB(Vector3(-1.51,1.32,1.07),Vector3(.165,.83,.14)),
  AABB(Vector3(0,.51,-1.29),Vector3(3.48,.51,2.58)),
  AABB(Vector3(0,1.,1.11),Vector3(3.48,.58,.18)),
  AABB(Vector3(0,1.,-1.29),Vector3(3.48,.58,.18)),
  AABB(Vector3(3.38,.948,-1.27),Vector3(.49,.123,2.54)) if ctx.gate_open else AABB(Vector3(3.35,1.,-1.27),Vector3(.15,.45,2.54))]

 if not ctx.mounts.is_empty() and is_instance_valid(ctx.guard_plate) and ctx.guard_plate.get_parent()==ctx.truck_body:
  boxes.append(AABB(Vector3(-3.28+ctx.damage_rig.front_loss,.36,-1.32),Vector3(.41,.59,2.64)))
 if not ctx.wrecked: boxes.append(AABB(Vector3(-1.51,2.115,-1.25),Vector3(1.43,.174,2.5)))
 boxes.append(AABB(Vector3(-1.29,.48,-1.29),Vector3(1.29,.245,2.58)))
 boxes.append(AABB(Vector3(-.135,.72,-1.29),Vector3(.135,.67,2.58)))
 if ctx.seat!=-1 and not ctx.damage_rig.glass_lost:
  boxes.append(AABB(Vector3(-1.59,1.37,-1.15),Vector3(.23,.76,2.3)))
 for s in ctx.hinges:
  if absf(ctx.hinges[s].basis.x.z)<.01:
   boxes.append(AABB(Vector3(-1.29,.725,s*1.2-.11),Vector3(1.155,.58,.22)))
 return boxes

func hits_truck(p):
 if not is_instance_valid(ctx.truck) or p.distance_squared_to(ctx.truck.position)>25.: return false
 var point=ctx.truck.to_local(p)
 for panel in truck_panels():
  if panel.has_point(point): return true
 return false

func truck_blocked(p,pad=.33):
 if not is_instance_valid(ctx.truck): return false
 var local=deck_point(p)
 return local.x>-3.04+ctx.damage_rig.front_loss-pad and local.x<(3.92 if ctx.gate_open else 3.54)+pad and absf(local.z)<1.52+pad

func blocked_walker(p):
 if ctx.in_bed or not truck_blocked(p): return false
 # Once over an edge, permit travel parallel to or away from the truck.
 var prev=deck_point(ctx.origin)
 var q=deck_point(p)
 if absf(prev.z)>=1.275 and absf(q.z)>=absf(prev.z)-.0001: return false
 if prev.x>=(3.86 if ctx.gate_open else 3.46) and q.x>=prev.x-.0001: return false
 return true

func gate_reachable(q):
 # Only the hinged edge is accessible from inside the bed.
 var edge=3.42 if ctx.in_bed or not ctx.gate_open else 3.87
 var gap=Vector2(maxf(0.,3.42-q.x) if ctx.in_bed else maxf(0.,q.x-edge),maxf(0.,absf(q.z)-1.27))
 return gap.length()<=.4 or facing_gate(q)

func facing_gate(q):
 # Project the view onto the deck so looking down at a close latch still works.
 var look=ctx.truck.global_basis.inverse()*(-ctx.cam.global_basis.z)
 var direction=Vector2(look.x,look.z).normalized()
 var toward=1. if ctx.in_bed else -1.
 if direction.x*toward<.5 or look.y>.54: return false
 var at_gate=q.z+direction.y*absf(3.42-q.x)/absf(direction.x)
 return absf(at_gate)<=1.62

func truck_action():
 if ctx.gun_side: return "release"
 if ctx.truck_air: return ""
 if ctx.overturned and ctx.seat: return "exit"
 if ctx.overturned and not ctx.in_bed and ctx.carried<0 and ctx.vertical==0.:
  var near=deck_point(ctx.origin)
  if absf(near.x)<5.1 and absf(near.z)<3.25: return "flip"
 if ctx.overturned: return ""
 if ctx.wrecked: return ""
 if ctx.seat: return "exit"
 if ctx.climb>0 or not is_instance_valid(ctx.truck) or (not ctx.in_bed and Vector2(ctx.cruising,ctx.slide_speed).length()>1.5): return ""
 var q=deck_point(ctx.origin)
 if ctx.in_bed and ctx.vertical==0 and not ctx.mounts.is_empty() and absf(q.z)>.33:
  if q.x<=1.22: return "cache"
  if q.x<2.38: return "mount"
 if ctx.in_bed: return "gate" if q.x>2.39 and ctx.vertical==0 and gate_reachable(q) else ""
 if ctx.vertical!=0: return ""
 if q.x>3.44 and q.x<5.28 and absf(q.z)<1.63 and gate_reachable(q): return "gate"
 if q.x> -2.1 and q.x<.34 and absf(q.z)>1.28 and absf(q.z)<3.12:
  return "driver" if q.z>0 else "passenger"
 return ""

func truck_use():
 var action=truck_action()
 if action=="flip":
  var center=ctx.truck.to_global(ctx.TRUCK_CENTER)
  var safe=exit_spot(1 if deck_point(ctx.origin).z>0 else -1)
  if safe==null: return
  ctx.truck.transform=truck_pose(center,ctx.heading)
  ctx.overturned=false
  if truck_blocked(ctx.origin,.55): ctx.origin=safe
  ctx.cruising=0.
  ctx.slide_speed=0.
  ctx.spin_rate=0.
  ctx.sound.play("metal",.75)
  return
 if action=="release": ctx.turrets.use_rotary(0)
 if action=="mount":
  var side=signi(int(deck_point(ctx.origin).z*100))
  if ctx.party.occupied("gun",side): ctx.say("MINIGUN IN USE")
  else: ctx.turrets.use_rotary(side)
 if action=="gate":
  if ctx.in_bed and ctx.gate_open and deck_point(ctx.origin).x>3.08:
   ctx.say("STEP BACK FROM THE GATE")
   return
  if not ctx.in_bed and not ctx.gate_open and deck_point(ctx.origin).x<4.29:
   var step=deck_point(ctx.origin)
   step.x=4.32
   var dest=ctx.truck.to_global(step)
   if ctx.terrain.obstruct(dest,.6):
    ctx.say("TAILGATE BLOCKED")
    return
   ctx.origin=dest
   ctx.origin.y=ctx.terrain.floor_at(ctx.origin)
   ctx.speed=Vector3.ZERO
  ctx.gate_open=not ctx.gate_open
  ctx.sound.play("metal",.69)
 elif action=="driver" or action=="passenger":
  enter_cab(1 if action=="driver" else -1)
 elif action=="exit":
  leave_classic(false)

# Make room only for the active door. The host moves hogs using the same
# obstacle checks as herd separation, without disabling attacks or collisions.
func clear_door(side,point,step=3.):
 var outward=Vector3.BACK.rotated(Vector3.UP,ctx.heading)*side
 if ctx.overturned: outward=(point-ctx.truck.position).slide(Vector3.UP).normalized()
 var along=outward.cross(Vector3.UP)
 for h in ctx.hogs:
  if h.has("flight_velocity") or h.n.position.distance_squared_to(point)>16.: continue
  var diff=h.n.position-point
  var width=.85+.75*h.s
  var x=diff.dot(along)
  var z=diff.dot(outward)
  if z< -1.2 or z>width or absf(x)>width: continue
  var sign_x=1. if x>=0. else -1.
  for offset in [outward*(width-z+.03),along*sign_x*(width-absf(x)+.03),-along*sign_x*(width+absf(x)+.03)]:
   if ctx.herd.shift_hog(h,offset.limit_length(step)): break

func exit_spot(preferred):
 var edge=ctx.farm.LIMIT if ctx.level_id==ctx.farm.LEVEL else 91.9
 var point
 for side in [preferred,-preferred]:
  for x in [-.81,.39,-1.91]:
   var p=ctx.truck.to_global(Vector3(x,0,side*2.304))
   if ctx.overturned: p=ctx.truck.to_global(ctx.TRUCK_CENTER)+Vector3(x,0,side*2.6).rotated(Vector3.UP,ctx.heading)
   p.y=ctx.terrain.floor_at(p)
   if absf(p.x)<(ctx.farm.WIDTH if ctx.level_id==ctx.farm.LEVEL else edge) and absf(p.z)<edge and not ctx.terrain.obstruct(p,.6):
    point=p
    break
  if point!=null: break
 return point

func leave_classic(force):
 if ctx.overturned and not force:
  ctx.cab.start_roll_exit()
  return
 var point=exit_spot(ctx.seat)
 if point==null and not force:
  ctx.say("EXIT BLOCKED")
  return
 ctx.cab.cancel_entry()
 if not force:
  ctx.cab_side=1 if ctx.truck.to_local(point).z>0. else -1
  ctx.entry_start=ctx.truck.to_local(point)
  ctx.open_entry=not ctx.hinges.has(ctx.cab_side)
  ctx.bailing=Vector2(ctx.cruising,ctx.slide_speed).length()>1.
  ctx.exit_length=(.49 if ctx.open_entry else .68) if ctx.bailing else (.95 if ctx.open_entry else 1.62)
  ctx.exiting=true
  ctx.entry_time=ctx.exit_length
  ctx.crossing=.51
  ctx.chase=false
  ctx.ads=0.
  ctx.reload_time=0.
  for node in ctx.cam.get_children(): node.hide()
  if not ctx.open_entry: ctx.sound.field_cue("latch",1.13,-10)
  return
 finish_exit(point,false)

func finish_exit(point,animated):
 ctx.chase=false
 ctx.crossing=0.
 ctx.exiting=false
 ctx.entry_time=0.
 ctx.view_state=-1
 ctx.origin=point if point!=null else ctx.truck.to_global(Vector3(1.82,ctx.DECK,0))
 ctx.in_bed=point==null
 var carry=Vector3(-ctx.cruising,0,ctx.slide_speed).rotated(Vector3.UP,ctx.heading)
 if carry.length()>1. and not ctx.in_bed:
  ctx.speed=carry*.63+Vector3.BACK.rotated(Vector3.UP,ctx.heading)*signf(ctx.truck.to_local(ctx.origin).z)*2.65
  ctx.origin.y+=.44
  ctx.vertical=1.34
 ctx.seat=0
 # Let the engine recede without leaving a pending stop on a quick re-entry.
 ctx.truck_body.get_node("Windows").visible=not ctx.damage_rig.glass_lost
 for node in ctx.cam.get_children(): node.show()
 if animated:
  if not ctx.bailing: ctx.yaw=ctx.heading+(PI if ctx.cab_side<0 else 0.)
  ctx.pitch=-.125
  ctx.height=1.68
  ctx.cam.fov=76.
  ctx.cam.position=ctx.origin+Vector3.UP*ctx.height
  ctx.cam.rotation=Vector3(ctx.pitch,ctx.yaw,0.)
  if not ctx.open_entry and ctx.hinges.has(ctx.cab_side) and not ctx.bailing: ctx.sound.field_cue("panel",1.06,-10)
 ctx.handling.hands(0.,0.)

func vault():
 if ctx.climb>0: return
 var action=truck_action()
 if not ctx.in_bed and action=="gate" and ctx.gate_open and ctx.gate.rotation.z< -1.48:
  ctx.going_up=true
  ctx.climb_end=ctx.truck.to_global(Vector3(2.59,ctx.DECK,clampf(deck_point(ctx.origin).z,-.65,.65)))

 else:
  if ctx.vertical==0: ctx.vertical=ctx.limbs.jump_speed()
  return
 ctx.climb_start=ctx.origin
 ctx.climb=.64
 ctx.speed=Vector3.ZERO
 ctx.vertical=0.
 ctx.ads=0.
 ctx.sound.play("metal",.75,-6)

# Resolve the suspension at the same substep rate as horizontal movement.
# Each corner can push the chassis up but never pull it down onto the road.
func suspension(previous,at,yaw_delta,velocity,accel,dt):
 core.center=ctx.TRUCK_CENTER
 var made=core.springs(previous,at,yaw_delta,accel,dt,ctx.terrain.floor_at,ctx.loose_wheels)
 var pose=made[0]
 var strike=core.strike
 var patch=core.patch
 handoff_left=maxf(0.,handoff_left-dt)
 if crest_air or supported<4:
  if ctx.level_id==ctx.farm.LEVEL: ctx.farm.hit_loft(previous.origin,3.6,signf(velocity.z))
  if (handoff_left<=0. or not supported) and frame_impact(pose,velocity,strike,patch): return ctx.truck.transform
 if crest_air and supported and strike>1.5:
  ctx.sound.location_sound("panel",at,.66,-7.,35.)
  ctx.impact_rate.y+=clampf(-patch.x*strike*.075,-1.18,1.18)
  ctx.impact_rate.x+=clampf(patch.z*strike*.04,-.38,.38)
 core.settle(made,dt)
 # Hand over to the full collision hull when the load passes the
 # outside tire line. Preserve momentum without adding a flip impulse.
 if core.rolled_over:
  ctx.truck.transform=pose
  launch_truck(Vector3.ZERO,-made[4]*signf(pose.basis.z.y),0.,velocity+Vector3.UP*crest_velocity)
  return ctx.truck.transform
 return pose

func frame_impact(pose,velocity,strike,patch):
 var depth=0.
 var local=patch
 for i in 6:
  var point=Vector3(-3.01+ctx.damage_rig.front_loss if i<3 else 3.47,.44,1.28*(i%3-1))
  var world=pose*point
  var penetration=ctx.terrain.floor_at(world)-world.y
  if penetration>depth:
   depth=penetration
   local=point
 if depth<=0. and (not crest_air or strike<4.): return false
 var p=pose*local
 var dx=ctx.terrain.floor_at(p+Vector3.RIGHT*.2)-ctx.terrain.floor_at(p-Vector3.RIGHT*.2)
 var dz=ctx.terrain.floor_at(p+Vector3.BACK*.2)-ctx.terrain.floor_at(p-Vector3.BACK*.2)
 var normal=Vector3(-dx,.4,-dz).normalized()
 var motion=velocity+Vector3.UP*crest_velocity
 var surface_speed=motion+air_spin.cross(pose.basis*(local-ctx.TRUCK_CENTER))
 var impact=maxf(0.,-surface_speed.dot(normal))
 if depth>0.:
  if impact<=3.: return false
 elif impact<=4. or (absf(ctx.slide_speed)<=6. and pose.basis.y.dot(normal)>=.88): return false
 pose.origin.y+=depth+.012
 ctx.truck.transform=pose
 ctx.damage_rig.hit(ctx,local,pose.basis.inverse()*normal,clampf((impact-2.)*.04,.05,.8))
 ctx.projectiles.burst(p,"a9794a")
 ctx.sound.impact_sound(p,.8,-2.)
 launch_truck(local,motion.normalized(),0.,motion)
 return true

# Clients can reconstruct wheel travel from the replicated chassis pose.
func wheel_travel(i,dt):
 if ctx.truck_air or ctx.overturned: return
 var p=ctx.truck.transform*PATCHES[i]
 var stroke=clampf(ctx.terrain.floor_at(p)-p.y+.045,.045-DROOP,.14)
 var wheel=ctx.wheels[i]
 wheel.position.y=move_toward(wheel.position.y,.471+stroke,dt*3.5)

func drive(dt,throttle,turn,brake,driver_id=1):
 if ctx.truck_air:
  wheel_mask=15
  steering_yaw=0.
  drift=0.
  follow_truck_tumble(dt)
  return
 if ctx.overturned: return
 var tire_delta=Vector3.ZERO
 var limit_speed=core.limit(throttle,ctx.damage_rig.drag,ctx.loose_wheels.size())
 # Integrate longitudinal grip, side slip and off-centre contact torque.
 var steps=maxi(1,ceili(dt/.012))
 var sub=dt/steps
 var pos=ctx.truck.position
 var last_heading=ctx.heading
 var angle=ctx.heading
 var velocity=Vector3(-ctx.cruising,0,ctx.slide_speed).rotated(Vector3.UP,ctx.heading)
 for step in steps:
  var prior_velocity=velocity
  # Deep canal water is the one place that holds a truck back.
  var cap=5. if ctx.level_id==ctx.farm.LEVEL and ctx.farm.canal(Vector2(pos.x,pos.z)) and pos.y< -2.5 else INF
  core.turn_input=ctx.turn_input
  core.spin_rate=ctx.spin_rate
  var next=core.steer(velocity,angle,throttle,turn,brake,limit_speed,ctx.loose_wheels.is_empty(),ctx.truck.basis.x.y,sub,cap)
  velocity=next[0]
  angle=next[1]
  ctx.turn_input=core.turn_input
  tire_delta+=velocity-prior_velocity
  ctx.spin_rate*=exp(-3.5*sub)
  pos+=velocity*sub
  var obstacles=ctx.farm.truck_contacts(pos) if ctx.level_id==ctx.farm.LEVEL else ctx.trees
  for tree in obstacles:
   if tree.distance_squared_to(pos)>50.: continue
   var offset=(tree-pos).rotated(Vector3.UP,-angle)
   offset.y=0.
   var closest=Vector3(clampf(offset.x,-3.075+ctx.damage_rig.front_loss,3.91 if ctx.gate_open else 3.5),0,clampf(offset.z,-1.57,1.57))
   var separation=closest-offset
   var length=separation.length()
   if length>=.359: continue
   var normal=separation.rotated(Vector3.UP,angle).normalized()
   if length<.0001: normal=-velocity.normalized()
   pos+=normal*(.36-length)
   var lever=closest.rotated(Vector3.UP,angle)
   var arm=lever.cross(normal).y
   var closing=-velocity.dot(normal)-(ctx.spin_rate+steering_yaw)*arm
   if closing<=0.: continue
   var rebound=clampf((closing-1.)*.045,0.,.36)
   var impulse=closing*(1.+rebound)/(1.+arm*arm/4.65)
   velocity+=normal*impulse
   ctx.spin_rate=clampf(ctx.spin_rate+arm*impulse/4.65,-2.95,2.95)
   if closing>1.45 and ctx.impact_cd<=0:
    ctx.impact_cd=.32
    var local=normal.rotated(Vector3.UP,-angle)
    ctx.impact_rate+=Vector2(-local.z,local.x)*minf(2.14,closing*.182)
    var hit_at=pos+lever+Vector3.UP*.82
    ctx.sound.location_sound("panel",hit_at,.72,-6.,68.,9.)
    ctx.sound.location_sound("mechanism",hit_at,clampf(.85-closing*.032,.4,.85),-7.,50.)
    ctx.sound.impact_sound(hit_at,.68,-4.)
    ctx.damage_rig.hit(ctx,closest+Vector3.UP*1.11,local,.052*closing+.0012*closing*closing)
    ctx.projectiles.burst(pos+lever+Vector3.UP*.82,"a9794a")
    if closing>8.:
     for j in 4:
      var hub=ctx.truck.to_local(ctx.hubs[j].global_position)
      if Vector2(hub.x-closest.x,hub.z-closest.z).length()<.77: ctx.repairs.knock_wheel(j,normal)
    ctx.herd.noise(48.)
  for axis in [0,2]:
   var limit=(ctx.farm.WIDTH if axis==0 else ctx.farm.LIMIT)-4. if ctx.level_id==ctx.farm.LEVEL else 87.
   if absf(pos[axis])>limit:
    pos[axis]=clampf(pos[axis],-limit,limit)
    velocity[axis]*=-.31
 var local_velocity=velocity.rotated(Vector3.UP,-angle)
 ctx.cruising=-local_velocity.x
 ctx.slide_speed=local_velocity.z
 if ctx.seat: ctx.yaw+=angle-ctx.heading
 ctx.heading=angle
 var accel=tire_delta/maxf(dt,.001)
 var pose=ctx.truck.transform
 var start=pose.origin
 for step in steps:
  pose=suspension(pose,start.lerp(pos,float(step+1)/steps),(angle-last_heading)/steps,velocity,accel,sub)
  if ctx.truck_air: return
 ctx.truck.transform=pose
 for j in ctx.wheels.size():
  if ctx.loose_wheels.has(j): continue
  var wheel=ctx.wheels[j]
  wheel_travel(j,dt)
  wheel.rotation.y=-ctx.turn_input*.38 if j<2 else 0.
  wheel.rotation.z+=ctx.cruising*dt/.471
 ctx.steering.rotation.x=-ctx.turn_input*.95
 var rpm=.79+drift*.32+absf(ctx.cruising)*.123+.16*absf(throttle)
 ctx.engine.pitch_scale=lerpf(ctx.engine.pitch_scale,rpm,1.-exp(-dt*10.))
 if ctx.seat==1:
  var motor_level=-16.+minf(4.,absf(ctx.cruising)*.38)+absf(throttle)*1.2-(3. if ctx.chase else 0.)
  ctx.engine.volume_db=lerpf(ctx.engine.volume_db,motor_level,1.-exp(-dt*6.))
 if ctx.seat: ctx.herd.noise(15+absf(ctx.cruising)*2.)
 elif absf(ctx.cruising)>2:
  for h in ctx.hogs:
   if ctx.truck.position.distance_to(h.n.position)<absf(ctx.cruising)*1.8: h.alert=5.
 if absf(ctx.cruising)>2:
  for h in ctx.hogs.duplicate():
   var q=ctx.truck.to_local(h.n.position)
   if absf(q.z)<1.65 and q.x> -3.16 and q.x<3.61 and (h.get("ram",0.)<ctx.elapsed):
    h.ram=ctx.elapsed+.75
    var front=ctx.cruising>0
    var contact=Vector3(-2.97 if front else 3.48,.93,clampf(q.z,-1.33,1.33))
    var severity=absf(ctx.cruising)*[.016,.027,.048][h.t]
    ctx.damage_rig.hit(ctx,contact,Vector3.RIGHT if front else Vector3.LEFT,severity)
    ctx.impact_rate+=Vector2(-contact.z*.54,signf(ctx.cruising))*severity*2.3
    ctx.sound.play("metal",.67,-5)
    ctx.anatomy.injure(h,ctx.CENTER,absf(ctx.cruising)*17.,"body",-ctx.truck.basis.x*signf(ctx.cruising),"",-1,driver_id)
    ctx.cruising*=.74

# Store free look on the viewing camera, separate from networked aim and drift yaw.
func look_around(motion):
 if motion.length_squared()<.00000001: return
 var look=ctx.cam.get_meta("truck_look",Vector2.ZERO)
 look.x=wrapf(look.x-motion.x,-PI,PI)
 look.y=clampf(look.y+motion.y,-.36,.87)
 ctx.cam.set_meta("truck_look",look)
 ctx.cam.set_meta("truck_hold",.68)

func chase_view(dt):
 # Follow world-space travel independently of chassis yaw and suspension roll.
 var rear=ctx.truck.basis.x
 var heading=atan2(-rear.z,rear.x) if not ctx.truck_air and not ctx.overturned else ctx.heading
 var speed=Vector2(ctx.cruising,ctx.slide_speed).length()
 var slip=atan2(ctx.slide_speed,maxf(2.,ctx.cruising))*smoothstep(1.,6.,ctx.cruising)
 var target=heading+clampf(slip,-1.12,1.12)
 var orbit=ctx.cam.get_meta("truck_orbit",target)
 var follow=lerpf(9.,5.4,smoothstep(3.,12.,speed))
 orbit=lerp_angle(orbit,target,1.-exp(-follow*dt))
 var offset=clampf(angle_difference(heading,orbit),-1.34,1.34)
 orbit=heading+offset
 ctx.cam.set_meta("truck_orbit",orbit)
 var focus=ctx.truck.position+Vector3.UP*1.23
 var pullback=smoothstep(0.,1.3,absf(offset))
 var boom=Vector3(8.11+pullback*1.25,3.6+pullback*.43,0).rotated(Vector3.UP,orbit)
 if ctx.cam.has_meta("truck_look"):
  var look=ctx.cam.get_meta("truck_look")
  var hold=maxf(0.,ctx.cam.get_meta("truck_hold",0.)-dt)
  ctx.cam.set_meta("truck_hold",hold)
  if hold<=0.:
   look*=exp(-dt*5.2)
   ctx.cam.set_meta("truck_look",look)
  boom=boom.rotated(Vector3.UP,look.x)
  boom=boom.rotated(boom.cross(Vector3.UP).normalized(),look.y)
 var hit=ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(focus,focus+boom,1<<18))
 if hit: boom=boom.limit_length(maxf(1.,focus.distance_to(hit.position)-.35))
 ctx.cam.position=focus+boom
 ctx.cam.fov+=smoothstep(5.,14.,speed)*5.
 ctx.cam.position.y=maxf(ctx.cam.position.y,ctx.terrain.floor_at(ctx.cam.position)+1.6)
 ctx.cam.look_at(focus)

func seated_view(dt=-1.):
 ctx.origin=ctx.truck.to_global(Vector3(-.723,1.06,ctx.seat*.576))
 ctx.truck_body.get_node("Windows").visible=ctx.chase and not ctx.damage_rig.glass_lost
 ctx.cam.fov=78.
 if ctx.chase:
  chase_view(ctx.get_process_delta_time() if dt<0. else dt)
 else:
  for key in ["truck_orbit","truck_look","truck_hold"]:
   if ctx.cam.has_meta(key): ctx.cam.remove_meta(key)
  var lean=clampf(cos(ctx.yaw-ctx.heading),0.,1.) if ctx.seat==-1 else 0.
  var eye=Vector3(-.621,ctx.SEATED_Y+.611+.023*lean,ctx.seat*.576-.186*lean)
  var ahead=Vector3.FORWARD.rotated(Vector3.UP,ctx.yaw-ctx.heading)
  eye+=ahead*lerpf(.11,.235,smoothstep(.12,1.15,-ctx.pitch))
  ctx.cam.position=ctx.truck.to_global(eye)
  ctx.cam.basis=ctx.truck.basis*Basis.from_euler(ctx.truck_body.rotation)*Basis(Vector3.UP,ctx.yaw-ctx.heading+(ctx.kick_yaw if ctx.seat==-1 else 0.))*Basis(Vector3.RIGHT,ctx.pitch+(ctx.kick if ctx.seat==-1 else 0.))

func truck_hud():
 if ctx.entry_time>0.: return
 if ctx.truck_air: return
 if ctx.overturned:
  if ctx.seat or truck_action()=="flip":
   ctx.rect(415,495,450,41,ctx.INK)
   ctx.center(522,"F   EXIT OVERTURNED TRUCK" if ctx.seat else "F   FLIP TRUCK",16,ctx.GOLD)
  return
 if ctx.seat and ctx.level_id==ctx.farm.LEVEL:
  if ctx.ads<.5: ctx.farm_run.drive_prompt()
  return
 if ctx.seat==-1 and not ctx.chase:
  if ctx.ads<.5:
   ctx.rect(839,23,416,42,ctx.INK)
   ctx.txt(855,50,"PASSENGER    V  VIEW    F  EXIT" if ctx.party.occupied("cab",1) else "PASSENGER    E  DRIVE    V  VIEW    F  EXIT",15,ctx.GOLD)
  return
 if ctx.seat:
  ctx.rect(303,608,674,77,ctx.INK)
  ctx.center(637,(("DRIFT" if absf(ctx.slide_speed)>3. else "DRIVER")+"     %02d km/h"%int(Vector2(ctx.cruising,ctx.slide_speed).length()*3.6)) if ctx.seat==1 else "PASSENGER",20,ctx.GOLD)
  ctx.center(667,("WASD DRIVE   SPACE DRIFT   MOUSE LOOK   L LIGHTS   " if ctx.seat==1 else ("DRIVER BUSY      " if ctx.party.occupied("cab",1) else "E   TAKE DRIVER SEAT      "))+"V   CAMERA      F   EXIT",16,ctx.WHITE)
  return
 var action=truck_action()
 var hint={"mount":"F   MOUNT MINIGUN   /   5.56 NATO","driver":"F   DRIVE ARMORED" if ctx.armored else "F   DRIVE CLASSIC","passenger":"F   PASSENGER SEAT","gate":"F   LOWER TAILGATE","jump":""}.get(action,"")
 if action=="gate" and ctx.gate_open: hint="F   CLOSE TAILGATE      "+("WALK OFF REAR" if ctx.in_bed else "SPACE   VAULT IN")
 if action in ["mount","cache"]:
  var side=1 if deck_point(ctx.origin).z>0 else -1
  var m=ctx.mounts[side]
  var label="LEFT" if side==1 else "RIGHT"
  hint=("F   MOUNT "+label+" MINIGUN" if action=="mount" else ("HOLD F   RELOAD "+label if m.belt<ctx.BELT else label+" CACHE   /   FULL"))+"     %d / %d"%[m.belt,ctx.BELT]
  if m.feed>0.: ctx.rect(415,537,450*m.feed/ctx.FEED_SECONDS,6,ctx.GOLD)
 if action in ["driver","passenger"] and ctx.party.occupied("cab",1 if action=="driver" else -1): hint="SEAT OCCUPIED"
 if action in ["mount","cache"] and ctx.party.occupied("gun",1 if deck_point(ctx.origin).z>0 else -1): hint="MINIGUN IN USE"
 if hint!="" and ctx.lift<.1:
  ctx.rect(415,495,450,41,ctx.INK)
  ctx.center(522,hint,16,ctx.GOLD)

func enter_cab(side):
 if ctx.party.occupied("cab",side):
  ctx.say("SEAT OCCUPIED")
  return
 if ctx.seat==0:
  if ctx.closing_time>0.:
   ctx.cab.swing_door(ctx.closing_side,0.)
   ctx.closing_time=0.
  ctx.open_entry=not ctx.hinges.has(side)
  ctx.entry_time=1.13 if ctx.open_entry else ctx.ENTRY_DURATION
  ctx.entry_start=ctx.truck.to_local(ctx.origin)
 ctx.appearance.begin_crossing(side,ctx.seat==0)
 ctx.seat=side
 ctx.chase=false
 ctx.ads=0.
 ctx.lift=0.
 ctx.gps=false
 ctx.reload_time=0.
 ctx.speed=Vector3.ZERO
 ctx.vertical=0.
 ctx.pitch=-.127
 ctx.yaw=ctx.heading+PI*.5
 if ctx.seat==1:
  for node in ctx.cam.get_children(): node.hide()
  if not ctx.engine.playing:
   ctx.engine.volume_db=-26.
   ctx.engine.play()
 else:
  if ctx.slot>=2: ctx.handling.change_slot(0)
  ctx.yaw=ctx.heading
  ctx.recoil.clear()
  for node in ctx.cam.get_children(): node.show()
  ctx.handling.hands(0.,0.)
 if ctx.seat==1: ctx.pitch=-.238
 if ctx.entry_time>0.:
  if not ctx.open_entry: ctx.sound.field_cue("latch",1.,-11)
  for node in ctx.cam.get_children(): node.hide()
 else: ctx.sound.cab_sound(true)
 seated_view()
