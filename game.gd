extends "res://systems/session_state.gd"

# Ridge owns the scene lifecycle and shares one session with its systems.
var anatomy=preload("res://systems/anatomy.gd").new(self)
var arena=preload("res://systems/arena.gd").new(self)
var lowland=preload("res://systems/lowland.gd").new(self)
var appearance=preload("res://systems/appearance.gd").new(self)
var cab=preload("res://systems/cab.gd").new(self)
var carcasses=preload("res://systems/carcasses.gd").new(self)
var checks
var city=preload("res://systems/city.gd").new(self)
var extraction=preload("res://systems/extraction.gd").new(self)
var field_checks
var gunmen=preload("res://systems/gunmen.gd").new(self)
var handling=preload("res://systems/handling.gd").new(self)
var farm=preload("res://systems/farm.gd").new(self)
var crossings=preload("res://systems/farm_crossings.gd").new(self)
var farm_run=preload("res://systems/farm_run.gd").new(self)
var horde=preload("res://systems/horde.gd").new(self)
var stations=preload("res://systems/farm_stations.gd").new(self)
var herd=preload("res://systems/herd.gd").new(self)
var recoil=preload("res://systems/recoil.gd").new(self)
var limbs=preload("res://systems/limbs.gd").new(self)
var lights=preload("res://systems/lights.gd").new(self)
var models=preload("res://systems/models.gd").new(self)
var profile=preload("res://systems/profile.gd").new(self)
var pvp=preload("res://systems/pvp.gd").new(self)
var projectiles=preload("res://systems/projectiles.gd").new(self)
var ragdoll=preload("res://systems/ragdoll.gd").new(self)
var repairs=preload("res://systems/repairs.gd").new(self)
var screens=preload("res://systems/screens.gd").new(self)
var sound=preload("res://systems/sound.gd").new(self)
var targets=preload("res://systems/targets.gd").new(self)
var terrain=preload("res://systems/terrain.gd").new(self)
var turrets=preload("res://systems/turrets.gd").new(self)
var utilities=preload("res://systems/utilities.gd").new(self)
var vehicle_checks
var vehicles=preload("res://systems/vehicles.gd").new(self)

func _ready():

 for i in guns.size():
  data.kits.append([0,0,0,2 if i==5 else 0,0])
 if FileAccess.file_exists("user://ridge.save") and not testing():
  data=FileAccess.open("user://ridge.save",FileAccess.READ).get_var()
 if not data.has("steps"): data.steps=.66
 if not data.has("loud"): data.loud=.8
 if not data.has("nature"): data.nature=.9
 while data.look.size()<7: data.look.append(0)
 if data.look.size()==7:
  if data.look[4]==5: data.look[4]=2 # Retired cap used the long haircut.
  data.look.append(data.look[3])
 profile.migrate_arsenal(data)
 profile.extend_kits(data.kits)
 anatomy.init_wounds()
 # Request the damage shaders during loading instead of the first blast.
 if RenderingServer.get_current_rendering_method()=="forward_plus":
  for shader in [wound_shader,bruise_shader,tissue_shader,interior_shader]:
   var warm=ShaderMaterial.new()
   warm.shader=shader
   warm.get_rid()
   shader.get_shader_uniform_list()
 selected=data.gun
 add_child(cam)
 cam.near=.018
 cam.far=420
 cam.environment=env
 env.background_mode=Environment.BG_COLOR
 env.background_color=Color("23343a")
 env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 env.ambient_light_color=Color("d8e5f0")
 env.ambient_light_energy=.54
 add_child(sun)
 sun.rotation_degrees=Vector3(-48,-34,0)
 sun.light_color=Color("ffe5be")
 sun.light_energy=1.04
 sun.shadow_enabled=true
 sun.directional_shadow_max_distance=65
 field_menu.setup(self)
 nv.setup(self)
 add_child(ui)
 ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 ui.mouse_filter=Control.MOUSE_FILTER_IGNORE
 ui.draw.connect(screens.paint)
 party.name="Party"
 add_child(party)
 porch.name="HighPorch"
 add_child(porch)
 porch.setup(self)
 sound.audio_bank()
 sound.build_field_audio()
 sound.setup_mix()
 menu()
 if "--guide" in OS.get_cmdline_user_args():
  porch.start()
  porch.panel(3)
 elif not testing():
  porch.start()
  porch.intro=3.8

 if testing(): call_deferred("test_game")

