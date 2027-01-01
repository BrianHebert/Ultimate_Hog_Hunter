extends "res://systems/system.gd"

# Physics bodies, player ragdoll, camera recovery and rig synchronization.

const MAX_DEBRIS=32

var grounded_time=0.

var follow_dir=Vector3.BACK

func physics_body(pos,size,mass,loose=true):
 var body=RigidBody3D.new()
 ctx.world.add_child(body)
 body.position=pos
 body.mass=mass
 body.collision_layer=4 if loose else 2
 body.collision_mask=1 if loose else 3
 body.continuous_cd=true
 body.angular_damp=1.26
 body.linear_damp=.36
 var mat=PhysicsMaterial.new()
 mat.bounce=.23 if loose else .08
 mat.friction=.83
 body.physics_material_override=mat
 var col=CollisionShape3D.new()
 var box=BoxShape3D.new()
 box.size=size
 col.shape=box
 body.add_child(col)
 if loose:
  body.set_meta("free_at",ctx.elapsed+.25)
  body.set_meta("expire",ctx.elapsed+14.)
  ctx.debris.append(body)
  if ctx.debris.size()>MAX_DEBRIS:
   ctx.debris.pop_front().queue_free()
 return body

# The hunter is simulated only during a blast. All parts share the initial
# launch velocity, with angular motion around the torso for a natural tumble.
func rag_part(center,size,kg,tint):
 var part=RigidBody3D.new()
 ctx.puppet.add_child(part)
 part.position=center
 part.mass=kg
 part.max_contacts_reported=3
 part.contact_monitor=true
 part.collision_layer=8
 part.collision_mask=9
 part.gravity_scale=1.48
 part.angular_damp=1.5
 part.linear_damp=.12
 part.continuous_cd=true
 var collider=CollisionShape3D.new()
 var box=BoxShape3D.new()
 box.size=size
 collider.shape=box
 part.add_child(collider)

 ctx.segments.append(part)
 return part

# Each link stores the same pivot in both segment frames. The hands and
# boots are rigid children of their lower limbs, never independently launched.
func connect_bones(a,b,anchor,role,side=0,rig=null):
 if rig==null: rig=ctx.puppet
 var joint=Generic6DOFJoint3D.new()
 joint.exclude_nodes_from_collision=true
 var lo=Vector3.ZERO
 var hi=Vector3.ZERO
 match role:
  "spine":
   lo=Vector3(-19,-20,-15)
   hi=Vector3(15,20,15)
  "neck":
   lo=Vector3(-26,-38,-20)
   hi=Vector3(33,38,20)
  "shoulder":
   lo=Vector3(-38,-33,-72 if side<0 else -7)
   hi=Vector3(94,33,7 if side<0 else 72)
  "elbow":
   hi.x=125.
  "hip":
   lo=Vector3(-26,-14,-40 if side<0 else -6)
   hi=Vector3(74,14,6 if side<0 else 40)
  "knee":
   lo.x=-119.
 # Lock all translation. Zero swing/twist at elbows and knees makes a hinge.
 for k in 3:
  var axis=["x","y","z"][k]
  joint.set("linear_limit_"+axis+"/enabled",true)
  joint.set("linear_limit_"+axis+"/lower_distance",0.)
  joint.set("linear_limit_"+axis+"/upper_distance",0.)
  joint.set("angular_limit_"+axis+"/enabled",true)
  # The joint measures A relative to B. The pose limits below are B relative to A.
  joint.set("angular_limit_"+axis+"/lower_angle",deg_to_rad(-hi[k]))
  joint.set("angular_limit_"+axis+"/upper_angle",deg_to_rad(-lo[k]))
 joint.position=anchor
 rig.add_child(joint)
 joint.node_a=joint.get_path_to(a)
 joint.node_b=joint.get_path_to(b)
 var pivot=rig.to_global(anchor)
 b.set_meta("link",[a,a.to_local(pivot),b.to_local(pivot),role,side,lo,hi])
 return joint

