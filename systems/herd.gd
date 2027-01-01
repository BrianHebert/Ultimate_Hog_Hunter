extends "res://systems/system.gd"

func refresh_box_path(p):
 if routed_world!=ctx.world.get_instance_id(): return
 for x in range(roundi(p.x)-3,roundi(p.x)+4):
  for z in range(roundi(p.z)-2,roundi(p.z)+3):
   paths.set_point_solid(Vector2i(x,z),ctx.farm.obstruct(Vector3(x,0,z),1.15))

# Hog sensing, pursuit, charge, contact and living poses.

const TITAN_WINDUP=.6

var warning_smoke:StandardMaterial3D

var dizzy_mesh:Mesh

func noise(radius):
 if ctx.city.active(): ctx.gunmen.hear(ctx.origin,radius)
 for h in ctx.hogs:
  if ctx.origin.distance_to(h.n.position)<radius:
   h.alert=4. if h.t==0 else 13.

func clear_approach(p,dir,length,radius,ram=false):
 for step in range(1,ceili(length/.6)+1):
  var sample=p+dir*minf(step*.6,length)
  if ctx.terrain.obstruct(sample,radius) or (not ram and ctx.vehicles.truck_blocked(sample,radius*.55)): return false
 return true

func titan_breath(h):
 if warning_smoke==null:
  warning_smoke=StandardMaterial3D.new()
  warning_smoke.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
  warning_smoke.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  warning_smoke.albedo_color=Color(1.,.012,.003,.56)
  warning_smoke.emission_enabled=true
  warning_smoke.emission=Color(.95,.025,.002)
 var facing=Vector3.FORWARD.rotated(Vector3.UP,h.dir)
 var side=facing.cross(Vector3.UP)
 if not h.has("flare"):
  var glow=OmniLight3D.new()
  h.n.add_child(glow)
  glow.position=h.n.to_local(h.snout.global_position+facing*.36)
  glow.light_color=Color("ff1905")
  glow.omni_range=2.2
  h.flare=glow
 h.flare.light_energy=4.+(1.-h.windup/TITAN_WINDUP)*6.
 for sign_x in [-1,1]:
  var start=h.snout.global_position+side*.103*sign_x+facing*.09
  var steam=ctx.shape(ctx.world,start,Vector3(.34,.32,.44),"ff3621",1)
  steam.material_override=warning_smoke
  ctx.lights.bloom_card(steam,true)
  steam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  ctx.fx.append([steam,.43,facing*2.1+side*1.35*sign_x+Vector3.UP*randf_range(2.4,3.2)])

func dizzy_pose(h,dt):
 if dizzy_mesh==null:
  var st=SurfaceTool.new()
  st.begin(Mesh.PRIMITIVE_TRIANGLES)
  for i in 10:
   st.set_color(Color("ffdf57" if i%2 else "ffad22"))
   st.add_vertex(Vector3.ZERO)
   for j in [i,i+1]:
    st.add_vertex(Vector3.UP.rotated(Vector3.BACK,j*TAU/10.)*(.055 if j%2 else .13))
  var gold=StandardMaterial3D.new()
  gold.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  gold.vertex_color_use_as_albedo=true
  gold.cull_mode=BaseMaterial3D.CULL_DISABLED
  st.set_material(gold)
  dizzy_mesh=st.commit()
 if not h.has("dizzy"):
  h.dizzy=ctx.group(h.n,Vector3(0,1.23,-.68))
  for i in 3:
   var star=MeshInstance3D.new()
   star.mesh=dizzy_mesh
   star.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   h.dizzy.add_child(star)
 h.dizzy.show()
 var age=ctx.TITAN_STUN-h.stun
 var strength=smoothstep(0.,.31,h.stun)
 var phase=age*7.6
 var blend=minf(1.,dt*12.)*strength
 h.n.rotation.x-=(.105+.055*cos(phase*2.)+.11*exp(-age*9.))*blend
 h.n.rotation.z+=.16*sin(phase)*blend
 for star in h.dizzy.get_children():
  var angle=age*5.7+star.get_index()*TAU/3.
  star.position=Vector3(.46*cos(angle),.07*sin(2.*angle),.34*sin(angle))
  var size=maxf(.001,strength*(1.+.12*sin(angle*3.+age)))
  star.basis=h.n.global_basis.orthonormalized().inverse()*ctx.cam.global_basis.orthonormalized()*Basis(Vector3.BACK,age*3.+angle)*size

func titan_speed(h):
 if h.has("drag_legs"): return 13. if h.drag_legs.size()==2 else 9.
 return 16.5 if h.has("missing_leg") else ctx.TITAN_SPEED

