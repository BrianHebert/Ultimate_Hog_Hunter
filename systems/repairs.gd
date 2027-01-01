extends "res://systems/system.gd"

# Wheel handling, damage, smoke, destruction and repair.

const CORNERS=["FRONT RIGHT","FRONT LEFT","REAR RIGHT","REAR LEFT"]

const REPAIR_SECONDS=10.
var workers=[]
var hidden_gear=[]

func restore_gear():
 for part in hidden_gear:
  if is_instance_valid(part): part.show()
 hidden_gear.clear()

func working():
 return ctx.mode=="hunt" and not ctx.practice and workers.has(ctx.party.local_id) and ctx.repair_time>0. and not ctx.seat and ctx.carried<0 and ctx.puppet==null and ctx.hp>0 and ctx.charge_kind==""

func work_point(feet,height):
 var p=ctx.truck.to_local(feet+Vector3.UP*minf(1.15,height-.22))
 return ctx.truck.to_global(p.clamp(Vector3(-3.,.61,-1.42),Vector3(3.46,1.27,1.42)))

func make_ratchet(rig):
 var tool=MeshInstance3D.new()
 rig.add_child(tool)
 tool.name="BodyRatchet"
 ctx.rod(tool,Vector3.ZERO,Vector3.BACK*.09,.063,"596573")
 ctx.rod(tool,Vector3.BACK*.063,Vector3.BACK*.108,.097,"bac5c4")
 ctx.rod(tool,Vector3.BACK*.108,Vector3.BACK*.12,.04,"37444b")
 ctx.rod(tool,Vector3(.025,0,.085),Vector3(.32,0,.085),.033,"ccd3ce")
 ctx.rod(tool,Vector3(.158,0,.085),Vector3(.34,0,.085),.058,"ce6328")
 for x in [.16,.19,.29,.33]:
  ctx.rod(tool,Vector3(x,0,.085),Vector3(x+.012,0,.085),.063,"293338")
 return tool

func repair_pose(rig,feet,height,first,dt):
 var tool=rig.get_node_or_null("BodyRatchet")
 if not tool: tool=make_ratchet(rig)
 if not tool.visible: tool.set_meta("in_use",false)
 tool.show()
 var contact=work_point(feet,height)
 var normal=feet-contact
 normal.y=0.
 if normal.length_squared()<.001: normal=ctx.truck.basis.z
 var frame=Basis.looking_at(-normal.normalized())
 var elapsed=ctx.repair_time
 if not tool.get_meta("in_use",false):
  tool.set_meta("start_work",elapsed)
  tool.set_meta("in_use",true)
 var reach=smoothstep(0.,.32,elapsed-tool.get_meta("start_work"))*(1.-smoothstep(REPAIR_SECONDS-.27,REPAIR_SECONDS,elapsed))
 var cycle=maxf(0.,elapsed-.28)/.63
 var phase=fposmod(cycle,1.)
 var pull=smoothstep(.03,.47,phase)-smoothstep(.56,.98,phase)
 var angle=lerpf(.64,-.74,pull)
 var pivot=contact+frame*Vector3(-.075,-.26*(1.-reach),.23*(1.-reach))
 tool.global_transform=Transform3D(frame*Basis(Vector3.BACK,angle),pivot)
 if first:
  for part in ctx.cam.get_children():
   if part.visible:
    hidden_gear.append(part)
    part.hide()
  var eye=contact+frame*Vector3(0,.42,.49)
  ctx.cam.position=ctx.cam.position.lerp(eye,reach)
  ctx.cam.basis=ctx.cam.basis.slerp(Basis.looking_at(contact-eye),reach)
  ctx.cam.fov=74.
  var beat=floori(cycle+.52)
  if beat!=tool.get_meta("beat",beat) and reach>.8: ctx.sound.play("metal",1.52,-14.)
  tool.set_meta("beat",beat)
 else:
  rig.basis=frame
 for j in 2:
  var i=6+j*7
  var side=j*2.-1.
  var grip=tool.to_global(Vector3(.247,0,.086)) if j else pivot+frame*Vector3(-.118,.024,.056)
  var hand=rig.to_local(grip)
  var shoulder=Vector3(.23*side,.39,0)
  var elbow=shoulder.lerp(hand,.49)+Vector3(.135*side,-.165,.055)
  ctx.extraction.cin_limb(rig.get_child(i+2),shoulder,elbow,.155)
  ctx.extraction.cin_limb(rig.get_child(i+3),elbow,hand,.112)
  rig.get_child(i+4).position=hand
  rig.get_child(i+4).rotation.z=angle if j else -.12