func build_player():
 ctx.puppet=ctx.group(ctx.world,ctx.origin+Vector3.UP*.12)
 ctx.puppet.rotation.y=ctx.yaw
 var shirt=ctx.colors[ctx.data.look[0]]
 var pants=ctx.colors[ctx.data.look[1]]
 var skin=ctx.skins[ctx.data.look[2]]
 ctx.chest=rag_part(Vector3(0,1.26,0),Vector3(.46,.558,.284),31.,shirt)
 ctx.chest.contact_monitor=true
 ctx.chest.max_contacts_reported=6
 var hips=rag_part(Vector3(0,.876,0),Vector3(.44,.214,.278),13.,pants)
 connect_bones(ctx.chest,hips,Vector3(0,.976,0),"spine")
 var head=rag_part(Vector3(0,1.787,0),Vector3(.535,.496,.452),5.3,skin)
 connect_bones(ctx.chest,head,Vector3(0,1.495,0),"neck")
 for d in [-1,1]:
  var x=d*.304
  var arm=rag_part(Vector3(x,1.318,0),Vector3(.153,.343,.168),3.8,shirt)
  var forearm=rag_part(Vector3(x,.976,0),Vector3(.132,.344,.138),2.,skin)
  connect_bones(ctx.chest,arm,Vector3(d*.257,1.447,0),"shoulder",d)
  connect_bones(arm,forearm,Vector3(x,1.147,0),"elbow",d)
  x=d*.121
  var thigh=rag_part(Vector3(x,.589,0),Vector3(.193,.381,.208),8.,pants)
  var shin=rag_part(Vector3(x,.207,0),Vector3(.176,.39,.192),4.2,pants)
  connect_bones(hips,thigh,Vector3(x,.78,0),"hip",d)
  connect_bones(thigh,shin,Vector3(x,.399,0),"knee",d)
 ctx.targets.bind_tumble_ragdoll()
 rig_visuals()
 for child in ctx.cam.get_children(): child.hide()
 follow_dir=Vector3.BACK.rotated(Vector3.UP,ctx.yaw)
 ctx.gps=false
 ctx.reload_time=0
 ctx.lift=0
 ctx.ads=0
 ctx.recoil.clear()
 ctx.swing=0
 ctx.ttl=0

func drop_charge():
 if ctx.charge_kind=="frag" and not ctx.charge_released and ctx.frag_age>=ctx.FRAG_PIN:
  ctx.utilities.release_charge("frag",true)
 ctx.utilities.clear_charge()

func throw_player(point,kind,strength):
 drop_charge()
 if ctx.feeding: ctx.turrets.end_feed()
 if ctx.gun_side: ctx.turrets.use_rotary(0)
 ctx.repairs.drop_tire()
 if ctx.seat: ctx.vehicles.leave_classic(true)
 ctx.chase=false
 # Resolve any mid-flip pose before the camera leaves the player's head.
 ctx.nv_phase=1.
 ctx.in_bed=false
 ctx.climb=0.
 var repeat=ctx.puppet!=null
 if not repeat: build_player()
 var away=ctx.origin-point
 away.y=0
 var direct_mine=kind=="mine" and strength>.82
 if away.length()<.15 or direct_mine:
  away=Vector3.RIGHT.rotated(Vector3.UP,randf()*TAU)
 else: away=away.normalized()
 var up=13.5 if direct_mine else 2.5+strength*(10. if kind=="rocket" else 8.)
 var out=5.1 if direct_mine else 1.2+strength*(10.4 if kind=="rocket" else 7.5)
 if kind=="wreck":
  up=6.+strength*14.
  out=5.+strength*14.
 if kind=="titan":
  up=9.5
  out=14.
 if kind=="bed":
  up=15.
  out=11.
 var launch_velocity=Vector3.UP*up+away*out
 if not repeat: launch_velocity+=ctx.speed*.23
 var spin=away.cross(Vector3.UP)*(1.75+strength*3.75)+Vector3.UP*randf_range(-.62,.62)
 ctx.chest.sleeping=false
 ctx.chest.linear_velocity=(launch_velocity+(ctx.chest.linear_velocity*.44 if repeat else Vector3.ZERO)).limit_length(27. if kind=="wreck" else 20.)
 ctx.chest.angular_velocity=spin
 # Proximal to distal: match velocities exactly at the two ends of each joint.
 for part in ctx.segments:
  if part==ctx.chest: continue
  var link=part.get_meta("link")
  var parent=link[0]
  var d=link[4]
  var bend=Vector3.ZERO
  if not repeat:
   match link[3]:
    "spine": bend.x=-.44
    "neck": bend.x=.45
    "shoulder": bend=Vector3(.81+d*.51,0,d*1.12)
    "elbow": bend.x=1.45-d*.56
    "hip": bend=Vector3(.62-d*.65,0,d*.38)
    "knee": bend.x=-1.04-d*.48
  part.sleeping=false
  var parent_arm=parent.global_basis*link[1]
  var child_arm=part.global_basis*link[2]
  var pivot_velocity=parent.linear_velocity+parent.angular_velocity.cross(parent_arm)
  part.angular_velocity=parent.angular_velocity+parent.global_basis*bend*(.45+.55*strength)
  part.linear_velocity=pivot_velocity-part.angular_velocity.cross(child_arm)
 ctx.airborne=0
 grounded_time=0
 ctx.speed=Vector3.ZERO
 ctx.vertical=0
 track_tumble()

