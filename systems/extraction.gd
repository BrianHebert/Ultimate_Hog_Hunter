extends "res://systems/system.gd"

# Pickup selection, helicopter, rope and extraction poses.

var heli

var start_view

var escape_step=-1

var escape_rest=[]

var line_drop

var escape_frame

var rendezvous

var runner_start

func center_clear():
 ctx.say("CLEAR   /   EXTRACTION IN %d"%ceili(2.5-ctx.extraction_delay),.18)

func extract():
 if ctx.party.watching:
  ctx.origin=ctx.party.guests.values()[0].origin
 ctx.party.relay("extract")
 if ctx.feeding: ctx.turrets.end_feed()
 if ctx.gun_side: ctx.turrets.use_rotary(0)
 ctx.repairs.drop_tire()
 if ctx.seat: ctx.vehicles.leave_classic(true)
 if is_instance_valid(ctx.engine): ctx.engine.stop()
 ctx.mode="flight"
 ctx.elapsed=0
 for n in ctx.cam.get_children(): n.hide()
 start_view=ctx.cam.global_transform
 if ctx.level_id==ctx.farm.LEVEL and (ctx.hp<=0 or ctx.origin.distance_to(ctx.horde.destination)>ctx.horde.RADIUS+4.):
  ctx.origin=ctx.horde.destination
  start_view.origin=ctx.origin+Vector3.UP*1.68
 if ctx.city.active() and (ctx.hp<=0 or ctx.origin.distance_to(ctx.city.GOAL)>ctx.city.GOAL_RADIUS):
  ctx.origin=ctx.city.GOAL
  start_view.origin=ctx.origin+Vector3.UP*1.68
 choose_pickup()
 ctx.display=ctx.group(ctx.world)
 ctx.appearance.hunter()
 ctx.limbs.show(ctx.display,ctx.lost)
 ctx.nv.attach_to_head(ctx,ctx.display)
 ctx.display.basis=escape_frame
 escape_step=-1
 escape_rest.clear()
 for node in ctx.display.get_children(): escape_rest.append(node.transform)
 line_drop=ctx.group(ctx.world)
 for j in 18:
  ctx.shape(line_drop,Vector3.ZERO,Vector3.ONE,"b79354" if j%4 else "523f29",2)
 ctx.shape(line_drop,Vector3.ZERO,Vector3(.114,.207,.114),"ef9317",2)
 heli=ctx.group(ctx.world,ctx.pickup)
 heli.basis=escape_frame
 ctx.rod(heli,Vector3(.35,.63,.9),Vector3(.35,.63,1.8),.105,"323837")
 ctx.shape(heli,Vector3(.35,.63,1.8),Vector3(.32,.22,.26),"ce7d22")
 ctx.shape(heli,Vector3.ZERO,Vector3(5,2.23,2.37),"485551",1)
 ctx.shape(heli,Vector3(-1.69,.155,0),Vector3(1.98,1.64,2.03),"1a343d",1)
 ctx.shape(heli,Vector3(.35,0,.928),Vector3(1.61,1.578,.485),"10191c")
 ctx.shape(heli,Vector3(.35,-.81,1.07),Vector3(1.73,.12,.66),"efa33a")
 ctx.rod(heli,Vector3(1,0,0),Vector3(6,.64,0),.43,"414d45")
 ctx.shape(heli,Vector3(5.8,.9,0),Vector3(.54,1.95,.14),"eca633")
 for i in [-1,1]:
  ctx.rod(heli,Vector3(0,-.5,0),Vector3(0,-1.46,i*1.),.15,"34393c")
  ctx.rod(heli,Vector3(-2,-1.46,i*1.),Vector3(2,-1.46,i*1.),.13,"34393c")
 ctx.rotor=ctx.group(heli,Vector3.UP*1.4)
 ctx.rod(heli,Vector3.ZERO,ctx.rotor.position,.22,"192126")
 for i in 2: ctx.shape(ctx.rotor,Vector3.ZERO,Vector3(10,.072,.22),"242526").rotation.y=PI*.5*i

func choose_pickup():
 runner_start=ctx.origin
 if ctx.in_bed:
  runner_start=ctx.truck.to_global(Vector3(4.65,0,0))
 runner_start.y=ctx.terrain.floor_at(runner_start)
 var best=-INF
 for k in 24:
  var forward=Vector3.FORWARD.rotated(Vector3.UP,k*TAU/24.)
  var goal=runner_start+forward*4.96
  goal.y=ctx.terrain.floor_at(goal)
  var score=0.
  var side=forward.cross(Vector3.UP)
  for j in range(1,13):
   var q=runner_start.lerp(goal,j/12.)
   if ctx.terrain.obstruct(q,.87) or ctx.vehicles.truck_blocked(q): score-=24.
   for n in range(1,6):
    if ctx.terrain.obstruct(q-side*n,.54) or ctx.vehicles.truck_blocked(q-side*n): score-=2.
  for tree in ctx.trees:
   var d=Vector2(tree.x-goal.x,tree.z-goal.z).length()
   if d<7.: score-=(7.-d)*.42
  score-=absf(goal.y-runner_start.y)
  if score>best:
   best=score
   rendezvous=goal
   escape_frame=Basis.looking_at(forward)
 ctx.pickup=rendezvous+Vector3.UP*5.68-escape_frame*Vector3(.35,.63,1.8)