var char_shader

func init_wheels():
 ctx.loose_wheels.clear()
 ctx.carried=-1
 ctx.hubs.clear()
 ctx.bullet_marks.clear()
 for wheel in ctx.wheels:
  var loc=wheel.position
  wheel.set_meta("side",signf(loc.z))
  var hub=ctx.group(ctx.truck_body,loc)
  ctx.rod(hub,Vector3(0,0,-signf(loc.z)*.43),Vector3.ZERO,.214,"383432")
  ctx.rod(hub,Vector3.ZERO,Vector3(0,0,.081*signf(loc.z)),.337,"98573a")
  hub.hide()
  ctx.hubs.append(hub)

const BITES_TO_BREAK=4

func bite_wheel(slot):
 var hub=ctx.hubs[slot]
 if ctx.elapsed<hub.get_meta("bite_ready",-1.): return
 hub.set_meta("bite_ready",ctx.elapsed+.85)
 if ctx.level_id==ctx.farm.LEVEL and ctx.farm_run.guards>0:
  ctx.farm_run.guards-=1
  ctx.sound.location_sound("panel",hub.global_position,.68,-5.,48.,7.)
  return
 var hits=hub.get_meta("bites",0)+1
 hub.set_meta("bites",hits)
 ctx.sound.location_sound("panel",hub.global_position,.68,-5.,48.,7.)
 if hits>=BITES_TO_BREAK:
  knock_wheel(slot,ctx.truck.basis.z*signf(hub.position.z))
 elif ctx.seat:
  ctx.say("%s TIRE   %d / %d"%[CORNERS[slot],BITES_TO_BREAK-hits,BITES_TO_BREAK],.8)

func knock_wheel(i,dir):
 if ctx.loose_wheels.has(i): return
 ctx.party.relay("loose",[i,dir])
 var wheel=ctx.wheels[i]
 var out=ctx.truck.basis.z*signf(ctx.hubs[i].position.z)
 var rb=ctx.ragdoll.physics_body(wheel.global_position+out*.55+Vector3.UP*.18,Vector3.ONE,19.,false)
 rb.basis=ctx.truck.basis
 rb.collision_layer=16
 rb.collision_mask=1
 rb.linear_damp=1.36
 rb.angular_damp=1.78
 var tire=CylinderShape3D.new()
 tire.radius=.496
 tire.height=.57
 rb.get_child(0).shape=tire
 rb.get_child(0).rotation.x=PI*.5
 wheel.reparent(rb,false)
 wheel.transform=Transform3D(Basis.from_scale(Vector3(1,1,ctx.SPAN)),Vector3.ZERO)
 rb.linear_velocity=-ctx.truck.basis.x*ctx.cruising*.72+out*3.8+Vector3.UP*2.6+dir*.64
 rb.angular_velocity=ctx.truck.basis.z*(ctx.cruising*1.8+4.)+ctx.truck.basis.x*3.
 ctx.loose_wheels[i]=rb
 ctx.hubs[i].show()
 ctx.cruising*=.43
 ctx.sound.play("metal",.56)
 ctx.say(CORNERS[i]+" WHEEL LOST",2.3)