func track_tumble():
 pose_visuals()
 var focus=ctx.chest.global_position
 var desired=focus+follow_dir*4.18+Vector3.UP*1.43
 var query=PhysicsRayQueryParameters3D.create(focus,desired,1)
 var result=ctx.get_world_3d().direct_space_state.intersect_ray(query)
 if not result.is_empty(): desired=result.position.lerp(focus,.095)
 desired.y=maxf(desired.y,ctx.terrain.floor_at(desired)+.4)
 ctx.cam.position=desired
 ctx.cam.fov=69
 if desired.distance_to(focus)>.05: ctx.cam.look_at(focus)

func follow_player(dt):
 ctx.airborne+=dt
 track_tumble()
 var pos=ctx.chest.global_position
 var floor_y=ctx.terrain.on_surface(pos).y
 ctx.origin=Vector3(pos.x,maxf(floor_y,pos.y-.82),pos.z)
 var near_floor=pos.y-floor_y<.64
 var landed=(near_floor and (ctx.chest.get_contact_count()>0 or ctx.chest.sleeping or pos.y-floor_y<.27)) or (ctx.chest.sleeping and pos.y-floor_y<1.25)
 if ctx.airborne>.53 and not landed and pos.y-floor_y<1.37:
  for part in ctx.segments:
   if part.get_contact_count()>0 and part.global_position.y-ctx.terrain.on_surface(part.global_position).y<.32:
    landed=true
    break
 if ctx.airborne>.29 and landed and absf(ctx.chest.linear_velocity.y)<2.1:
  grounded_time+=dt
 else: grounded_time=0
 if grounded_time>.15:
  recover_player(pos)

func recover_player(pos):
 # Resolve a standing position beside the impact if the body touched a trunk.
 var edge=ctx.farm.LIMIT if ctx.level_id==ctx.farm.LEVEL else (ctx.arena.HALF-1. if ctx.arena.active() else (400. if ctx.city.active() else 92.))
 var width=ctx.farm.WIDTH if ctx.level_id==ctx.farm.LEVEL else edge
 var landing=Vector3(clampf(pos.x,-width,width),pos.y if ctx.box_map() else 0.,clampf(pos.z,-edge,edge))
 landing.y=ctx.terrain.floor_at(landing)
 if ctx.vehicles.truck_blocked(landing):
  landing=ctx.truck.to_global(Vector3(0,0,2.5 if ctx.truck.to_local(landing).z>0 else -2.5))
  landing.y=ctx.terrain.floor_at(landing)
 if ctx.terrain.obstruct(landing,.61):
  for i in 32:
   var p=landing+Vector3.RIGHT.rotated(Vector3.UP,i*TAU/8)*(.8+floori(i/8.)*.59)
   p.y=ctx.terrain.floor_at(p)
   if abs(p.x)<=edge and abs(p.z)<=edge and not ctx.terrain.obstruct(p,.61):
    landing=p
    break
 ctx.origin=landing
 ctx.puppet.queue_free()
 ctx.puppet=null
 ctx.segments.clear()
 ctx.chest=null
 ctx.saved_motion.clear()
 ctx.speed=Vector3.ZERO
 ctx.vertical=0
 ctx.height=1.68
 ctx.pitch=clampf(ctx.pitch,-.66,.66)
 ctx.cam.position=ctx.origin+Vector3.UP*ctx.height
 ctx.cam.rotation=Vector3(ctx.pitch,ctx.yaw,0)
 ctx.cam.fov=76
 ctx.switch_time=.21
 for child in ctx.cam.get_children(): child.show()
 if ctx.slot<2: ctx.flash.hide()
 ctx.handling.hands(0.,0.)
 ctx.sound.play("boot10",.78,1)

# Render a true parented chain. Even during a hard collision, solver drift
# cannot separate a wrist from its elbow or a knee from its thigh.
func rig_visuals():
 ctx.chest.set_meta("pose",ctx.chest)
 for part in ctx.segments:
  if part==ctx.chest: continue
  var link=part.get_meta("link")
  var pose=ctx.group(link[0].get_meta("pose"))
  part.set_meta("pose",pose)
  for mesh in part.get_children():
   if mesh is MeshInstance3D: mesh.reparent(pose,false)

func pose_visuals():
 for part in ctx.segments:
  if part==ctx.chest: continue
  var link=part.get_meta("link")
  var pose=part.get_meta("pose")
  var relative=link[0].global_basis.transposed()*part.global_basis
  var angles=relative.get_euler(EULER_ORDER_ZYX)
  for k in 3: angles[k]=clampf(angles[k],deg_to_rad(link[5][k]),deg_to_rad(link[6][k]))
  pose.basis=Basis.from_euler(angles,EULER_ORDER_ZYX)
  pose.position=link[1]-pose.basis*link[2]