func stalk(h,p,diff,dist,dt):
 var titan=h.t==2
 if titan and h.stun>0.:
  h.stun=maxf(0.,h.stun-dt)
  if h.stun<.00001:
   h.stun=0.
   h.dizzy.hide()
  h.sample=ctx.origin
  h.since=0.
  h.think=0.
  return 0.
 if titan and h.windup>0.:
  h.windup=maxf(0.,h.windup-dt)
  h.puff-=dt
  if h.puff<=0.:
   titan_breath(h)
   h.puff=.105
  if h.windup>0.: return 0.
  h.rush=h.run_time
  ctx.sound.hoof_attack(p,h.t,"rush")
  h.flare.light_energy=0.
  h.pace=titan_speed(h)
  h.sample=ctx.origin
  h.since=0.
  ctx.sound.animal_call(h.n.global_position,.72,-3.)
 var facing=Vector3.FORWARD.rotated(Vector3.UP,h.n.rotation.y)
 if not h.tracking:
  h.tracking=true
  h.think=0.
  h.rush=0.
  h.recover=0.
  h.avoid=0.
  h.sample=ctx.origin
  h.since=0.
  h.lead=Vector3.ZERO
  h.flank=diff.normalized().cross(Vector3.UP)*h.lane*randf_range(3.8,6.4)
  h.bypass=1. if randf()>.5 else -1.
  h.launch_range=randf_range(8.,11.) if titan else randf_range(4.3,6.8)
  h.cruise=randf_range(7.65,8.35) if titan else randf_range(5.85,6.65)
  if ctx.level_id==ctx.farm.LEVEL and not titan:
   h.cruise=randf_range(6.1,6.65)+.16*mini(12,ctx.horde.wave)
  if not titan:
   for mate in ctx.hogs:
    if mate.t==1 and mate.pack==h.pack and mate.alert<=0. and p.distance_squared_to(mate.n.position)<225.:
     mate.alert=11.
 h.since+=dt
 h.think-=dt
 h.avoid-=dt
 h.recover-=dt
 if h.rush>0.:
  h.rush-=dt
  if h.rush<=0.:
   h.recover=.46 if titan else .31
   h.think=0.
 var radius=.84 if titan else .66
 if h.think<=0. and h.rush<=0. and h.recover<=0.:
  # Extrapolate only from observations, never from the player's controls.
  var observed=ctx.origin-h.sample
  observed.y=0.
  h.lead=h.lead.lerp((observed/maxf(h.since,.001)).limit_length(8.),.64)
  h.sample=ctx.origin
  h.since=0.
  h.think=randf_range(.15,.24) if titan else randf_range(.2,.34)
  var sprint=titan_speed(h) if titan else 9.65
  if ctx.level_id==ctx.farm.LEVEL and not titan:
   sprint=9.85
  var aim=diff+h.lead*minf(dist/sprint,.66 if titan else .52)
  var direction=aim.normalized()
  if dist<h.launch_range and h.bite<=0. and facing.dot(direction)>.84 and clear_approach(p,direction,minf(dist,5.),radius,titan):
   h.goal=sprint
   if titan:
    h.windup=TITAN_WINDUP
    h.run_time=clampf((aim.length()+4.)/sprint,.45,.95)
    h.dir=atan2(-direction.x,-direction.z)
    h.pace=0.
    h.puff=.105
    titan_breath(h)
    ctx.sound.animal_call(h.n.global_position,.93,-3.)
    return 0.
   h.rush=clampf(aim.length()/sprint+.16,.36,1.15)
   ctx.sound.animal_call(h.n.global_position,.85 if titan else 1.16,-5.)
  else:
   var offset=h.flank*smoothstep(3.,10.,dist)
   if h.get("special",0)==ctx.farm_run.RUNNER:
    offset=diff.normalized().cross(Vector3.UP)*(8. if h.pack%2 else -8.)*smoothstep(4.,13.,dist)
   var separate=Vector3.ZERO
   for other in ctx.hogs:
    if other==h or not other.t: continue
    var gap=p-other.n.position
    gap.y=0.
    var d=gap.length()
    if d<2.6: separate+=gap.normalized()*(2.6-d)
   direction=(aim+offset+separate*smoothstep(1.6,4.,dist)).normalized()
   h.goal=h.cruise
   if ctx.level_id==ctx.farm.LEVEL and not titan and dist>9. and h.lead.length()>4.:
    h.goal+=.45
   if not clear_approach(p,direction,2.8,radius,titan):
    # Retain a passing side instead of oscillating at a tree or bumper.
    for angle in [.55,-.55,1.05,-1.05,1.62,-1.62,2.15,-2.15]:
     if h.avoid>0. and angle<0.: continue
     var turn=direction.rotated(Vector3.UP,angle*h.bypass)
     if clear_approach(p,turn,2.2,radius):
      direction=turn
      h.bypass*=signf(angle)
      h.avoid=.47
      break
    h.think=.13
  h.dir=atan2(-direction.x,-direction.z)
 if titan and h.rush>0. and h.has("missing_leg"):
  var progress=h.run_time-h.rush
  var period=.34 if h.has("drag_time") else .255
  var push=sin(TAU*progress/period)
  h.pace=titan_speed(h)*(1.+push*(.26 if h.has("drag_time") else .12))
  return h.pace
 var goal=2.1 if h.recover>0. else h.goal
 if h.rush<=0. and facing.dot(Vector3.FORWARD.rotated(Vector3.UP,h.dir))<.45: goal*=.38
 h.pace=move_toward(h.pace,goal*(.63 if h.get("limp",false) else 1.),dt*24.)
 return h.pace

func form_groups():
 var groups={}
 for h in ctx.hogs:
  if h.t==2: continue
  var key=h.pack if h.t==1 else -1
  if h.t==0:
   for other in groups:
    if other<0 and groups[other].center.distance_to(h.n.position)<32.:
     key=other
     break
   if key==-1: key=-2-groups.size()
  if not groups.has(key):
   groups[key]={"center":h.n.position,"count":0,"leader":null,"escape":0.,"heading":0.}
  var group=groups[key]
  var index=group.count
  group.count+=1
  h.roam_group=group
  var spacing=2.45 if h.t==1 else 3.8
  h.roam_offset=Vector3.RIGHT.rotated(Vector3.UP,index*2.4)*spacing*sqrt(float(index))

func follow_group(h,p,dt):
 var group=h.roam_group
 if group.leader==null:
  group.leader=h.n
  group.center=p-h.roam_offset
  return forage(h,p,dt)
 var delta=group.center+h.roam_offset-p
 delta.y=0.
 var distance=delta.length()
 var radius=2.1 if h.t==1 else 3.6
 if distance<radius: return forage(h,p,dt)
 var heading=atan2(-delta.x,-delta.z)
 if h.get("detour",0.)>0.:
  h.detour-=dt
 else:
  h.dir=heading
  var ahead=p+delta.normalized()*1.4
  if ctx.terrain.obstruct(ahead,.62) or ctx.vehicles.truck_blocked(ahead,.45):
   h.dir+=1.45
   h.detour=.8
 h.idle_action="regroup"
 h.turn=0.
 var pace=clampf((distance-radius)*.66+.55,.55,2.65)
 h.idle_speed=move_toward(h.idle_speed,pace*maxf(0.,cos(h.dir-h.n.rotation.y)),dt*3.)
 return h.idle_speed

func forage(h,p,dt):
 var farm=ctx.level_id==ctx.farm.LEVEL
 var edge=ctx.farm.LIMIT if farm else 87.
 if h.turn<=0.:
  if h.idle_action!="walk" or randf()<.32:
   h.idle_action="walk"
   h.turn=randf_range(10.,21.) if farm else randf_range(6.,14.)
   h.idle_pace=randf_range(1.05,1.85)
   h.dir=h.n.rotation.y+randf_range(-1.12,1.12)
   h.path_check=0.
  else:
   h.idle_action="listen" if randf()<(.45 if h.t else .23) else "graze"
   h.turn=randf_range(1.4,3.) if h.idle_action=="listen" else randf_range(2.5,5.)
   h.idle_heading=h.n.rotation.y
 var target=0.
 if h.idle_action=="walk":
  h.path_check-=dt
  if h.path_check<=0.:
   h.path_check=.45
   var turn=PI*.5*signf(randf()-.5)
   for attempt in 4:
    var ahead=p+Vector3.FORWARD.rotated(Vector3.UP,h.dir)*2.6
    if maxf(absf(ahead.x),absf(ahead.z))<edge and not ctx.terrain.obstruct(ahead,.8) and not ctx.vehicles.truck_blocked(ahead,.55): break
    h.dir+=turn
  target=h.idle_pace*maxf(0.,cos(h.n.rotation.y-h.dir))
 elif h.idle_action=="listen":
  h.dir=h.idle_heading+.46*sin(h.idle_phase*1.9)
 else:
  target=.19*maxf(0.,sin(h.idle_phase*2.1))
 h.idle_speed=move_toward(h.idle_speed,target,dt*1.65)
 return h.idle_speed