func nearest_tire():
 var nearest=-1
 var dist=2.38
 for i in ctx.loose_wheels:
  if ctx.party.occupied("wheel",i): continue
  var d=ctx.loose_wheels[i].position.distance_to(ctx.origin+Vector3.UP*.62)
  if d<dist:
   nearest=i
   dist=d
 return nearest

func refit_blocker():
 if ctx.truck_air: return "WAIT FOR LANDING"
 if ctx.overturned: return "FLIP TRUCK FIRST"
 if ctx.wrecked: return "REPAIR BODY FIRST"
 return ""

func wheel_use():
 if ctx.carried>=0 and refit_blocker()!="":
  ctx.say(refit_blocker()+"   /   Q  DROP WHEEL")
  return true
 if ctx.seat or ctx.in_bed or ctx.climb>0: return false
 if ctx.carried<0:
  var i=nearest_tire()
  if i<0: return false
  ctx.carried=i
  var rb=ctx.loose_wheels[i]
  rb.freeze=true
  rb.collision_layer=0
  rb.collision_mask=0
  for part in ctx.cam.get_children(): part.hide()
  ctx.gps=false
  ctx.ads=0.
  ctx.lift=0.
  ctx.reload_time=0.
  hold_tire()
  ctx.sound.play("metal",.88)
 else:
  var slot=nearest_hub()
  if slot<0: return true
  attach_wheel(slot)
  free_hands()
 return true

func nearest_hub():
 if refit_blocker()!="": return -1
 if ctx.carried<0 or Vector2(ctx.cruising,ctx.slide_speed).length()>=.65: return -1
 var best=1.86
 var slot=-1
 for i in ctx.loose_wheels:
  if ctx.party.occupied("wheel",i): continue
  var dist=ctx.hubs[i].global_position.distance_to(ctx.origin+Vector3.UP*.54)
  if dist<best:
   best=dist
   slot=i
 return slot

func mount_reachable():
 return nearest_hub()>=0

func hold_tire():
 var rb=ctx.loose_wheels[ctx.carried]
 rb.global_transform=ctx.cam.global_transform*Transform3D(Basis(Vector3.UP,-.47),Vector3(.51,-.557,-1.09))

func drop_tire():
 if ctx.carried<0: return
 var rb=ctx.loose_wheels[ctx.carried]
 rb.position=ctx.origin+Vector3.UP*1.07
 rb.freeze=false
 rb.collision_layer=16
 rb.collision_mask=1
 rb.linear_velocity=-ctx.cam.basis.z*1.7
 rb.angular_velocity=Vector3.ZERO
 free_hands()

func free_hands():
 ctx.carried=-1
 for part in ctx.cam.get_children(): part.show()
 ctx.handling.hands(0.,0.)
 ctx.sound.play("metal",1.26)

func tire_hud():
 var blocker=refit_blocker()
 for i in ctx.loose_wheels:
  if blocker!="" and ctx.carried>=0: continue
  var marker=ctx.hubs[i] if ctx.carried>=0 else ctx.loose_wheels[i]
  var p=marker.global_position+Vector3.UP*.61
  if ctx.cam.is_position_behind(p): continue
  var loc=ctx.cam.unproject_position(p)
  if loc.x>57 and loc.x<1222 and loc.y>72 and loc.y<606:
   ctx.rect(loc.x-55,loc.y-19,110,26,ctx.INK)
   ctx.txt(loc.x-47,loc.y,("HUB" if ctx.carried>=0 else "TIRE")+"  %dm"%roundi(p.distance_to(ctx.cam.position)),14,ctx.GOLD)
 if ctx.seat==1 and not ctx.loose_wheels.is_empty():
  ctx.rect(425,26,430,42,ctx.INK)
  ctx.center(54,"MISSING WHEELS   %d   /   F  EXIT TO REPAIR"%ctx.loose_wheels.size(),16,ctx.GOLD)
 if ctx.seat or ctx.in_bed: return
 if ctx.carried>=0:
  ctx.rect(391,533,498,46,ctx.INK)
  var slot=nearest_hub()
  ctx.center(562,(blocker if blocker!="" else ("F   REFIT   "+CORNERS[slot] if slot>=0 else "CARRY TO ANY EMPTY HUB"))+"     /     Q   DROP",16,ctx.GOLD)
 elif nearest_tire()>=0:
  ctx.rect(422,493,436,44,ctx.INK)
  ctx.center(522,"F   RETRIEVE WHEEL     /     E   FLIP TRUCK" if ctx.overturned and ctx.vehicles.truck_action()=="flip" else "F   RETRIEVE WHEEL",17,ctx.GOLD)