# The fenced box maps share one collision interface. Null on every other level.
func _exit_tree():
 if lowland.map: lowland.map.stop()

func box_map():
 if level_id==arena.LEVEL: return arena
 return city if level_id==city.LEVEL else null

func testing():
 return "--check" in OS.get_cmdline_user_args()

func group(parent,p=Vector3.ZERO):
 var n=Node3D.new()
 parent.add_child(n)
 n.position=p
 return n

func primitive_mesh(c,type):
 var cache=primitive_cache[type]
 if cache.has(c): return cache[c]
 var mesh
 if type==0:
  mesh=BoxMesh.new()
 elif type==1:
  mesh=SphereMesh.new()
  mesh.radial_segments=8
  mesh.rings=4
 else:
  mesh=CylinderMesh.new()
  mesh.radial_segments=10
  mesh.height=1
  if type==3: mesh.top_radius=0
 if not mats.has(c):
  var m=StandardMaterial3D.new()
  m.albedo_color=Color(c)
  m.roughness=.89
  m.metallic_specular=.27
  if c in ["ff3621","6dff65","ffcf66"]:
   m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  mats[c]=m
 mesh.material=mats[c]
 cache[c]=mesh
 return mesh

func shape(parent,p,s,c,type=0):
 var n=MeshInstance3D.new()
 n.mesh=primitive_mesh(c,type)
 # Keep panels, thin strips, sights, tracers and hit proxies on original primitives.
 if type==0 and parent!=truck_body and parent!=gate and c not in ["ff3621","6dff65","ffcf66"] and s[s.min_axis_index()]>.021 and s[s.max_axis_index()]<s[s.min_axis_index()]*12.:
  n.mesh=Craft.painted_block(c,mats[c])
 parent.add_child(n)
 n.position=p
 n.scale=s
 return n

func rod(parent,a,b,r,c,type=2):
 var n=shape(parent,(a+b)*.5,Vector3(r,a.distance_to(b),r),c,type)
 n.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
 return n

func menu(msg=""):
 if party.active:
  party.finish(msg)
  return
 lowland.leave()
 feeding=0
 gun_side=0
 mounts.clear()
 breeze.stream_paused=false
 crossing=0.
 if is_instance_valid(reach): reach.hide()
 practice=false
 dummy=null
 range_actors.clear()
 target_zones.clear()
 carried=-1
 loose_wheels.clear()
 seat=0
 in_bed=false
 climb=0.
 truck=null
 truck_air=false
 overturned=false
 tumble_truck=null
 mode="menu"
 Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
 for child in cam.get_children():
  cam.remove_child(child)
  child.queue_free()
 if is_instance_valid(world): world.queue_free()
 hogs.clear()
 trees.clear()
 tree_cells.clear()
 puppet=null
 chest=null
 segments.clear()
 saved_motion.clear()
 mine_count=0
 rounds.clear()
 tracer_segments.clear()
 bodies.clear()
 debris.clear()
 blood_pools.clear()
 extraction_delay=0.
 ordnance.clear()
 fx.clear()
 lights.set_light_cycle(false,true)
 env.fog_enabled=false
 env.background_mode=Environment.BG_COLOR
 cam.position=Vector3(0,0,1.42)
 cam.rotation=Vector3.ZERO
 cam.fov=42
 edit_slot=0
 selected=data.gun
 page=0
 note=msg
 ttl=5.

func say(s,t=2.2):
 note=s
 ttl=t

func launch():
 porch.reset()
 field_menu.backdrop.hide()
 if is_instance_valid(display): display.queue_free()
 mode="hunt"
 Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
 world=group(self)
 practice=level_id in [1,arena.LEVEL,city.LEVEL]
 if lowland.hosts(level_id):
  cam.far=420.
  lowland.build_world()
  return
 # Include the opposite foothills even from the corners of Harvest Flats.
 cam.far=820. if level_id==farm.LEVEL else 420.
 lights.set_light_cycle(level_id==2,false)
 lamp_on=level_id==2
 field_lamp=SpotLight3D.new()
 lights.flashlight_shadows(field_lamp,LOCAL_HUNTER_LAYER)
 world.add_child(field_lamp)
 if level_id==arena.LEVEL:
  arena.build()
 elif level_id==city.LEVEL:
  city.build()
 elif practice:
  targets.build_range()
 elif level_id==farm.LEVEL:
  farm.build()
 else:
  terrain.reserve_spawn()
 if not practice: herd.form_groups()
 start_hunt()