var pose_frame=0

func riding(s):
 return s.seat!=0 or s.in_bed or s.gun_side!=0

func occupied_truck():
 if not is_instance_valid(ctx.truck) or ctx.wrecked: return false
 if ctx.hp>0 and not ctx.party.watching and riding(ctx): return true
 for guest in ctx.party.guests.values():
  if guest.hp>0 and riding(guest): return true
 return false

# Prefer a wheel on this side, then round the nearest bumper to cross sides.
func wheel_target(h,local):
 var slot=h.get("wheel_target",-1)
 if slot>=0 and not ctx.loose_wheels.has(slot): return slot
 var best=INF
 slot=-1
 for i in 4:
  if ctx.loose_wheels.has(i): continue
  var hub=ctx.hubs[i].position
  var cost=absf(local.x-hub.x)+(6. if hub.z*local.z<0. else 0.)
  if cost<best:
   slot=i
   best=cost
 h.wheel_target=slot
 h.cross_end=-4.45 if local.x<0. else (5.15 if ctx.gate_open else 4.7)
 return slot

const STRIKE=.27
const RELEASE=.63

func truck_strike(h,p,contact,inward,slot):
 ctx.sound.hoof_attack(p,h.t,"ram")
 if slot>=0: ctx.repairs.bite_wheel(slot)
 else:
  ctx.damage_rig.hit(ctx,contact,inward.normalized(),.065)
  ctx.sound.location_sound("panel",ctx.truck.to_global(contact),.86,-5.,55.,7.)
 var kick=Vector2(-contact.z,contact.x*.52).normalized()*(.48 if slot>=0 else .63)
 ctx.impact_rate+=kick

func pursue_truck(h,p,dist,dt):
 var local=ctx.truck.to_local(p+Vector3.UP*.86)
 var slot=wheel_target(h,local)
 var contact=local.clamp(Vector3(-3.+ctx.damage_rig.front_loss,.55,-1.29),Vector3(3.48,1.05,1.29))
 var approach=contact
 if slot>=0:
  var hub=ctx.hubs[slot].position
  var side=signf(hub.z)
  contact=Vector3(hub.x,.65,side*1.4)
  approach=contact
  var end=h.cross_end
  if local.z*side<0. and absf(local.x)<absf(end)-.48:
   approach=Vector3(end,.7,-side*2.62)
  elif local.z*side<2.04 and (local.x< -2.85 or local.x>3.3):
   approach=Vector3(end,.7,side*2.68)
  elif absf(local.x-hub.x)>1.25:
   approach.z=side*2.32
 var inward=contact-local
 var forward=Vector3.FORWARD.rotated(Vector3.UP,h.n.rotation.y)
 var facing=forward.dot(ctx.truck.basis*inward.normalized())
 var grounded=not ctx.truck_air and not ctx.vehicles.crest_air
 if not h.has("strike") and grounded and dist<5. and h.bite<=0. and inward.length_squared()<1.4 and facing>.5:
  h.strike=0.
  h.strike_slot=slot
  h.strike_side=signf(contact.z)
  h.bite=1.03 if h.get("special",0)==ctx.farm_run.BRUISER else randf_range(1.4,1.9)
 if h.has("strike"):
  var before=h.strike
  h.strike+=dt
  if before<STRIKE and h.strike>=STRIKE and grounded and slot==h.strike_slot and inward.length_squared()<1.85 and facing>.25:
   truck_strike(h,p,contact,inward,slot)
  if h.strike<RELEASE:
   if slot==h.strike_slot and h.strike<STRIKE:
    var look=ctx.truck.basis*inward
    h.dir=atan2(-look.x,-look.z)
   if h.strike<.15: return -1.32
   if h.strike<.31: return 3.8
   if h.strike<.47: return -.94
   return 0.
  h.erase("strike")
 var velocity=Vector3(-ctx.cruising,0.,ctx.slide_speed).rotated(Vector3.UP,ctx.heading)
 var aim=ctx.truck.position-p+velocity.limit_length(15.)*minf(.55,dist*.04)
 aim.y=0.
 var course=aim.normalized()
 aim+=course.cross(Vector3.UP)*h.lane*minf(3.,dist*.24)
 aim=aim.lerp(ctx.truck.to_global(approach)-p,1.-smoothstep(4.5,9.,dist))
 aim.y=0.
 course=aim.normalized()
 if ctx.terrain.obstruct(p+course*2.,.7): aim=aim.rotated(Vector3.UP,1.32)
 h.dir=atan2(-aim.x,-aim.z)
 h.tracking=false
 h.rush=0.
 if dist<6. and inward.length_squared()<1.32 and h.bite>0.: return 0.
 return 9.65*(.63 if h.get("limp",false) else 1.)*clampf(cos(h.dir-h.n.rotation.y),.03,1.)

func plan_escape(dt):
 var groups=[]
 var driving=is_instance_valid(ctx.truck) and absf(ctx.cruising)>2.
 var radius=clampf(23.+absf(ctx.cruising)*1.55,30.,62.)
 for h in ctx.hogs:
  if not h.has("roam_group"): continue
  var g=h.roam_group
  g.leader=null
  if h.t==1: continue
  if not driving and g.escape<=0.: continue
  if h.has("flight_velocity") or h.has("drag_time"): continue
  if g.get("frame",-1)!=pose_frame:
   groups.append(g)
   g.frame=pose_frame
   g.sum=Vector3.ZERO
   g.live=0
   g.near=false
  g.sum+=h.n.position
  g.live+=1
  if driving and h.n.position.distance_squared_to(ctx.truck.position)<radius*radius: g.near=true
 for g in groups:
  var running=g.escape>0.
  g.escape=3.5 if g.near else maxf(0.,g.escape-dt)
  if g.escape<=0.: continue
  g.center=g.sum/g.live
  var away=g.center-ctx.truck.position
  away.y=0.
  var route=away.normalized()
  if running: route+=Vector3.FORWARD.rotated(Vector3.UP,g.heading)*.65
  # Turn the whole group before the outside animals hit the boundary.
  var edge=ctx.farm.LIMIT if ctx.level_id==ctx.farm.LEVEL else 87.
  for axis in [0,2]:
   var weight=smoothstep(edge-32.,edge-8.,absf(g.center[axis]))
   if weight>0.:
    route[axis]=lerpf(route[axis],-.85*signf(g.center[axis]),weight)
    if absf(route[2-axis])<.35: route[2-axis]+=.55*weight
  var target=atan2(-route.x,-route.z)
  if ctx.terrain.obstruct(g.center+route.normalized()*10.,4.):
   target+=1.18
  g.heading=rotate_toward(g.heading,target,dt*1.8) if running else target