func wheel_contact(p):
 if p.distance_squared_to(ctx.truck.position)>24.: return -1
 for i in 4:
  if ctx.loose_wheels.has(i): continue
  var q=ctx.wheels[i].to_local(p)
  if absf(q.z)<=.31 and Vector2(q.x,q.y).length()<.51: return i
 return -1

func truck_shot(p,b,boxes=[]):
 if p.distance_squared_to(ctx.truck.position)>25.: return false
 var dir=b.v.normalized()
 var wheel=wheel_contact(p)
 if wheel>=0:
  knock_wheel(wheel,dir)
  ctx.projectiles.burst(p,"353335")
  return true
 var local:Vector3=ctx.truck.to_local(p)
 if boxes.is_empty(): boxes.assign(ctx.vehicles.truck_panels())
 var struck=false
 for box:AABB in boxes:
  if box.has_point(local):
   struck=true
   break
 if not struck: return false
 if ctx.wrecked:
  ctx.projectiles.burst(p,"776659")
  return true
 var incoming=ctx.truck.basis.inverse()*dir
 var power=clampf(b.damage/960.,.039,.235)
 var old_doors=ctx.hinges.size()
 var old_front=ctx.damage_rig.front_loss
 var old_glass=ctx.damage_rig.glass_lost
 ctx.damage_rig.hit(ctx,local,incoming,power)
 if old_doors!=ctx.hinges.size() or old_front!=ctx.damage_rig.front_loss or old_glass!=ctx.damage_rig.glass_lost: boxes.clear()
 # Seat each mark directly on the nearest struck triangle after deformation.
 var best:=1.36
 var surface
 var at
 var start:Vector3=p-dir*.86
 var block:int=ctx.damage_rig.BLOCK
 for panel in ctx.damage_rig.panels:
  var node:MeshInstance3D=panel.node
  if not node.visible or not panel.box.grow(.91).has_point(local): continue
  if not panel.has("rest"): ctx.damage_rig.prepare(panel)
  var a:Vector3=panel.frame*node.to_local(start)
  var ray:Vector3=panel.frame.basis*(node.global_basis.inverse()*dir)
  var shift:float=panel.shift
  if panel.box.grow(shift).intersects_segment(a,a+ray*best)==null: continue
  var faces:PackedVector3Array=panel.now
  var rest:PackedVector3Array=panel.rest
  var indices:PackedInt32Array=panel.indices
  var blocks:Array[AABB]=panel.blocks
  for index in blocks.size():
   if blocks[index].grow(shift).intersects_segment(a,a+ray*best)==null: continue
   var first:int=index*block
   for j in range(first,mini(first+block,indices.size()),3):
    var u:=indices[j]
    var v:=indices[j+1]
    var k:=indices[j+2]
    var hit=Geometry3D.ray_intersects_triangle(a,ray,faces[u],faces[v],faces[k])
    if hit==null: continue
    var distance=ray.dot(hit-a)/ray.length_squared()
    if distance>=best: continue
    best=distance
    surface=panel
    var w=Geometry3D.get_triangle_barycentric_coords(hit,faces[u],faces[v],faces[k])
    at=rest[u]*w.x+rest[v]*w.y+rest[k]*w.z
 if surface!=null and surface.node!=ctx.damage_rig.glass:
  ctx.damage_rig.stamp(surface,at,.032+power*.19,ctx.bullet_marks)
 ctx.sound.play("metal",1.47,-11)
 return true

