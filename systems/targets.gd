extends "res://systems/system.gd"

# Test range, target anatomy, patrol and injury poses.

var hunter_wound

const TARGET_POS=Vector3(0,.946,-7)

const RANGE_INK="203139"

const STRIPE="f0ae42"

func range_wall(at,size,c):
 ctx.shape(ctx.world,at,size,c)
 var wall=StaticBody3D.new()
 ctx.world.add_child(wall)
 wall.position=at
 var col=CollisionShape3D.new()
 wall.add_child(col)
 col.shape=BoxShape3D.new()
 col.shape.size=size

func range_text(at,value,size,c):
 var label=Label3D.new()
 label.text=value
 label.font_size=84
 label.pixel_size=size/84.
 label.outline_size=0
 label.modulate=Color(c)
 label.position=at
 ctx.world.add_child(label)
 return label

func build_range():
 ctx.truck=null
 ctx.cruising=0.
 ctx.env.background_mode=Environment.BG_SKY
 var sky=Sky.new()
 var light=ProceduralSkyMaterial.new()
 light.sky_top_color=Color("4e83a1")
 light.sky_horizon_color=Color("ffedd2")
 sky.sky_material=light
 ctx.env.sky=sky
 ctx.lights.set_light_cycle(false,true)
 ctx.env.fog_enabled=false
 range_wall(Vector3(0,-.19,-3),Vector3(22,.38,34),"968972")
 range_wall(Vector3(0,1.97,13.25),Vector3(21,4,.5),"6f7468")
 range_wall(Vector3(0,2.43,-19.25),Vector3(21,4.86,.5),RANGE_INK)
 ctx.shape(ctx.world,Vector3(0,4.06,-18.91),Vector3(21,.28,.34),"80503a")
 ctx.shape(ctx.world,Vector3(0,4.33,-18.88),Vector3(21,.17,.55),"ba7950")
 for post in [-9.,-6.,-2.9,2.9,6.,9.]:
  ctx.shape(ctx.world,Vector3(post,1.98,-18.87),Vector3(.16,3.98,.21),"966345")
  for brace in [-1,1]:
   ctx.shape(ctx.world,Vector3(post+.32*brace,3.64,-18.79),Vector3(.11,.89,.145),"c68d5b").rotation.z=-brace*.79
 for j in 39:
  ctx.shape(ctx.world,Vector3((j-19)*.54,1.94,-18.956),Vector3(.515,3.82,.075),"49645e" if j%2 else "526b64")
 var range_pines=SurfaceTool.new()
 range_pines.begin(Mesh.PRIMITIVE_TRIANGLES)
 for d in [-1,1]:
  range_wall(Vector3(d*10.25,1.43,-3),Vector3(.5,2.86,32),"768477")
  ctx.shape(ctx.world,Vector3(d*10.16,2.93,-3),Vector3(.6,.14,32),RANGE_INK)
  for j in 12:
   ctx.shape(ctx.world,Vector3(9.93*d,1.46,-18.8+j*2.87),Vector3(.19,3.04,.17),RANGE_INK)
  ctx.shape(ctx.world,Vector3(d*9.969,1.,-3),Vector3(.067,.13,32),STRIPE)
  ctx.shape(ctx.world,Vector3(d*1.24,.008,2.7),Vector3(.064,.012,20.5),"f4e5c0")
  for j in 20:
   ctx.shape(ctx.world,Vector3(d*1.46,.009,-7+j),Vector3(.27 if j%5 else .68,.015,.044),STRIPE)
  for j in 11:
   ctx.shape(ctx.world,Vector3(d*4.18,.009,-11.6+j*2.3),Vector3(2.78,.014,.026),"565f5b")
  ctx.shape(ctx.world,Vector3(d*8.5,1.7,-18.83),Vector3(1.55,2.55,.14),"283434")
  for j in 5:
   ctx.rod(ctx.world,Vector3(d*8.5,1.87,-18.73+j*.014),Vector3(d*8.5,1.87,-18.72+j*.014),1.33-j*.253,[ "c4b58e","333f3f","c4b58e","333f3f","bf532c"][j])
  for j in 6:
   ctx.shape(ctx.world,Vector3(d*(1.86+j*.27),3.27,-18.865),Vector3(.127,.46,.029),STRIPE).rotation.z=-.41
  for j in 14:
   var tree=Vector3(d*(13.+j%4*1.36),0,-21.+j*2.58)
   ctx.terrain.pine_crown(range_pines,tree,6.8+j%3)
 var pine_mesh=MeshInstance3D.new()
 pine_mesh.mesh=range_pines.commit()
 var needles=StandardMaterial3D.new()
 needles.vertex_color_use_as_albedo=true
 needles.vertex_color_is_srgb=true
 needles.cull_mode=BaseMaterial3D.CULL_DISABLED
 pine_mesh.material_override=needles
 ctx.world.add_child(pine_mesh)
 for layer in 2:
  ctx.shape(ctx.world,Vector3(0,4.94+layer*.16,-19.14),Vector3(21,.126,.48),STRIPE if not layer else RANGE_INK)
 range_text(Vector3(0,4.354,-18.92),"02       /       T E S T    R A N G E",.53,"ffda81")
 for d in [-1,1]:
  range_text(Vector3(d*5.2,2.94,-18.845),"LATERAL" if d<0 else "DEPTH",.49,"b6c1b2")
 for j in 4:
  var z=-2+j*5.
  ctx.shape(ctx.world,Vector3(0,.008,z),Vector3(2.45,.013,.044),STRIPE)
  range_text(Vector3(2.17,.021,z),"%02d m"%((j+1)*5),.273,"ffd776").rotation.x=-PI*.5
 ctx.shape(ctx.world,Vector3(0,.007,-7),Vector3(2.14,.014,1.45),RANGE_INK)
 for d in [-1,1]: ctx.shape(ctx.world,Vector3(.97*d,.02,-7),Vector3(.062,.023,1.36),STRIPE)
 for lane in patrol_routes():
  var line=lane[1]-lane[0]
  for k in 18:
   var at=lane[0]+line*((k+.5)/18.)
   at.y=.024
   ctx.shape(ctx.world,at,Vector3(.09,.012,line.length()/32.),"84dccc").rotation.y=atan2(line.x,line.z)
  for endpoint in lane:
   ctx.shape(ctx.world,Vector3(endpoint.x,.026,endpoint.z),Vector3(.54,.015,.54),STRIPE)
 reset_target()