func start_hunt():
 nv_down=false
 nv_phase=1.
 last_report=-5.
 appearance.build_avatar()
 slot=0
 switch_time=0
 swing=0
 utility_cd=0
 charge_kind=""
 charge_view=null
 rockets=2
 rpg_loading=false
 grenades=3
 mines=2
 run_guns=[0,6] if level_id==farm.LEVEL else [data.gun,data.secondary]
 spent_points=0
 refills={}
 selected=run_guns[1]
 handling.reset_twin()
 magnum_empty=[0,0]
 magnum_start_empty=0
 magazines[1]=profile.cap()
 selected=run_guns[0]
 magazines[0]=profile.cap()
 models.make_gun(cam,true)
 origin=Vector3(0,terrain.ground(0,0),0)
 if level_id==farm.LEVEL: origin=horde.ground(horde.START)
 cam.position=origin+Vector3.UP*1.68
 cam.fov=76
 speed=Vector3.ZERO
 height=1.68
 yaw=0
 if level_id==arena.LEVEL:
  origin=arena.SPAWNS[0]
  cam.position=origin+Vector3.UP*1.68
  yaw=arena.facing(origin)
 elif level_id==city.LEVEL:
  origin=city.START
  cam.position=origin+Vector3.UP*1.68
 pitch=-.083 if practice else -.245
 vertical=0
 cd=0
 ads=0
 recoil.clear()
 hp=100
 hurt=0
 limbs.clear()
 ammo=profile.cap()
 if level_id==farm.LEVEL: horde.issue_ammo(self)
 gps=false
 lift=0
 elapsed=0
 reload_time=0
 earned=0
 mark=0
 cam.rotation=Vector3(pitch,yaw,0)
 handling.hands(0.,0.)
 if party.active: return
 if level_id==2: say("N   NIGHT VISION     /     L   FLASHLIGHT     /     M   GPS" if weapon.has_meta("lamp") else "N   NIGHT VISION     /     M   GPS",4)
 elif level_id==arena.LEVEL: say("FIGHT FRIENDS FROM A LOBBY   /   ESC   PAUSE",4)
 elif level_id==city.LEVEL: say("CLEAR THE STREETS   /   REACH THE BEACON",4)
 elif practice: say("T   RESET ALL TARGETS     /     ESC   PAUSE",3)
 else: say("ARMORED   /   VAULT INTO BED FOR GUNS" if armored else "F   CLASSIC TO YOUR RIGHT     /     M   GPS",4)

func limb(n,a,b,r):
 n.position=(a+b)*.5
 n.scale=Vector3(r,a.distance_to(b),r)
 n.quaternion=Quaternion(Vector3.UP,(b-a).normalized())

func key(k):
 if party.sim_id!=1: return party.held(k)
 return porch.sheet=="" and not party.overlay and not party.watching and not testing() and Input.is_physical_key_pressed(k)

