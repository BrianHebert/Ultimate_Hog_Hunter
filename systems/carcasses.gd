extends "res://systems/system.gd"

# Fragment creation, fallen poses, carcass physics and cleanup.

func fallen(h,q):
 h.decay_age=0.0
 if h.has("dizzy"): h.dizzy.hide()
 if h.has("flare"): h.flare.light_energy=0.
 var p=h.n.to_global(ctx.CENTER)
 var body=ctx.ragdoll.physics_body(p,Vector3(.65,.704,1.42)*h.s,43.*h.s,false)
 body.basis=h.n.global_basis.orthonormalized()
 # A single hull follows the actual shoulder, rump and head profile.
 var shell=ConvexPolygonShape3D.new()
 var samples=PackedVector3Array()
 for part in [h.hide[0]]:
  for ring in part.mesh.get_meta("rings"):
   for v in ring: samples.append((v-ctx.CENTER)*h.s)
 shell.margin=.004
 shell.points=samples
 body.get_child(0).shape=shell
 h.n.reparent(body,true)
 h.rigid=body
 var roll=1 if q.x>=0 else -1
 body.angular_velocity=body.basis.z*roll*4.25
 body.linear_velocity=body.basis.x*(-roll*.71)
 if h.has("inner"): rag_hog(h)
 else: h.links=[]
 h.pool=ctx.anatomy.stain(p,.71*h.s,.655*h.s,"561423")

func fling(body,direction,force):
 var v=direction.normalized()+Vector3(randf_range(-.83,.83),randf_range(.48,1.41),randf_range(-.83,.83))
 v.y=maxf(.41,v.y)
 # A curved rib can extend much farther below its pivot than a flat plate.
 var collider=body.get_child(0).shape
 var clearance=.14
 if collider is ConvexPolygonShape3D:
  var base_height:float=ctx.terrain.floor_at(body.position)
  var transform_world:Transform3D=body.global_transform
  for vertex:Vector3 in collider.points:
   var point:Vector3=transform_world*vertex
   clearance=maxf(clearance,transform_world.origin.y-point.y+ctx.terrain.floor_at(point)-base_height+.036)
 elif collider is BoxShape3D:
  clearance=maxf(clearance,collider.size.length()*.51)
 body.position.y=maxf(body.position.y,ctx.terrain.floor_at(body.position)+clearance)
 body.linear_velocity=v.normalized()*force
 body.angular_velocity=Vector3(randf_range(-11,11),randf_range(-15,15),randf_range(-14,14))

func build_skull(h):
 # Fit breakable plates between the head's outer hide and its tissue pass.
 var loops=[]
 for points in h.hide[1].mesh.get_meta("rings").slice(1,5):
  var center=(points[0]+points[points.size()/2])*.5
  var row=[]
  for k in [0,1,2,3,5,7,8,9]:
   row.append(center.lerp(points[k],.91))
  loops.append(row)
 for ring in 3:
  for j in 8:
   var k=(j+1)%8
   var corners=[loops[ring][j],loops[ring][k],loops[ring+1][k],loops[ring+1][j]]
   var mid=(corners[0]+corners[1]+corners[2]+corners[3])*.25
   var axis=(loops[ring][0]+loops[ring][4]+loops[ring+1][0]+loops[ring+1][4])*.25
   mid=mid.lerp(axis,.044)
   var st=SurfaceTool.new()
   st.begin(Mesh.PRIMITIVE_TRIANGLES)
   for side in 4:
    var u=corners[side]
    var v=corners[(side+1)%4]
    var inside=ctx.CRANIUM.lerp(mid,.66)
    if u.distance_to(v)<.001: continue
    ctx.terrain.tri(st,Vector3.ZERO,v-mid,u-mid,"e8c596")
    ctx.terrain.tri(st,inside-mid,u-mid,v-mid,"e8c596")
   var part=MeshInstance3D.new()
   part.mesh=st.commit()
   part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   var mat=StandardMaterial3D.new()
   mat.albedo_color=Color("d5b991")
   mat.cull_mode=BaseMaterial3D.CULL_DISABLED
   part.mesh.surface_set_material(0,mat)
   h.n.add_child(part)
   part.position=mid
   h.plates.append(part)

