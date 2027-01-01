extends "res://systems/system.gd"

# Doors and cab entry, exit and rollover animations.

var roll_side=false

var roll_ground=Vector3.ZERO

var roll_out=Vector3.ZERO

func build_cab_doors():
 ctx.hinges.clear()
 ctx.handles.clear()
 ctx.hinge_wear={-1:0.,1:0.}
 # The original glazing was a closed prism, including a horizontal face across the cab.
 var glass=ctx.truck_body.get_node("Windows")
 var faces=glass.mesh.get_faces()
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 for i in range(0,faces.size(),3):
  var mid=(faces[i]+faces[i+1]+faces[i+2])/3.
  if mid.x> -1.363 and mid.x< -.26: continue
  for j in 3: st.add_vertex(faces[i+j])
 st.generate_normals()
 var panes=st.commit()
 var tint=StandardMaterial3D.new()
 tint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
 tint.albedo_color=Color(.54,.79,.88,.135)
 tint.roughness=.24
 tint.cull_mode=BaseMaterial3D.CULL_DISABLED
 glass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 panes.surface_set_material(0,tint)
 glass.mesh=panes
 # Split the continuous cab skin before the damage system registers its parts.
 for part in ctx.truck_body.get_children():
  if not part is MeshInstance3D or not part.mesh is BoxMesh: continue
  var p=part.position
  if is_equal_approx(p.y,.855) and part.scale.x>6.:
   split_cab_block(part)
  elif part.scale.x>2.8 and absf(p.x+1.425)<.01 and p.y>=1. and p.y<1.2:
   var trim=absf(p.z)>.9
   for side in [-1,1]:
    if trim and p.z*side<0.: continue
    for span in [Vector2(-2.85,-1.29),Vector2(-1.285,-.14),Vector2(-.135,0.)]:
     var piece=part.duplicate()
     ctx.truck_body.add_child(piece)
     piece.position=Vector3((span.x+span.y)*.5,p.y,p.z if trim else side*.953)
     piece.scale=Vector3(span.y-span.x,part.scale.y,part.scale.z if trim else .094)
     if is_equal_approx(span.x,-1.285): piece.set_meta("swing_side",side)
   if trim: part.free()
   else: split_cab_block(part)
  elif absf(p.x+.67)<.01 and absf(p.y-1.185)<.01:
   var side=signi(roundi(p.z))
   ctx.handles[side]=part
   part.set_meta("swing_side",side)
 for side in [-1,1]:
  var skin=ctx.shape(ctx.truck_body,Vector3(-.712,.852,side*.953),Vector3(1.145,.257,.094),"ae573f")
  skin.set_meta("swing_side",side)
  var liner=ctx.shape(ctx.truck_body,Vector3(-.712,1.12,side*.897),Vector3(1.12,.31,.04),"403e39")
  liner.set_meta("swing_side",side)
  var pull=ctx.shape(ctx.truck_body,Vector3(-.78,1.17,side*.84),Vector3(.33,.052,.104),"22292b")
  pull.set_meta("swing_side",side)

func hinge_panels():
 for side in [-1,1]:
  var pivot=ctx.group(ctx.truck_body,Vector3(-1.29,1.,side*.979))
  ctx.hinges[side]=pivot
  for part in ctx.truck_body.get_children():
   if part.get_meta("swing_side",0)==side: part.reparent(pivot,true)

func swing_door(side,amount):
 if not ctx.hinges.has(side): return
 var stretch=Basis.from_scale(Vector3(1,1,ctx.SPAN))
 ctx.hinges[side].basis=stretch.inverse()*Basis(Vector3.UP,-side*1.17*amount)*stretch

func cancel_entry():
 ctx.exiting=false
 if ctx.entry_time>0.:
  swing_door(ctx.cab_side,0.)
  ctx.entry_time=0.
  ctx.view_state=-1