func hunt(dt):
 nv_phase=minf(1.,nv_phase+dt/nv.DURATION)
 if practice: targets.patrol_tick(dt)
 else:
  turrets.rotary_tick(dt)
  turrets.feed_tick(dt,key(KEY_F))
 carcasses.clean_debris()
 switch_time=maxf(0,switch_time-dt)
 swing=maxf(0,swing-dt)
 utility_cd-=dt
 cd-=dt
 recoil.cool(dt)
 hurt=maxf(0,hurt-dt)
 mark-=dt
 if not party.active and not practice and seat!=1 and entry_time<=0. and (truck_air or vehicles.crest_air or (not seat and absf(cruising)+absf(slide_speed)+absf(spin_rate)>.04)):
  vehicles.drive(dt,0.,0.,false)
 if puppet!=null:
  ragdoll.follow_player(dt)
  projectiles.ballistics(dt)
  utilities.explosives(dt)
  herd.beasts(dt)
  if not party.active and puppet==null and hp<=0: menu("DOWNED    /    $%d BANKED"%earned)
  return
 impact_cd=maxf(0.,impact_cd-dt)
 impact_rate+=(-92.*impact_spring-9.*impact_rate)*dt
 impact_spring=(impact_spring+impact_rate*dt).limit_length(.155)
 if not practice:
  if closing_time>0.:
   closing_time=maxf(0.,closing_time-dt)
   cab.swing_door(closing_side,smoothstep(0.,.37,closing_time))
   if closing_time==0. and hinges.has(closing_side): sound.field_cue("panel",1.06,-12)
  var roll=impact_spring
  truck_body.rotation=Vector3(roll.x,0,roll.y)
  gate.rotation.z=move_toward(gate.rotation.z,-PI*.5 if gate_open else 0.,dt*4.5)
  var door=truck.get_node("TruckCollision/Tailgate")
  door.rotation.z=gate.rotation.z
  door.position=gate.position+Vector3.UP.rotated(Vector3.BACK,gate.rotation.z)*.213
 if gun_side or feeding or seat or climb>0:
  if feeding: turrets.feed_view()
  elif gun_side: turrets.rotary_view(dt)
  elif seat:
   if party.active: pass
   elif entry_time>0.: vehicles.drive(dt,0.,0.,not (exiting and bailing))
   elif seat==1: vehicles.drive(dt,float(key(KEY_W))-float(key(KEY_S)),float(key(KEY_D))-float(key(KEY_A)),key(KEY_SPACE))
   vehicles.seated_view()
   if seat==-1 and not chase and entry_time<=0.:
    var aiming=party.mouse_down(MOUSE_BUTTON_RIGHT) and reload_time<=0 and switch_time<=0
    ads=move_toward(ads,float(aiming and not handling.cycling_action()),dt*6.8)
    recoil.tick(dt)
    cam.fov=lerpf(76.,[55.,43.,18.][profile.kit()[3]],ads)
    handling.hands(dt,0.)
    if selected in [2,3,8] and party.mouse_down(MOUSE_BUTTON_LEFT): projectiles.fire()
  else:
   climb=maxf(0.,climb-dt)
   var t=1.-climb/.64
   origin=climb_start.lerp(climb_end,smoothstep(0.,1.,t))+Vector3.UP*.868*sin(PI*t)
   if climb<=0:
    in_bed=going_up
    sound.footstep(false,false)
   cam.position=origin+Vector3.UP*1.68
   cam.rotation=Vector3(pitch,yaw,.072*sin(PI*t))
   handling.hands(dt,0.)
  projectiles.ballistics(dt)
  utilities.explosives(dt)
  herd.beasts(dt)
  if not party.active and puppet==null and hp<=0: menu("DOWNED")
  elif not practice and level_id!=farm.LEVEL and hogs.is_empty():
   extraction_delay+=dt
   if extraction_delay>=2.5: extraction.extract()
   else: extraction.center_clear()
  return
 if party.watching:
  party.spectator_view(dt)
  if mode!="hunt": return
 elif not party.busy(1): appearance.walk_hunter(dt)
 projectiles.ballistics(dt)
 utilities.explosives(dt)
 herd.beasts(dt)
 if puppet!=null: return
 if hp<=0 and not party.active:
  menu("DOWNED    /    $%d BANKED"%earned)
 elif not practice and level_id!=farm.LEVEL and hogs.is_empty():
  extraction_delay+=dt
  if extraction_delay>=2.5: extraction.extract()
  else: extraction.center_clear()

func sample_fps(now:int):
 var duration=now-frame_start
 frame_start=now
 if now>=peak_until or duration>peak_us:
  peak_us=duration
  peak_until=now+1000000
 frame_count+=1
 if now-frame_window>=250000:
  fps_value=roundi(1000000.*frame_count/(now-frame_window))
  frame_window=now
  frame_count=0