func loose_mesh(h,parts,p,size,direction,force):
 var rb=ctx.ragdoll.physics_body(h.n.to_global(p),size*h.s,.21*h.s)
 rb.set_meta("expire",ctx.elapsed+maxf(.05,ctx.CARCASS_TIME-h.get("decay_age",0.)))
 rb.basis=h.n.global_basis.orthonormalized()
 for part in parts:
  h.inner.erase(part)
  part.material_override=null
  part.show()
  part.reparent(rb,true)
 ctx.anatomy.fit_fragment(rb)
 fling(rb,direction,force)

# Intersect the far side of the actual head, including its species-specific tilt.
func sniper_exit(h,entry,direction,cartridge):
 var skin=h.hide[1]
 var ray=(h.n.global_basis.inverse()*direction).normalized()
 if ray.is_zero_approx(): ray=(skin.position-entry).normalized()
 var start=skin.transform.affine_inverse()*entry
 var faces=skin.mesh.get_faces()
 var far=0.
 for i in range(0,faces.size(),3):
  var point=Geometry3D.ray_intersects_triangle(start,ray,faces[i],faces[i+1],faces[i+2])
  if point!=null: far=maxf(far,(point-start).dot(ray))
 # Grazing hits tear the near side only.
 if far<.065: return
 var exit_hit=entry+ray*far
 h.exit_hit=exit_hit
 var heavy=cartridge==".338 Lapua"
 ctx.anatomy.wound(h,exit_hit,.398 if heavy else .345)
 var chips=[]
 h.plates.sort_custom(func(a,b): return a.position.distance_squared_to(exit_hit)<b.position.distance_squared_to(exit_hit))
 for plate in h.plates.duplicate():
  if plate.position.distance_to(exit_hit)>.313 or chips.size()>=(5 if heavy else 4): break
  h.plates.erase(plate)
  chips.append(plate)
 # One connected impact fragment keeps the debris budget bounded.
 if not chips.is_empty():
  loose_mesh(h,chips,chips[0].position,Vector3.ONE*.19,direction,5.3 if heavy else 4.4)
 for part in h.dental.duplicate():
  if part.position.distance_to(exit_hit)<.26:
   h.dental.erase(part)
   h.inner.erase(part)
   part.queue_free()

func break_skull(h,q,direction,count):
 h.plates.sort_custom(func(a,b): return a.position.distance_squared_to(q)<b.position.distance_squared_to(q))
 for i in mini(count,h.plates.size()):
  # Repeated hits through a gap must not strip the opposite side.
  if h.plates[0].position.distance_to(q)>.32: break
  var plate=h.plates.pop_front()
  h.inner.erase(plate)
  plate.queue_free()
 # Remove small features with the skull surface, without loose triangle bodies.
 for part in h.inner.duplicate():
  if part in h.dental and part.position.distance_to(q)<.26:
   h.inner.erase(part)
   h.dental.erase(part)
   part.queue_free()
 ctx.sound.impact_sound(h.n.to_global(q),1.22,-5)

func break_rib(h,q,direction):
 if h.ribs.is_empty() or h.get("shed",0)>=2: return
 h.ribs.sort_custom(func(a,b): return a[2].position.distance_squared_to(q)<b[2].position.distance_squared_to(q))
 var rib=h.ribs[0]
 if rib[2].position.distance_to(q)>.425:
  var vertebra=null
  var dist=.31
  for part in h.spine:
   if part in h.inner and part.position.distance_to(q)<dist:
    dist=part.position.distance_to(q)
    vertebra=part
  if vertebra!=null:
   h.inner.erase(vertebra)
   vertebra.queue_free()
 else:
  h.ribs.pop_front()
  h.shed=h.get("shed",0)+1
  loose_mesh(h,rib,rib[2].position,Vector3(.146,.34,.06),direction,3.4)
 ctx.sound.impact_sound(h.n.to_global(q),.92,-6)