func truck_blast(p,radius,power):
 if ctx.wrecked: return
 var source=ctx.truck.to_local(p)
 var point=source.clamp(Vector3(-3.+ctx.damage_rig.front_loss,.56,-1.29),Vector3(3.48,1.53,1.29))
 var strength=power/600.*pow(maxf(0.,1.-source.distance_to(point)/radius),2.)
 if strength<=0.: return
 var push=(point-source+Vector3(-source.x*.23,.63,-source.z*.36)).normalized()
 ctx.damage_rig.hit(ctx,point,push,strength)
 for i in 4:
  if i==ctx.carried: continue
  var loose=ctx.loose_wheels.has(i)
  var pos=ctx.loose_wheels[i].global_position if loose else ctx.hubs[i].global_position
  var delta=pos-p
  var energy=power*pow(maxf(0.,1.-delta.length()/radius),2.)
  if energy<8. or (not loose and energy<196.): continue
  var away=(delta.normalized()+Vector3.UP*.95+ctx.truck.basis.z*signf(ctx.hubs[i].position.z)*.45).normalized()
  if not loose: knock_wheel(i,away)
  var rb=ctx.loose_wheels[i]
  rb.sleeping=false
  rb.linear_velocity=(rb.linear_velocity+away*minf(12.,energy*.025)).limit_length(17.)
  rb.angular_velocity+=Vector3(7.,-4.,11.)*minf(1.,energy/350.)
 ctx.cruising-=push.x*strength*6.
 ctx.slide_speed+=push.z*strength*6.
 ctx.spin_rate+=clampf(point.cross(push).y*strength*.71,-1.45,1.45)
 ctx.impact_rate+=Vector2(-point.z*push.y-push.z,point.x*push.y+push.x)*strength*2.4

func stress_doors(point,force):
 for side in ctx.hinges.keys():
  var local=ctx.hinges[side].to_local(ctx.truck.to_global(point))
  var gap=local.distance_to(local.clamp(Vector3(0,-.27,-.07),Vector3(1.15,.31,.07)))
  ctx.hinge_wear[side]+=force*(1.-smoothstep(.1,.89+force*.95,gap))
  if ctx.hinge_wear[side]<.56: continue
  var pivot=ctx.hinges[side]
  var outward=ctx.truck.basis.z*side
  var rb=ctx.ragdoll.physics_body(pivot.to_global(Vector3(.57,.015,0)),Vector3(1.15,.58,.18),17.)
  rb.basis=ctx.truck.basis
  for panel in ctx.damage_rig.panels.duplicate():
   if panel.node.get_parent()==pivot:
    ctx.damage_rig.panels.erase(panel)
    panel.node.reparent(rb,true)
  ctx.anatomy.fit_fragment(rb)
  rb.add_collision_exception_with(ctx.truck.get_node("TruckCollision"))
  rb.linear_velocity=-ctx.truck.basis.x*ctx.cruising*.8+outward*(1.7+force*5.)+Vector3.UP*(1.+force*3.)
  if ctx.truck_air and is_instance_valid(ctx.tumble_truck):
   rb.add_collision_exception_with(ctx.tumble_truck)
   rb.linear_velocity+=ctx.tumble_truck.linear_velocity
  rb.angular_velocity=ctx.truck.basis*Vector3(3.*side,-4.*side,1.8)
  ctx.hinges.erase(side)
  ctx.handles.erase(side)
  pivot.queue_free()
  ctx.damage_rig.broken+=1
  ctx.sound.play("metal",.68)

