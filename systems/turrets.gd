extends "res://systems/system.gd"

# Mounted gun models, use, heat, ammo feed and aiming.

# name, price, damage, capacity, interval, muzzle speed, recoil, reload, finish, ammo
const TRUCK_ROUND={"damage":46,"speed":205,"ammo":"5.56 NATO"}

func outfitting():
 # Build in chassis metres, then bake the trim into the same dentable panels.
 var trim=ctx.group(ctx.truck)
 var steel="393c45"
 var edge="565964"
 ctx.guard_plate=ctx.shape(trim,Vector3(-3.08,.675,0),Vector3(.36,.58,1.82),steel)
 ctx.shape(trim,Vector3(-3.12,.405,0),Vector3(.25,.14,1.86),edge).rotation.z=-.37
 for side in [-1,1]:
  var d=float(side)
  ctx.shape(trim,Vector3(-2.983,.68,d*1.113),Vector3(.37,.56,.59),steel).rotation.y=-d*.38
  ctx.shape(trim,Vector3(-3.24,.68,.63*d),Vector3(.095,.59,.16),edge)
  ctx.shape(trim,Vector3(-3.304,.718,.63*d),Vector3(.095,.112,.229),"202127")
  for k in 8:
   var a=k*PI/4.
   var b=a+PI/4.
   ctx.rod(trim,Vector3(-3.37,.623+.119*cos(a),.63*d+.091*sin(a)),Vector3(-3.37,.623+.119*cos(b),.63*d+.091*sin(b)),.045,"ffaf22")
  for z in [.19,1.]:
   ctx.rod(trim,Vector3(-3.24,.83,z*d),Vector3(-3.284,.83,z*d),.045,"939398")
  # Outrider's corner cages stop short of the swinging tailgate.
  var post=Vector3(3.53,.66,1.094*d)
  for y in [.69,1.415]:
   ctx.rod(trim,Vector3(2.79,y,1.356*d),Vector3(3.44,y,1.356*d),.074,steel)
   ctx.rod(trim,Vector3(3.44,y,1.356*d),Vector3(post.x,y,post.z),.074,steel)
  ctx.rod(trim,post,post+Vector3.UP*.77,.074,steel)
  ctx.rod(trim,Vector3(3.44,.66,1.356*d),Vector3(3.44,1.45,1.356*d),.074,steel)
  build_rotary(side)
 ctx.shape(trim,Vector3(3.542,.612,0),Vector3(.15,.275,1.84),edge)
 for i in range(-3,4):
  ctx.shape(trim,Vector3(3.622,.614,i*.207),Vector3(.017,.16,.059),"202228").rotation.x=.32
 for part in trim.get_children(): part.reparent(ctx.truck_body,true)
 trim.queue_free()
 ctx.rod(ctx.gate,Vector3(.13,.31,-.795),Vector3(.13,.31,.795),.066,steel)