func break_leg(h,q,direction,leg_index=-1):
 var nearest=h.legs[leg_index] if leg_index>=0 else ctx.anatomy.closest_leg(h,q)
 if nearest==null or not nearest.visible: return
 if leg_index<0 and ctx.anatomy.limb_distance(nearest,q)>=.32: return
 if h.life>0:
  h.missing_leg=h.legs.find(nearest)
  var remaining=[]
  for j in 4:
   if h.legs[j]!=nearest and h.legs[j].visible: remaining.append(j)
  if remaining.size()<=2:
   h.drag_legs=remaining
   if remaining.is_empty() and h.t==2:
    h.rush=0.
    h.windup=0.
    if h.has("flare"): h.flare.light_energy=0.
   if not h.has("drag_time"):
    h.drag_time=0.
    if h.t==2:
     h.windup=0.
     if h.stun<=0. and h.has("dizzy"): h.dizzy.hide()
     if h.has("flare"): h.flare.light_energy=0.
    h.drag_start=(h.n.position.y-ctx.terrain.floor_at(h.n.position))/h.s
    h.rush=0.
    h.pace=0.
  if not h.has("stride"): h.stride=0.
  h.limp=true
 remove_hog_link(h,nearest)
 nearest.hide()
 nearest.get_meta("joint").hide()
 cast_leg(h,nearest,direction,3.6)
 ctx.sound.impact_sound(h.n.to_global(q),.84,-4)

func copy_fragment(parent,part,pose):
 var clone=MeshInstance3D.new()
 clone.mesh=part.mesh
 clone.material_override=part.material_override
 parent.add_child(clone)
 clone.transform=pose

func finish_fragment(rb,frame,direction,force):
 # Flatten the scaled assembly into one rigid body with a single fitted hull.
 for child in frame.get_children():
  child.reparent(rb,true)
 frame.queue_free()
 ctx.anatomy.fit_fragment(rb)
 fling(rb,direction,force)

func cast_leg(h,leg,direction,force):
 var rb=ctx.ragdoll.physics_body(leg.global_position,Vector3(.164,.416,.166)*h.s,.98*h.s)
 rb.set_meta("expire",ctx.elapsed+maxf(.05,ctx.CARCASS_TIME-h.get("decay_age",0.)))
 rb.basis=leg.global_basis.orthonormalized()
 var frame=ctx.group(rb)
 frame.scale=Vector3.ONE*h.s
 var local=Transform3D(Basis.from_scale(leg.scale),Vector3.ZERO)
 copy_fragment(frame,leg,local)
 for toe in leg.get_children():
  if toe is MeshInstance3D: copy_fragment(frame,toe,local*toe.transform)
  elif toe==leg.get_meta("joint",null):
   for segment in toe.get_children():
    if segment.visible: copy_fragment(frame,segment,local*toe.transform*segment.transform)
 var centers=leg.get_meta("centers")
 var hip=centers[0]
 var axis=(hip-centers[1]).normalized()
 var width=[1.,.92,1.23][h.t]
 ctx.shape(frame,hip,Vector3(.232*width,.092,.275*width),"882534",1)
 ctx.rod(frame,hip,hip+axis*.103,.059,"e7cba4")
 ctx.shape(frame,hip+axis*.103,Vector3(.082,.061,.078),"e7cba4",1)
 finish_fragment(rb,frame,direction,force)