func flee_together(h,p):
 var g=h.roam_group
 var offset=g.center+h.roam_offset*.77-p
 offset.y=0.
 var forward=Vector3.FORWARD.rotated(Vector3.UP,g.heading)
 var course=forward+offset.limit_length(6.)*.123
 if ctx.terrain.obstruct(p+course.normalized()*2.,.75): course=course.rotated(Vector3.UP,1.32)
 h.dir=atan2(-course.x,-course.z)
 var pace=8.6+clampf(offset.dot(forward)*.57,-2.,3.)
 return pace*(.63 if h.get("limp",false) else 1.)*clampf(cos(h.dir-h.n.rotation.y),.22,1.)

# Shared static clearance grid. Only reroute when the direct approach is blocked.
var paths=AStarGrid2D.new()
var routed_world=0

func prepare_routes():
 routed_world=ctx.world.get_instance_id()
 var farm=ctx.level_id==ctx.farm.LEVEL
 var edge=int(ctx.farm.LIMIT) if farm else 87
 var width=int(ctx.farm.WIDTH) if farm else edge
 paths.region=Rect2i(-width,-edge,width*2+1,edge*2+1)
 paths.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
 paths.default_compute_heuristic=AStarGrid2D.HEURISTIC_OCTILE
 paths.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
 paths.update()
 paths.fill_solid_region(paths.region,false)
 var boxes=ctx.farm.buildings.duplicate() if farm else []
 if not farm:
  for tree in ctx.trees: boxes.append(Rect2(Vector2(tree.x,tree.z),Vector2.ZERO))
 for box in boxes:
  var area=box.grow(1.15)
  var first=Vector2i(area.position.ceil())
  var clipped=Rect2i(first,Vector2i(area.end.floor())-first+Vector2i.ONE).intersection(paths.region)
  if clipped.has_area(): paths.fill_solid_region(clipped,true)

func free_cell(p):
 var cell=Vector2i(roundi(p.x),roundi(p.z))
 for r in 11:
  for x in range(-r,r+1):
   for z in range(-r,r+1):
    if maxi(absi(x),absi(z))!=r: continue
    var c=cell+Vector2i(x,z)
    if paths.is_in_boundsv(c) and not paths.is_point_solid(c): return c
 return null

# Measure displacement over two windows so circling a post also counts as stuck.
func check_progress(h,p,target,dt):
 if ctx.level_id!=ctx.farm.LEVEL or not h.t: return false
 var distance=p.distance_to(target)
 if h.bite>0.:
  h.erase("progress_anchor")
  return false
 if h.recover>0. or h.rush>0. or h.get("stun",0.)>0. or h.get("windup",0.)>0.: return false
 if not h.has("progress_anchor"):
  h.progress_anchor=p
  h.loop_anchor=p
  h.stalled=0.
  h.loop_time=0.
  h.remote_time=0.
 var crawling=h.has("drag_time")
 h.stalled+=dt
 h.loop_time+=dt
 if p.distance_squared_to(h.progress_anchor)>(.16 if crawling else 2.25):
  h.progress_anchor=p
  h.stalled=0.
 if p.distance_squared_to(h.loop_anchor)>(4. if crawling else 49.):
  h.loop_anchor=p
  h.loop_time=0.
 var last=ctx.horde.pending==0 and ctx.hogs.size()<=2 and ctx.horde.countdown<0.
 h.remote_time=h.remote_time+dt if last and distance>65. else 0.
 if h.stalled<5. and h.loop_time<10. and h.remote_time<8.: return false
 if ctx.horde.recover_hog(h,target): return true
 h.stalled=3.
 h.loop_time=8.
 h.remote_time=6.
 return false

func detour(h,p,target,dt):
 var delta=target-p
 delta.y=0.
 h.route_timer=h.get("route_timer",0.)-dt
 if h.route_timer<=0. or (h.has("route_goal") and h.route_goal.distance_squared_to(target)>64.):
  h.route_goal=target
  h.route_timer=.18+float(h.n.get_index()%7)*.013
  h.route=[]
  if not clear_approach(p,delta.normalized(),minf(12.,delta.length()),.88,true):
   if routed_world!=ctx.world.get_instance_id(): prepare_routes()
   var start=free_cell(p)
   var goal=free_cell(target)
   if start!=null and goal!=null and start!=goal:
    h.route=paths.get_id_path(start,goal)
    h.route_timer=.82
 if not h.has("route") or h.route.is_empty(): return
 for i in range(mini(8,h.route.size()-1),-1,-1):
  var c=h.route[i]
  var offset=Vector3(c.x-p.x,0,c.y-p.z)
  if offset.length()<.48: continue
  # Leave turn space at corners. Allow a hog pressed against a wall to step away.
  if not clear_approach(p,offset.normalized(),offset.length(),.84,true):
   if i>2 or not clear_approach(p,offset.normalized(),offset.length(),.62,true): continue
  if i>0: h.route=h.route.slice(i)
  h.dir=atan2(-offset.x,-offset.z)
  return true
 h.route=[]
 h.route_timer=.16

# The host simulates each crossing. The existing herd snapshot includes height and leg pose.
func canal_takeoff(h,p,np,target):
 var center=signf(p.z)*ctx.farm.CREST
 var direction=signf(center-p.z)
 if absf(p.x)>3.7 or absf(p.z-center)<9. or absf(np.z-center)>=9.: return false
 var following=ctx.vehicles.crest_air and target==ctx.truck.position and ctx.truck.basis.x.z*ctx.cruising*direction>0.
 if (not following and (target.z-center)*direction<4.) or h.has("drag_time"): return false
 var forward=Vector3.BACK*direction
 if h.t==1:
  launch_hog(h,forward,Vector3.ZERO)
  h.flight_velocity=forward*7.5+Vector3.UP*3.
  return true
 if h.t!=2 or h.stun>0. or h.windup>0.: return false
 var end=ctx.farm.anchor(clampf(p.x*.55+target.x*.15,-3.,3.),center+direction*10.)
 if ctx.farm.obstruct(end,1.): return false
 launch_hog(h,forward,Vector3.ZERO)
 h.crossing=[p,end,0.]
 h.dir=atan2(p.x-end.x,p.z-end.z)
 return true

func titan_crossing(h,dt):
 var arc=h.crossing
 arc[2]=minf(1.,arc[2]+dt/1.08)
 var t=arc[2]
 var lift=4.*t*(1.-t)
 var point=arc[0].lerp(arc[1],t)+Vector3.UP*4.6*lift
 ctx.farm.hit_loft(point,1.5,signf(arc[1].z-arc[0].z))
 h.n.position=point
 h.n.rotation=Vector3(.44*(1.-2.*t),h.dir,0.)
 for j in 4: pose_hog_leg(h.legs[j],lift*(.86 if j<2 else -.72))
 if t<1.: return
 h.erase("crossing")
 h.erase("flight_velocity")
 h.n.rotation.x=0.
 h.recover=.25
 h.think=0.
 ctx.sound.impact_sound(point,1.,0.)
 ctx.projectiles.burst(point,"b69467")