func build_rotary(side):
 var stand=ctx.group(ctx.truck,Vector3(1.66,1.525,1.22*side))
 stand.name="RailGun"+str(side)
 var dark="23252c"
 var steel="434650"
 ctx.shape(stand,Vector3.ZERO,Vector3(.58,.13,.33),dark)
 ctx.shape(stand,Vector3(0,.096,0),Vector3(.35,.106,.35),steel,2)
 ctx.rod(stand,Vector3.UP*.14,Vector3(0,.553,.208*side),.137,dark)
 var pivot=ctx.group(stand,Vector3(0,.57,.208*side))
 ctx.rod(pivot,Vector3(-.275,0,0),Vector3(.335,0,0),.38,steel)
 ctx.rod(pivot,Vector3(.31,0,0),Vector3(.406,0,0),.327,dark)
 ctx.rod(pivot,Vector3(.023,0,0),Vector3(.112,0,0),.392,"e9a12b")
 ctx.shape(pivot,Vector3(0,.203,0),Vector3(.32,.057,.108),dark)
 for s in [-1,1]:
  ctx.rod(pivot,Vector3(.39,0,0),Vector3(.49,0,.235*s),.044,steel)
  ctx.rod(pivot,Vector3(.49,-.126,.235*s),Vector3(.49,.073,.235*s),.053,dark)
  for y in [-.13,.068]: ctx.rod(pivot,Vector3(.49,y,.235*s),Vector3(.49,y+.018,.235*s),.074,steel)
 ctx.shape(pivot,Vector3(0,0,-.188*side),Vector3(.39,.095,.058),dark)
 ctx.shape(pivot,Vector3(0,0,-.22*side),Vector3(.354,.055,.011),"111619")
 var rotor=ctx.group(pivot)
 var alloy=StandardMaterial3D.new()
 alloy.emission_enabled=true
 alloy.emission=Color("ff2304")
 alloy.emission_energy_multiplier=0.
 var clouds=[]
 for i in 16:
  var n=ctx.shape(stand,Vector3.ZERO,Vector3.ONE,"888888",1)
  n.top_level=true
  n.hide()
  n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  n.material_override=n.mesh.material.duplicate()
  n.material_override.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
  clouds.append({"n":n})
 for i in 6:
  var p=Vector3(0,.089*cos(i*TAU/6),.089*sin(i*TAU/6))
  ctx.rod(rotor,p+Vector3.LEFT*.25,p+Vector3.LEFT*1.31,.069,steel).material_override=alloy
  ctx.rod(rotor,p+Vector3.LEFT*1.31,p+Vector3.LEFT*1.317,.045,"101116")
 for x in [.31,.855,1.223]:
  ctx.rod(rotor,Vector3.LEFT*x,Vector3.LEFT*(x+.074),.289,dark)
 var flare=ctx.shape(rotor,Vector3(-1.465,.089,0),Vector3(.345,.089,.089),"ffcf66",1)
 flare.hide()
 ctx.mounts[side]={"steel":alloy,"clouds":clouds,"smoke_wait":0.,"next":0,"stand":stand,"pivot":pivot,"rotor":rotor,"flare":flare,"spin":0.,"pulse":0.,"belt":ctx.BELT,"heat":0.,"locked":false,"delay":0.,"feed":0.}
 var socket=Vector3(-.365,.115,.195*side)
 ctx.shape(pivot,socket+Vector3(.065,-.025,-.038*side),Vector3(.14,.094,.105),steel)
 ctx.rod(pivot,socket+Vector3.RIGHT*.09,socket,.121,dark)
 ctx.rod(pivot,socket,socket+Vector3.LEFT*.024,.134,steel)
 var lens=ctx.rod(pivot,socket+Vector3.LEFT*.025,socket+Vector3.LEFT*.03,.108,"ffcf66")
 lens.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 var flood=SpotLight3D.new()
 pivot.add_child(flood)
 flood.position=socket+Vector3.LEFT*.045
 flood.rotation.y=PI*.5
 flood.light_color=Color("fff4df")
 flood.spot_range=78.
 flood.spot_angle=26.
 flood.spot_attenuation=1.27
 flood.spot_angle_attenuation=2.1
 flood.light_energy=53.
 flood.light_volumetric_fog_energy=.42
 flood.shadow_enabled=true
 flood.shadow_bias=.22
 flood.shadow_normal_bias=1.8
 flood.hide()
 lens.hide()
 ctx.mounts[side].lens=lens
 ctx.mounts[side].flood=flood
 ctx.mounts[side].advance=0.
 ctx.mounts[side].box=ctx.models.ammo_can(pivot)
 ctx.mounts[side].box.position=Vector3(0,-.285,-.346*side)
 ctx.mounts[side].box.rotation.y=PI if side<0 else 0.
 build_cache(side)

func use_rotary(side):
 if ctx.gun_side: ctx.mounts[ctx.gun_side].pivot.basis=Basis.IDENTITY
 ctx.rail_arms.visible=side!=0
 ctx.mounting=0.
 ctx.approach=ctx.cam.global_transform
 ctx.gun_side=side
 ctx.speed=Vector3.ZERO
 ctx.ads=0.
 ctx.recoil.clear()
 ctx.gps=false
 ctx.lift=0.
 ctx.reload_time=0.
 for child in ctx.cam.get_children(): child.visible=side==0
 if side:
  ctx.ttl=0.
  ctx.traverse=.16
  ctx.elevation=-.077
  rotary_view(0.)
 else:
  ctx.yaw=ctx.cam.rotation.y
  ctx.pitch=ctx.cam.rotation.x
  ctx.cam.position=ctx.origin+Vector3.UP*ctx.height
  ctx.cam.fov=76.
  ctx.handling.hands(0.,0.)
 ctx.sound.play("metal",.83)