func shatter(h,direction,damage):
 var s=h.s
 var force=clampf(3.2+damage*.008,3.6,8.)
 var p=h.n.to_global(ctx.CENTER)
 for leg in h.legs:
  if leg.visible: cast_leg(h,leg,direction,force*randf_range(.78,1.08))
 # Assign each surviving detail once, by its attachment rather than its tip.
 var details=[[],[],[],[]]
 for part in h.anchors:
  if not part.visible or part.has_meta("stripe"): continue
  var base=part.get_meta("base") if part.has_meta("base") else part
  var z=h.anchors[base].z
  var index=3 if part.has_meta("cranial") else (0 if z<-.65*.445 else (1 if z<.58*.445 else 2))
  details[index].append(part)
 for j in 4:
  if j==3 and h.get("head_lost",false): continue
  var origin=[Vector3(0,.666,-.48),Vector3(0,.63,0),Vector3(0,.633,.525),ctx.CRANIUM][j]
  var rb=ctx.ragdoll.physics_body(h.n.to_global(origin),Vector3(.5,.55,.45)*s,3.1*s if j==3 else 2.6*s)
  rb.set_meta("expire",ctx.elapsed+maxf(.05,ctx.CARCASS_TIME-h.get("decay_age",0.)))
  rb.basis=h.n.global_basis.orthonormalized()
  var frame=ctx.group(rb)
  frame.scale=Vector3.ONE*s
  if j==3:
   if h.has("neck"):
    rb.position=h.neck.to_global(origin)
    rb.basis=h.neck.global_basis.orthonormalized()
   details[j].append(h.hide[1])
   for piece in h.get("inner",[]):
    if piece.visible and piece.has_meta("cranial"): details[j].append(piece)
   var loop=h.hide[1].mesh.get_meta("rings")[5]
   var neck=(loop[0]+loop[5])*.5-origin
   ctx.shape(frame,neck,Vector3(.45,.444,.244),"852633",1)
   ctx.rod(frame,neck+Vector3.UP*.046,neck+Vector3(0,.057,.172),.112,"dfc59d")
  else:
   ctx.boar_factory.section(frame,h.t,h.hide[0],j,origin)
  for part in details[j]:
   var pose=part.transform
   pose.origin-=origin
   copy_fragment(frame,part,pose)
  finish_fragment(rb,frame,direction+(rb.position-p).normalized(),force*randf_range(.51,.95))

 retire_hog(h)

# Keep wound coordinates in the original mesh frame while physics moves the
# neck, shoulders and hips. Reconstruct each pivot to eliminate solver gaps.
func attach_hog_part(h,visual,anchor,center,size,mass,neck):
 var base=h.rigid
 var limb_body=ctx.ragdoll.physics_body(h.n.to_global(center),size*h.s,mass*h.s,false)
 limb_body.basis=base.basis
 limb_body.collision_layer=32
 # Terrain, carcasses and the other limbs. The hip sits inside the torso,
 # so fit the contact surface to the exposed shank and hoof only.
 limb_body.collision_mask=1|2|32
 if not neck:
  var points=visual.get_meta("centers")
  var rest=visual.basis.orthonormalized()
  # Include both split toes. Keep the overlapping thigh out of self-contact.
  var samples=PackedVector3Array()
  var hull=PackedVector3Array()
  for part in [visual]+visual.get_children():
   if not part is MeshInstance3D: continue
   for v in part.mesh.get_faces():
    var p=visual.scale*(v if part==visual else part.transform*v)
    if p.y>points[2].y+.001 or samples.has(p-points[0]): continue
    samples.append(p-points[0])
    if p.y<points[2].y-.001: hull.append((visual.position+rest*p-center)*h.s)
  visual.set_meta("support",samples)
  var shape3=ConvexPolygonShape3D.new()
  shape3.margin=.002
  shape3.points=hull
  limb_body.get_child(0).shape=shape3
 limb_body.angular_damp=3.4
 limb_body.linear_velocity=base.linear_velocity+base.angular_velocity.cross(limb_body.position-base.position)
 limb_body.angular_velocity=base.angular_velocity
 var joint=Generic6DOFJoint3D.new()
 # The overlapping neck root alone needs a collision exception.
 joint.exclude_nodes_from_collision=neck
 var angles=Vector3(.52,.52,.37) if neck else Vector3(.78,.29,.67)
 for j in 3:
  var axis=["x","y","z"][j]
  joint.set("linear_limit_"+axis+"/enabled",true)
  joint.set("linear_limit_"+axis+"/lower_distance",0.)
  joint.set("linear_limit_"+axis+"/upper_distance",0.)
  joint.set("angular_limit_"+axis+"/enabled",true)
  joint.set("angular_limit_"+axis+"/lower_angle",-angles[j])
  joint.set("angular_limit_"+axis+"/upper_angle",angles[j])
 ctx.world.add_child(joint)
 joint.global_transform=Transform3D(base.basis,h.n.to_global(anchor))
 joint.node_a=joint.get_path_to(base)
 joint.node_b=joint.get_path_to(limb_body)
 h.links.append({"rb":limb_body,"joint":joint,"visual":visual,"anchor":anchor,"rest":visual.transform})