func beasts(dt):
 pose_frame+=1
 plan_escape(dt)
 var occupied=occupied_truck()
 var detection=clampf(23.+absf(ctx.cruising)*1.55,30.,62.)
 for h in ctx.hogs:
  if h.has("flight_velocity"):
   h.erase("progress_anchor")
   if h.has("crossing"): titan_crossing(h,dt)
   else: flying_hog(h,dt)
   continue
  var n=h.n
  var p=n.position
  var owner_origin=ctx.origin
  var victim=null
  var victim_id=1
  var host_target=ctx.hp>0 and not ctx.party.watching
  var compare_truck=occupied and (h.t==1 or (h.t==2 and ctx.level_id==ctx.farm.LEVEL and absf(absf(p.z)-ctx.farm.CREST)<30. and absf(p.x)<20.)) and not h.has("drag_time")
  var nearest=owner_origin.distance_squared_to(p) if host_target and not (compare_truck and riding(ctx)) else INF
  for peer_id in ctx.party.guests:
   var guest=ctx.party.guests[peer_id]
   if guest.hp>0 and not guest.seat and not (compare_truck and riding(guest)) and guest.origin.distance_squared_to(p)<nearest:
    nearest=guest.origin.distance_squared_to(p)
    victim=guest
    victim_id=peer_id
    ctx.origin=guest.origin
  var diff=ctx.origin-p
  diff.y=0
  var dist=diff.length()
  h.alert=maxf(0,h.alert-dt)
  if ctx.level_id==ctx.farm.LEVEL: h.alert=15.
  h.bite-=dt
  h.turn-=dt
  if (h.t==2 and (dist<52 or h.stun>0. or h.rush>0. or h.windup>0.)) or (h.t==1 and dist<19):
   h.alert=15.
  var v=.63
  var dragging=h.has("drag_time")
  var truck_dist=ctx.truck.position.distance_to(p) if compare_truck else INF
  var pursuing=compare_truck and truck_dist*truck_dist<nearest and truck_dist<detection
  var farm=ctx.level_id==ctx.farm.LEVEL
  var special=h.get("special",0)
  if farm and compare_truck and ctx.farm_run.lure>0. and truck_dist<55.: pursuing=true
  var chase_cab=compare_truck and h.t==2 and truck_dist*truck_dist<nearest
  if chase_cab:
   diff=ctx.truck.position-p
   diff.y=0.
   dist=diff.length()
   pursuing=false
  if not pursuing:
   h.erase("strike")
   h.erase("wheel_target")
  if compare_truck and truck_dist<detection: h.alert=maxf(h.alert,3.)
  var destination=ctx.truck.position if pursuing or chase_cab else ctx.origin
  # Clearance must include the real host even when pursuing a guest.
  if victim!=null: ctx.origin=owner_origin
  if check_progress(h,p,destination,dt): continue
  if victim!=null: ctx.origin=victim.origin
  var escaping=h.t==0 and h.has("roam_group") and h.roam_group.escape>0. and not dragging
  if escaping: h.alert=maxf(h.alert,.2)
  if dragging: h.alert=1.
  if h.alert>0:
   h.turn=0.
   h.idle_speed=0.
   h.idle_action="graze"
   if dragging:
    h.drag_time+=dt
    var count=h.drag_legs.size()
    var progress=maxf(0.,h.drag_time-.54)
    var power=0.
    for i in count:
     var stroke=fposmod(progress/.94+i*.5,1.)
     power+=smoothstep(.27,.48,stroke)*(1.-smoothstep(.53,.84,stroke))
    if dist>.02 and count>0 and h.t!=2: h.dir=atan2(-diff.x,-diff.z)
    var facing=maxf(0.,cos(h.dir-n.rotation.y))
    v=1.57*power*facing*smoothstep(.82*h.s,1.23*h.s,dist)
    if h.t==2 and (h.stun>0. or (count>0 and h.drag_time>.59)):
     var drive=stalk(h,p,diff,dist,dt)
     if h.rush>0. or h.stun>0. or h.windup>0. or h.recover>0.: v=drive if h.rush>0. else 0.
   elif pursuing:
    v=pursue_truck(h,p,truck_dist,dt)
   elif escaping:
    v=flee_together(h,p)
   elif h.t:
    v=stalk(h,p,diff,dist,dt)
   else:
    v=6.1*(.63 if h.get("limp",false) else 1.)
    var dir=-diff.normalized()
    if maxf(abs(p.x),abs(p.z))>(ctx.farm.LIMIT-4. if ctx.level_id==ctx.farm.LEVEL else 83.): dir=(dir-p.normalized()*1.6).normalized()
    h.dir=atan2(-dir.x,-dir.z)+sin(ctx.clock*3+n.get_index())*.55
   var charging=h.t==2 and h.rush>0.
   var contact=dist<1.18*h.s
   if charging:
    var heading=Vector3.FORWARD.rotated(Vector3.UP,h.dir)
    contact=diff.dot(heading)>=0. and diff.dot(heading)<2.3 and absf(diff.dot(heading.cross(Vector3.UP)))<1.06
   if not chase_cab and not pursuing and not escaping and (not dragging or h.drag_time>.55) and (victim!=null or (host_target and not ctx.seat and not (charging and (ctx.in_bed or ctx.gun_side)) and ctx.puppet==null)) and h.t and contact and abs(ctx.origin.y-p.y)<1.25 and (h.t!=2 or (h.windup<=0. and h.stun<=0. and h.recover<=0.)):
    if h.bite<=0:
     var damage=[0,12,26][h.t]
     if ctx.farm_run.owns(5,victim_id): damage=ceili(damage*.5)
     var shove=special==ctx.farm_run.BRUISER
     if victim!=null:
      victim.hp-=damage
      victim.hurt=.43
      if not ctx.party.care.has(victim_id):
       victim.speed+=diff.normalized()*(15 if charging else 5)
       if charging: victim.vertical=8.
       elif shove: victim.vertical=4.3
     else: ctx.hp-=damage
     ctx.sound.hoof_attack(p,h.t,"bite")
     h.bite=1.06
     h.rush=0.
     h.recover=.32
     h.think=0.
     v=0.
     if victim==null: ctx.hurt=.43
     if charging:
      h.pace=0.
      h.recover=.85
      if victim==null and not ctx.party.care.has(1): ctx.ragdoll.throw_player(ctx.origin-Vector3.FORWARD.rotated(Vector3.UP,h.dir),"titan",1.)
     elif victim==null and not ctx.party.care.has(1):
      ctx.speed+=diff.normalized()*(12. if shove else 5.)
      if shove: ctx.vertical=4.3
     ctx.sound.animal_call(p,.8,-2.)
  else:
   h.idle_phase+=dt
   v=follow_group(h,p,dt) if h.has("roam_group") else forage(h,p,dt)
  if farm and h.t==1 and not dragging and not h.has("strike"):
   if special==ctx.farm_run.RUNNER: v*=1.32
   elif special==ctx.farm_run.BRUISER: v*=.86
   elif special==ctx.farm_run.HOWLER and h.get("call_in",5.)<1.6: v*=.25
   if ctx.farm_run.rally>0.: v*=1.22
  if h.t and h.alert>0. and not escaping and not h.has("strike") and v>0. and h.rush<=0. and (h.t!=2 or (h.stun<=0. and h.windup<=0.)):
   if detour(h,p,destination,dt):
    v*=clampf(cos(h.dir-n.rotation.y),.08,1.)
  if farm and h.t==2 and chase_cab and not dragging and h.stun<=0. and h.windup<=0. and h.rush<=0.:
   var gap=signf(p.z)*ctx.farm.CREST-p.z
   if absf(gap)>9. and absf(gap)<29. and (diff.z-gap)*signf(gap)>0. and absf(p.x)<9.:
    h.dir=atan2(p.x,-gap)
  if h.t==2 and h.rush>0. and h.has("missing_leg"):
   n.rotation.y=h.dir
  elif dragging:
   n.rotation.y=rotate_toward(n.rotation.y,h.dir,dt*1.72*smoothstep(.4,.7,h.drag_time))
  elif h.t and h.alert>0.:
   n.rotation.y=rotate_toward(n.rotation.y,h.dir,dt*(4.6 if h.t==2 else 6.2))
  else:
   if h.t: h.tracking=false
   if h.alert>0.: n.rotation.y=lerp_angle(n.rotation.y,h.dir,minf(dt*7,1))
   else: n.rotation.y=rotate_toward(n.rotation.y,h.dir,dt*1.32)
  if farm and ctx.farm.canal(Vector2(p.x,p.z)): v*=.39
  var f=-n.basis.z.normalized()
  var np=p+f*v*dt
  if farm and h.t and canal_takeoff(h,p,np,destination):
   if victim!=null: ctx.origin=owner_origin
   continue
  if h.t==2 and h.rush>0. and (ctx.terrain.obstruct(np+f*1.92,.92) or ctx.terrain.obstruct(np+f*.96,.92) or ctx.terrain.obstruct(np,.92) or ctx.vehicles.titan_ram(p,np,f)):
   np=p
   h.rush=0.
   h.stun=ctx.TITAN_STUN
   h.pace=0.
   h.lead=Vector3.ZERO
   h.sample=ctx.origin
   h.since=0.
   v=0.
   ctx.projectiles.burst(h.snout.global_position,"ac804d")
   ctx.sound.impact_sound(p,.65,-2.)
   ctx.sound.location_sound("panel",p,.54,-6.,65.,10.)
  elif not escaping and h.t and h.alert>0. and (ctx.vehicles.truck_blocked(np,.32) or ctx.terrain.obstruct(np,.62)):
   np=p
   var slides=[Vector3(f.x,0,0),Vector3(0,0,f.z)]
   if absf(f.z)>absf(f.x): slides.reverse()
   for slide in slides:
    var attempt=p+slide*v*dt
    if not ctx.terrain.obstruct(attempt,.62) and not ctx.vehicles.truck_blocked(attempt,.32):
     np=attempt
     break
   h.rush=0.
   h.think=0.
   h.pace=1.
  elif ctx.vehicles.truck_blocked(np,.18):
   np=p+Vector3(-f.z,0,f.x)*v*dt
   if ctx.vehicles.truck_blocked(np,.05): np=p
  if ctx.terrain.obstruct(np,.56):
   np=p+Vector3(-f.z,0,f.x)*v*dt
   if ctx.terrain.obstruct(np,.49) or ctx.vehicles.truck_blocked(np,.18):
    np=p-f*v*dt
    if ctx.terrain.obstruct(np,.49) or ctx.vehicles.truck_blocked(np,.18): np=p
  var limit=ctx.farm.LIMIT if ctx.level_id==ctx.farm.LEVEL else 87.
  var width=ctx.farm.WIDTH if farm else limit
  np.x=clampf(np.x,-width,width)
  np.z=clampf(np.z,-limit,limit)
  np.y=ctx.terrain.floor_at(np)
  n.position=np
  ctx.sound.hog_steps(h,p,dt)
  # Only decimate cosmetic poses. Keep movement and hit detection at full rate.
  if dist>85. and h.t!=2 and not dragging and not h.has("missing_leg") and (pose_frame+n.get_index())%3!=0:
   h.foot_phase+=dt*(5.+v*2.)
   if h.t: h.stride+=dt*(5.+v*2.)
   if victim!=null: ctx.origin=owner_origin
   continue
  var dx=ctx.terrain.ground(np.x+.4,np.z)-ctx.terrain.ground(np.x-.4,np.z)
  var dz=ctx.terrain.ground(np.x,np.z+.4)-ctx.terrain.ground(np.x,np.z-.4)
  var slope=Vector3(dx,0,dz).rotated(Vector3.UP,-n.rotation.y)
  var pitch_target=-atan(slope.z/.8)
  var roll_target=atan(slope.x/.8)
  var idle_pitch=0.
  if h.alert<=0.:
   var phase=h.idle_phase
   if h.idle_action=="graze":
    idle_pitch=-.16+.036*sin(phase*5.)+.018*sin(phase*11.)
   elif h.idle_action=="listen":
    idle_pitch=.086+.018*sin(phase*3.)
   else:
    idle_pitch=.026*sin(h.foot_phase*2.)
   roll_target+=.018*sin(phase*2.4)
  h.idle_pose=move_toward(h.idle_pose,idle_pitch,dt*.64)
  pitch_target+=h.idle_pose
  if special==ctx.farm_run.HOWLER and not dragging and not h.has("strike"):
   pitch_target+=.26*(1.-smoothstep(.3,1.6,h.get("call_in",4.)))
  var gait=clampf(v*.16,0.,.49)
  var missing=h.get("missing_leg",-1)
  var drive_time=-1.
  if h.t==2 and missing>=0 and (h.windup>0. or h.rush>0.):
   drive_time=TITAN_WINDUP-h.windup if h.windup>0. else TITAN_WINDUP+h.run_time-h.rush
  if h.t==2: h.drive_time=drive_time
  if drive_time>=0.:
   var phase=maxf(0.,drive_time-TITAN_WINDUP)
   var brace=smoothstep(0.,TITAN_WINDUP,drive_time)*(1.-smoothstep(0.,.12,phase))
   var beat=TAU*phase/(.34 if dragging else .255)
   var push=maxf(0.,sin(beat))
   var lateral=0.
   var longitudinal=0.
   for leg in h.legs:
    if leg.visible:
     var joint=leg.get_meta("hip")
     lateral+=signf(joint.x)
     longitudinal+=signf(joint.z)
   var low=.237 if dragging else 0.
   n.position.y+=h.s*(-low-.034*brace+push*(.077 if dragging else .106))
   pitch_target+=longitudinal*(.05+.046*push)-.115*brace+.077*sin(beat)
   roll_target+=lateral*(.055+.039*push)+.06*sin(beat*2.)
   if not dragging:
    # The lone supporting leg plants for longer than the paired limbs.
    for j in 4:
     if not h.legs[j].visible: continue
     var singleton=j==(missing^2)
     var front=j%2==0
     var sweep=sin(beat+(.46 if singleton else (-.35 if front else PI-.35)))
     var angle=(.34 if front else -.34)*brace+sweep*(.49 if singleton else .67)
     pose_hog_leg(h.legs[j],angle)
  elif dragging:
   var drop=smoothstep(0.,.37,h.drag_time)
   var recoil=sin(PI*smoothstep(.37,.59,h.drag_time))
   var beat=TAU*maxf(0.,h.drag_time-.54)/.94
   var side=0.
   var fore=0.
   for j in h.drag_legs:
    side+=signf(h.legs[j].get_meta("hip").x)
    fore+=signf(h.legs[j].get_meta("hip").z)
   var effort=minf(1.,v)
   var depth=.312-.038*h.t-.024*effort
   n.position.y+=h.s*(lerpf(h.drag_start,-depth,drop)+.044*recoil)
   pitch_target+=drop*(.046*fore+.042*effort)-.105*recoil
   roll_target+=drop*(.063*side+.072*sin(beat)*effort)
  elif missing>=0:
   # One long support beat and a short recovery hop, mirrored at the injured hip.
   var strength=clampf(v/2.4,0.,1.)
   h.stride+=dt*(4.3+v*1.83)
   var beat=h.stride
   var drop=pow(maxf(0.,cos(beat)),2.)
   var hop=maxf(0.,-cos(beat))
   var hip=h.legs[missing].get_meta("hip")
   pitch_target+=signf(hip.z)*(.034+.108*drop-.042*hop)*strength
   roll_target-=signf(hip.x)*(.048+.126*drop-.062*hop)*strength
   n.position.y+=h.s*strength*(.071*hop-.024*drop)
   # Brace on the opposite side, then recover the other pair in sequence.
   var phase=beat+.38*sin(beat)
   var direction=1. if hip.z<0. else -1.
   for j in 4:
    var angle=0.
    if j==(missing^2): angle=direction*gait*(.76*sin(phase-.62)-.24)
    elif j==(missing^1): angle=direction*gait*.98*sin(phase+2.32)
    elif j==(missing^3): angle=direction*gait*.82*sin(phase+3.79)
    pose_hog_leg(h.legs[j],angle)
  if h.has("strike"):
   var t=h.strike
   var brace=smoothstep(0.,.14,t)*(1.-smoothstep(.14,STRIKE,t))
   var snap=smoothstep(.14,STRIKE,t)*(1.-smoothstep(STRIKE,.45,t))
   var tug=sin(PI*smoothstep(STRIKE,RELEASE,t))
   var low=h.strike_slot>=0
   pitch_target+=.09*brace+(-.19 if low else .18)*snap+.09*tug
   roll_target+=h.strike_side*(.085*snap-.055*tug)
   n.position.y+=-.045*brace+(.027 if low else .105)*snap
  n.rotation.x=lerp_angle(n.rotation.x,pitch_target,minf(1,dt*(24 if missing>=0 or h.has("strike") else 12)))
  n.rotation.z=lerp_angle(n.rotation.z,roll_target,minf(1,dt*(24 if missing>=0 else 12)))
  if h.t==2:
   if h.stun>0.:
    dizzy_pose(h,dt)
   elif h.windup>0.: n.rotation.x-=.06*minf(1.,dt*12.)
  if dragging:
   drag_pose(h,h.drag_time,drive_time)
  elif missing<0:
   if h.t: h.stride+=dt*(5+v*2)
   h.foot_phase+=dt*(5.+v*2.)
   var foot_phase=h.stride if h.t else h.foot_phase
   for j in 4:
    var swing=gait
    if h.get("limp",false) and h.get("weak_leg",-1)==j: swing*=.28
    pose_hog_leg(h.legs[j],ctx.screens.trot(foot_phase,j)*swing)

  if h.has("strike"):
   var reach=sin(PI*smoothstep(.14,.44,h.strike))
   var plant=sin(PI*smoothstep(0.,.24,h.strike))
   for j in 4:
    if h.legs[j].visible:
     pose_hog_leg(h.legs[j],(.39*plant-.48*reach) if j%2==0 else (-.28*plant+.29*reach))
  if victim!=null: ctx.origin=owner_origin
  if h.t and dist<24 and h.alert>0 and randf()<dt*.28: ctx.sound.animal_call(p,1.15-h.t*.19,-8.)

 resolve_herd()