func reset_target():
 if ctx.party.active and ctx.party.hosting and not ctx.party.loading: ctx.party.reset_range.rpc(ctx.party.round_id)
 for actor in ctx.range_actors: actor.rig.queue_free()
 ctx.range_actors.clear()
 for rb in ctx.debris.duplicate():
  if rb.has_meta("range_piece"):
   ctx.debris.erase(rb)
   rb.queue_free()
 for pool in ctx.blood_pools: pool.queue_free()
 ctx.blood_pools.clear()
 ctx.range_hits=0
 ctx.target_zones.clear()
 var fixed=make_actor(TARGET_POS)
 ctx.dummy=fixed.rig
 ctx.target_zones=fixed.zones
 for lane in patrol_routes():
  var actor=make_actor(lane[0])
  actor.route=lane
  actor.time=0.
  walk_actor(actor,0.)
  for node in actor.parts: node.set_meta("bind",node.transform)
 if Vector2(ctx.origin.x,ctx.origin.z+7.).length()<.9: ctx.origin=Vector3(0,0,-5.5)
 if ctx.mode=="hunt":
  ctx.grenades=3
  ctx.rockets=2
  ctx.mines=2
  for charge in ctx.ordnance: charge.n.queue_free()
  ctx.ordnance.clear()
  ctx.mine_count=0
  for b in ctx.rounds: b.n.queue_free()
  ctx.rounds.clear()

func target_zone(p):
 for actor in ctx.range_actors:
  var index=actor_zone(actor,p)
  if index>=0: return index
 return -1

func actor_zone(actor,p):
 if not actor.has("fallen") and p.distance_squared_to(actor.rig.position)>1.54: return -1
 for i in [1,3,5,2,4,10,11,8,9,6,7,0]:
  var zone=actor.zones[i]
  if zone.gone: continue
  for part in zone.parts:
   var local=part.to_local(p)
   if not part.get_aabb().has_point(local): continue
   if part.mesh is CylinderMesh and Vector2(local.x,local.z).length()>.51: continue
   if part.mesh is SphereMesh and local.length()>.52: continue
   actor.contact=part
   return i
 return -1