func can_rebuild():
 if ctx.hp<=0 or ctx.charge_kind!="" or ctx.gps or ctx.entry_time>0. or ctx.reload_time>0.: return false
 if ctx.party.active and (ctx.party.busy(ctx.party.sim_id) or ctx.party.riders_present()): return false
 if ctx.truck_air or ctx.overturned: return false
 if ctx.seat or ctx.in_bed or ctx.climb>0. or ctx.puppet!=null or ctx.carried>=0 or ctx.vertical!=0.: return false
 if not ctx.wrecked and (ctx.damage_rig.wear<=0. or Vector2(ctx.cruising,ctx.slide_speed).length()>.5): return false
 var p=ctx.truck.to_local(ctx.origin+Vector3.UP*.85)
 return p.distance_to(p.clamp(Vector3(-3.,.45,-1.32),Vector3(3.54,1.6,1.32)))<1.55

func update_chassis(dt,held):
 if not ctx.wrecked and ctx.damage_rig.wear>=ctx.BODY_LIMIT:
  destroy_classic()
  return
 if not ctx.wrecked and ctx.damage_rig.wear>=ctx.BODY_LIMIT*.7: hood_smoke(dt)
 var sink=move_toward(ctx.settle,.345 if ctx.loose_wheels.size()==4 else 0.,dt*1.26)
 if sink!=ctx.settle:
  ctx.truck.position.y+=ctx.settle-sink
  ctx.settle=sink
 workers=ctx.party.guest_repair.duplicate() if ctx.party.active else []
 if held and can_rebuild(): workers.append(1)
 if not workers.is_empty():
  ctx.repair_time=minf(REPAIR_SECONDS,ctx.repair_time+dt*repair_rate())
  if ctx.repair_time>=REPAIR_SECONDS: rebuild_classic()

func repair_rate():
 return 2. if ctx.level_id==ctx.farm.LEVEL and ctx.crossings.earned(3) else 1.

func chassis_hud():
 if ctx.entry_time>0.: return
 var close=can_rebuild()
 if not close and not ctx.seat: return
 var health=clampf(1.-ctx.damage_rig.wear/ctx.BODY_LIMIT,0.,1.)
 if ctx.seat and ctx.level_id==ctx.farm.LEVEL:
  ctx.farm_run.vehicle_status(health)
  return
 var y=567 if working() else (414 if close else 88)
 ctx.rect(466,y,348,55,ctx.INK)
 var hint="BODY   %d%%"%ceili(health*100.) if not ctx.wrecked else "WRECK"
 var progress=close and ctx.repair_time>0.
 if progress:
  hint=("REPAIRING" if not workers.is_empty() else "H   RESUME")+"   %d%%    /    %.1fs LEFT"%[floori(ctx.repair_time*100./REPAIR_SECONDS),(REPAIR_SECONDS-ctx.repair_time)/repair_rate()]
 elif close: hint+="    /    HOLD H   REPAIR"
 ctx.center(y+24,hint,16,ctx.WHITE)
 ctx.rect(482,y+36,316,6,Color("354349"))
 ctx.rect(482,y+36,316*(ctx.repair_time/REPAIR_SECONDS if progress else health),6,ctx.GOLD if progress or health>.3 else Color("e85c36"))