func drag_pose(h,time,drive_time=-1.):
 # Plant each surviving foot, sweep it back, then lift it clear on recovery.
 var drop=smoothstep(0.,.37,time)
 var elapsed_drag=maxf(0.,time-.54)
 var depth=(ctx.terrain.floor_at(h.n.position)-h.n.position.y)/h.s
 var index=0
 for leg in h.legs:
  if not leg.visible: continue
  var hip=leg.get_meta("hip")
  var phase=fposmod(elapsed_drag/.94+index*.5,1.)
  index+=1
  var pull=smoothstep(.27,.84,phase)
  var reach=smoothstep(0.,.27,phase)-pull
  var lift=.075*sin(PI*smoothstep(0.,.27,phase))
  var front=hip.z<0.
  var angle=lerpf(.12 if front else -.68,.76 if front else -.09,reach)*drop
  if drive_time>=0.:
   var charge=maxf(0.,drive_time-TITAN_WINDUP)
   var load=smoothstep(0.,TITAN_WINDUP,drive_time)
   var beat=TAU*charge/.34
   var stroke=cos(beat+signf(hip.x)*.22)
   var plant=(.47 if front else -.47)+.435*stroke
   angle=lerpf(angle,plant,load)
   lift=lerpf(lift,.107*maxf(0.,-sin(beat)),load)
  var swing=Basis(Vector3.RIGHT,angle)
  var toe=leg.get_meta("centers")[4]-Vector3.UP*.27
  var clearance=hip.y-depth-.045-lift+hip.x*sin(h.n.rotation.z)-hip.z*sin(h.n.rotation.x)
  var spread=acos(clampf(clearance/maxf(.1,-(swing*toe).y),.05,1.))*signf(hip.x)*drop
  leg.basis=Basis(Vector3.BACK,spread)*swing*Basis.from_scale(Vector3(.21,.54,.24))
  leg.position=hip-leg.basis.y*.5