func target_distance(p,dir,limit):
 for actor in ctx.range_actors: limit=actor_distance(actor,p,dir,limit)
 return limit

func actor_distance(actor,p,dir,limit):
 for zone in actor.zones:
  if zone.gone: continue
  for node in zone.parts:
   var hit=node.get_aabb().intersects_segment(node.to_local(p),node.to_local(p+dir*limit))
   if hit!=null: limit=minf(limit,node.to_global(hit).distance_to(p))
 return limit

func target_shot(p,damage,cartridge,direction):
 for actor in ctx.range_actors:
  if actor_shot(actor,p,damage,cartridge,direction): return true
 return false

func actor_shot(actor,p,damage,cartridge,direction):
 var i=actor_zone(actor,p)
 if i<0: return false
 return apply_range_hit(actor,i,p,damage,cartridge,direction)

func apply_range_hit(actor,i,p,damage,cartridge,direction,shooter=ctx.party.sim_id):
 if ctx.party.active and ctx.party.hosting: ctx.party.target_hit.rpc(ctx.party.round_id,ctx.range_actors.find(actor),i,actor.zones[i].parts.find(actor.contact),actor.contact.to_local(p),damage,cartridge,direction,shooter)
 if ctx.party.is_local_hit(shooter):
  ctx.range_hits+=1
  ctx.mark=.21
 ctx.gunmen.wake_body(actor)
 var zone=actor.zones[i]
 zone.damage+=damage
 var radius=ctx.CARTRIDGES[cartridge][0] if cartridge!="" else .125
 var offset=Vector3(0,.6,-.18)
 var pose=Transform3D(Basis.from_scale(Vector3.ONE*.71),offset)
 var map=ctx.anatomy.stamp_damage(actor.rig,pose*actor.contact.get_meta("bind",actor.contact.transform)*actor.contact.to_local(p),minf(.21,radius)*.71)
 for part in zone.parts:
  if part.mesh.get_surface_count()==0: continue
  if not part.has_meta("cut"):
   var shell=ShaderMaterial.new()
   if hunter_wound==null:
    hunter_wound=Shader.new()
    # Match the outfit material's vertex_color_is_srgb conversion before interpolation.
    var color_vertex="""
 if(!OUTPUT_IS_SRGB){
  COLOR.rgb=mix(pow((COLOR.rgb+vec3(.055))/1.055,vec3(2.4)),COLOR.rgb/12.92,lessThan(COLOR.rgb,vec3(.04045)));
 }
"""
    hunter_wound.code=ctx.wound_shader.code.replace("hide_color.rgb","COLOR.rgb").replace("void vertex() {","void vertex() {"+color_vertex).replace("ROUGHNESS=0.8;","ROUGHNESS=0.9;")
   shell.shader=hunter_wound
   shell.set_shader_parameter("piece",pose*part.get_meta("bind",part.transform))
   shell.set_shader_parameter("hide_color",part.mesh.surface_get_material(0).albedo_color)
   shell.set_shader_parameter("damage_map",map)
   part.material_override=shell
   var inside=MeshInstance3D.new()
   inside.mesh=part.mesh
   part.add_child(inside)
   inside.scale=Vector3.ONE*.79
   var tissue=StandardMaterial3D.new()
   tissue.albedo_color=Color("862432")
   inside.material_override=tissue
   part.set_meta("cut",true)
 ctx.projectiles.burst(p,"872633")
 if i==0 and zone.damage>=235.:
  if not actor.has("fallen"): collapse_target(actor,direction)
  else: zone.body.apply_central_impulse(direction*minf(damage*.04,6.))
  return true
 if zone.damage>=[235.,95.,76.,58.,76.,58.,108.,108.,78.,78.,52.,52.][i]:
  release_target(actor,i,direction,clampf(damage*.035,2.,7.))
 return true