func _process(delta):
 if mode!="pause" and not lowland.active(): repairs.restore_gear()
 if show_fps: sample_fps(Time.get_ticks_usec())
 var dt=minf(.05,delta)
 clock+=dt
 ttl-=dt
 sound.field_mix(dt)
 party.tick(dt)
 porch.tick(dt)
 if porch.walking:
  ui.queue_redraw()
  return
 if lowland.active():
  if not party.loading: lowland.tick(dt)
  ui.queue_redraw()
  return
 if party.active and (party.loading or not party.hosting):
  if not party.loading:
   party.client_frame(dt)
   if mode=="hunt" and level_id==city.LEVEL: gunmen.client_tick(dt)
   if mode=="hunt" and level_id==farm.LEVEL:
    crossings.carry_view()
    stations.box.animate(dt)
   farm.crush_crops()
   lights.update_lamp()
   appearance.night_equipment(dt)
  ui.queue_redraw()
  return
 if mode=="menu":
  if page==3:
   display.rotation=Vector3(.095,2.398+angle,0)
   screens.pose_guide()
  else:
   if page==1:
    preview_flip=move_toward(preview_flip,float(preview_down),dt*2.9)
    appearance.hunter_preview()
   display.rotation=Vector3(.045 if page==1 else .135,((-1.99 if selected==6 else -1.28) if page==0 else PI)+angle+(.055*sin(clock*.72) if page!=1 else 0.),-.093 if page==0 else 0.)
 elif mode!="pause":
  elapsed+=dt
  if mode=="hunt":
   if party.active: party.host_players(dt)
   hunt(dt)
   if mode=="hunt" and level_id==city.LEVEL:
    gunmen.tick(dt)
    city.tick(dt)
   if mode=="hunt" and level_id==farm.LEVEL:
    horde.tick(dt)
    crossings.carry_view()
   farm.crush_crops()
   if mode=="hunt" and not practice: repairs.update_chassis(dt,key(KEY_H))
   if party.active: party.sync(dt)
  elif mode=="flight": extraction.flight(dt)
  if is_instance_valid(avatar):
   avatar.visible=mode=="hunt" and puppet==null and not party.watching
   if avatar.visible:
    if not party.active or not party.medical_view(dt): appearance.animate_avatar(dt)
   else: reach.hide()
 lights.update_lamp()
 appearance.night_equipment(dt)
 ui.queue_redraw()