func rag_hog(h):
 h.links=[]
 var head=ctx.group(h.n)
 h.neck=head
 h.hide[1].reparent(head,false)
 for part in h.anchors:
  if part.has_meta("cranial"): part.reparent(head,false)
 for part in h.inner:
  if part.has_meta("cranial"): part.reparent(head,false)
 if not h.get("head_lost",false): attach_hog_part(h,head,Vector3(0,.677,-.428),h.hide[1].position,Vector3(.4,.406,.64),8.,true)
 for leg in h.legs:
  if not leg.visible: continue
  var offset=leg.get_meta("centers")[3]
  var ankle=leg.position+leg.basis.orthonormalized()*offset
  var hip=leg.get_meta("hip")
  attach_hog_part(h,leg,hip,ankle.lerp(hip,.43),Vector3(.16,.49,.19),3.6,false)

func pose_carcass(h):
 for link in h.links:
  if link.rb.sleeping and h.rigid.sleeping and link.get("settled",false): continue
  link.settled=link.rb.sleeping and h.rigid.sleeping
  var relative=h.rigid.basis.transposed()*link.rb.basis
  var pivot=link.anchor
  if link.visual==h.neck:
   link.visual.transform=Transform3D(relative,pivot-relative*pivot)*link.rest
   continue
  # A running pose already has hip rotation. Bound the final joint angle in
  # torso space as well, so a transient solver overshoot cannot invert a leg.
  var rest=link.rest
  var angles=(relative*rest.basis.orthonormalized()).get_euler(EULER_ORDER_ZYX)
  var side=signf(pivot.x)
  angles.y=clampf(angles.y,-.22,.22)
  angles.z=side*clampf(angles.z*side,-.22,.86)
  var leg=link.visual
  var centers=leg.get_meta("centers")
  var axis=centers[4]-centers[0]
  var neutral=atan2(axis.z,-axis.y)
  angles.x=clampf(angles.x,neutral-.65,neutral+.65)
  var basis=Basis.from_euler(angles,EULER_ORDER_ZYX)
  # Clamping a solver pose can put the rendered toes below the ground.
  # Rotate about the fixed hip, using the lowest vertex on the terrain.
  var hip:Vector3=h.n.to_global(pivot)
  var frame:Basis=h.n.global_basis
  var support:PackedVector3Array=leg.get_meta("support")
  for attempt in 5:
   var depth=0.
   var low=Vector3.ZERO
   var world_basis:Basis=frame*basis
   for v:Vector3 in support:
    var p:=hip+world_basis*v
    var overlap:float=ctx.terrain.surface_height(p)-p.y
    if overlap>depth:
     depth=overlap
     low=p
   if depth<.001: break
   if attempt==4:
    # If the ground normal points along the leg, torque alone cannot
    # unfold it. Try splaying out or folding along the flank.
    var best=depth
    for bend in [Vector2(0,1.25),Vector2(.92,1.18),Vector2(1.39,.41),Vector2(1.25,-.32),
      Vector2(-.85,1.25),Vector2(0,-.62),Vector2(.52,-.75),Vector2(-.52,-.75),
      Vector2(0,-.87),Vector2(0,1.61),Vector2(1.64,0)]:
     var candidate=Basis.from_euler(Vector3(neutral-signf(pivot.z)*bend.x,0,side*bend.y),EULER_ORDER_ZYX)
     var test_frame:Basis=frame*candidate
     var penetration=0.
     for v:Vector3 in support:
      var p:=hip+test_frame*v
      penetration=maxf(penetration,ctx.terrain.surface_height(p)-p.y)
      if penetration>=best: break
     if penetration<best:
      best=penetration
      basis=candidate
     if best<.001: break
    break
   var up=Vector3.UP
   var y=ctx.terrain.surface_height(low)
   up.x=(y-ctx.terrain.surface_height(low+Vector3.RIGHT*.03))/.03
   up.z=(y-ctx.terrain.surface_height(low+Vector3.BACK*.03))/.03
   var torque=(low-hip).cross(up)
   var delta=frame.orthonormalized().transposed()*torque*minf(1.5,depth/maxf(.001,torque.length_squared()))
   angles.x=clampf(angles.x+delta.x,neutral-.72,neutral+.72)
   angles.z=side*clampf((angles.z+delta.z)*side,-.36,1.03)
   basis=Basis.from_euler(angles,EULER_ORDER_ZYX)
  leg.transform=Transform3D(basis*Basis.from_scale(rest.basis.get_scale()),pivot-basis*leg.get_meta("centers")[0])