func start_roll_exit():
 roll_side=absf(ctx.truck.basis.z.y)>.64
 var upper=1 if ctx.truck.basis.z.y>0. else -1
 var found=false
 var limit=ctx.farm.LIMIT if ctx.level_id==ctx.farm.LEVEL else 91.8
 for side in ([upper] if roll_side else [ctx.seat,-ctx.seat]):
  var outward=ctx.truck.basis.y if roll_side else ctx.truck.basis.z*side
  roll_out=outward.slide(Vector3.UP).normalized()
  var across=roll_out.cross(Vector3.UP)
  var edge=ctx.truck.to_global(Vector3(-.64,2.26,1.28*side)) if roll_side else ctx.truck.to_global(Vector3(-.62,1.61,1.32*side))
  for offset in [0.,.72,-.72,1.25,-1.25]:
   var goal=edge+roll_out*(2.82-(edge-ctx.truck.to_global(ctx.TRUCK_CENTER)).dot(roll_out))+across*offset
   goal.y=ctx.terrain.floor_at(goal)
   if absf(goal.x)>(ctx.farm.WIDTH if ctx.level_id==ctx.farm.LEVEL else limit) or absf(goal.z)>limit or ctx.terrain.obstruct(goal,.62) or ctx.terrain.obstruct(edge.lerp(goal,.5),.46): continue
   if ctx.vehicles.truck_blocked(goal,.48): continue
   roll_ground=goal
   ctx.cab_side=side
   found=true
   break
  if found: break
 if not found:
  ctx.say("EXIT BLOCKED")
  return
 ctx.open_entry=not ctx.hinges.has(ctx.cab_side)
 ctx.bailing=false
 ctx.exiting=true
 ctx.chase=false
 ctx.exit_length=(2.14 if roll_side else 1.89)+(.38 if ctx.cab_side!=ctx.seat else 0.)-(.16 if ctx.open_entry else 0.)
 ctx.entry_time=ctx.exit_length
 ctx.crossing=.51
 ctx.ads=0.
 ctx.reload_time=0.
 for node in ctx.cam.get_children(): node.hide()
 if not ctx.open_entry: ctx.sound.field_cue("latch",.95,-9)