func collapse_target(actor,direction):
 actor.fallen=true
 var parents=[-1,0,0,2,0,4,0,0,6,7,8,9]
 var roles=["","neck","shoulder","elbow","shoulder","elbow","hip","hip","knee","knee","ankle","ankle"]
 var masses=[31.,5.,3.,2.,3.,2.,8.,8.,4.,4.,1.5,1.5]
 var fall=direction.slide(Vector3.UP).normalized()
 if fall.is_zero_approx(): fall=actor.rig.global_basis.z
 # Keep the current animated pose and existing wounds. The range rig owns
 # the entire skeleton so reset can remove it without the debris timer.
 for i in actor.zones.size():
  var zone=actor.zones[i]
  if zone.gone: continue
  var body=ctx.ragdoll.physics_body(zone.parts[0].global_position,Vector3.ONE*.2,masses[i],false)
  body.basis=actor.rig.global_basis
  body.reparent(actor.rig,true)
  body.collision_layer=8
  body.collision_mask=9
  body.angular_damp=2.4
  zone.body=body
  for part in zone.parts: part.reparent(body,true)
  ctx.anatomy.fit_fragment(body)
  if i>0:
   var side=signf(zone.joint.x)
   zone.constraint=ctx.ragdoll.connect_bones(actor.zones[parents[i]].body,body,zone.joint,roles[i],side,actor.rig)
  var height_above_floor=clampf(body.global_position.y,0.,1.8)
  body.linear_velocity=fall*height_above_floor*1.25
  body.angular_velocity=Vector3.UP.cross(fall)*1.25

func release_target(actor,i,dir,force):
 var zone=actor.zones[i]
 if zone.gone: return
 if actor.has("fallen"):
  if i==0:
   for j in range(1,actor.zones.size()): release_target(actor,j,dir,force*.85)
  else: zone.constraint.queue_free()
  zone.gone=true
  zone.body.apply_central_impulse(dir*force*zone.body.mass)
  return
 if i==0:
  for j in range(1,8): release_target(actor,j,dir,force*.85)
 zone.gone=true
 var parts=zone.parts.duplicate()
 if i in [2,4] and not actor.zones[i+1].gone:
  actor.zones[i+1].gone=true
  parts.append_array(actor.zones[i+1].parts)
 var masses=[19.,4.,3.,1.4,3.,1.4,3.,3.,2.,2.,1.,1.]
 var mass=masses[i]
 if i>=6:
  for child in range(i+2,12,2):
   if actor.zones[child].gone: break
   actor.zones[child].gone=true
   parts.append_array(actor.zones[child].parts)
   mass+=masses[child]
 var p=parts[0].global_position
 var rb=ctx.ragdoll.physics_body(p,Vector3.ONE*.19,mass)
 rb.set_meta("range_piece",true)
 rb.basis=actor.rig.basis
 for part in parts: part.reparent(rb,true)
 if i!=0:
  var center=zone.joint
  var axis=(center-actor.rig.to_local(p)).normalized()
  var r=[0.,.11,.084,.066,.084,.066,.108,.108,.088,.088,.067,.067][i]
  var end=rb.to_local(actor.rig.to_global(center))
  ctx.shape(rb,end,Vector3.ONE*r*1.84,"812330",1)
  ctx.rod(rb,end,end+axis*r*1.29,r*.62,"e6c494")
  if not actor.zones[0].gone:
   var parent=actor.zones[i-1].parts[0] if i in [3,5] else actor.zones[0].parts[0]
   if i>=8: parent=actor.zones[i-2].parts[0]
   var stump=ctx.shape(actor.rig,center,Vector3.ONE*r*1.78,"852330",1)
   stump.reparent(parent,true)
 ctx.anatomy.fit_fragment(rb)
 ctx.carcasses.fling(rb,dir,force)
 ctx.sound.impact_sound(rb.global_position,1.,-7.)

func target_blast(p,radius,power):
 for actor in ctx.range_actors: actor_blast(actor,p,radius,power)

func actor_blast(actor,p,radius,power):
 if actor.rig.global_position.distance_to(p)<radius+2.: ctx.gunmen.wake_body(actor)
 for i in [1,3,5,2,4,6,7,8,9,10,11,0]:
  if actor.zones[i].gone: continue
  var delta=actor.zones[i].parts[0].global_position-p
  var ratio=maxf(0.,1.-delta.length()/radius)
  if ratio*power>(135 if i==0 else 68): release_target(actor,i,delta.normalized(),ratio*7.)