func rotary_view(dt):
 var m=ctx.mounts[ctx.gun_side]
 ctx.origin=ctx.truck.to_global(Vector3(2.14,ctx.DECK,.82*ctx.gun_side))
 m.pivot.basis=Basis(Vector3.UP,ctx.traverse*ctx.gun_side)*Basis(Vector3.BACK,-ctx.elevation)
 var axis=m.pivot.global_basis
 ctx.mounting=minf(1.,ctx.mounting+dt/.6)
 var distance=1.28+.015*(76.-ctx.cam.fov)
 var eye=m.pivot.global_position+axis*Vector3(distance,.38,-.425*ctx.gun_side)
 var facing=Basis.looking_at(m.pivot.global_position-axis.x*(16.-distance)-eye,axis.y)
 ctx.cam.global_transform=ctx.approach.interpolate_with(Transform3D(facing,eye),smoothstep(0.,.81,ctx.mounting))
 for hand in ctx.palms:
  var grip=m.pivot.to_global(Vector3(.49,-.021,-.235*hand.d))
  if hand.d<0 and ctx.nv_phase<1.:
   var target=Vector3(-.028,.108,-.18)+Basis(Vector3.RIGHT,(1.-ctx.nv.amount(ctx.nv_down,ctx.nv_phase))*1.98)*Vector3(-.139,-.102,-.07)
   grip=grip.lerp(ctx.cam.to_global(target),ctx.nv.reach(ctx.nv_phase))
  pose_grip(hand,grip,axis,smoothstep(.18 if hand.d==ctx.gun_side else .33,1.,ctx.mounting))
 ctx.cam.fov=lerpf(ctx.cam.fov,48. if ctx.party.mouse_down(MOUSE_BUTTON_RIGHT) else 76.,minf(1.,dt*13.))
 if dt>0 and (not ctx.party.active or ctx.party.hosting) and ctx.party.mouse_down(MOUSE_BUTTON_LEFT): rotary_fire()

func rotary_fire():
 if ctx.mounting<1. or ctx.rotary_wait>0. or ctx.wrecked: return
 var m=ctx.mounts[ctx.gun_side]
 if m.belt<=0 or m.locked: return
 m.belt-=1
 m.advance+=1.
 m.heat=minf(1.,m.heat+(.009 if ctx.farm_run.owns(4) else .018))
 m.delay=.24
 if m.heat>=1.:
  m.locked=true
  ctx.sound.play("metal",.49)
 var rifle=TRUCK_ROUND
 var muzzle=m.rotor.to_global(Vector3(-1.32,.089,0))
 var aim=rail_target(ctx.cam.global_position,-ctx.cam.global_basis.z)
 if (aim-muzzle).dot(-ctx.cam.global_basis.z)<.2: aim=ctx.cam.global_position-ctx.cam.global_basis.z*3.
 var dir=rail_direction(muzzle,aim,rifle.speed)
 # Each 150-round belt has a tracer in every third position.
 var green=(ctx.BELT-m.belt)%3==0
 var tracer=ctx.shape(ctx.world,muzzle,Vector3(.058,.058,.085),"6dff65")
 tracer.visible=green
 tracer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 tracer.look_at(muzzle+dir)
 ctx.rounds.append({"shooter":ctx.party.sim_id,"n":tracer,"v":dir*rifle.speed,"age":0.,"damage":rifle.damage,"cartridge":rifle.ammo,"mounted":true,"green":green})
 ctx.rotary_wait=maxf(0.,ctx.rotary_wait+.055)
 m.spin=29.
 m.pulse=.031
 if ctx.party.sim_id==1: ctx.recoil.shot(ctx.recoil.MOUNTED)
 m.flare.show()
 ctx.party.report_shot(-1,false,muzzle)
 ctx.herd.noise(44)