func _input(e):
 if mode=="hunt" and lowland.active() and lowland.looks.input(e): return
 if porch.input(e): return
 if porch.sheet!="" or porch.intro>0.: return
 if party.active and party.intercept(e): return
 if e is InputEventKey and e.keycode==KEY_F3 and e.pressed and not e.echo:
  show_fps=not show_fps
  frame_start=Time.get_ticks_usec()
  frame_window=frame_start
  frame_count=0
  fps_value=Engine.get_frames_per_second()
  peak_us=0
  return
 if mode=="hunt" and entry_time>0. and not (e is InputEventKey and e.keycode in [KEY_ESCAPE,KEY_F11]): return
 if e is InputEventKey and e.pressed and not e.echo:
  if e.keycode==KEY_F11:
   get_window().mode=Window.MODE_WINDOWED if get_window().mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
  if mode=="pause":
   if e.keycode==KEY_ESCAPE: screens.resume()
  elif mode=="hunt":
   if lowland.active() and (e.keycode!=KEY_ESCAPE or lowland.looks.open):
    lowland.press(e.keycode)
    return
   if puppet!=null and e.keycode!=KEY_ESCAPE: return
   if (feeding or charge_kind!="") and e.keycode!=KEY_ESCAPE: return
   if e.keycode==KEY_N:
    appearance.flip_visor()
    return
   if gun_side and e.keycode not in [KEY_ESCAPE,KEY_F]: return
   if e.keycode==KEY_L:
    lights.toggle_lamp()
    return
   if practice and box_map()==null and e.keycode==KEY_T:
    targets.reset_target()
    say("TARGETS RESET",1.)
    return
   if e.keycode==KEY_E and farm_run.action(): return
   if e.keycode==KEY_E and overturned and vehicles.truck_action()=="flip":
    vehicles.truck_use()
    return
   if e.keycode==KEY_E and seat==-1 and not truck_air and not overturned:
    vehicles.enter_cab(1)
    return
   if e.keycode==KEY_F and puppet==null:
    if level_id==arena.LEVEL:
     arena.press()
     return
    if level_id==city.LEVEL: return
    if level_id==farm.LEVEL and crossings.can_work(self,1): return
    if stations.use(): return
    if not repairs.wheel_use(): vehicles.truck_use()
    return
   if carried>=0 and e.keycode!=KEY_ESCAPE:
    if e.keycode==KEY_Q: repairs.drop_tire()
    return
   if seat or climb>0:
    if e.keycode==KEY_V and seat:
     chase=not chase
     ads=0.
     if seat==-1:
      for node in cam.get_children(): node.visible=not chase
     yaw=heading+(PI*.5 if seat==1 else 0.)
     pitch=-.127
    if seat==-1 and not chase and e.keycode in [KEY_1,KEY_2,KEY_R]: pass
    elif e.keycode!=KEY_ESCAPE: return
   match e.keycode:
    KEY_ESCAPE:
     mode="pause"
     screens.set_rigid_pause(true)
     Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
    KEY_1: handling.change_slot(0)
    KEY_2: handling.change_slot(1)
    KEY_3: handling.change_slot(2)
    KEY_4: handling.change_slot(3)
    KEY_G: utilities.deploy_charge("frag")
    KEY_B: utilities.deploy_charge("mine")
    KEY_M:
     if practice: return
     gps=not gps
     reload_time=0
     sound.play("metal")
    KEY_R: handling.reload_start()
    KEY_SPACE:
     vehicles.vault()
 if e is InputEventMouseMotion:
  if mode=="hunt" and puppet==null:
   if lowland.active() and lowland.trucks.mouse(e): return
   if feeding: return
   var mult=.0023*data.sens*cam.fov/76
   if chase and seat:
    vehicles.look_around(e.relative*mult)
    return
   if gun_side:
    traverse=clampf(traverse-e.relative.x*mult*gun_side,0.,PI)
    elevation=clampf(elevation-e.relative.y*mult,-.57,.72)
    return
   if lowland.active() and lowland.glance(Vector2(-e.relative.x*mult,-e.relative.y*mult)): return
   var turn=recoil.counter(Vector2(-e.relative.x*mult,-e.relative.y*mult))
   yaw+=turn.x
   pitch=clampf(pitch+turn.y,-1.44,1.44)
  elif mode=="menu" and dragging:
   if page==2:
    screens.slide(volume_drag if volume_drag is String else "sens",e.position.x)
   else:
    angle+=e.relative.x*.011
    if page==1: hunter_angle=angle
 if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
  dragging=false
  if not e.pressed: return
  if lowland.active() and mode=="hunt": lowland.fire()
  elif mode=="hunt": projectiles.fire()
  elif mode=="menu" or mode=="pause":
   for b in buttons:
    if b[0].has_point(e.position):
     screens.click(b[1],e.position)
     return
   if page!=2 and not party.panel and porch.sheet=="": dragging=true

func rect(x,y,w,h,c):
 ui.draw_rect(Rect2(x,y,w,h),c)

func line(x,y,u,v,c,w=1.):
 ui.draw_line(Vector2(x,y),Vector2(u,v),c,w,true)

func txt(x,y,s,size=17,c=WHITE,width=-1,align=HORIZONTAL_ALIGNMENT_LEFT):
 ui.draw_string(ThemeDB.fallback_font,Vector2(x,y),str(s),align,width,size,c)

func center(y,s,size=17,c=WHITE):
 txt(0,y,s,size,c,1280,HORIZONTAL_ALIGNMENT_CENTER)

func btn(x,y,w,h,s,a,on=false,hot=false,size=16):
 field_menu.button(x,y,w,h,s,a,on,hot,size)