func make_actor(where):
 var rig=ctx.group(ctx.world,where)
 var zones=[]
 rig.rotation.y=PI
 ctx.appearance.dress_hunter(rig,true)
 # Keep the original hit zones and let the harness travel with the head.
 var visor=ctx.nv.build(ctx,rig,false)
 ctx.nv.rotate_hinge(visor,0.)
 visor.reparent(rig.get_child(2),true)
 # Indices reference the same mesh instances assembled by the outfit preview.
 var groups=[[0,1,11,12,18,19],[2,3,4,5],[8],[9,10],[15],[16,17],[6],[13],[20],[21],[7],[14]]
 var roots=[Vector3.ZERO,Vector3(0,.463,0),Vector3(-.274,.356,0),Vector3(-.35,.012,0),Vector3(.274,.356,0),Vector3(.35,.012,0),Vector3(-.125,-.1,0),Vector3(.125,-.1,0)]
 # Paired thigh, shin and boot zones. The boot is the support contact.
 for k in 2:
  var d=k*2-1
  var knee=Vector3(.14*d,-.48,0)
  var ankle=Vector3(.155*d,-.861,0)
  roots.append(knee)
  ctx.extraction.cin_limb(rig.get_child(6+k*7),roots[6+k],knee,.21)
  ctx.appearance.align_boot(rig.get_child(20+k),rig.get_child(7+k*7),knee,ankle)
 roots.append_array([Vector3(-.155,-.768,0),Vector3(.155,-.768,0)])
 for node in rig.get_children(): node.set_meta("bind",node.transform)
 for j in groups.size():
  var parts=[]
  for id in groups[j]: parts.append(rig.get_child(id))
  zones.append({"parts":parts,"joint":roots[j],"damage":0.,"gone":false})
 var actor={"rig":rig,"zones":zones,"parts":rig.get_children(),"motion":"walk","age":0.}
 ctx.range_actors.append(actor)
 return actor

func patrol_routes():
 return [[Vector3(-8,.946,-10),Vector3(-1.85,.946,-10)],[Vector3(3.65,.946,-5.5),Vector3(3.65,.946,-16.5)]]

func patrol_tick(dt):
 for actor in ctx.range_actors:
  walk_actor(actor,dt)

func walk_actor(actor,dt):
 if actor.has("fallen"): return
 var z=actor.zones
 if z[0].gone: return
 if z[1].gone or z[10].gone or z[11].gone:
  wounded_motion(actor,dt)
  return
 if not actor.has("route"): return
 actor.time+=dt
 var a=actor.route[0]
 var b=actor.route[1]
 var length=a.distance_to(b)
 var duration=length/1.55
 var half_cycle=duration+.55
 var leg=floori(actor.time/half_cycle)
 var t=fmod(actor.time,half_cycle)
 var turn=smoothstep(duration,half_cycle,t)
 var u=minf(t/duration,1.)
 var dist=u-sin(u*TAU)*.019
 var rig=actor.rig
 var parts=actor.parts
 rig.position=a.lerp(b,dist if leg%2==0 else 1.-dist)
 rig.rotation.y=atan2(a.x-b.x,a.z-b.z)+PI*(leg%2+turn)
 var phase=PI*dist*roundf(length/.63)
 var weight=smoothstep(0.,.2,t)*(1.-smoothstep(duration-.22,duration,t))
 var stride_wave=cos(phase)*weight
 var bob=.052*weight*pow(cos(phase),2.)
 rig.position+=rig.basis.x*.025*weight*sin(phase-.14)
 rig.position.y-=bob
 for j in 2:
  var d=2*j-1
  var base=6+j*7
  var rise=maxf(0.,d*sin(phase))*weight
  var hip=Vector3(.125*d,-.1,0)
  var ankle=Vector3(.136*d,-.861+bob+.118*rise,.31*d*stride_wave)
  ankle.y+=.055*maxf(0.,d*sin(turn*TAU))
  var delta=ankle-hip
  var knee=hip.lerp(ankle,.5)+delta.cross(Vector3.LEFT).normalized()*sqrt(maxf(.001,.395*.395-.25*delta.length_squared()))
  z[8+j].joint=knee
  ctx.extraction.cin_limb(parts[base],hip,knee,.21)
  z[10+j].joint=ctx.appearance.align_boot(parts[20+j],parts[base+1],knee,ankle,Basis(Vector3.RIGHT,-.21*rise))
  var upper=2+j*2
  if z[upper].gone: continue
  var shoulder=Vector3(.274*d,.356,0.)
  var swing=-d*stride_wave
  var elbow=shoulder+Vector3(.054*d,-.307+.05*swing*swing,.165*swing-.016*weight*sin(phase)*d)
  z[upper+1].joint=elbow
  ctx.extraction.cin_limb(parts[base+2],shoulder,elbow,.169)
  if z[upper+1].gone: continue
  var palm=elbow+Vector3(.006*d,-.297+.04*swing*swing,-.087+.134*swing)
  ctx.extraction.cin_limb(parts[base+3],elbow,palm,.128)
  parts[base+4].position=palm