func rotary_tick(dt):
 ctx.rotary_wait=maxf(-.018,ctx.rotary_wait-dt)
 for m in ctx.mounts.values():
  if m.advance>0.:
   m.advance=maxf(0.,m.advance-dt/.05)
   ctx.models.position_links(m.box,m.belt+m.advance)
  m.delay=maxf(0.,m.delay-dt)
  if m.delay<=0.: m.heat=maxf(0.,m.heat-dt*.18)
  if m.locked and m.heat<=.24: m.locked=false
  barrel_heat(m,dt)
  m.spin=move_toward(m.spin,0.,dt*29.)
  m.rotor.rotation.x+=dt*m.spin
  m.pulse-=dt
  m.flare.visible=m.pulse>0.

func rotary_hud():
 if ctx.mounting<1.: return
 var m=ctx.mounts[ctx.gun_side]
 ctx.rect(411,18,458,56,ctx.INK)
 var status="OVERHEATED" if m.locked else "HEAT"
 if m.belt==0: status="EMPTY   /   E THEN USE FRONT CACHE"
 ctx.txt(423,45,"%03d / %d"%[m.belt,ctx.BELT],16,ctx.WHITE)
 ctx.txt(536,45,status,15,ctx.RED if m.locked or not m.belt else ctx.GOLD)
 ctx.rect(423,55,434,7,ctx.DIM)
 ctx.rect(423,55,434*m.heat,7,ctx.RED if m.locked or m.heat>.8 else ctx.GOLD)
 ctx.rect(315,674,650,36,ctx.INK)
 ctx.center(698,("LEFT" if ctx.gun_side==1 else "RIGHT")+"  /  5.56 NATO     LMB  FIRE     RMB  ZOOM     E  RELEASE",16,ctx.GOLD)
 for i in 4:
  var v=Vector2.from_angle(i*PI*.5)
  ctx.ui.draw_line(Vector2(640,360)+v*5,Vector2(640,360)+v*13,ctx.WHITE,2)
 ctx.ui.draw_circle(Vector2(640,360),2.,ctx.GOLD)
 ctx.txt(30,50,"%d HP"%int(ctx.hp),20,ctx.WHITE)

func build_cache(side):
 var cache=ctx.group(ctx.truck,Vector3(.61,ctx.DECK,side*.934))
 var lid=ctx.group(cache,Vector3(0,.37,side*.163))
 ctx.mounts[side].cache=cache
 ctx.mounts[side].lid=lid
 ctx.shape(cache,Vector3(0,.055,0),Vector3(.718,.11,.339),"495538")
 for d in [-1,1]:
  ctx.shape(cache,Vector3(0,.182,.16*d),Vector3(.718,.364,.026),"495538")
  ctx.shape(cache,Vector3(.343*d,.182,0),Vector3(.032,.364,.339),"495538")
 ctx.shape(lid,Vector3(0,.014,-side*.163),Vector3(.751,.057,.36),"65754a")
 for x in [-.269,.269]:
  ctx.shape(cache,Vector3(x,.18,0),Vector3(.044,.355,.357),"292f2c")
  ctx.shape(lid,Vector3(x,.016,-side*.163),Vector3(.05,.067,.369),"333835")
  ctx.shape(cache,Vector3(x,.309,-side*.189),Vector3(.071,.082,.027),"eca332")
 for j in 3:
  ctx.shape(lid,Vector3((j-1)*.078,.045,-side*.163),Vector3(.04,.006,.157),"ffbe42").rotation.y=-.31
 ctx.mounts[side].spare=ctx.models.ammo_can(cache,false)
 ctx.mounts[side].spare.position=Vector3(0,.155,0)
 ctx.mounts[side].spare.rotation.y=PI if side<0 else 0.

func feed_tick(dt,held):
 var active=0
 var moving=ctx.key(KEY_W) or ctx.key(KEY_S) or ctx.key(KEY_A) or ctx.key(KEY_D) or ctx.key(KEY_SPACE)
 if held and not moving and ctx.in_bed and ctx.puppet==null and not ctx.gps and ctx.vehicles.truck_action()=="cache":
  active=1 if ctx.vehicles.deck_point(ctx.origin).z>0 else -1
  if ctx.party.occupied("gun",active): active=0
 if ctx.feeding and active!=ctx.feeding: end_feed()
 for side in ctx.mounts:
  var m=ctx.mounts[side]
  if ctx.party.occupied("gun",side):
   update_box(m,side,dt)
   continue
  if side==active and m.belt<ctx.BELT:
   if m.feed==0.:
    ctx.sound.play("metal",.74)
    ctx.feeding=side
    ctx.approach=ctx.cam.global_transform
    ctx.speed=Vector3.ZERO
    ctx.rail_arms.show()
    for child in ctx.cam.get_children(): child.hide()
   if m.feed<1.94 and m.feed+dt>=1.94: ctx.sound.play("metal",1.4)
   m.feed+=dt
   if m.feed>=ctx.FEED_SECONDS:
    m.belt=ctx.BELT
    m.advance=0.
    ctx.models.position_links(m.box,ctx.BELT)
    end_feed()
    ctx.sound.play("metal",1.17)
    ctx.say("5.56 BELT LOADED",1.)
  else: m.feed=0.
  update_box(m,side,dt)