func pose_hog_leg(leg,angle):
 leg.rotation.x=angle
 leg.position=leg.get_meta("hip")-leg.basis.y*.5

# Horizontal capsules follow the long axis of the torso and shoulders.
func resolve_herd():
 # Farm hogs span less than 2.4 m per pair. Index each into nearby cells.
 var grid={}
 var farm=ctx.level_id==ctx.farm.LEVEL
 if farm:
  for i in ctx.hogs.size():
   var pos=ctx.hogs[i].n.position
   var cell=Vector2i(floori(pos.x/5.),floori(pos.z/5.))
   if not grid.has(cell): grid[cell]=[]
   grid[cell].append(i)
 for i in ctx.hogs.size():
  var a=ctx.hogs[i]
  if a.has("flight_velocity"): continue
  var nearby=[]
  if farm:
   var pos=a.n.position
   for x in range(floori((pos.x-3.)/5.),floori((pos.x+3.)/5.)+1):
    for z in range(floori((pos.z-3.)/5.),floori((pos.z+3.)/5.)+1):
     var bucket=grid.get(Vector2i(x,z))
     if bucket!=null: nearby.append_array(bucket)
  else: nearby=range(i+1,ctx.hogs.size())
  for j in nearby:
   if j<=i: continue
   var b=ctx.hogs[j]
   if b.has("flight_velocity"): continue
   var p=a.n.position
   var q=b.n.position
   var size=a.s+b.s
   var delta=q-p
   delta.y=0.
   if delta.length_squared()>size*size: continue
   var front=Vector3.FORWARD.rotated(Vector3.UP,a.n.rotation.y)
   var other=Vector3.FORWARD.rotated(Vector3.UP,b.n.rotation.y)
   var pair=Geometry3D.get_closest_points_between_segments(-front*.29*a.s,front*.51*a.s,delta-other*.29*b.s,delta+other*.51*b.s)
   var axis=pair[1]-pair[0]
   var gap=axis.length()
   var overlap=.397*size-gap
   if overlap<=0.: continue
   var normal=axis/gap if gap>.0001 else (delta.normalized() if delta.length_squared()>.001 else Vector3.RIGHT)
   var ram_a=a.t==2 and a.rush>0. and front.dot(delta)>.05
   var ram_b=b.t==2 and b.rush>0. and other.dot(-delta)>.05
   if ram_a and ram_b and front.dot(other)<-.76:
    # Resolve both impulses before either participant loses its charge.
    var axis_hit=(front-other).normalized()
    launch_hog(a,-axis_hit,-normal)
    launch_hog(b,axis_hit,normal)
    a.stun_on_landing=true
    b.stun_on_landing=true
    var hit=p.lerp(q,.5)+Vector3.UP*.96
    ctx.projectiles.burst(hit,"ac804d")
    ctx.sound.location_sound("panel",hit,.49,-3.,88.,14.)
    break
   if ram_a: launch_hog(b,front,normal)
   if ram_b: launch_hog(a,other,-normal)
   if ram_b: break
   if ram_a: continue
   var share=b.s*b.s/(a.s*a.s+b.s*b.s)
   var shift=normal*minf(.4,overlap+.002)
   var moved=shift_hog(a,-shift*share)
   if not shift_hog(b,shift*(1.-share if moved else 1.)) and moved:
    shift_hog(a,-shift*(1.-share))

