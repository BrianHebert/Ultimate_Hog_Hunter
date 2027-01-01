extends "res://systems/system.gd"

# Hunter customization, preview poses, wearable gear and locomotion.

const GLOVE_COLORS=["","23262b","495335","906036","45596a","d66727"]

var cab_from=Transform3D.IDENTITY

var air_mix=0.

var last_fall=0.

func view_hand(parent,p,index):
 var hand=MeshInstance3D.new()
 ctx.tumble.prepare(hunter_palette())
 hand.mesh=ctx.tumble.hand_mesh(index)
 parent.add_child(hand)
 hand.position=p
 hand.scale=Vector3(.64,.57,.65)
 hand.rotation.x=.23
 hand.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 return hand

func hunter():
 dress_hunter(ctx.display)

func hand_paint():
 var index=ctx.data.look[6]
 return GLOVE_COLORS[index] if index else ctx.skins[ctx.data.look[2]]

func hunter_palette():
 var l=ctx.data.look
 var skin=ctx.skins[l[2]]
 # Only the hand surfaces use the fifth swatch. Leave wrists and face bare.
 return [ctx.colors[l[0]],ctx.colors[l[1]],skin,ctx.HAIR[l[3]],hand_paint(),l[4],l[5],has_goggles(),ctx.HAIR[l[7]]]

func dress_hunter(display,force_visor=false):
 display.set_meta("haircut",ctx.data.look[4])
 var outfit=hunter_palette()
 if force_visor: outfit[7]=true
 ctx.tumble.dress(display,outfit)

func hunter_preview():
 var close=ctx.preview_zoom
 ctx.display.scale=Vector3.ONE*(.65 if close else .324)
 ctx.display.position=Vector3(0,(lerpf(-.583,-.49,ctx.preview_flip) if has_goggles() else -.502) if close else -.049,0)
 if has_goggles(): ctx.nv.rotate_hinge(ctx.display.get_node("NightOptics"),ctx.preview_flip)

func has_goggles():
 return ctx.data.get("goggles",true)

func flip_visor():
 if not has_goggles(): return
 if ctx.nv_phase<1. or ctx.hp<=0 or ctx.reload_time>0. or ctx.charge_kind!="" or ctx.puppet!=null or ctx.feeding or ctx.carried>=0: return
 ctx.nv_down=not ctx.nv_down
 ctx.nv_phase=0.

func night_equipment(dt):
 if ctx.mode=="hunt" and ctx.level_id==ctx.farm.LEVEL:
  ctx.lights.farm_light(ctx.horde.dusk)
 ctx.nv.update(ctx,dt)
 if ctx.mode!="hunt": return
 if not ctx.practice:
  ctx.vehicles.update_floodlights()
  ctx.vehicles.update_skids()
 for side in ctx.mounts:
  var m=ctx.mounts[side]
  var lit=not ctx.wrecked and (ctx.gun_side==side or ctx.party.occupied("gun",side))
  m.flood.visible=lit
  m.lens.visible=lit

func build_avatar():
 ctx.exiting=false
 ctx.entry_time=0.
 ctx.avatar=ctx.group(ctx.world)
 dress_hunter(ctx.avatar)
 ctx.lights.hunter_layer(ctx.avatar,ctx.LOCAL_HUNTER_LAYER)
 ctx.reach=ctx.group(ctx.world)
 ctx.rod(ctx.reach,Vector3.ZERO,Vector3.DOWN,.137,ctx.colors[ctx.data.look[0]])
 view_hand(ctx.reach,Vector3.ZERO,0)
 ctx.lights.hunter_layer(ctx.reach,ctx.LOCAL_HUNTER_LAYER)
 ctx.reach.hide()
 ctx.crossing=0.
 ctx.view_state=-1
 ctx.gait=Vector3.ZERO
 air_mix=0.
 ctx.landing=0.
 last_fall=0.

func begin_crossing(side,full):
 cab_from=ctx.avatar.global_transform
 ctx.cab_side=side
 ctx.crossing=.51 if full else .33