func begin_motion(actor,state):
 actor.motion=state
 actor.age=0.
 actor.from_height=actor.rig.position.y
 actor.from_basis=actor.rig.basis
 actor.start_pose={}
 for part in actor.parts:
  if is_instance_valid(part) and part.get_parent()==actor.rig:
   actor.start_pose[part]=part.transform

func wound_route(actor,advance):
 if not actor.has("route"): return
 actor.time+=advance
 var a=actor.route[0]
 var b=actor.route[1]
 var duration=a.distance_to(b)/1.55
 var half_cycle=duration+.55
 var leg=floori(actor.time/half_cycle)
 var t=fmod(actor.time,half_cycle)
 var u=minf(t/duration,1.)
 var dist=u-sin(u*TAU)*.019
 var p=a.lerp(b,dist if leg%2==0 else 1.-dist)
 actor.rig.position.x=p.x
 actor.rig.position.z=p.z
 actor.heading=atan2(a.x-b.x,a.z-b.z)+PI*(leg%2+smoothstep(duration,half_cycle,t))

func wounded_motion(actor,dt):
 var z=actor.zones
 var rig=actor.rig
 var legs=int(not z[10].gone)+int(not z[11].gone)
 var arms=int(not z[2].gone)+int(not z[4].gone)
 var usable=(not z[3].gone or not z[5].gone)
 var dead=z[1].gone or (arms==0 and legs==0)
 if actor.motion=="dead": return
 if actor.motion=="walk":
  actor.heading=rig.rotation.y
  begin_motion(actor,"fall")
 var can_rise=legs==1 and usable and not dead
 if actor.motion in ["rise","hop"] and not can_rise: begin_motion(actor,"fall")
 if actor.motion=="crawl" and dead: begin_motion(actor,"settle")
 actor.age+=dt
 if actor.motion=="fall" and actor.age>=.83:
  begin_motion(actor,"settle" if dead else ("rise" if can_rise else "crawl"))
 elif actor.motion=="rise" and actor.age>=1.34: begin_motion(actor,"hop")
 elif actor.motion=="settle" and actor.age>=.36:
  actor.motion="dead"
  return
 var t=actor.age
 var h=.253
 var pitch_down=1.46
 var roll=0.
 var twist=0.
 var phase=0.
 var air=0.
 var push=0.
 var fold=0.
 var side=1. if z[10].gone else -1.
 var blend=smoothstep(0.,.18,t)
 match actor.motion:
  "fall":
   var drop=smoothstep(.03,.57,t)
   var rebound=sin(PI*clampf((t-.57)/.21,0.,1.))
   h=lerpf(actor.from_height,.253,drop)+.058*rebound
   roll=-side*.32*sin(drop*PI)
   pitch_down=1.46*drop
   blend=smoothstep(0.,.32,t)
   wound_route(actor,dt*.6*(1.-drop))
  "rise":
   push=smoothstep(.06,.65,t)
   fold=smoothstep(.26,.81,t)
   var stand=smoothstep(.73,1.34,t)
   h=.253+.21*push+.451*stand
   pitch_down=1.46-.69*push-.67*stand
   roll=side*.12*sin(PI*stand)
  "hop":
   var u=fmod(t,.69)/.69
   var flight=clampf((u-.24)/.55,0.,1.)
   air=4.*flight*(1.-flight)
   phase=u*TAU
   h=.914+.168*air-.089*maxf(0.,sin(phase+.5))
   pitch_down=.13+.085*cos(phase)
   roll=side*.084+.049*sin(phase)
   wound_route(actor,dt*1.05*sin(PI*flight))
  "crawl":
   phase=t*5.7
   twist=.22*sin(phase)
   roll=.145*cos(phase)
   pitch_down=1.4+.055*sin(phase)
   h=.288+.032*cos(phase*2.)
   wound_route(actor,dt*(.21+.16*cos(phase*2.)))
 var yaw_frame=Basis(Vector3.UP,actor.heading+twist)
 var torso=Basis(Vector3.RIGHT,-pitch_down)*Basis(Vector3.BACK,roll)
 rig.position.y=h
 if not z[1].gone:
  var pivot=Vector3(0,.475,0)
  var look_up=Basis(Vector3.RIGHT,.55*smoothstep(.78,1.36,pitch_down))
  for node in z[1].parts:
   node.transform=Transform3D(look_up,pivot-look_up*pivot)*node.get_meta("bind")
 var desired=yaw_frame*torso
 rig.basis=actor.from_basis.slerp(desired,smoothstep(0.,.24,t))
 var local_frame=rig.basis.inverse()*yaw_frame
 wounded_limbs(actor,local_frame,h,phase,air,fold,blend)