func shift_hog(h,offset):
 var p=h.n.position
 var dest=p+offset
 var limit=ctx.farm.LIMIT if ctx.level_id==ctx.farm.LEVEL else 87.
 if absf(dest.x)>(ctx.farm.WIDTH if ctx.level_id==ctx.farm.LEVEL else limit) or absf(dest.z)>limit or ctx.terrain.obstruct(dest,.46) or ctx.vehicles.truck_blocked(dest,.21): return false
 dest.y+=ctx.terrain.floor_at(dest)-ctx.terrain.floor_at(p)
 h.n.position=dest
 return true

func launch_hog(h,forward,normal):
 var dir=(forward+normal*.65).normalized()
 var scale_factor=1. if h.t!=2 else .78
 h.flight_velocity=(dir*12.8+Vector3.UP*10.8)*scale_factor
 h.flight_point=h.n.position
 h.flight_point.y=ctx.terrain.floor_at(h.n.position)
 h.flight_angle=h.n.rotation.y
 h.flight_spin=0.
 h.flight_side=1. if forward.cross(normal).y>=0 else -1.
 h.alert=15.
 if h.t:
  h.tracking=false
  h.rush=0.
  h.pace=0.
 if h.t==2:
  h.windup=0.
  h.stun=0.
  if h.has("dizzy"): h.dizzy.hide()
  if h.has("flare"): h.flare.light_energy=0.
 ctx.sound.impact_sound(h.n.position+Vector3.UP*.5,.72,-2.)

func flying_hog(h,dt):
 var v=h.flight_velocity
 v.y-=21.*dt
 var p=h.flight_point+v*dt
 var limit=ctx.farm.LIMIT if ctx.level_id==ctx.farm.LEVEL else 87.
 if absf(p.x)>(ctx.farm.WIDTH if ctx.level_id==ctx.farm.LEVEL else limit) or absf(p.z)>limit or ctx.terrain.obstruct(p,.55) or (p.y<ctx.terrain.floor_at(p)+2. and ctx.vehicles.truck_blocked(p,.3)):
  p.x=h.flight_point.x
  p.z=h.flight_point.z
  v.x*=-.28
  v.z*=-.28
 var ground_y=ctx.terrain.floor_at(p)
 var height_above=maxf(0.,p.y-ground_y)
 var airborne=smoothstep(0.,1.12,height_above)
 h.flight_spin+=dt*7.4
 var tilt=Basis(Vector3.UP,h.flight_angle)*Basis(Vector3.BACK,h.flight_side*h.flight_spin)*Basis(Vector3.RIGHT,h.flight_spin*.51)
 if v.y<0.:
  tilt=tilt.slerp(Basis(Vector3.UP,h.flight_angle),1.-airborne)
 h.n.basis=tilt.scaled(Vector3.ONE*h.s)
 h.n.position=p+(ctx.CENTER-tilt*ctx.CENTER)*h.s
 h.flight_velocity=v
 h.flight_point=p
 for j in 4:
  pose_hog_leg(h.legs[j],airborne*.67*sin(h.flight_spin*1.8+j*2.))
 if height_above>0. or v.y>0.: return
 h.n.position.y=ground_y
 h.erase("flight_velocity")
 if h.has("drag_time"):
  h.drag_time=0.
  h.drag_start=0.
 h.bite=.42
 if h.get("stun_on_landing",false):
  h.erase("stun_on_landing")
  h.stun=ctx.TITAN_STUN
  h.recover=0.
  h.alert=15.
  dizzy_pose(h,dt)
 ctx.sound.location_sound("panel",p,.7,-12.,32.)