func animate_avatar(dt):
 if ctx.entry_time>0.:
  if ctx.cab.animate_entry(dt): return
 ctx.crossing=maxf(0.,ctx.crossing-dt)
 var blend=smoothstep(0.,1.,1.-ctx.crossing/.51)
 var arc=sin(PI*blend) if ctx.crossing>0. else 0.
 var seated=ctx.seat!=0
 var external=seated and ctx.chase
 var state=4 if ctx.carried>=0 else (2 if external else (3 if ctx.seat==1 else int(seated or ctx.crossing>0.)))
 if seated and not external and blend>.88: state=5 if ctx.seat==1 else 6
 var fixing=ctx.repairs.working()
 if fixing: state=7
 elif ctx.avatar.has_node("BodyRatchet"): ctx.avatar.get_node("BodyRatchet").hide()
 if state!=ctx.view_state:
  ctx.view_state=state
  for part in ctx.avatar.get_children():
   var i=part.get_index()
   var lower=i in [0,1,6,7,11,12,13,14,18,19,20,21]
   part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if external or lower or (fixing and i in [8,9,10,15,16,17]) or (state in [3,4,5] and i in [9,10,16,17]) or (state==5 and i in [8,15]) else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
 # The camera rig is decorative. Only the jointed world model casts limb shadows.
 for part in ctx.cam.get_children():
  if part is GeometryInstance3D: part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  if part==ctx.weapon:
   # During a seat change the view jumps ahead of the body. Avoid a detached
   # equipment shadow until the character catches up with the camera.
   var detached=ctx.crossing>.08
   if detached!=bool(part.get_meta("detached",false)):
    for mesh in part.find_children("*","GeometryInstance3D",true,false):
     if detached:
      mesh.set_meta("cast_before",mesh.cast_shadow)
      mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
     elif mesh.has_meta("cast_before"):
      mesh.cast_shadow=mesh.get_meta("cast_before")
      mesh.remove_meta("cast_before")
    part.set_meta("detached",detached)
   continue
  if not part.has_meta("view_only"):
   for mesh in part.find_children("*","GeometryInstance3D",true,false):
    mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   part.set_meta("view_only",true)
 var local=ctx.speed.rotated(Vector3.UP,-ctx.yaw)
 var target=Vector3.ZERO if seated or ctx.climb>0 else local.limit_length(6.)/6.
 ctx.gait=ctx.gait.lerp(target,1.-exp(-dt*14.))
 var moving=ctx.gait.length()
 var low=clampf((1.68-ctx.height)/.65,0.,1.)
 if last_fall< -2. and ctx.vertical==0.: ctx.landing=minf(1.,-last_fall/6.)
 last_fall=ctx.vertical
 ctx.landing*=exp(-dt*11.)
 air_mix=lerpf(air_mix,float(ctx.vertical!=0 or ctx.climb>0),1.-exp(-dt*16.))
 var mount=blend if seated else 1.-blend
 var lean=.039*sin(ctx.stride-.11)*moving
 var pelvis=.947-.39*low+.031*(cos(ctx.stride*2.)-.14*cos(ctx.stride*4.))*moving-.095*ctx.landing
 var frame=Basis(Vector3.UP,ctx.yaw)
 var dest=Transform3D(frame,ctx.origin+frame*Vector3(lean,pelvis,.26+.055*low))
 if fixing:
  var point=ctx.repairs.work_point(ctx.origin,ctx.height)
  var aim=point-ctx.origin
  aim.y=0.
  if aim.length_squared()>.001: frame=Basis.looking_at(aim.normalized())
  dest=Transform3D(frame,point+frame*Vector3(0,-.25,.86))
 if ctx.gun_side or ctx.feeding:
  var forward=-ctx.cam.global_basis.z
  forward.y=0.
  if forward.length_squared()>.001: frame=Basis.looking_at(forward.normalized())
  var feet=ctx.vehicles.deck_point(ctx.cam.global_position+frame.z*.28)
  var stance=ctx.truck.to_global(feet)
  stance.y=minf(stance.y+pelvis,ctx.cam.global_position.y-.65)
  dest=Transform3D(frame,stance)
 if seated:
  dest=ctx.truck.global_transform*Transform3D(Basis(Vector3.UP,PI*.5),Vector3(-.621,ctx.SEATED_Y,ctx.seat*.576))
 ctx.avatar.global_transform=cab_from.interpolate_with(dest,blend) if ctx.crossing>0. else dest
 ctx.avatar.position.y+=.105*arc
 var chest_pose=Basis.from_euler(Vector3(-.19*low-.105*moving-.31*arc+.036*sin(ctx.clock*2.),.13*cos(ctx.stride)*moving+.42*ctx.cab_side*arc,-.027*ctx.gait.x-.029*sin(ctx.stride-.24)*moving))
 for i in [0,1,2,3,4,5,11,12,18,19]:
  var node=ctx.avatar.get_child(i)
  if not node.has_meta("rest"): node.set_meta("rest",node.transform)
  node.transform=Transform3D(chest_pose,Vector3.DOWN*.139*mount if i in [2,3,4,5] else Vector3.ZERO)*node.get_meta("rest")
 for j in 2:
  var sign_side=j*2.-1.
  var base=6+j*7
  var phase=ctx.stride+j*PI
  var hip=Vector3(.133*sign_side,-.082-.014*mount,.035*mount)
  var ankle=Vector3(.155*sign_side,.088-pelvis,-.212-.13*low)
  # The raised foot travels forward. Keep the planted boot on its side of the body.
  var travel=-cos(phase)
  ankle.z+=ctx.gait.z*travel*.31
  ankle.x+=sign_side*absf(ctx.gait.x)*.105+ctx.gait.x*travel*.115
  ankle.y+=maxf(0.,sin(phase))*.175*moving
  var jump_pose=Vector3(.15*sign_side,-.56+.094*sign_side,-.15+.24*sign_side)
  if ctx.climb>0.:
   var step_up=smoothstep(.12,.84,1.-ctx.climb/.64)
   jump_pose=Vector3(.153*sign_side,-.47+.16*sign_side*cos(step_up*PI),-.31-.23*sign_side*cos(step_up*PI))
  ankle=ankle.lerp(jump_pose,air_mix)
  ankle=ankle.lerp(Vector3(.16*sign_side,-.435,-.49),mount)
  ankle.y+=arc*(.15+.09*sign_side*ctx.cab_side)
  var delta=ankle-hip
  var pole=Vector3(.17*sign_side,0,-1).slide(delta.normalized()).normalized()
  var knee=hip.lerp(ankle,.5)+pole*sqrt(maxf(.001,.419*.419-.25*delta.length_squared()))
  # The thigh underside rests on the cushion, with knees clear of the dash.
  knee=knee.lerp(Vector3(.139*sign_side,-.073,-.341),mount)
  ctx.extraction.cin_limb(ctx.avatar.get_child(base),hip,knee,.205)
  align_boot(ctx.avatar.get_child(20+j),ctx.avatar.get_child(base+1),knee,ankle,Basis(Vector3.RIGHT,-.36*maxf(0.,sin(phase))*moving))
  var shoulder=chest_pose*Vector3(.272*sign_side,.357,0)
  var hand=Vector3(.143*sign_side,.31+ctx.pitch*.21,-.46+.09*sign_side)
  if ctx.slot<2 and ctx.weapon.visible and not seated and ctx.carried<0:
   var anchor=ctx.weapon.to_global(Vector3(.023,-.1,.046) if j else ctx.support.position)
   hand=ctx.avatar.to_local(anchor)
  if ctx.gun_side or ctx.feeding:
   hand=ctx.avatar.to_local(ctx.palms[j].p.global_position)
  elif ctx.carried>=0:
   # Both grips follow the wheel in view space even at steep pitch.
   var grip=Vector3(.12,-.33,-.73) if not j else Vector3(.68,-.33,-.62)
   hand=ctx.avatar.to_local(ctx.cam.to_global(grip))
  elif ctx.slot>=2 and ctx.weapon.visible and not seated:
   hand=ctx.avatar.to_local(ctx.weapon.get_node("Grip"+str(j)).global_position)
  elif seated and ctx.reload_time>0 and j==0: hand.y-=.24*sin(PI*ctx.reload_time/ctx.guns[ctx.selected][7])
  hand=hand.lerp(Vector3(.22*sign_side,.25,-.51),mount)
  if ctx.seat==1:
   var contact=ctx.avatar.to_local(ctx.steering.to_global(Vector3(.014,.062,-.167*sign_side)))
   var start=Vector3(.34*sign_side,-.14,-.22)
   hand=start.lerp(contact,smoothstep(.04 if j else .28,1.,blend))
  elif sign_side==ctx.cab_side: hand=hand.lerp(Vector3(.5*sign_side,.41,-.32),arc)
  var elbow=shoulder.lerp(hand,.49)+Vector3(.104*sign_side,-.19,.066)
  if ctx.seat==1:
   elbow=Vector3(.296*sign_side,.132,-.167)
   if not external:
    # Track the wheel in truck space while the hips are sliding across.
    var grip=ctx.steering.to_global(Vector3(.014,.062,-.167*sign_side))
    var sleeve=ctx.truck.to_global(Vector3(-.788,1.352,.576-.296*sign_side))
    elbow=ctx.avatar.to_local(sleeve)
    hand=ctx.avatar.to_local(sleeve.lerp(grip,smoothstep(.0 if j else .16,.92,blend)))
  if ctx.carried>=0:
   elbow=ctx.avatar.to_local(ctx.cam.to_global(Vector3(.38*sign_side,-.49,-.075)))
  ctx.extraction.cin_limb(ctx.avatar.get_child(base+2),shoulder,elbow,.161)
  ctx.extraction.cin_limb(ctx.avatar.get_child(base+3),elbow,hand,.121)
  var glove=ctx.avatar.get_child(base+4)
  glove.position=hand
  glove.rotation.z=ctx.steering.rotation.x*mount if ctx.seat==1 else 0.
 ctx.limbs.apply(ctx.avatar,ctx.limbs.own_state(),true)
 if fixing: ctx.repairs.repair_pose(ctx.avatar,ctx.origin,ctx.height,true,dt)
 ctx.reach.visible=ctx.crossing>0. and not external and ctx.seat!=1 and ctx.slot<2 and not ctx.profile.kit()[0] and ctx.ads==0 and ctx.cd<=0
 if ctx.reach.visible:
  ctx.reach.global_transform=ctx.cam.global_transform
  var palm=Vector3(.32*ctx.cab_side,-.61,.02).lerp(Vector3(.226*ctx.cab_side,-.106,-.47),arc)
  ctx.extraction.cin_limb(ctx.reach.get_child(0),Vector3(.35*ctx.cab_side,-.355,.09),palm,.132)
  ctx.tumble.prepare(hunter_palette())
  ctx.reach.get_child(1).mesh=ctx.tumble.hand_mesh(1 if ctx.cab_side>0 else 0)
  ctx.reach.get_child(1).position=palm
  for part in ctx.reach.get_children(): part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func align_boot(shin,boot,knee,ankle,orientation=Basis.IDENTITY):
 # Use the center of the leather cuff, independent of toe length or foot roll.
 boot.transform=Transform3D(orientation*Basis.from_scale(Vector3(.222,.17,.32)),ankle+orientation*Vector3.FORWARD*.045)
 ctx.extraction.cin_limb(shin,knee,ankle+orientation.y*.093,.177)
 return ankle+orientation.y*.093