# Thin, fast fragments can pass a triangle between physics ticks. Recover them
# at the actual mesh height, accounting for the pivot of an asymmetric piece.
func _physics_process(_dt):
 if mode not in ["hunt","testing","flight"]: return
 carcasses.decay_hogs(_dt)
 var wheel_limit=farm.LIMIT if level_id==farm.LEVEL else 90.
 for i in loose_wheels:
  if i==carried or loose_wheels[i].freeze: continue
  var wheel=loose_wheels[i]
  if wheel.linear_damp<1. and wheel.linear_velocity.y<0. and wheel.position.y<terrain.floor_at(wheel.position)+.85: wheel.linear_damp=1.36
  var p=wheel.position
  if p.y<terrain.floor_at(p)-.1 or absf(p.z)>wheel_limit or absf(p.x)>(farm.WIDTH if level_id==farm.LEVEL else wheel_limit):
   var safe_edge=wheel_limit-1.
   var safe_x=farm.WIDTH-1. if level_id==farm.LEVEL else safe_edge
   p.x=clampf(p.x,-safe_x,safe_x)
   p.z=clampf(p.z,-safe_edge,safe_edge)
   p.y=terrain.floor_at(p)+.64
   wheel.position=p
   wheel.linear_velocity=Vector3.ZERO
   wheel.angular_velocity=Vector3.ZERO
 for piece in debris:
  if piece.freeze or piece.sleeping: continue
  var pos=piece.position
  var surface_y=terrain.on_surface(pos).y-.007
  if pos.y>=surface_y-.012: continue
  var minimum=.022
  var shape3d=piece.get_child(0).shape
  if shape3d is ConvexPolygonShape3D:
   for vertex in shape3d.points:
    var world_point=piece.to_global(vertex)
    minimum=maxf(minimum,pos.y-world_point.y+terrain.on_surface(world_point).y-surface_y)
  elif shape3d is BoxShape3D:
   minimum=shape3d.size.length()*.5
  pos.y=surface_y+minimum
  piece.position=pos
  var velocity=piece.linear_velocity
  velocity.y=absf(velocity.y)*.17
  piece.linear_velocity=velocity

# Public entry points used by existing lodge, equipment and network scripts.
func extend_kits(kits):
 return profile.extend_kits(kits)

func save():
 return profile.save()

func kit():
 return profile.kit()

func cap():
 return profile.cap()

func make_gun(parent,fp):
 return models.make_gun(parent,fp)

func view_hand(parent,p,index):
 return appearance.view_hand(parent,p,index)

func hunter():
 return appearance.hunter()

func hand_paint():
 return appearance.hand_paint()

func dress_hunter(display,force_visor=false):
 return appearance.dress_hunter(display,force_visor)

func preview():
 return screens.preview()

func floor_at(p):
 return terrain.floor_at(p)

func has_goggles():
 return appearance.has_goggles()

func flip_visor():
 return appearance.flip_visor()

func obstruct(p,r):
 return terrain.obstruct(p,r)

func titan_breath(h):
 return herd.titan_breath(h)

func dizzy_pose(h,dt):
 return herd.dizzy_pose(h,dt)

func drag_pose(h,time,drive_time=-1.):
 return herd.drag_pose(h,time,drive_time)

func pose_hog_leg(leg,angle):
 return herd.pose_hog_leg(leg,angle)

func fire():
 return projectiles.fire()

func burst(p,c):
 return projectiles.burst(p,c)

func trace_flight(a,b):
 return projectiles.trace_flight(a,b)

func ballistics(dt):
 return projectiles.ballistics(dt)

func reset_twin():
 return handling.reset_twin()

func magnum_angle(count,cooldown):
 return handling.magnum_angle(count,cooldown)

func magnum_eject_at(i):
 return handling.magnum_eject_at(i)

func magnum_time():
 return handling.magnum_time()

func reload_start():
 return handling.reload_start()

func hands(dt,walk):
 return handling.hands(dt,walk)

func blocked_before(point):
 return projectiles.blocked_before(point)

func extract():
 return extraction.extract()

func cin_limb(node,a,b,width):
 return extraction.cin_limb(node,a,b,width)

func flight(dt):
 return extraction.flight(dt)

func footstep(low,run):
 return sound.footstep(low,run)

func play(id,rate=1.,db=0.,pan=0.):
 return sound.play(id,rate,db,pan)

func fixed_part(i):
 return profile.fixed_part(i)

func click(a,p):
 return screens.click(a,p)

func paint():
 return screens.paint()

func test_game():
 checks=load("res://checks/checks.gd").new(self)
 field_checks=load("res://checks/field_checks.gd").new(self)
 vehicle_checks=load("res://checks/vehicle_checks.gd").new(self)
 await checks.test_game()

func change_slot(next):
 return handling.change_slot(next)

func deploy_charge(kind):
 return utilities.deploy_charge(kind)

func explode(p,kind,shooter=0):
 return utilities.explode(p,kind,shooter)

func injure(h,q,damage,zone,direction=Vector3.ZERO,cartridge="",gun_id=-1,shooter=party.sim_id,leg_index=-1):
 return anatomy.injure(h,q,damage,zone,direction,cartridge,gun_id,shooter,leg_index)