func scorch(panel):
 if char_shader==null:
  char_shader=Shader.new()
  char_shader.code="""
shader_type spatial;
render_mode cull_disabled;
uniform vec4 paint : source_color;
uniform mat4 frame;
varying vec3 chassis;
void vertex(){chassis=(frame*vec4(VERTEX,1.0)).xyz;}
float hash3(vec3 p){
 p=fract(p*vec3(.1031,.103,.0973));
 p+=dot(p,p.yzx+33.33);
 return fract((p.x+p.y)*p.z);
}
float grain(vec3 p){
 vec3 a=floor(p),f=fract(p);
 f=f*f*(3.0-2.0*f);
 vec2 h=vec2(0.,1.);
 return mix(mix(mix(hash3(a),hash3(a+h.yxx),f.x),mix(hash3(a+h.xyx),hash3(a+h.yyx),f.x),f.y),
 mix(mix(hash3(a+h.xxy),hash3(a+h.yxy),f.x),mix(hash3(a+h.xyy),hash3(a+h.yyy),f.x),f.y),f.z);
}
void fragment(){
 vec3 p=chassis;
 float ash=grain(p*3.1)*.51+grain(p*10.)*.32+grain(p*48.)*.17;
 float heat=ash+.26-.075*p.x;
 vec3 soot=mix(vec3(.009,.008,.008),vec3(.085,.074,.064),ash*ash);
 vec3 rust=mix(vec3(.095,.032,.012),vec3(.26,.121,.045),ash);
 vec3 base=mix(paint.rgb*.38,rust,smoothstep(.42,.54,heat));
 ALBEDO=mix(base,soot,smoothstep(.54,.64,heat));
 ROUGHNESS=.96;
}
"""
 var node=panel.node
 var mat=ShaderMaterial.new()
 mat.shader=char_shader
 mat.set_shader_parameter("paint",node.mesh.surface_get_material(0).albedo_color)
 mat.set_shader_parameter("frame",ctx.truck.global_transform.affine_inverse()*node.global_transform)
 node.material_override=mat

func destroy_classic():
 for guest in ctx.party.guests.values():
  if guest.seat or guest.in_bed or guest.climb>0: ctx.party.eject(guest)
 if ctx.feeding: ctx.turrets.end_feed()
 if ctx.gun_side: ctx.turrets.use_rotary(0)
 for m in ctx.mounts.values():
  m.stand.hide()
  m.cache.hide()
 if ctx.wrecked: return
 workers.clear()
 ctx.wrecked=true
 ctx.party.relay("wreck")
 for puff in ctx.exhaust_cloud: puff.n.hide()
 ctx.repair_time=0.
 var center_point=ctx.truck.to_global(Vector3(-.55,1.,0))
 var motion=-ctx.truck.basis.x*ctx.cruising+ctx.truck.basis.z*ctx.slide_speed
 ctx.engine.stop()
 ctx.damage_rig.glass_lost=true
 ctx.damage_rig.glass.hide()
 var cab=ctx.truck.get_node("TruckCollision/Cab")
 cab.shape.size.y=1.36
 cab.position.y=.68
 var roof=ctx.ragdoll.physics_body(ctx.truck.to_global(Vector3(-.79,2.21,0)),Vector3(1.48,.16,2.54),23.)
 roof.basis=ctx.truck.basis
 roof.add_collision_exception_with(ctx.truck.get_node("TruckCollision"))
 for panel in ctx.damage_rig.panels.duplicate():
  if panel.node==ctx.damage_rig.glass: continue
  scorch(panel)
  if panel.frame.origin.y>2.1:
   panel.node.reparent(roof,true)
   ctx.damage_rig.panels.erase(panel)
 for i in 4:
  if ctx.loose_wheels.has(i): continue
  knock_wheel(i,Vector3.ZERO)
  var tire=ctx.loose_wheels[i]
  var radial=(ctx.hubs[i].global_position-center_point).normalized()
  tire.linear_damp=.54
  tire.linear_velocity=motion*.55+radial*15.+Vector3.UP*(12.+i)
  tire.angular_velocity=Vector3(10.-i,5.*i,16.)
 ctx.cruising=0.
 ctx.slide_speed=0.
 ctx.spin_rate=0.
 ctx.impact_rate=Vector2.ZERO
 ctx.impact_spring=Vector2.ZERO
 ctx.utilities.explode(center_point,"wreck")
 roof.linear_velocity=motion*.65+Vector3.UP*13.-ctx.truck.basis.x*5.+ctx.truck.basis.z*3.
 roof.angular_velocity=ctx.truck.basis*Vector3(4.,1.7,-3.)
 ctx.say("CLASSIC DESTROYED   /   HOLD H NEAR WRECK",3.)