func update_box(m,side,dt):
 m.spare.visible=m.feed/ctx.FEED_SECONDS<.24 or m.feed/ctx.FEED_SECONDS>.82
 m.box.visible=m.feed==0. or m.feed/ctx.FEED_SECONDS>.84
 m.lid.rotation.x=move_toward(m.lid.rotation.x,side*1.27 if m.feed>.32 and m.feed<1.98 else 0.,dt*7.)

func make_gunner():
 ctx.rail_arms=ctx.group(ctx.truck)
 ctx.rail_arms.hide()
 ctx.palms.clear()
 var skin=ctx.skins[ctx.data.look[2]]
 for d in [-1,1]:
  var palm=ctx.group(ctx.rail_arms)
  var model=ctx.appearance.view_hand(palm,Vector3(.011,0,0),0 if d<0 else 1)
  # Rotate the existing wrist toward the shooter with the thumb on top.
  model.basis=Basis(Vector3.FORWARD,Vector3.RIGHT,Vector3.DOWN)*Basis.from_scale(Vector3(.83,.79,.81))
  var arm=ctx.shape(ctx.rail_arms,Vector3.ZERO,Vector3.ONE,ctx.colors[ctx.data.look[0]],2)
  var sleeve=ctx.shape(ctx.rail_arms,Vector3.ZERO,Vector3.ONE,ctx.colors[ctx.data.look[0]],2)
  ctx.palms.append({"p":palm,"arm":arm,"sleeve":sleeve,"d":d})
 ctx.fresh_belt=ctx.models.ammo_can(ctx.rail_arms)
 ctx.fresh_belt.hide()

func pose_grip(hand,target,orientation,reach):
 var d=hand.d
 var elbow=ctx.cam.to_global(Vector3(.326*d,-.357,-.075))
 var start=ctx.cam.to_global(Vector3(.289*d,-.48,-.32))
 var contact=start.lerp(target,reach)+ctx.cam.global_basis*Vector3(.03*d,.083,-.012)*sin(PI*reach)
 hand.p.global_transform=Transform3D(orientation,contact)
 var wrist=hand.p.to_global(Vector3(.063,0,0))
 var split=elbow.lerp(wrist,.54)
 grip_segment(hand.arm,split,wrist,.091)
 grip_segment(hand.sleeve,elbow,split,.136)

func grip_segment(node,a,b,width):
 # Anchor the cylinder seam to the view instead of twisting around truck up.
 var axis=(b-a).normalized()
 var normal=ctx.cam.global_basis.x.cross(axis)
 if normal.length_squared()<.0001: normal=ctx.cam.global_basis.y.cross(axis)
 normal=normal.normalized()
 var frame=Basis(axis.cross(normal),axis,normal)
 node.global_transform=Transform3D(frame*Basis.from_scale(Vector3(width,a.distance_to(b),width)),(a+b)*.5)