func physics_body(pos,size,mass,loose=true):
 return ragdoll.physics_body(pos,size,mass,loose)

func fling(body,direction,force):
 return carcasses.fling(body,direction,force)

func fit_fragment(rb):
 return anatomy.fit_fragment(rb)

func drop_charge():
 return ragdoll.drop_charge()

func recover_player(pos):
 return ragdoll.recover_player(pos)

func deck_point(p):
 return vehicles.deck_point(p)

func truck_blocked(p,pad=.33):
 return vehicles.truck_blocked(p,pad)

func truck_action():
 return vehicles.truck_action()

func truck_use():
 return vehicles.truck_use()

func exit_spot(preferred):
 return vehicles.exit_spot(preferred)

func leave_classic(force):
 return vehicles.leave_classic(force)

func vault():
 return vehicles.vault()

func drive(dt,throttle,turn,brake,driver_id=1):
 return vehicles.drive(dt,throttle,turn,brake,driver_id)

func seated_view():
 return vehicles.seated_view()

func knock_wheel(i,dir):
 return repairs.knock_wheel(i,dir)

func wheel_use():
 return repairs.wheel_use()

func drop_tire():
 return repairs.drop_tire()

func set_light_cycle(night,studio):
 return lights.set_light_cycle(night,studio)

func hunter_layer(root,layer):
 return lights.hunter_layer(root,layer)

func flashlight_shadows(light,layer):
 return lights.flashlight_shadows(light,layer)

func light_beam(light,kind):
 return lights.light_beam(light,kind)

func muzzle_light(point,gun):
 return lights.muzzle_light(point,gun)

func toggle_lamp():
 return lights.toggle_lamp()

func reset_target():
 return targets.reset_target()

func apply_range_hit(actor,i,p,damage,cartridge,direction,shooter=party.sim_id):
 return targets.apply_range_hit(actor,i,p,damage,cartridge,direction,shooter)

func field_cue(tag,rate,db,pan=0.):
 return sound.field_cue(tag,rate,db,pan)

func animate_avatar(dt):
 return appearance.animate_avatar(dt)

func stress_doors(point,force):
 return repairs.stress_doors(point,force)

func can_rebuild():
 return repairs.can_rebuild()

func destroy_classic():
 return repairs.destroy_classic()

func rebuild_classic():
 return repairs.rebuild_classic()

func hood_smoke(dt):
 return repairs.hood_smoke(dt)

func patrol_tick(dt):
 return targets.patrol_tick(dt)

func align_boot(shin,boot,knee,ankle,orientation=Basis.IDENTITY):
 return appearance.align_boot(shin,boot,knee,ankle,orientation)

func use_rotary(side):
 return turrets.use_rotary(side)

func rotary_view(dt):
 return turrets.rotary_view(dt)

func rotary_fire():
 return turrets.rotary_fire()

func rotary_tick(dt):
 return turrets.rotary_tick(dt)

func feed_view():
 return turrets.feed_view()

func end_feed():
 return turrets.end_feed()

func bison_feed(chain,count,cooldown):
 return models.bison_feed(chain,count,cooldown)

func position_links(box,remaining):
 return models.position_links(box,remaining)

func cartridge_name():
 return profile.cartridge_name()

func cycling_action():
 return handling.cycling_action()

func movement_pace(low,run,aiming=false):
 return appearance.movement_pace(low,run,aiming)

func stride_rate(velocity):
 return appearance.stride_rate(velocity)

func walk_hunter(dt):
 return appearance.walk_hunter(dt)

func clean_debris():
 return carcasses.clean_debris()

func attach_wheel(slot):
 return repairs.attach_wheel(slot)

func location_sound(tag,p,rate,level,radius,near_size=6.):
 return sound.location_sound(tag,p,rate,level,radius,near_size)

func animal_call(p,rate,level):
 return sound.animal_call(p,rate,level)

func report_layer(gun,quiet,point,own,radius):
 return sound.report_layer(gun,quiet,point,own,radius)

func mine_basis(p,feet):
 return utilities.mine_basis(p,feet)

func charge_model(n,kind):
 return utilities.charge_model(n,kind)

func clear_charge():
 return utilities.clear_charge()