func retire_hog(h):
 remove_hog_link(h,null)
 ctx.bodies.erase(h)
 if is_instance_valid(h.get("pool")): h.pool.queue_free()
 var owner_id=h.n.get_instance_id()
 for i in range(ctx.blood_pools.size()-1,-1,-1):
  if ctx.blood_pools[i].get_meta("owner_hog",0)==owner_id:
   ctx.blood_pools[i].queue_free()
   ctx.blood_pools.remove_at(i)
 if ctx.party.active and h.has("net_id"): ctx.party.herd[h.net_id]=null
 h.rigid.hide()
 h.rigid.queue_free()

func decay_hogs(dt):
 var tick=Engine.get_physics_frames()
 for index in range(ctx.bodies.size()-1,-1,-1):
  var h=ctx.bodies[index]
  h.decay_age+=dt
  var age:float=h.decay_age
  if age>=ctx.CARCASS_TIME-.00001:
   retire_hog(h)
   continue
  var body:RigidBody3D=h.rigid
  if not h.has("rest_y"):
   # Bake the current joint pose once settled. Airborne bodies keep falling.
   var settled=age>=1.25 and (body.sleeping or (body.linear_velocity.length_squared()<.16 and body.angular_velocity.length_squared()<1.))
   if settled or age>=2.75:
    pose_carcass(h)
    remove_hog_link(h,null)
    body.freeze=true
    body.collision_layer=0
    body.collision_mask=0
    h.rest_y=body.position.y
   else:
    # Spread expensive terrain contact checks across frames for distant kills.
    var dist2=ctx.cam.global_position.distance_squared_to(body.position)
    var period=1 if dist2<100. else (2 if dist2<900. else 4)
    if age<=dt or (tick+index)%period==0: pose_carcass(h)
  if age>2.75 and h.has("rest_y"):
   body.position.y=h.rest_y-2.4*h.s*smoothstep(2.75,ctx.CARCASS_TIME,age)

func remove_hog_link(h,visual):
 for link in h.get("links",[]).duplicate():
  if visual!=null and link.visual!=visual: continue
  link.joint.queue_free()
  link.rb.queue_free()
  h.links.erase(link)

func rest_hit(h,q,zone):
 if h.has("neck") and zone in ["head","snout"]: return h.neck.transform.affine_inverse()*q
 return q

func clean_debris():
 for j in range(ctx.debris.size()-1,-1,-1):
  var part=ctx.debris[j]
  if ctx.elapsed>=part.get_meta("expire"):
   ctx.debris.remove_at(j)
   part.queue_free()
  elif part.collision_mask==1 and ctx.elapsed>=part.get_meta("free_at"):
   part.collision_mask=3