func animate_roll_exit(dt):
 ctx.vehicles.clear_door(ctx.cab_side,roll_ground,dt*8.)
 ctx.entry_time=maxf(0.,ctx.entry_time-dt)
 var t=1.-ctx.entry_time/ctx.exit_length
 var s=ctx.cab_side
 var across=smoothstep(0.,.28,t) if ctx.seat!=s else 1.
 var u=clampf((t-.2)/.8,0.,1.) if ctx.seat!=s else t
 var door=smoothstep(.04,.28,u)*(1.-smoothstep(.71,.97,u))
 swing_door(s,door)
 var facing=Basis.looking_at(roll_out,Vector3.UP)
 var final_yaw=atan2(-roll_out.x,-roll_out.z)
 if ctx.entry_time<=0.:
  ctx.vehicles.finish_exit(roll_ground,true)
  ctx.yaw=final_yaw
  ctx.cam.rotation=Vector3(ctx.pitch,ctx.yaw,0)
  return false
 ctx.view_state=-1
 ctx.reach.hide()
 for part in ctx.avatar.get_children():
  part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
 var start=ctx.truck.to_global(Vector3(-.621,ctx.SEATED_Y,lerpf(.576*ctx.seat,.576*s,across)))
 var opening=ctx.truck.to_global(Vector3(-.58,1.52,1.29*s))
 var rim=ctx.truck.to_global(Vector3(-.58,2.29,1.46*s))
 var seated=ctx.truck.basis*Basis(Vector3.UP,PI*.5)
 var turn=smoothstep(.08,.43,u)
 var clear=smoothstep(.28,.59,u)
 var stand=smoothstep(.81,1.,u)
 var arc=sin(PI*smoothstep(.52,.83,u))
 var pelvis=start.lerp(opening,turn)+Vector3.UP*.041*sin(PI*turn)
 var frame=seated.slerp(facing,turn)
 var crouch=0.
 if roll_side:
  # Haul hips above the upper sill, swing both boots over, then drop.
  pelvis=pelvis.lerp(rim+Vector3.UP*.37,clear)
  var drop=clampf((u-.58)/.24,0.,1.)
  var land=roll_ground+Vector3.UP*.59
  var height=pelvis.y
  pelvis=pelvis.lerp(land,smoothstep(0.,1.,drop))
  pelvis.y=lerpf(height,land.y,drop*drop)+.11*arc
  crouch=.68*sin(PI*clear)+.46*smoothstep(.69,.83,u)*(1.-stand)
 else:
  # Roll onto the shoulder and crawl out beneath the inverted door.
  var low=opening+roll_out*.49
  low.y=ctx.terrain.floor_at(low)+.48
  pelvis=pelvis.lerp(low,clear)
  pelvis=pelvis.lerp(roll_ground+Vector3.UP*.49,smoothstep(.48,.82,u))
  var kneel=smoothstep(.44,.8,u)
  frame=seated.slerp(facing*Basis(Vector3.RIGHT,-1.27),turn)
  frame=frame.slerp(facing,kneel)
  crouch=1.27*kneel*(1.-smoothstep(.69,.97,u))
 pelvis=pelvis.lerp(roll_ground+Vector3.UP*.947+facing.z*.26,stand)
 ctx.avatar.global_transform=Transform3D(frame,pelvis)
 var lean=Basis(Vector3.RIGHT,-crouch-.046*sin(PI*stand))
 for i in [0,1,2,3,4,5,11,12,18,19]:
  var part=ctx.avatar.get_child(i)
  if not part.has_meta("rest"): part.set_meta("rest",part.transform)
  part.transform=Transform3D(lean,Vector3.DOWN*.139*(1.-turn) if i in [2,3,4,5] else Vector3.ZERO)*part.get_meta("rest")
 for j in 2:
  var d=j*2-1
  var base=6+j*7
  var delay=.065*j
  var hip=Vector3(.133*d,-.082,0)
  var boot=Vector3(.16*d,-.435,-.49)
  var tuck=Vector3(.18*d,-.36,.22 if roll_side else .49)
  boot=boot.lerp(tuck,smoothstep(.18+delay,.54+delay,u))
  var plant=roll_ground+facing*Vector3(.155*d,.09,.12*d*(1.-stand))
  plant.y=ctx.terrain.floor_at(plant)+.09
  boot=boot.lerp(ctx.avatar.to_local(plant),smoothstep(.59+delay,.8+delay,u))
  var world_boot=ctx.avatar.to_global(boot)
  world_boot.y=maxf(world_boot.y,ctx.terrain.floor_at(world_boot)+.095)
  boot=ctx.avatar.to_local(world_boot)
  var leg=(boot-hip).limit_length(.8)
  var knee=hip+leg*.5+Vector3(.34*d,0,-1).slide(leg.normalized()).normalized()*sqrt(maxf(.001,.16-leg.length_squared()*.25))
  ctx.extraction.cin_limb(ctx.avatar.get_child(base),hip,knee,.205)
  ctx.appearance.align_boot(ctx.avatar.get_child(20+j),ctx.avatar.get_child(base+1),knee,hip+leg)
  var shoulder=lean*Vector3(.272*d,.357,0)
  var hand=Vector3(.23*d,.18,-.4)
  var brace=ctx.truck.to_global(Vector3(-.65+.25*d,1.94,1.32*s))
  if d==-s and ctx.hinges.has(s):
   brace=ctx.hinges[s].to_global(Vector3(.51,.17,-.14*s)).lerp(brace,smoothstep(.19,.36,u))
  hand=hand.lerp(ctx.avatar.to_local(brace),smoothstep(.0,.17,u))
  var palm=roll_ground+facing*Vector3(.32*d,.095,-.51)
  hand=hand.lerp(Vector3(.42*d,.06,-.38) if roll_side else ctx.avatar.to_local(palm),smoothstep(.42+delay,.67+delay,u))
  hand=hand.lerp(Vector3(.33*d,-.25,-.08),smoothstep(.77,.99,u))
  var arm=(hand-shoulder).limit_length(.68)
  var elbow=shoulder+arm*.5+Vector3(.65*d,-1,.32).slide(arm.normalized()).normalized()*sqrt(maxf(.001,.119-arm.length_squared()*.25))
  ctx.extraction.cin_limb(ctx.avatar.get_child(base+2),shoulder,elbow,.161)
  ctx.extraction.cin_limb(ctx.avatar.get_child(base+3),elbow,shoulder+arm,.121)
  ctx.avatar.get_child(base+4).position=shoulder+arm
  ctx.avatar.get_child(base+4).rotation.z=0.
 if u>=.82 and u-dt/ctx.exit_length*(1.25 if ctx.seat!=s else 1.)<.82: ctx.sound.footstep(false,false)
 var focus=opening.lerp(pelvis+Vector3.UP*.24,.36+.64*clear)
 ctx.cam.position=focus+roll_out*3.32+ctx.truck.basis.x*1.74+Vector3.UP*(1.58 if roll_side else .84)
 ctx.cam.position.y=maxf(ctx.cam.position.y,ctx.terrain.floor_at(ctx.cam.position)+.87)
 ctx.cam.look_at(focus)
 ctx.cam.fov=56.
 return true