func feed_view():
 var m=ctx.mounts[ctx.feeding]
 var t=m.feed/ctx.FEED_SECONDS
 var lift_belt=smoothstep(.26,.47,t)
 var across=smoothstep(.39,.73,t)
 var insert=smoothstep(.7,.84,t)
 var pickup_point=m.cache.to_local(m.spare.global_position)+m.cache.position
 var socket=ctx.truck.to_local(m.box.global_position)
 var belt=pickup_point.lerp(socket,across)+Vector3(0,.4*lift_belt*(1.-across)+.105*(across-insert),-ctx.feeding*(.105*lift_belt+.205*across-.31*insert))
 var eye=Vector3(.91+.51*across,2.18+.27*across,.13*ctx.feeding)
 var to_eye=ctx.truck.to_global(eye)
 var facing=Basis.looking_at(ctx.truck.to_global(belt+Vector3.UP*.123)-to_eye,ctx.truck.global_basis.y)
 var blend=smoothstep(0.,.2,t)*(1.-smoothstep(.85,1.,t))
 ctx.cam.global_transform=ctx.approach.interpolate_with(Transform3D(facing,to_eye),blend)
 ctx.fresh_belt.visible=t>=.24 and t<=.84
 ctx.fresh_belt.position=belt
 ctx.fresh_belt.rotation=Vector3(ctx.feeding*.12*sin(PI*across),PI if ctx.feeding<0 else 0.,0.)
 for hand in ctx.palms:
  var d=hand.d
  var latch=d==ctx.feeding
  var dest=ctx.fresh_belt.to_global(Vector3(-d*.22,.028,0))
  if latch:
   dest=m.lid.to_global(Vector3(.185,.04,-.305*ctx.feeding)).lerp(dest,smoothstep(.15,.26,t))
  var reach=smoothstep(.02 if latch else .12,.15 if latch else .26,t)*(1.-smoothstep(.83,.96,t))
  pose_grip(hand,dest,ctx.truck.global_basis*Basis(Vector3.UP,ctx.feeding*PI*.5),reach)

func end_feed():
 if not ctx.feeding: return
 ctx.mounts[ctx.feeding].feed=0.
 ctx.mounts[ctx.feeding].box.show()
 ctx.mounts[ctx.feeding].spare.show()
 ctx.feeding=0
 ctx.rail_arms.hide()
 ctx.fresh_belt.hide()
 ctx.cam.global_transform=ctx.approach
 for child in ctx.cam.get_children(): child.show()
 ctx.handling.hands(0.,0.)

func barrel_heat(m,dt):
 var hot=smoothstep(.42,1.,m.heat)
 m.steel.albedo_color=Color("434650").lerp(Color("f43a12"),hot)
 m.steel.emission_energy_multiplier=hot*1.65
 m.smoke_wait-=dt
 if not ctx.wrecked and m.heat>.65 and m.smoke_wait<=0.:
  m.smoke_wait=lerpf(.19,.069,hot)
  var cloud=m.clouds[m.next]
  m.next=(m.next+1)%m.clouds.size()
  cloud.n.global_position=m.pivot.to_global(Vector3(randf_range(-1.29,-.58),.115,randf_range(-.07,.07)))
  cloud.age=0.
  cloud.v=Vector3(randf_range(-.16,.16),randf_range(.38,.67),randf_range(-.18,.18))
  cloud.n.show()
 for cloud in m.clouds:
  if not cloud.n.visible: continue
  cloud.age+=dt
  var t=cloud.age/1.03
  if t>=1. or ctx.wrecked:
   cloud.n.hide()
   continue
  cloud.n.global_position+=dt*cloud.v
  cloud.n.scale=Vector3.ONE*(.062+.242*t)
  cloud.n.material_override.albedo_color=Color(.67,.65,.63,.48*(1.-t)*smoothstep(0.,.12,t))

# Find the surface under the reticle. The projectile still travels from the
# rotating barrel and must clear any cover between that barrel and the target.
func rail_target(start,ray):
 var limit=210.
 for h in ctx.hogs+ctx.bodies:
  var center=h.n.to_global(ctx.CENTER)
  var along=(center-start).dot(ray)
  if along<0. or along>limit+2. or (start+ray*along).distance_squared_to(center)>4.: continue
  var t=maxf(.1,along-2.)
  while t<minf(limit,along+2.):
   if ctx.anatomy.hit_zone(h,h.n.to_local(start+ray*t))!="":
    limit=t
    break
   t+=.035
 var t=.1
 while t<limit:
  var p=start+ray*t
  if p.y<ctx.terrain.floor_at(p) or ctx.terrain.obstruct(p,.317): return p
  t+=.105
 return start+ray*limit

func rail_direction(muzzle,aim,velocity):
 var delta=aim-muzzle
 var flight_time=delta.length()/velocity
 for i in 4:
  flight_time=(delta+Vector3.UP*4.905*flight_time*flight_time).length()/velocity
 return (delta+Vector3.UP*4.905*flight_time*flight_time).normalized()