func rebuild_classic():
 ctx.party.relay("repair")
 var old=ctx.truck
 var pose=ctx.truck.transform
 var saved_settle=ctx.settle
 var saved_guns=ctx.mounts.duplicate()
 var angle=ctx.heading
 var missing=ctx.loose_wheels.duplicate()
 var original=ctx.wheels.duplicate()
 old.queue_free()
 ctx.vehicles.create_classic()
 ctx.heading=angle
 ctx.truck.transform=pose
 ctx.settle=saved_settle
 for side in ctx.mounts:
  for field in ["belt","heat","delay","locked"]: ctx.mounts[side][field]=saved_guns[side][field]
  ctx.models.position_links(ctx.mounts[side].box,ctx.mounts[side].belt)
 for i in missing:
  ctx.wheels[i].queue_free()
  ctx.wheels[i]=original[i]
  ctx.loose_wheels[i]=missing[i]
  ctx.hubs[i].show()
 ctx.sound.play("metal",1.15)
 ctx.say("BODY RESTORED   /   %d WHEELS MISSING"%missing.size(),2.5)

func hood_smoke(dt):
 var heat=clampf((ctx.damage_rig.wear/ctx.BODY_LIMIT-.7)/.3,0.,1.)
 ctx.puff_wait-=dt
 if ctx.puff_wait<=0.:
  ctx.puff_wait=lerpf(.17,.082,heat)
  var puff
  for item in ctx.exhaust_cloud:
   if not item.n.visible:
    puff=item
    break
  if puff==null and ctx.exhaust_cloud.size()<24:
   var n=ctx.shape(ctx.truck,Vector3.ZERO,Vector3.ONE,"393a3b",1)
   n.top_level=true
   n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   n.material_override=n.mesh.material.duplicate()
   n.material_override.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
   puff={"n":n}
   ctx.exhaust_cloud.append(puff)
  if puff!=null:
   puff.age=0.
   puff.n.show()
   puff.n.global_position=ctx.truck.to_global(Vector3(-2.23+ctx.damage_rig.front_loss*.65,1.41,-.43+randf_range(-.15,.15)))
   puff.v=Vector3(randf_range(-.24,.24),randf_range(1.23,1.65),randf_range(-.22,.22))+ctx.truck.basis.x*(.35-.16*ctx.cruising)
 for p in ctx.exhaust_cloud:
  if not p.n.visible: continue
  p.age+=dt
  var u=p.age/1.78
  if u>=1.:
   p.n.hide()
   continue
  p.n.position+=p.v*dt
  p.n.scale=Vector3(1.,.93,1.)*(.21+u*1.02+.22*heat)
  var shade=.32-.18*heat+.09*u
  p.n.material_override.albedo_color=Color(shade,shade,shade+.008,(.52+.28*heat)*(1.-smoothstep(.18,1.,u)))

func attach_wheel(slot):
 ctx.party.relay("attach",[ctx.carried,slot])
 var wheel=ctx.wheels[ctx.carried]
 var rb=ctx.loose_wheels[ctx.carried]
 # Missing slots index the remaining loose bodies. Swap both together.
 if slot!=ctx.carried:
  ctx.wheels[ctx.carried]=ctx.wheels[slot]
  ctx.loose_wheels[ctx.carried]=ctx.loose_wheels[slot]
  ctx.wheels[slot]=wheel
 ctx.loose_wheels.erase(slot)
 ctx.hubs[slot].set_meta("bites",0)
 ctx.hubs[slot].set_meta("bite_ready",ctx.elapsed+.85)
 wheel.reparent(ctx.truck_body,false)
 wheel.transform=Transform3D(Basis.IDENTITY,ctx.hubs[slot].position)
 if wheel.get_meta("side")!=signf(ctx.hubs[slot].position.z):
  for part in wheel.get_children():
   part.transform=Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO)*part.transform
  wheel.set_meta("side",signf(ctx.hubs[slot].position.z))
 ctx.hubs[slot].hide()
 rb.queue_free()
 ctx.say("WHEEL SECURED")
 ctx.carried=-1