func cin_limb(node,a,b,width):
 node.position=(a+b)*.5
 if a.distance_squared_to(b)>.00000001:
  var axis=(b-a).normalized()
  # Downward legs need a stable reference to avoid a half-turn at vertical.
  node.quaternion=Quaternion(Vector3.DOWN,axis)*Quaternion(Vector3.RIGHT,PI) if node.has_meta("leg_axis") else Quaternion(Vector3.UP,axis)
 node.scale=Vector3(width,maxf(.001,a.distance_to(b)+.015),width)

# Each contact is a world-space anchor. Ease through the first and last
# half steps, then travel at one full step per beat between them.
func stride_distance(beat):
 if beat<1.: return .5*beat*beat
 if beat>7.: return 7.-.5*(8.-beat)*(8.-beat)
 return beat-.5

func escape_pose(beat,walk,grip,climb_t,board):
 var step=mini(7,int(beat))
 var u=beat-step
 var stride=(Vector2(runner_start.x,runner_start.z).distance_to(Vector2(rendezvous.x,rendezvous.z))-.474)/7.
 var phase=PI*beat
 var sway=sin(phase)*walk
 var twist=cos(phase)*walk
 var pull=climb_t*8.
 var hanging=grip*(1.-board)
 var chest=Transform3D(Basis.from_euler(Vector3(-.125*walk-.18*board,.145*twist+.09*sin(pull*PI)*hanging,.035*sway)),Vector3(.03*sway,0,0))
 for id in [0,1,11,12,18,19]:
  ctx.display.get_child(id).transform=chest*escape_rest[id]
 var neck=chest*Vector3(0,.47,0)
 var head=Basis.from_euler(Vector3(.085*walk+.38*hanging+.018*walk*sin(phase*2.),.052*twist,-.028*sway))
 for id in [2,3,4,5]:
  ctx.display.get_child(id).transform=Transform3D(head,neck-head*Vector3(0,.47,0))*escape_rest[id]
 for j in 2:
  var d=j*2-1
  var active=step%2==j
  var swing_t=smoothstep(.055,.985,u)
  var along=lerpf(maxf(0.,step-1.),minf(7.,step+1.),swing_t) if active else float(step)
  var foot=runner_start+escape_frame*Vector3(.115*d,0,-along*stride)
  var lift=sin(PI*clampf((u-.055)/.93,0.,1.)) if active else 0.
  var roll=lift*lerpf(-.74,.38,u)
  foot.y=ctx.terrain.on_surface(foot).y+.091+lift*(.115-.034*u)
  var hip=Vector3(.119*d,-.086,.048*d*twist)
  var ankle=ctx.display.to_local(foot)
  # Clamp the rope between the boots, alternating tuck and push.
  var high=cos(pull*PI)*d
  var rope_foot=Vector3(.094*d,-.56+.146*high,-.422+.051*high)
  var entry=smoothstep(.0,.71,board) if j==0 else smoothstep(.25,1.,board)
  rope_foot=rope_foot.lerp(Vector3(.128*d,-.63,-.16),entry)
  rope_foot.y+=.23*sin(entry*PI)
  ankle=ankle.lerp(rope_foot,grip)
  var delta=ankle-hip
  var bend=delta.cross(Vector3.LEFT).normalized()
  var knee=hip.lerp(ankle,.5)+bend*sqrt(maxf(.0004,.407*.407-.25*delta.length_squared()))
  var base=6+j*7
  cin_limb(ctx.display.get_child(base),hip,knee,.216)
  ctx.appearance.align_boot(ctx.display.get_child(20+j),ctx.display.get_child(base+1),knee,ankle,Basis(Vector3.RIGHT,lerpf(roll,-.24*high,grip)))
  var shoulder=chest*Vector3(.276*d,.356,0)
  var swing=d*cos(phase-.18)*walk
  var palm=shoulder+Vector3(.056*d,-.635+.091*walk+.105*swing*swing,-.115+.342*swing)
  # Keep each glove fixed on the line until the opposite hand takes the load.
  var beat_hand=pull+j
  var advance=2.*floorf(beat_hand*.5)+2.*smoothstep(1.,2.,fmod(beat_hand,2.))
  var hand_y=minf(.752+(advance-beat_hand+.5)*.384, .755+(1.-climb_t)*3.95)
  var rope_hand=Vector3(.034*d,hand_y,-.474)
  rope_hand=rope_hand.lerp(Vector3(.32*d,.38,-.29),smoothstep(.04+j*.27,.67+j*.27,board))
  var hold=smoothstep(3.03+.18*j,3.58+.15*j,ctx.elapsed)
  palm=palm.lerp(rope_hand,hold)
  var axis=(palm-shoulder).normalized()
  var pole=Vector3(.33*d,-.3,1.).lerp(Vector3(.85*d,-1.,.42),hold)
  var elbow=shoulder.lerp(palm,.5)+pole.slide(axis).normalized()*sqrt(maxf(.001,.346*.346-.25*palm.distance_squared_to(shoulder)))
  cin_limb(ctx.display.get_child(base+2),shoulder,elbow,.162)
  cin_limb(ctx.display.get_child(base+3),elbow,palm,.129)
  ctx.display.get_child(base+4).position=palm
 var contact=int(beat)
 if contact!=escape_step:
  if contact>0: ctx.sound.footstep(false,false)
  escape_step=contact