func wounded_limbs(actor,frame,h,phase,air,fold,blend):
 var z=actor.zones
 var parts=actor.parts
 var t=actor.age
 var rising=actor.motion=="rise"
 var hopping=actor.motion=="hop"
 var prone=actor.motion in ["crawl","settle"]
 for j in 2:
  var d=j*2-1
  var base=6+j*7
  if not z[6+j].gone:
   var hip=Vector3(.125*d,-.1,0)
   var reach=.716
   if actor.motion=="fall": reach*=smoothstep(0.,.56,t)
   if rising: reach=lerpf(.716,-.055,fold)
   if hopping: reach=.075+.105*air
   if prone: reach-=.19*(1.+sin(phase))*.5
   var foot=frame*Vector3(.143*d,.093-h+.25*air,reach)
   var delta=(foot-hip).limit_length(.793)
   var ankle=hip+delta
   var pole=frame*Vector3(d*(.23+.8*maxf(reach,0.)),-.35,-1.)
   var knee=hip.lerp(ankle,.5)+pole.slide(delta.normalized()).normalized()*sqrt(maxf(.001,.16-.25*delta.length_squared()))
   # Let the unsupported side swing behind the body, lagging the planted leg.
   if z[10+j].gone:
    var upright=smoothstep(.37,.83,h)
    var pendulum=sin(phase-.83)*.32 if hopping else .08*sin(phase)
    var thigh_angle=lerpf(1.14,-.32+pendulum,upright)
    var shin_angle=lerpf(1.62,1.02+.35*sin(phase-1.52),upright)
    knee=hip+frame*Vector3(.068*d,-.385*cos(thigh_angle),.385*sin(thigh_angle))
    var low=frame.inverse()*knee
    low.y=maxf(.114-h,low.y)
    knee=frame*low
    ankle=knee+frame*Vector3(.025*d,-.368*cos(shin_angle),.368*sin(shin_angle))
    low=frame.inverse()*ankle
    low.y=maxf(.109-h,low.y)
    ankle=frame*low
   var floor_knee=frame.inverse()*knee
   floor_knee.y=maxf(.106-h,floor_knee.y)
   knee=frame*floor_knee
   ctx.extraction.cin_limb(parts[base],hip,knee,.21)
   z[8+j].joint=knee
   if not z[10+j].gone:
    z[10+j].joint=ctx.appearance.align_boot(parts[20+j],parts[base+1],knee,ankle,frame*Basis(Vector3.RIGHT,-.29*air))
   elif not z[8+j].gone:
    ctx.extraction.cin_limb(parts[20+j],knee,ankle,.177)
  var upper=2+j*2
  if z[upper].gone: continue
  var shoulder=Vector3(.274*d,.356,0.)
  var palm=Vector3(.37*d,.105-h,-.59)
  if rising:
   palm.z+=.32*fold
   palm=palm.lerp(Vector3(.64*d,-.22,-.17),smoothstep(.68,1.24,t))
  if hopping:
   palm=Vector3(d*(.642+.078*cos(phase)),-.19+.19*sin(phase),-.165-.16*d*cos(phase))
  if prone: palm.z-=.205*sin(phase+d*1.57)
  var arm=(frame*palm-shoulder).limit_length(.679)
  var pole=frame*Vector3(d*.88,-.54,.42)
  var elbow=shoulder+arm*.51+pole.slide(arm.normalized()).normalized()*sqrt(maxf(.001,.116-.25*arm.length_squared()))
  var floor_elbow=frame.inverse()*elbow
  floor_elbow.y=maxf(.09-h,floor_elbow.y)
  elbow=frame*floor_elbow
  ctx.extraction.cin_limb(parts[base+2],shoulder,elbow,.169)
  z[upper+1].joint=elbow
  if not z[upper+1].gone:
   ctx.extraction.cin_limb(parts[base+3],elbow,shoulder+arm,.128)
   parts[base+4].position=shoulder+arm
 if blend<1.:
  for node in actor.start_pose:
   if is_instance_valid(node) and node.get_parent()==actor.rig:
    node.transform=actor.start_pose[node].interpolate_with(node.transform,blend)