func movement_pace(low,run,aiming=false):
 return 2.1 if low else (2.85 if aiming else (8.35 if run else 4.95))

func stride_rate(velocity):
 return minf(velocity*1.59,10.32)

func walk_hunter(dt):
 ctx.limbs.enforce(dt)
 var low=ctx.key(KEY_CTRL) or ctx.key(KEY_C)
 var run=ctx.key(KEY_SHIFT) and not low and ctx.carried<0
 var aiming=ctx.limbs.arms(ctx.lost)>0 and ctx.charge_kind=="" and ctx.carried<0 and ctx.slot<2 and ctx.switch_time<=0 and (ctx.party.held(9) if ctx.party.sim_id!=1 else ctx.party.mouse_down(MOUSE_BUTTON_RIGHT)) and not ctx.gps and ctx.reload_time<=0
 ctx.ads=move_toward(ctx.ads,float(aiming and not ctx.handling.cycling_action()),dt*6.8)
 var dir=Vector3(int(ctx.key(KEY_D))-int(ctx.key(KEY_A)),0,int(ctx.key(KEY_S))-int(ctx.key(KEY_W))).normalized().rotated(Vector3.UP,ctx.yaw)
 var pace=ctx.limbs.pace(movement_pace(low,run,aiming),run,aiming)
 if run and not aiming and ctx.farm_run.owns(3): pace*=1.2
 ctx.speed=ctx.speed.move_toward(dir*pace,dt*(36 if ctx.in_bed or ctx.origin.y<=ctx.terrain.floor_at(ctx.origin)+.08 else 8))
 if ctx.charge_kind=="mine": ctx.speed=Vector3.ZERO
 var np=ctx.origin+ctx.speed*dt
 var limit=ctx.farm.LIMIT if ctx.level_id==ctx.farm.LEVEL else (400. if ctx.city.active() else 92.)
 var width=ctx.farm.WIDTH if ctx.level_id==ctx.farm.LEVEL else limit
 np.x=clampf(np.x,-width,width)
 np.z=clampf(np.z,-limit,limit)
 if ctx.box_map(): np=ctx.box_map().slide(ctx.origin,np,dt)
 elif ctx.terrain.obstruct(np,.599) or ctx.vehicles.blocked_walker(np):
  np.z=ctx.origin.z
  if ctx.terrain.obstruct(np,.599) or ctx.vehicles.blocked_walker(np):
   np.x=ctx.origin.x
   np.z=ctx.origin.z+ctx.speed.z*dt
   if ctx.terrain.obstruct(np,.599) or ctx.vehicles.blocked_walker(np): np=ctx.origin
 ctx.vertical-=dt*ctx.PLAYER_GRAVITY
 np.y+=ctx.vertical*dt
 if ctx.in_bed:
  var q=ctx.vehicles.deck_point(np)
  q.x=maxf(q.x,.32)
  var height_above=maxf(0.,(ctx.truck.to_local(ctx.origin).y-ctx.DECK)/ctx.truck.basis.y.y+ctx.vertical*dt)
  if height_above==0: ctx.vertical=0.
  # Test feet against the rail tops, allowing an airborne player to clear them.
  var above=height_above*ctx.truck.basis.y.y
  if above<.635: q.z=clampf(q.z,-.91,.91)
  if above<.45 and (not ctx.gate_open or ctx.gate.rotation.z> -1.48): q.x=minf(q.x,3.08)
  np=ctx.truck.to_global(q)+Vector3.UP*height_above
  if absf(q.z)>1.28 or q.x>(3.87 if ctx.gate_open else 3.47):
   ctx.in_bed=false
   if absf(q.z)>1.28:
    ctx.speed+=ctx.truck.basis.z*signf(q.z)*1.5
   else: ctx.speed+=ctx.truck.basis.x*1.5
 elif np.y<=ctx.terrain.floor_at(np) or (ctx.vertical<0 and ctx.origin.y<=ctx.terrain.floor_at(ctx.origin)+.015 and ctx.origin.y-ctx.terrain.floor_at(np)<.5):
  np.y=ctx.terrain.floor_at(np)
  ctx.vertical=0
 ctx.origin=np
 ctx.height=lerpf(ctx.height,ctx.limbs.eye(low),dt*11)
 var walk=minf(1,ctx.speed.length()/5)
 var prev=ctx.stride
 if ctx.vertical==0: ctx.stride+=ctx.limbs.advance(dt)
 if ctx.limbs.beat(prev,ctx.lost)!=ctx.limbs.beat(ctx.stride,ctx.lost) and ctx.vertical==0:
  ctx.sound.footstep(low,run)
  if not low: ctx.herd.noise(24 if run else 13)
 ctx.recoil.tick(dt)
 ctx.cam.rotation=Vector3(ctx.pitch+ctx.kick,ctx.yaw+ctx.kick_yaw,-ctx.speed.dot(ctx.cam.basis.x)*.002+ctx.recoil.model().z*.12)
 ctx.cam.position=ctx.origin+Vector3.UP*(ctx.height+.029*cos(ctx.stride*2)*walk)
 ctx.limbs.apply_view(dt)
 ctx.cam.fov=lerpf(76+walk*float(run)*5,[55.,43.,18.][ctx.profile.kit()[3]],ctx.ads)
 if ctx.slot<2 and ctx.selected in [2,3,8] and (ctx.party.held(8) if ctx.party.sim_id!=1 else ctx.party.mouse_down(MOUSE_BUTTON_LEFT)): ctx.projectiles.fire()
 if ctx.carried>=0: ctx.repairs.hold_tire()
 else: ctx.handling.hands(dt,walk)