func animate_entry(dt):
 if ctx.overturned and ctx.exiting: return animate_roll_exit(dt)
 var t=(.54+(1.13-ctx.entry_time+dt)*1.19) if ctx.open_entry else ctx.ENTRY_DURATION-ctx.entry_time+dt
 if ctx.exiting:
  var progress=clampf(1.-(ctx.entry_time-dt)/ctx.exit_length,0.,1.)
  var landing=ctx.vehicles.exit_spot(ctx.cab_side)
  if landing!=null and signf(ctx.truck.to_local(landing).z)==ctx.cab_side: ctx.entry_start=ctx.truck.to_local(landing)
  t=lerpf(1.87 if ctx.open_entry else ctx.ENTRY_DURATION,.54 if ctx.open_entry else (.61 if ctx.bailing else 0.),progress)
 ctx.entry_time=maxf(0.,ctx.entry_time-dt)
 var s=ctx.cab_side
 var opening=ctx.truck.to_global(Vector3(-.8,0,s*2.3))
 ctx.vehicles.clear_door(s,opening,dt*8.)
 var amount=smoothstep(.28,.76,t)*(1.-smoothstep(1.34,1.8,t))
 if ctx.exiting and ctx.bailing: amount=smoothstep(0.,.34,1.-ctx.entry_time/ctx.exit_length)
 swing_door(s,amount)
 if not ctx.exiting and not ctx.open_entry and ctx.hinges.has(s) and t>=1.78 and t-dt<1.78: ctx.sound.field_cue("panel",.88,-8)
 if ctx.entry_time<=0.:
  if ctx.exiting:
   var landing=ctx.vehicles.exit_spot(s)
   if landing==null:
    cancel_entry()
    swing_door(s,0.)
    ctx.vehicles.enter_cab(ctx.seat)
    ctx.say("EXIT BLOCKED")
    return false
   if ctx.bailing and ctx.hinges.has(s):
    ctx.closing_time=.37
    ctx.closing_side=s
   ctx.vehicles.finish_exit(landing,true)
   return false
  ctx.crossing=0.
  ctx.view_state=-1
  if ctx.seat==-1:
   for node in ctx.cam.get_children(): node.show()
   ctx.handling.hands(0.,0.)
  ctx.vehicles.seated_view()
  return false
 ctx.view_state=-1
 ctx.reach.hide()
 for part in ctx.avatar.get_children():
  part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
 var approach=smoothstep(.54,.88,t) if ctx.open_entry else smoothstep(0.,.32,t)
 var pull=0. if ctx.open_entry else smoothstep(.27,.73,t)
 var step=smoothstep(.64,1.12,t)
 var sit=smoothstep(1.02,1.48,t)
 var duck=sin(step*PI*.55)*(1.-sit)
 var pelvis=(ctx.entry_start+Vector3.UP*.95).lerp(Vector3(-.37,.97,1.88*s),approach)
 pelvis=pelvis.lerp(Vector3(-.1,.93,2.13*s),pull)
 pelvis=pelvis.lerp(Vector3(-.625,1.32,1.41*s),step)
 pelvis=pelvis.lerp(Vector3(-.621,ctx.SEATED_Y,.576*s),sit)
 if ctx.exiting and ctx.seat!=s:
  pelvis.z=lerpf(.576*ctx.seat,pelvis.z,smoothstep(0.,.25,1.-ctx.entry_time/ctx.exit_length))
 # Transfer weight through the sill, then compress briefly into the seat.
 pelvis.y+=.038*sin(PI*step)-.028*sin(PI*sit)*sit
 var angle=(0. if s==1 else PI)+s*PI*.5*smoothstep(.59,1.33,t)
 ctx.avatar.global_transform=ctx.truck.global_transform*Transform3D(Basis(Vector3.UP,angle),pelvis)
 var lean=Basis.from_euler(Vector3(-.22*approach*(1.-pull)-.48*duck,.24*s*pull*(1.-sit),-.19*s*duck-.046*s*sin(PI*pull)))
 for i in [0,1,2,3,4,5,11,12,18,19]:
  var part=ctx.avatar.get_child(i)
  if not part.has_meta("rest"): part.set_meta("rest",part.transform)
  var rest=part.get_meta("rest")
  if ctx.exiting and i in [2,3,4,5]:
   rest=Transform3D(Basis(Vector3.UP,-s*.36*sin(PI*step)),Vector3.ZERO)*rest
  part.transform=Transform3D(lean,Vector3.DOWN*(.139*sit+.12*duck) if i in [2,3,4,5] else Vector3.ZERO)*rest
 for j in 2:
  var d=j*2-1
  var outer=d==-s
  var base=6+j*7
  var hip=Vector3(.133*d,-.082-.014*sit,.035*sit)
  var lift=smoothstep(.74,1.23,t) if outer else smoothstep(.51,1.02,t)
  var foot=(ctx.entry_start+Vector3(.15*d*s,.095,0)).lerp(Vector3(-.37+.15*d*s,.095,1.88*s),approach)
  foot=foot.lerp(Vector3(-.1+.15*d*s,.095,2.13*s),pull)
  foot=foot.lerp(Vector3(-.73,.76,1.41*s),lift)
  foot.y+=.21*sin(lift*PI)
  foot=foot.lerp(Vector3(-1.111,ctx.SEATED_Y-.435,.576*s-.16*d),smoothstep(1.28 if outer else .98,1.58 if outer else 1.35,t))
  var ankle=hip+(ctx.avatar.to_local(ctx.truck.to_global(foot))-hip).limit_length(.851)
  var delta=ankle-hip
  var knee=hip.lerp(ankle,.5)+Vector3(.19*d,0,-1).slide(delta.normalized()).normalized()*sqrt(maxf(.001,.176-.25*delta.length_squared()))
  knee=knee.lerp(Vector3(.139*d,-.073,-.341),sit)
  ctx.extraction.cin_limb(ctx.avatar.get_child(base),hip,knee,.205)
  ctx.appearance.align_boot(ctx.avatar.get_child(20+j),ctx.avatar.get_child(base+1),knee,ankle)
  var shoulder=lean*Vector3(.272*d,.357,0)
  var hand=Vector3(.32*d,-.16,-.15)
  var clear_entry=not ctx.hinges.has(s)
  if clear_entry:
   # Keep the outer elbow clear of the post. Lead with the inside hand.
   var reach_t=smoothstep(.57,.99,t)
   var forward=Vector3(.31*d,.105,-.395) if outer else Vector3(.276*d,.338,-.546)
   hand=hand.lerp(forward,reach_t)
  elif outer:
   var handle=ctx.avatar.to_local(ctx.handles[s].global_position)
   var inside=ctx.avatar.to_local(ctx.hinges[s].to_global(Vector3(.51,.17,-.14*s)))
   hand=hand.lerp(handle.lerp(inside,smoothstep(.67,.98,t)),smoothstep(.02,.28,t)*(1.-smoothstep(1.59,1.86,t)))
  else:
   hand=hand.lerp(ctx.avatar.to_local(ctx.truck.to_global(Vector3(-1.22,1.39,1.1*s))),smoothstep(.48,.84,t)*(1.-smoothstep(.9,1.33,t)))
  var grip=ctx.avatar.to_local(ctx.steering.to_global(Vector3(.014,.062,-.167*d))) if s==1 else Vector3(.22*d,.25,-.51)
  var take_hold=smoothstep(1.61,1.91,t) if outer else smoothstep(.99,1.4,t)
  if clear_entry: take_hold=smoothstep(1.19,1.64,t) if outer else smoothstep(1.04,1.5,t)
  hand=hand.lerp(grip,take_hold)
  hand=shoulder+(hand-shoulder).limit_length(.775)
  var arm=hand-shoulder
  var pole_arm=Vector3(.44*d,-1,.41)
  if clear_entry: pole_arm=Vector3(.68*d,-.75,.8)
  var elbow=shoulder.lerp(hand,.5)+pole_arm.slide(arm.normalized()).normalized()*sqrt(maxf(.001,.119-.25*arm.length_squared()))
  if clear_entry and s==1:
   elbow=elbow.lerp(Vector3(.296*d,.152,-.167),take_hold)
  ctx.extraction.cin_limb(ctx.avatar.get_child(base+2),shoulder,elbow,.161)
  ctx.extraction.cin_limb(ctx.avatar.get_child(base+3),elbow,hand,.121)
  ctx.avatar.get_child(base+4).position=hand
  ctx.avatar.get_child(base+4).rotation.z=0.

 var target=ctx.truck.to_global(Vector3(-.58,1.25,s*(1.51-.49*sit)))
 ctx.cam.position=ctx.truck.to_global(Vector3(1.08-.73*step,1.8+.29*step,s*(4.51-.69*sit)))
 if ctx.exiting:
  ctx.cam.position=ctx.truck.to_global(Vector3(.68+.56*step,1.76+.36*step,s*(4.69-.75*sit)))
  target=target.lerp(ctx.avatar.global_position+Vector3.UP*.22,.4)
 ctx.cam.look_at(target)
 ctx.cam.fov=55.
 return true

func split_cab_block(part):
 var low=part.position.x-part.scale.x*.5
 var high=part.position.x+part.scale.x*.5
 for span in [Vector2(low,-1.29),Vector2(-.135,high)]:
  var end=part.duplicate()
  ctx.truck_body.add_child(end)
  end.scale.x=span.y-span.x
  end.position.x=(span.x+span.y)*.5
 part.free()