func flight(dt):
 ctx.rotor.rotation.y+=dt*32
 var blades=heli.get_node_or_null("BladeLoop")
 if not blades:
  blades=AudioStreamPlayer3D.new()
  blades.name="BladeLoop"
  blades.stream=ctx.sounds.rotors
  blades.bus="Landscape"
  blades.unit_size=8.
  blades.max_db=-8.
  heli.add_child(blades)
  blades.play()
 blades.pitch_scale=.92+.11*smoothstep(5.7,7.3,ctx.elapsed)
 blades.volume_db=-10.+linear_to_db(maxf(.001,smoothstep(0.,.6,ctx.elapsed)*(1.-smoothstep(6.6,7.45,ctx.elapsed))))
 var descend=smoothstep(0.,1.08,ctx.elapsed)
 var drop=smoothstep(.19,2.24,ctx.elapsed)
 var beat=clampf((ctx.elapsed-.24)/.409,0.,8.)
 var run=stride_distance(beat)/7.
 var climb_t=smoothstep(3.72,5.99,ctx.elapsed)
 var board=smoothstep(5.91,6.49,ctx.elapsed)
 var depart=smoothstep(6.35,7.69,ctx.elapsed)
 heli.position=ctx.pickup+Vector3.UP*(5.6*(1.-descend)+.049*sin(ctx.elapsed*3.3)+depart*5.4)+escape_frame*Vector3(-depart*6.8,0,0)
 var top=heli.to_global(Vector3(.35,.63,1.8))
 line_drop.visible=drop>.003
 var bottom=top+Vector3.DOWN*5.54*drop*(1.-smoothstep(6.04,6.92,ctx.elapsed))
 var last=top
 for j in (18 if line_drop.visible else 0):
  var u=(j+1)/18.
  var p=top.lerp(bottom,u)+escape_frame.x*sin(ctx.elapsed*4.+u*2.)*u*.19*drop*(1.-run)*(1.-board)
  cin_limb(line_drop.get_child(j),last,p,.053)
  last=p
 line_drop.get_child(18).position=last
 var runner=runner_start.lerp(rendezvous+escape_frame.z*.474,run)
 var moving=smoothstep(0.,1.,beat)*(1.-smoothstep(7.,8.,beat))
 var grip=smoothstep(3.56,3.98,ctx.elapsed)
 var bob=(.5-.5*cos(beat*TAU-.64))*moving
 runner.y=ctx.terrain.on_surface(runner).y+.978-.052*moving+.052*bob-.082*sin(grip*PI)
 var raised=top+escape_frame.z*.474-Vector3.UP*.793
 ctx.display.position=runner.lerp(raised,climb_t).lerp(heli.to_global(Vector3(.35,-.045,.59)),board)
 ctx.display.visible=board<.9
 escape_pose(beat,moving,grip,climb_t,board)
 # Side tracking shot, then cut to the rope and finally the flyaway.
 # Track smooth route coordinates instead of the gait's vertical bounce.
 var focus=runner_start.lerp(rendezvous,run)+Vector3.UP*1.02
 var target=focus-escape_frame.z*(.96-.74*run)
 var offset=Vector3(-4.55,.18,-1.77).lerp(Vector3(-3.65,.04,.99),run)
 var lens=49.
 if ctx.elapsed>=3.57:
  target=focus.lerp(raised,climb_t)+Vector3.UP*.17
  offset=Vector3(-2.64,-.31,1.41).lerp(Vector3(-3.44,.16,2.37),climb_t)
  lens=51.
 if ctx.elapsed>=5.88:
  target=ctx.pickup+escape_frame*Vector3(-depart*3.8,.07+depart*4.1,.78)
  offset=Vector3(-5.28,-1.44,7.6+depart*5.)
  lens=54.
 var eye=target+escape_frame*offset
 eye.y=maxf(eye.y,ctx.terrain.floor_at(eye)+.68)
 ctx.cam.position=eye
 ctx.cam.look_at(target)
 ctx.cam.fov=lens
 if ctx.elapsed>=7.45: ctx.menu(ctx.horde.result if ctx.level_id==ctx.farm.LEVEL else ctx.city.result() if ctx.city.active() else "RIDGE CLEARED    /    $%d BANKED"%ctx.earned)