func bind_tumble_ragdoll():
 var rig=ctx.group(ctx.puppet,Vector3.UP*.955)
 ctx.appearance.dress_hunter(rig)
 ctx.nv.attach_to_head(ctx,rig)
 ctx.limbs.show(rig,ctx.lost)
 var nodes=rig.get_children()
 # Chest, hips, head, followed by upper arm, forearm, thigh and shin per side.
 var links=[0,1,2,2,2,2,5,6,3,4,4,1,1,9,10,7,8,8,1,1,6,10]
 for j in 2:
  var base=6+j*7
  var d=j*2-1
  var pivot=Vector3(d*.121,.399,0)
  ctx.extraction.cin_limb(nodes[base],Vector3(d*.121,.78,0),pivot,.205)
  ctx.appearance.align_boot(nodes[20+j],nodes[base+1],pivot,Vector3(d*.121,.092,0))
  var elbow=Vector3(d*.304,1.147,0)
  ctx.extraction.cin_limb(nodes[base+2],Vector3(d*.257,1.447,0),elbow,.162)
  ctx.extraction.cin_limb(nodes[base+3],elbow,Vector3(d*.304,.81,0),.129)
  nodes[base+4].position=Vector3(d*.304,.81,0)
 for i in nodes.size():
  var body=ctx.segments[links[i]]
  var node=nodes[i]
  if i in [6,7,8,9,10,13,14,15,16,17,20,21]: node.position.y-=.955
  if links[i]==2: node.position.y+=.083
  node.reparent(body,true)
 rig.free()

# Broad phase once per projectile frame. Only test triangles of parts whose
# local bounds overlap the segment. Each part follows its current joint pose.
func range_trace(start,finish,skip=[]):
 var distance_sq=start.distance_squared_to(finish)
 var best={}
 if distance_sq<.000000001: return best
 var nearest=distance_sq+0.000001
 for actor in ctx.range_actors:
  if actor.rig in skip: continue
  var center=actor.rig.global_position
  if not actor.has("fallen") and center.distance_squared_to(Geometry3D.get_closest_point_to_segment(center,start,finish))>1.96: continue
  for index in actor.zones.size():
   var zone=actor.zones[index]
   if zone.gone: continue
   for node in zone.parts:
    var inv=node.global_transform.affine_inverse()
    var a=inv*start
    var b=inv*finish
    var box=node.get_aabb()
    if not box.has_point(a) and box.intersects_segment(a,b)==null: continue
    var mesh=node.mesh
    if not mesh.has_meta("trace_faces"): mesh.set_meta("trace_faces",mesh.get_faces())
    var faces=mesh.get_meta("trace_faces")
    for k in range(0,faces.size(),3):
     var local=Geometry3D.segment_intersects_triangle(a,b,faces[k],faces[k+1],faces[k+2])
     if local==null: continue
     var hit=node.to_global(local)
     var dist=start.distance_squared_to(hit)
     if dist>=nearest: continue
     nearest=dist
     best={"point":hit,"fraction":minf(1.,sqrt(dist/distance_sq)),"node":node,"zone":index,"actor":actor}
 return best
