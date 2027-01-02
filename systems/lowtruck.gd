extends "res://systems/system.gd"

# Both trucks for the low poly level. Driving, dents, wheels, doors, rolls,
# explosions, repair and the miniguns follow the rules the other maps use.
# In truck space the nose points down -z and the driver sits on the left.
const AXLES=[Vector3(-1.17,.47,-1.94),Vector3(1.17,.47,-1.94),Vector3(-1.17,.47,2.22),Vector3(1.17,.47,2.22)]
const CORNERS=["FRONT LEFT","FRONT RIGHT","REAR LEFT","REAR RIGHT"]
const MASS=Vector3(0,1.02,.14)
# Same driving as every other map, see truck_physics.gd.
const Physics=preload("res://systems/truck_physics.gd")
const Cars=preload("res://systems/lowcars.gd")
const RIDE=.045
const DECK=1.012
const LIMIT=3.06
const REPAIR=10.
const BELT=150
const FEED=3.4
const SOLID=1<<12
const PANES=["windshield","rearglass","glass_l","glass_r"]
const ARMOR=["ram","cage","plate_l","plate_r"]
# Strain at which trim lets go of the body.
const LOOSE={"bumper":.68,"rbumper":.68,"lamp_l":.4,"lamp_r":.4,"mirror_l":.4,"mirror_r":.4,"hood":1.25,"tail_l":.5,"tail_r":.5,"ram":1.9,"cage":1.5}

var trucks=[]
var near_things=[]
var me                 # truck the player is using, or null
var seat=0             # 1 driver, -1 passenger
var bed=false
var gunner=0           # -1 left gun, 1 right gun
var carried=null       # [truck, wheel index]
var chase=false
var gun_up=0.            # seconds the gun stays out while driving, where a map allows it
var leaning=0.              # how far out of the window you leaning to shoot
var crossing=0.
var cross_side=0
var leaving=false
var cross_from=Transform3D.IDENTITY
var look=Vector2.ZERO
var look_hold=0.
var orbit=0.
var feeding=0.
var climb=0.
var climb_from=Vector3.ZERO
var climb_to=Vector3.ZERO
var held_e=false
var puffs=[]
var fires=[]
var graze=1.             # what one of many enemy rounds does to a truck, against a crash
var obstacles=[]
var bins={}              # the same circles, sorted into 16 m squares
var dyed={}
var clear_glass
var hot
var char_cache={}
var rider
var rng=RandomNumberGenerator.new()

func land():
 return ctx.lowland

func start():
 rng.seed=19
 trucks=[]
 puffs=[]
 fires=[]
 me=null
 seat=0
 bed=false
 gunner=0
 carried=null
 chase=false
 crossing=0.
 climb=0.
 clear_glass=StandardMaterial3D.new()
 clear_glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
 clear_glass.albedo_color=Color("a5d6e23a")
 clear_glass.roughness=.12
 clear_glass.metallic_specular=.8
 clear_glass.cull_mode=BaseMaterial3D.CULL_DISABLED
 chart()
 for row in land().map.parked: trucks.append(create(row[0],row[1],row[2]))

func stop():
 trucks=[]
 puffs=[]
 fires=[]
 me=null
 seat=0
 gunner=0
 bed=false
 carried=null
 rider=null

# Everything solid on the map as circles, the way the original trucks see trees.
func chart():
 obstacles=[]
 for q in land().pads:
  if q.size()<4:
   obstacles.append([q[0],maxf(.18,q[1]*.8)])
   continue
  var half=q[5]
  var scale=q[3].basis.x.length()
  var step=.5/scale
  var nx=maxi(1,ceili(half.x*2./step))
  var nz=maxi(1,ceili(half.y*2./step))
  for i in nx+1:
   for j in nz+1:
    if i>0 and i<nx and j>0 and j<nz: continue
    var w=q[3]*Vector3(q[4].x-half.x+half.x*2.*i/nx,0,q[4].y-half.y+half.y*2.*j/nz)
    obstacles.append([Vector2(w.x,w.z),.12])
 bins={}
 for o in obstacles: file(o)

func file(o):
 var key=Vector2i(floori(o[0].x/16.),floori(o[0].y/16.))
 if not bins.has(key): bins[key]=[]
 bins[key].append(o)

# Circles within reach of a point, up to 16 m.
func near_by(p,far):
 var out=[]
 for x in range(floori((p.x-far)/16.),floori((p.x+far)/16.)+1):
  for z in range(floori((p.y-far)/16.),floori((p.y+far)/16.)+1):
   for o in bins.get(Vector2i(x,z),[]):
    if o[0].distance_squared_to(p)<far*far: out.append(o)
 return out+land().map.trunks(p,far) if land().map.own_ground else out

# A car model in somebody's own paint: the pure green on the model is a stand-in.
func dye(e,kind,hue):
 var key=kind+hue
 if not dyed.has(key):
  var made={}
  var paint=Color(hue)
  for row in land().lib[kind]:
   var arrays=row.mesh.surface_get_arrays(0)
   var colors=arrays[Mesh.ARRAY_COLOR]
   for i in colors.size():
    var c=colors[i]
    if c.r<.02 and c.b<.02 and c.g>.5:
     var shade=c.g*(.86 if c.g<.88 else 1.)
     colors[i]=Color(paint.r*shade,paint.g*shade,paint.b*shade,c.a)
   made[row.name]=land().build(arrays[Mesh.ARRAY_VERTEX],arrays[Mesh.ARRAY_NORMAL],colors)
  dyed[key]=made
 for name in e.parts: e.parts[name].mesh.mesh=dyed[key][name]

func create(at,heading,armored,kind="wagon",hue="b23b34"):
 var k=Cars.shape(kind)
 var e=land().assemble(kind,ctx.world)
 if kind!="wagon": dye(e,kind,hue)
 var t={"root":e.root,"parts":e.parts,"armored":armored,"heading":heading,"speed":0.,"slip":0.,"spin":0.,"steer":0.,"yaw_rate":0.,"drift":0.,"wear":0.,"bent":[0.,0.,0.,0.],"hang":{},"cracks":{},"drag":0.,"front":0.,"doors":{},"hinge":{-1:0.,1:0.},"gate":false,"gate_turn":0.,"wrecked":false,"fix":0.,"air":null,"over":false,"rest":0.,"sink":0.,"lean":Vector2.ZERO,"lean_rate":Vector2.ZERO,"cool":0.,"wheels":[],"hubs":[],"loose":{},"bites":[0,0,0,0],"guns":{},"touched":{},"smoke":0.,"dust":0.,"last":Vector3.ZERO,"lights":true,"beams":[],"swing":{-1:0.,1:0.},"holes":0,"popped":false,"core":Physics.new(),"k":k,"hue":hue,"foe":false,"mud":0.,"mud_shown":-1.,"painted":[],"asleep":false,"awake":1.5,"handoff":0.,"rolling":false,"grip":0.}
 # The tires in the shared layout: nose down -x, left side +z.
 t.core.patches=k.axles.map(func(a): return Vector3(a.z,0,-a.x*.929))
 t.core.center=Vector3(k.mass.z,k.mass.y,0)
 t.core.top_speed=k.top
 t.root.position=Vector3(at.x,0,at.z)
 for name in t.parts:
  var p=t.parts[name]
  p.strain=0.
  # Own copies: packed arrays inside a dictionary are shared by reference.
  p.tris=p.tris.duplicate()
  p.rest_tris=p.tris.duplicate()
  p.hue=null
  var frame=p.pivot
  p.frame=frame
  if name in PANES:
   p.mesh.material_override=clear_glass
   land().off(p.mesh)
  if name in ARMOR and not armored: gone(p)
 if armored and kind=="wagon": gone(t.parts.bumper)
 for d in [-1,1]: t.doors[d]=true
 for i in 4:
  var hub=land().piece("hub",e.parts.frame.node)
  hub.position=k.axles[i]
  hub.scale=Vector3.ONE*k.radius/.47
  hub.rotation.y=PI if i%2==0 else 0.
  hub.hide()
  t.hubs.append(hub)
  var wheel=ctx.group(e.parts.frame.node,k.axles[i])
  var m=land().piece("tire",wheel)
  m.rotation.y=PI if i%2==0 else 0.
  m.scale=Vector3.ONE*k.radius/.47
  t.wheels.append(wheel)
 if armored and kind=="wagon":
  for d in [-1,1]:
   var g=land().assemble("mini" if d<0 else "minir",e.parts.frame.node)
   g.root.position=Vector3(d*1.14,2.14,1.66)
   var box=land().assemble("cache",e.parts.frame.node)
   box.root.position=Vector3(d*.88,DECK,.61)
   box.root.rotation.y=0. if d>0 else PI
   # The feed box hangs over the bed side of the gun.
   hot_metal(g)
   t.guns[d]={"e":g,"cache":box,"spin":0.,"belt":BELT,"heat":0.,"locked":false,"delay":0.,"flash":0.,"turn":0.,"tip":0.,"smoke":0.,"advance":0.}
   load_can(t.guns[d],-d)
 # Panels take on mud, each from its own place on the truck.
 for name in t.parts:
  var p=t.parts[name]
  if p.mesh.material_override==land().skin:
   p.mesh.material_override=land().coat(6)
   p.mesh.set_instance_shader_parameter("seat",p.pivot)
   t.painted.append(p.mesh)
 for w in t.wheels+t.hubs:
  for m in [w]+w.get_children():
   if m is MeshInstance3D and m.material_override==land().skin:
    m.material_override=land().coat(6)
    t.painted.append(m)
 # Physical hull for bodies and wheels. Bullets test the real panels instead.
 var hull=AnimatableBody3D.new()
 hull.sync_to_physics=false
 hull.collision_layer=SOLID
 hull.collision_mask=0
 t.root.add_child(hull)
 for b in boxes(t):
  var c=CollisionShape3D.new()
  c.shape=BoxShape3D.new()
  c.shape.size=b[1]
  c.position=b[0]
  hull.add_child(c)
 t.hull=hull
 for d in ([-1,1] if kind=="wagon" else []):
  var beam=SpotLight3D.new()
  t.root.add_child(beam)
  beam.position=Vector3(d*.97,1.03,-3.15)
  beam.rotation.x=-.07
  beam.spot_range=60.
  beam.spot_angle=30.
  beam.light_energy=10.
  beam.light_color=Color("fff0d2")
  beam.shadow_enabled=true
  beam.hide()
  t.beams.append(beam)
 t.pad=[Vector2.ZERO,k.pad[0],Transform3D.IDENTITY,Transform3D.IDENTITY,k.pad[1],k.pad[2]]
 land().pads.append(t.pad)
 t.root.transform=pose(t,t.root.position,heading)
 follow_pad(t)
 return t

func hot_metal(g):
 var m=land().skin.duplicate()
 g.parts.rotor.mesh.material_override=m

func boxes(t):
 var k=t.k
 if k.kind!="wagon":
  var tall=k.belt-k.sill
  var out=[[Vector3(0,k.sill+tall*.5,(k.nose+k.scuttle+t.front)*.5),Vector3(k.wide*1.9,tall,k.scuttle-k.nose-t.front)],[Vector3(0,k.sill+tall*.5,(k.scuttle+k.tail)*.5),Vector3(k.wide*1.9,tall*(1. if k.kind!="ute" else .5),k.tail-k.scuttle)]]
  out.append([Vector3(0,(k.belt+k.roof)*.5,(k.cab[0]+k.cab[1])*.5),Vector3(k.wide*1.6,k.roof-k.belt,k.cab[1]-k.cab[0])])
  return out
 return [[Vector3(0,.95,-2.2+t.front*.5),Vector3(2.5,.8,1.5-t.front)],[Vector3(0,1.,-.75),Vector3(2.5,.8,1.4)],[Vector3(0,1.8,-.62),Vector3(2.2,.8,1.3)],[Vector3(0,.78,1.7),Vector3(2.5,.44,3.4)],[Vector3(-1.19,1.25,1.7),Vector3(.18,.6,3.4)],[Vector3(1.19,1.25,1.7),Vector3(.18,.6,3.4)]]

func gone(p):
 p.lost=true
 if is_instance_valid(p.node): p.node.hide()

func alive(p):
 return not p.lost and is_instance_valid(p.mesh) and p.mesh.is_visible_in_tree()

func follow_pad(t):
 var g=t.root.global_transform
 var flat=Transform3D(Basis(Vector3.UP,t.heading),Vector3(g.origin.x,0,g.origin.z))
 if t.over or t.air: flat.origin=(g*t.k.mass)*Vector3(1,0,1)
 t.pad[0]=Vector2(flat.origin.x,flat.origin.z)
 t.pad[2]=flat.affine_inverse()
 t.pad[3]=flat
 # While the player stands on or sits in it, it must not push the player out.
 var use=me==t and (bed or seat or gunner)
 t.pad[1]=-99. if use or t.asleep else t.k.pad[0]

# ---------------------------------------------------------------- terrain pose

func ahead(h):
 return Vector3(-sin(h),0,-cos(h))

func pose(t,p,h):
 var f=ahead(h)
 var r=Vector3(cos(h),0,-sin(h))
 var y=[]
 var axles=t.k.axles
 for a in axles: y.append(land().height(p+r*a.x-f*a.z))
 var slope=(y[2]+y[3]-y[0]-y[1])/(2.*(axles[2].z-axles[0].z))
 var bank=(y[1]+y[3]-y[0]-y[2])/(4.*axles[1].x)
 var back=(-f+Vector3.UP*slope).normalized()
 var side=(r+Vector3.UP*bank).normalized()
 var up=back.cross(side).normalized()
 side=up.cross(back).normalized()
 p.y=(y[0]+y[1]+y[2]+y[3])*.25-(axles[0].z+axles[2].z)*.5*slope+RIDE
 return Transform3D(Basis(side,up,back),p)

func local(t,p):
 return t.root.global_transform.affine_inverse()*p

func near_box(t,p,pad=0.):
 var q=local(t,p)
 return absf(q.x)<t.k.wide-.02+pad and q.z>t.k.nose+.02+t.front-pad and q.z<t.k.tail-.02+pad and q.y>-.4 and q.y<2.6

# ---------------------------------------------------------------- driving

func drive(t,dt,throttle,turn,brake):
 if t.air:
  tumble(t,dt)
  return
 t.cool=maxf(0.,t.cool-dt)
 t.awake=maxf(0.,t.awake-dt)
 if t.over: return
 if t.wrecked:
  throttle=0.
  turn=0.
  brake=true
 # Only what the truck could reach this frame.
 var here=Vector2(t.root.position.x,t.root.position.z)
 near_things=near_by(here,7.)
 var core=t.core
 var top=core.limit(throttle,t.drag,t.loose.size())
 var steps=maxi(1,ceili(dt/.012))
 var sub=dt/steps
 var pos=t.root.position
 var h=t.heading
 var was=h
 var v=ahead(h)*t.speed+Vector3(-cos(h),0,sin(h))*t.slip
 var pull=Vector3.ZERO
 core.hills=land().map.home
 core.tidy=not t.foe
 if core.hills: core.surface=footing(t)
 for step in steps:
  var prior=v
  var before=h
  core.spin_rate=t.spin
  var next=core.steer(v,h-PI*.5,throttle,turn,brake,top,t.loose.is_empty(),t.root.basis.z.y,sub)
  v=next[0]
  h=next[1]+PI*.5
  t.steer=core.turn_input
  t.drift=core.drift
  t.yaw_rate=core.steering_yaw
  pull+=v-prior
  var v_tires=v
  t.spin*=exp(-3.5*sub)
  pos+=v*sub
  var got=bump_into(t,pos,h,v)
  pos=got[0]
  v=got[1]
  if core.hills:
   v=on_slope(t,pos,(next[1]+PI*.5)-before,v,(v_tires-prior)/sub,sub)
   if t.air: return
   face(t,h)
   # In gear or on the brake it stays where you left it, as long as the tires hold.
   if core.supported>=2 and (throttle==0. or brake) and v.length()<.5 and core.grade.length()<1.1*core.surface: v=Vector3.ZERO
 t.speed=v.dot(ahead(h))
 t.slip=v.dot(Vector3(-cos(h),0,sin(h)))
 if me==t and seat: ctx.yaw+=h-was
 t.heading=h
 if not core.hills:
  if not ride_springs(t,pos,(h-was)/steps,v,pull/maxf(dt,.001),sub,steps): return
  face(t,h)
 # Body rolls on its springs over the wheels.
 # A heavy body on soft springs: it squats, dives and leans, and takes its time.
 var soft=1. if not core.hills else 1.9
 t.lean_rate+=(-92./(1. if not core.hills else 1.7)*t.lean-(9. if not core.hills else 7.)*t.lean_rate)*dt
 t.lean_rate+=Vector2((throttle*float(absf(t.speed)<11.)-1.6*float(brake)*signf(t.speed)*minf(1.,absf(t.speed)*.3))*.45,-t.yaw_rate*t.speed*.05)*dt*6.*soft
 t.lean=(t.lean+t.lean_rate*dt).limit_length(.15)
 for i in 4:
  if t.loose.has(i): continue
  var w=t.wheels[i]
  w.position.y=move_toward(w.position.y,t.k.axles[i].y+core.stroke(shared(t.root.transform),i,floor_y if core.hills else land().height),dt*3.5)
  w.rotation.y=-t.steer*.38 if i<2 else 0.
  w.rotation.z=t.bent[i]
  w.get_child(0).rotation.x+=(t.speed+core.spinning*9.*signf(throttle))*dt/t.k.radius*(1. if i%2==0 else -1.)
 if t.parts.steer.node: t.parts.steer.node.rotation=Vector3(-.42,0,0)*0.+Vector3(0,sin(-.42),cos(-.42))*(-t.steer*1.2)
 if me==t and seat==1:
  if absf(t.speed)>3.: land().startle(12.+absf(t.speed))
 trample(t)
 t.dust-=dt
 var tar=land().map.moving and land().map.paved_at(t.root.position)
 if t.dust<=0. and (core.spinning>.25 or absf(t.slip)>(3.4 if tar else 2.4) or (absf(t.speed)>9. and not brake and not tar)):
  t.dust=.05 if absf(t.slip)>2.4 or core.spinning>.25 else .13
  for i in [2,3]:
   if not t.loose.has(i): puff(t.root.global_transform*(t.k.axles[i]*Vector3(1,.15,1)),Vector3(rng.randf_range(-.5,.5),rng.randf_range(.5,1.1),rng.randf_range(-.5,.5)),Color("b9bcc2") if tar else (Color("eef4f8") if land().map.home and land().map.paint_at(t.root.position)==9 else Color("cdb486")),.14,.62,.75,.22 if tar else .5)

# Turn a truck pose into the shared layout and back.
func shared(p):
 return Transform3D(Basis(p.basis.z,p.basis.y,-p.basis.x),p.origin)

func unshared(p):
 return Transform3D(Basis(-p.basis.z,p.basis.y,p.basis.x),p.origin)

# Springs, jumps and rolling over. False once the truck has left its wheels.
func ride_springs(t,pos,twist,v,accel,sub,steps):
 var core=t.core
 var at=shared(t.root.transform)
 var from=at.origin
 for step in steps:
  var flying=core.crest_air
  var made=core.springs(at,from.lerp(pos,float(step+1)/steps),twist,accel,sub,land().height,t.loose)
  t.handoff=maxf(0.,t.handoff-sub)
  if (flying or core.supported<4) and (t.handoff<=0. or not core.supported) and frame_hit(t,made[0],v): return false
  if flying and core.supported and core.strike>1.5:
   var w=made[0]*core.patch
   clang(w,.7,-4.)
   for i in 4: puff(w,Vector3(rng.randf_range(-1.5,1.5),rng.randf_range(.4,1.2),rng.randf_range(-1.5,1.5)),Color("cdb486"),.2,.8,.8,.5)
   if me==t: land().shake=maxf(land().shake,minf(1.,core.strike*.13))
  core.settle(made,sub)
  at=made[0]
  if core.rolled_over:
   t.root.transform=unshared(at)
   launch(t,Vector3.ZERO,Vector3.ZERO,0.,v+Vector3.UP*core.crest_velocity)
   return false
 t.root.transform=unshared(at)
 return true

# A blow can twist the body a little every time. It always points where it drives.
func face(t,h):
 var f=-t.root.basis.z
 if absf(f.y)>.93: return
 var off=angle_difference(atan2(-f.x,-f.z),h)
 if absf(off)>.0005: t.root.basis=(Basis(Vector3.UP,off)*t.root.basis).orthonormalized()

# The ground under a tire, or whatever lies on it: a rock, a log, the roof of a car.
# Only looked for where there is something to find.
var felt=[Vector3.INF,0.,0.,Vector3.UP]
func feel(p,rise):
 if felt[0]==p and felt[1]==rise: return
 felt=[p,rise,land().height(p),null]
 if near_things.is_empty(): return
 var q=PhysicsRayQueryParameters3D.create(p+Vector3.UP*rise,p+Vector3.DOWN*.45,1)
 var hit=ctx.get_world_3d().direct_space_state.intersect_ray(q)
 if hit.is_empty() or hit.position.y<felt[2]+.03: return
 var n=hit.normal if hit.normal.y>0. else -hit.normal
 if n.y<.3: return
 felt[2]=hit.position.y
 felt[3]=n
func floor_y(p,rise=.5):
 feel(p,rise)
 return felt[2]
func floor_n(p,rise=.5):
 feel(p,rise)
 if felt[3]==null: felt[3]=land().slope(p)
 return felt[3]

# What the tires stand on.
func footing(t):
 var M=land().map
 var p=t.root.position
 if M.frost!=null and M.frost.on_ice(p): return .17
 if M.paint_at(p)==9: return .8
 return 1. if M.wet(p)<=0. else .85

# One step over open country. Gives back the speed the ground leaves it.
func on_slope(t,pos,twist,v,accel,dt):
 var core=t.core
 var at=shared(t.root.transform)
 var flying=core.crest_air
 var made=core.springs_on(at,pos,twist,accel,dt,floor_y,floor_n,t.loose,v)
 v+=made[5]
 t.handoff=maxf(0.,t.handoff-dt)
 if flying and core.supported and core.strike>1.5:
  var w=made[0]*core.patch
  clang(w,.7,-4.)
  for i in 4: puff(w,Vector3(rng.randf_range(-1.5,1.5),rng.randf_range(.4,1.2),rng.randf_range(-1.5,1.5)),Color("cdb486"),.2,.8,.8,.5)
  if me==t: land().shake=maxf(land().shake,minf(1.,core.strike*.13))
 core.settle(made,dt)
 v=scuff(t,made,v)
 t.root.transform=unshared(made[0])
 if core.rolled_over: launch(t,Vector3.ZERO,Vector3.ZERO,0.,v+Vector3.UP*core.crest_velocity)
 return v

# Bumpers, sills and tail against the ground. They scrape and ride up. Only the blow
# itself does damage, and nothing gets thrown.
func scuff(t,made,v):
 var core=t.core
 var deepest=0.
 var raise=0.
 var spots=[]
 for i in 9: spots.append([Vector3([t.k.nose+.11+t.front,.3,t.k.tail-.15][i/3],minf(.5,t.k.sill-.02),(t.k.wide-.08)*(i%3-1)),0.])
 if not near_things.is_empty():
  var inv=made[0].affine_inverse()
  for o in near_things:
   if o.size()<4 or o[3]==INF: continue
   var q=inv*Vector3(o[0].x,made[0].origin.y+.5,o[0].y)
   if q.x>t.k.nose+t.front and q.x<t.k.tail and absf(q.z)<t.k.wide: spots.append([Vector3(q.x,.5,q.z),o[3]])
 for spot_ in spots:
  var point=spot_[0]
  var w=made[0]*point
  # Coming down on something it slides over the top of it.
  var rise=.14 if core.supported>2 else .42
  var under=(floor_y(w,rise) if spot_[1]==0. else spot_[1])-w.y
  if under<=0.: continue
  var n=floor_n(w,rise) if spot_[1]==0. else Vector3.UP
  var arm=made[0].basis*(point-core.center)
  var into=-(v+Vector3.UP*core.crest_velocity+core.air_spin.cross(arm)).dot(n)
  raise=maxf(raise,under*n.y*n.y)
  if into<=0.: continue
  # An off-centre blow turns the truck as much as it stops it.
  var bend=arm.cross(n)
  var give=1.+bend.x*bend.x/4.+bend.z*bend.z/5.8
  var kick=n*(into/give)
  v+=Vector3(kick.x,0,kick.z)
  core.crest_velocity+=kick.y
  core.air_spin+=Vector3(bend.x/2.4,0,bend.z/5.8)*(into/give)*.6
  v*=1.-minf(.12,into*.012)
  if into>deepest:
   deepest=into
   core.patch=point
 if raise>0.: made[0].origin.y+=minf(raise,.09)
 if deepest>6.5 and t.cool<=0.:
  t.cool=.35
  var spot=core.patch
  var n=land().slope(made[0]*spot)
  hit(t,Vector3(-spot.z,spot.y,spot.x),unshared(made[0]).basis.inverse()*n,clampf((deepest-5.)*.035,.04,.6))
  clang(made[0]*spot,.7,0.)
  if me==t: land().shake=maxf(land().shake,minf(1.,deepest*.09))
 elif deepest>2.5 and t.cool<=0.:
  t.cool=.25
  clang(made[0]*core.patch,.8,-8.)
 return v

# The body itself strikes the ground: nose into a bank, or down flat from a jump.
func frame_hit(t,made,v):
 var core=t.core
 var depth=0.
 var spot=core.patch
 for i in 6:
  var point=Vector3(t.k.nose+.11+t.front if i<3 else t.k.tail-.15,minf(.44,t.k.sill-.06),(t.k.wide-.08)*(i%3-1))
  var w=made*point
  var under=land().height(w)-w.y
  if under>depth:
   depth=under
   spot=point
 # Out in the hills every slope has bumps, so only a real crash puts it on its side.
 var soft=2.1 if land().map.home else 1.
 if depth<=0. and (not core.crest_air or core.strike<4.*soft): return false
 var normal=land().slope(made*spot)
 var motion=v+Vector3.UP*core.crest_velocity
 var impact=maxf(0.,-(motion+core.air_spin.cross(made.basis*(spot-core.center))).dot(normal))
 if depth>0.:
  if impact<=3.*soft:
   return false
 elif impact<=4.*soft or (absf(t.slip)<=6. and made.basis.y.dot(normal)>=.88): return false
 made.origin.y+=depth+.012
 t.root.transform=unshared(made)
 var at=Vector3(-spot.z,spot.y,spot.x)
 hit(t,at,t.root.global_basis.inverse()*normal,clampf((impact-2.)*.04,.05,.8))
 clang(made*spot,.7,0.)
 launch(t,at,motion.normalized(),0.,motion)
 return true

# Circles against the truck rectangle, with spin from off-centre hits.
func bump_into(t,pos,h,v):
 var k=t.k
 var inv=Basis(Vector3.UP,h).inverse()
 var flat=Vector2(pos.x,pos.z)
 var close=[]
 for o in near_things:
  if o[0].distance_squared_to(flat)<20.: close.append(o)
 for other in trucks:
  if other==t or other.asleep or other.root.position.distance_squared_to(pos)>64.: continue
  for q in other.k.dots:
   var w=other.root.global_transform*q
   close.append([Vector2(w.x,w.z),.3,other])
 for o in close:
  var off=inv*Vector3(o[0].x-pos.x,0,o[0].y-pos.z)
  var near=Vector3(clampf(off.x,-k.wide,k.wide),0,clampf(off.z,k.nose+t.front,3.95 if t.gate else k.tail))
  var gap=near-off
  var length=gap.length()
  # Right under the floor: the belly rests on it, see scuff().
  if length<.0001 and o.size()>3 and o[3]<INF: continue
  var need=o[1]+.06
  if length>=need: continue
  # High enough over it: that is a jump, not a crash.
  if o.size()>3 and (t.root.transform*(near+Vector3.UP*(.5 if t.core.supported>2 else .9))).y>=o[3]: continue
  var n=(Basis(Vector3.UP,h)*gap).normalized() if length>.0001 else -v.normalized()
  pos+=n*(need-length)
  var arm=Basis(Vector3.UP,h)*near
  var lever=arm.cross(n).y
  var other=o[2] if o.size()>2 else null
  var closing=-v.dot(n)-(t.spin+t.yaw_rate)*lever
  # On a fast road both of them are moving: only the difference counts.
  if other and land().map.moving: closing+=(ahead(other.heading)*other.speed+Vector3(-cos(other.heading),0,sin(other.heading))*other.slip).dot(n)
  if closing<=0.: continue
  var push=closing*(1.+clampf((closing-1.)*.045,0.,.36))/(1.+lever*lever/4.65)
  # A light car gives way to a heavy one.
  if other: push*=2.*other.k.weight/(k.weight+other.k.weight)*(.6 if land().map.moving else 1.)
  v+=n*push
  t.spin=clampf(t.spin+lever*push/4.65,-2.95,2.95)
  if closing>1.45 and t.cool<=0.:
   t.cool=.32
   var ln=inv*n
   var at=near+Vector3.UP*.95
   t.lean_rate+=Vector2(ln.z,-ln.x)*minf(2.1,closing*.18)
   var w=pos+arm+Vector3.UP*.95
   clang(w,clampf(.85-closing*.03,.45,.85),0.)
   land().shake=maxf(land().shake,minf(1.,closing*.09) if me==t else 0.)
   hit(t,at,ln,.052*closing+.0012*closing*closing,1.1 if other else clampf(o[1],.12,1.2))
   sparks(w,n)
   if closing>8.:
    for i in 4:
     if closing<land().map.wheel_knock(t): break
     if Vector2(k.axles[i].x-near.x,k.axles[i].z-near.z).length()<.85: lose_wheel(t,i,n)
   if other:
    var b=other
    var give=.5*k.weight/b.k.weight
    b.speed+=-n.dot(ahead(b.heading))*push*give
    b.slip+=-n.dot(Vector3(-cos(b.heading),0,sin(b.heading)))*push*give
    if b.k.kind!="wagon": b.spin=clampf(b.spin-(w-b.root.global_position).cross(n).y*push*give/4.65,-2.4,2.4)
    b.awake=1.5
    land().map.bumped(t,b,closing,w)
    hit(b,shell(b,local(b,w)),b.root.global_basis.inverse()*-n,.045*closing)
 var rim=land().map.rim(pos,2.)
 if rim:
  pos=rim[0]
  var into=v.dot(rim[1])
  if into>0.:
   v-=rim[1]*into*1.3
   if land().map.moving and into>2. and t.cool<=0.: scrape(t,rim[1],into,h)
 return [pos,v]

# Along a guard rail: sparks, and the corner that touched it gives way.
func scrape(t,n,into,h):
 t.cool=.3
 var q=Basis(Vector3.UP,h).inverse()*n
 var at=Vector3(signf(q.x)*(t.k.wide-.09),.8,(t.k.nose+.3+t.front) if q.z<0. or t.speed>3. else t.k.tail-.3)
 var w=t.root.global_transform*at
 clang(w,clampf(.85-into*.03,.45,.85),-2.)
 for i in 3: sparks(w,-n)
 if me==t: land().shake=maxf(land().shake,minf(.8,into*.07))
 hit(t,at,-q,.03*into)

# The nearest point of the bodywork to q.
func shell(t,q):
 var k=t.k
 return q.clamp(Vector3(.09-k.wide,k.sill,k.nose+.12+t.front),Vector3(k.wide-.09,k.belt+.1,k.tail-.17))

func trample(t):
 if absf(t.speed)<2.4: return
 for e in land().actors.duplicate():
  if e.dead or e.has("car") or e.get("ram",0.)>ctx.elapsed: continue
  var q=local(t,e.p)
  var wide=land().KIND[e.kind][5]
  if absf(q.x)>t.k.wide-.06+wide or q.z<t.k.nose-.03-wide+t.front or q.z>t.k.tail-.02+wide: continue
  e.ram=ctx.elapsed+.7
  var big=e.kind=="titan"
  var front=t.speed>0.
  var way=ahead(t.heading)*signf(t.speed)
  var at=Vector3(clampf(q.x,.16-t.k.wide,t.k.wide-.16),.95,t.k.nose+.12+t.front if front else t.k.tail-.17)
  var worth=absf(t.speed)*{"titan":.06,"pack":.022,"forager":.014}.get(e.kind,.012)
  hit(t,at,Vector3.BACK if front else Vector3.FORWARD,worth,.55 if big else .35)
  t.lean_rate+=Vector2(signf(t.speed),0.)*worth*2.6
  clang(e.p+Vector3.UP*.8,.67,-2.)
  land().spray(e.p+Vector3.UP*.7,way*3.+Vector3.UP,14)
  var worth_hp=absf(t.speed)*(17. if not t.armored else 23.)
  if ctx.party.wire.boss(): land().run_over(e,worth_hp,way,absf(t.speed))
  elif e.has("nid"): ctx.party.wire.ask("run_over",[e.nid,worth_hp,way,absf(t.speed)])
  t.speed*=.25 if big else .78

# ---------------------------------------------------------------- damage

# The lower the rate, the bigger the bang.
func clang(p,rate,db):
 ctx.sound.hear("crash_big" if rate<.66 else "crash_small",p,db)

func sparks(p,n):
 for i in 7: land().chip(p,(n+land().random_unit()*.8).normalized()*rng.randf_range(1.5,5.),Color("ffb24a"),rng.randf_range(.02,.05))

func trace(t,a,b,clear=false):
 if t.asleep or not is_instance_valid(t.root): return {}
 var mid=t.root.global_transform*Vector3(0,1.2,.2)
 if mid.distance_squared_to(Geometry3D.get_closest_point_to_segment(mid,a,b))>20.: return {}
 var best={}
 for name in t.parts:
  var p=t.parts[name]
  if not alive(p) or (clear and name in PANES): continue
  var h=land().trace_part(p,a,b)
  if h and (best.is_empty() or h.d<best.d):
   best=h
   best.name=name
 for i in 4:
  if t.loose.has(i): continue
  var u=t.wheels[i].global_transform.affine_inverse()*a
  var w=t.wheels[i].global_transform.affine_inverse()*b
  var big=t.k.radius/.47
  var hit_at=AABB(Vector3(-.19,-.42,-.42)*big,Vector3(.38,.84,.84)*big).intersects_segment(u,w)
  if hit_at==null: continue
  var d=u.distance_to(hit_at)
  if best.is_empty() or d<best.d: best={"d":d,"at":t.wheels[i].global_transform*hit_at,"n":(a-b).normalized(),"local":hit_at,"name":"wheel%d"%i}
 if best: best.t=t
 return best

func shot(h,s,dir):
 var part=h.name if h.name.begins_with("wheel") else h.name

 # Their fire wears a tire down slowly, or a chase would be over in a minute.
 if s.has("foe"): s={"power":s.power*land().map.plate(h.t,part)}
 if s.power<=0.:
  sparks(h.at,h.n)
  return
 shot_at(h.t,part,h.t.root.global_transform.affine_inverse()*h.at,h.t.root.global_basis.inverse()*h.n,h.t.root.global_basis.inverse()*dir,s.power)

func shot_at(t,name,at,n,way,power):
 if ctx.party.wire.mirror(t,"shot_at",[name,at,n,way,power]): return
 var h={"t":t,"name":name,"at":t.root.global_transform*at,"n":t.root.global_basis*n}
 var dir=t.root.global_basis*way
 var s={"power":power}
 sparks(h.at,h.n)
 if name not in PANES: ctx.sound.hear("step_leaves" if name.begins_with("wheel") else "hit_metal",h.at)
 if h.name.begins_with("wheel"):
  t.bites[int(h.name.substr(5))]+=.2 if land().map.moving and t.k.kind=="wagon" else (1. if s.power<40. else 3.)
  if t.k.kind!="wagon": t.bites[int(h.name.substr(5))]+=1.
  if t.bites[int(h.name.substr(5))]>=4.: lose_wheel(t,int(h.name.substr(5)),dir)
  return
 if h.name in PANES:
  shatter(t,h.name)
  return
 if t.wrecked: return
 if t.holes<70:
  t.holes+=1
  if not t.parts.has(h.name) or not is_instance_valid(t.parts[h.name].mesh): return
  var m=MeshInstance3D.new()
  m.mesh=hole_mesh()
  m.material_override=land().skin
  t.parts[h.name].mesh.add_child(land().off(m))
  m.global_transform=Transform3D(land().aim(h.n).scaled(Vector3.ONE*(.03+s.power*.00022)),h.at+h.n*.006)
 graze=.1 if land().map.moving and t.k.kind=="wagon" else 1.
 hit(t,local(t,h.at),t.root.global_basis.inverse()*dir,clampf(s.power/(1150. if t.armored else 700.),.03,.235),.05)
 graze=1.

var hole
func hole_mesh():
 if hole: return hole
 var list=[]
 for i in 7:
  var a=TAU*i/7.
  var b=TAU*(i+1)/7.
  var u=Vector3(sin(a),0,cos(a))
  var w=Vector3(sin(b),0,cos(b))
  list.append([Vector3.ZERO,u*.55,w*.55,Color("121214")])
  list.append([u*.55,u*(1.+.25*sin(i*2.6)),w*(1.+.25*sin((i+1)%7*2.6)),Color("b9bec2",.55)])
  list.append([u*.55,w*(1.+.25*sin((i+1)%7*2.6)),w*.55,Color("a4aab0",.55)])
 hole=land().faces(list)
 return hole

# Impact in truck space. normal points the way the metal is pushed.
# blunt: how wide the thing is that hit it. A bullet, a tree, a wall.
func hit(t,point,normal,energy,blunt=1.):
 if ctx.party.wire.mirror(t,"hit",[point,normal,energy,blunt]): return
 if energy<.03 or t.wrecked: return
 var power=clampf(energy,.045,.85)
 if t.armored and point.z< -2.3: power*=.45
 t.wear+=power*graze
 t.drag=minf(.34,t.drag+power*.155*graze)
 if point.z<t.k.nose+.55: t.front=minf(.52,t.front+power*.43)
 dent(t,point,normal,power,blunt)
 if blunt>=.1: knock(t,point,normal,power)
 if power>.71 and point.z<0. or t.front>.39: shatter(t,"windshield")
 for name in PANES:
  if not alive(t.parts[name]): continue
  var gap=t.parts[name].pivot.distance_to(point)
  if power>.3 and gap<1.1+power: shatter(t,name)
  elif (power>.13 and gap<1.5+power) or blunt<.1 and gap<.9: crack(t,name,point)
 for side in [-1,1]:
  if not t.doors[side]: continue
  var edge=Vector3(side*(t.k.wide-.09)+clampf(point.x-side*(t.k.wide-.09),-.05,.05),clampf(point.y,t.k.sill+.1,t.k.belt-.1),clampf(point.z,t.k.door[0],t.k.door[1]))
  t.hinge[side]+=power*(1.-smoothstep(.1,.89+power*.95,edge.distance_to(point)))
  if t.hinge[side]>=.56: lose_door(t,side)
 # The bonnet pops once the nose is pushed in.
 if t.front>.2 and not t.popped and alive(t.parts.hood):
  t.popped=true
 if t.wear>=t.k.limit: destroy(t)

# The metal gives way in front of what hit it and piles up behind: the closer to the
# blow, the further it moves. What can't go back goes up or out. All of it depends only
# on where a point lies, so panels that share an edge keep sharing it.
func dent(t,point,normal,power,blunt):
 var small=blunt<.1
 var n=normal.normalized()
 var crush=power*(.34 if small else 1.02)
 var zone=.34 if small else .55+power*1.55
 var wide=.06 if small else blunt
 var soft=.24 if small else .38+power*.62
 var deep_to=t.k.scuttle
 var top=t.k.roof
 var reach=zone+wide+soft
 for name in t.parts:
  var p=t.parts[name]
  if p.lost or not is_instance_valid(p.mesh) or name in PANES or name in ["inside","steer","seat_l","seat_r"]: continue
  var box=p.box
  box.position+=p.frame
  if not box.grow(reach).has_point(point): continue
  var now=p.tris
  var rest=p.rest_tris
  var most=0.
  var stiff=.45 if name in ARMOR or name=="frame" else 1.
  for i in now.size():
   var r=rest[i]+p.frame
   var q=r-point
   var back=q.dot(n)
   if back>zone: continue
   var aside=(q-n*back)*Vector3(1.,.62,1.)
   var gap=aside.length()
   if gap>=wide+soft: continue
   var near=1.-smoothstep(wide,wide+soft,gap)
   var u=clampf(back/zone,0.,1.)
   var give=near*pow(1.-u,1.6)
   var move=n*crush*give
   if not small:
    # Buckling: the bonnet folds up like a tent, the wings swell out to the sides.
    var wave=sin(PI*minf(1.,u*1.25+.10))*near*crush
    wave*=.62+.38*sin(r.z*8.3+r.x*2.1)
    move.y+=wave*.46*smoothstep(t.k.belt-.5,t.k.belt-.1,r.y)*(1.-absf(n.y))
    move.x+=signf(r.x)*wave*.30*smoothstep(t.k.wide-.45,t.k.wide-.1,absf(r.x))*absf(n.z)
    # No two corners alike.
    move+=Vector3(sin(r.y*9.+r.z*5.),sin(r.x*7.+r.z*6.),sin(r.x*6.+r.y*8.))*crush*give*.075
   var limit=.94 if r.z<deep_to else (.40 if r.z>0. else .24)
   if n.y< -.45 and r.y>top-.65: limit=lerpf(limit,.44,smoothstep(top-.65,top,r.y))
   now[i]=rest[i]+(now[i]-rest[i]+move*stiff).limit_length(limit)
   most=maxf(most,maxf(give,near*.4))
  if most<.01: continue
  p.tris=now
  p.strain+=most*power*stiff
  t.touched[name]=true

# Crooked wheels, and trim that hangs on by its last bolt before it goes.
func knock(t,point,normal,power):
 for i in 4:
  var a=t.k.axles[i]
  var d=Vector2(a.x-point.x,a.z-point.z).length()
  if d>1.5 or power<.12: continue
  var side=-1. if i%2==0 else 1.
  t.bent[i]=clampf(t.bent[i]+side*(1.-d/1.6)*power*.42*(1. if absf(normal.x)<.6 else -1.),-.24,.24)
 for name in LOOSE:
  var p=t.parts.get(name)
  if p==null or p.lost or not is_instance_valid(p.node) or t.hang.has(name): continue
  if p.strain<LOOSE[name]*.5: continue
  var s=signf(point.x) if absf(point.x)>.15 else (1. if int(p.strain*100.)%2 else -1.)
  match name:
   "bumper","rbumper","ram": t.hang[name]=Vector3(0,0,-s*.13)
   "mirror_l","mirror_r": t.hang[name]=Vector3(.5,0,.35*(1. if name.ends_with("r") else -1.))
   "lamp_l","lamp_r","tail_l","tail_r": t.hang[name]=Vector3(.28,0,.15*s)

# Loose things rattle.
func rattle(t):
 var shake=minf(1.,absf(t.speed)*.09)
 for name in t.hang:
  var p=t.parts[name]
  if p.lost or not is_instance_valid(p.node): continue
  var k=ctx.elapsed*21.+p.pivot.x*7.
  p.node.rotation=t.hang[name]*(1.+.35*shake*sin(k))+Vector3(.03*sin(k*1.3),0,.02*sin(k*.9))*shake
  p.node.position=p.pivot+Vector3.DOWN*(.05 if name in ["bumper","rbumper","ram"] else .02)

# A star in the glass. The second one in the same pane takes it out.
func crack(t,name,point):
 var p=t.parts[name]
 if t.cracks.has(name):
  if t.cracks[name]>=(3 if name in ["windshield","rearglass"] else 2):
   shatter(t,name)
   return
  t.cracks[name]+=1
 else: t.cracks[name]=1
 var big=0
 var size=0.
 for i in range(0,p.tris.size(),3):
  var a=(p.tris[i+1]-p.tris[i]).cross(p.tris[i+2]-p.tris[i]).length()
  if a>size:
   size=a
   big=i
 var o=p.tris[big]
 var n=(p.tris[big+1]-o).cross(p.tris[big+2]-o).normalized()
 var box=p.box
 var at=(point-p.pivot).clamp(box.position+box.size*.15,box.end-box.size*.15)
 at-=n*(at-o).dot(n)
 var u=n.cross(Vector3.UP if absf(n.y)<.8 else Vector3.RIGHT).normalized()
 var w=n.cross(u)
 var list=[]
 var seed_=t.cracks[name]*2.7+at.x*9.
 var tint=Color("e9f4f6",.97)
 var rim=[]
 for i in 9:
  var ang=i*TAU/9.+.45*sin(seed_+i*2.1)
  var from=at
  var far=.16+.22*absf(sin(seed_*1.7+i*3.3))
  for j in 3:
   ang+=.28*sin(seed_*3.+i+j*4.)
   var to=from+(u*cos(ang)+w*sin(ang))*far
   if not box.grow(-.02).has_point(to-n*(to-o).dot(n)): break
   var side=n.cross(to-from).normalized()*(.0065-.0018*j)
   for e in [n*.012,-n*.012]:
    list.append([from-side+e,from+side+e,to+side*.6+e,tint])
    list.append([from-side+e,to+side*.6+e,to-side*.6+e,tint])
    list.append([from+side+e,from-side+e,to+side*.6+e,tint])
    list.append([to+side*.6+e,from-side+e,to-side*.6+e,tint])
   if j==0: rim.append(from.lerp(to,.55))
   from=to
 for i in rim.size():
  var a=rim[i]
  var b=rim[(i+1)%rim.size()]
  if a.distance_to(b)>.3: continue
  var side=n.cross(b-a).normalized()*.004
  for e in [n*.012,-n*.012]:
   list.append([a-side+e,a+side+e,b+side+e,tint])
   list.append([a+side+e,a-side+e,b+side+e,tint])
 if list.is_empty(): return
 var m=MeshInstance3D.new()
 m.mesh=land().faces(list)
 m.material_override=land().skin
 m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 p.mesh.add_child(m)
 ctx.sound.hear("glass",p.mesh.global_transform*at,-10.,1.6)

# Meshes rebuild once per frame however many pellets landed.
func flush(t):
 if t.touched.is_empty(): return
 for name in t.touched:
  var p=t.parts[name]
  if p.lost or not is_instance_valid(p.mesh): continue
  if p.hue==null: p.hue=p.mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
  var normals=PackedVector3Array()
  normals.resize(p.tris.size())
  var hue=p.hue.duplicate()
  for i in range(0,p.tris.size(),3):
   var n=(p.tris[i+1]-p.tris[i]).cross(p.tris[i+2]-p.tris[i]).normalized()
   var c=hue[i]
   if c.a>.02:
    var a=c.a
    # Only where the metal is creased: shade in the fold, and the paint off its edge.
    var n0=(p.rest_tris[i+1]-p.rest_tris[i]).cross(p.rest_tris[i+2]-p.rest_tris[i]).normalized()
    var crease=1.-n.dot(n0)
    var bent=(p.tris[i]-p.rest_tris[i]).length()
    var luck=fposmod(sin(p.rest_tris[i].x*91.7+p.rest_tris[i].z*47.3+p.rest_tris[i].y*73.1)*437.5,1.)
    c=c.darkened(minf(.22,crease*.30))
    if bent>.06 and crease>.07:
     if luck>.80: c=c.lerp(Color("9a958e"),.8)
     elif luck<.09 and crease>.3: c=Color("6b3c2b")
    c.a=a
   for j in 3:
    normals[i+j]=n
    hue[i+j]=c
  p.mesh.mesh=land().build(p.tris,normals,hue)
  p.box=p.mesh.mesh.get_aabb()
  if LOOSE.has(name) and p.strain>LOOSE[name]: tear(t,name,2.)
 t.touched={}

# Part leaves the truck as its own body.
func tear(t,name,force,way=Vector3.ZERO):
 var p=t.parts[name]
 if p.lost or not is_instance_valid(p.node): return null
 p.lost=true
 var at=p.mesh.global_transform
 var body=RigidBody3D.new()
 body.collision_layer=land().BODIES
 body.collision_mask=1
 body.continuous_cd=true
 body.angular_damp=1.2
 body.mass=12.
 ctx.world.add_child(body)
 var mid=p.box.get_center()
 body.global_transform=Transform3D(at.basis.orthonormalized(),at*mid)
 var c=CollisionShape3D.new()
 c.shape=BoxShape3D.new()
 c.shape.size=(p.box.size*.9).max(Vector3.ONE*.06)
 body.add_child(c)
 p.mesh.reparent(body)
 # Doors keep their glass and plate only if those were already gone.
 p.node.queue_free()
 var out=(t.root.global_basis*Vector3(signf(p.pivot.x)*float(absf(p.pivot.x)>.3),.7,signf(p.pivot.z-.2)*.4)).normalized()+way
 body.linear_velocity=ahead(t.heading)*t.speed*.55+out*(force+rng.randf())
 body.angular_velocity=land().random_unit()*(2.+force)
 land().gibs.append([body,-15.])
 body.set_meta("made","metal")
 ctx.sound.hear("panel",body.global_position,2.)
 return body

func lose_door(t,side):
 if not t.doors[side]: return
 t.doors[side]=false
 var s="l" if side<0 else "r"
 if alive(t.parts["glass_"+s]): shatter(t,"glass_"+s)
 var plate=t.parts["plate_"+s]
 if not plate.lost: tear(t,"plate_"+s,2.4)
 tear(t,"door_"+s,2.6)

func shatter(t,name):
 var p=t.parts[name]
 if p.lost or not is_instance_valid(p.mesh): return
 var c=p.mesh.global_transform*p.box.get_center()
 var wide=p.box.size
 for i in 16: land().chip(p.mesh.global_transform*(p.box.position+wide*Vector3(rng.randf(),rng.randf(),rng.randf())),land().random_unit()*2.+Vector3.UP*.8+ahead(t.heading)*t.speed*.4,Color("bfe4ec"),rng.randf_range(.02,.055))
 gone(p)
 ctx.sound.hear("glass",c)

func lose_wheel(t,i,dir):
 if t.loose.has(i): return
 if ctx.party.wire.mirror(t,"lose_wheel",[i,dir]): return
 var w=t.wheels[i]
 var side=-1. if i%2==0 else 1.
 var out=t.root.global_basis.x*side
 var body=RigidBody3D.new()
 body.collision_layer=land().BODIES
 body.collision_mask=1
 body.mass=19.
 body.continuous_cd=true
 body.linear_damp=.5
 body.angular_damp=.8
 ctx.world.add_child(body)
 body.global_transform=Transform3D(t.root.global_basis.orthonormalized(),w.global_position+out*.5+Vector3.UP*.15)
 var c=CollisionShape3D.new()
 c.shape=CylinderShape3D.new()
 c.shape.radius=t.k.radius-.01
 c.shape.height=.34
 c.rotation.z=PI*.5
 body.add_child(c)
 w.reparent(body,false)
 w.transform=Transform3D.IDENTITY
 body.linear_velocity=ahead(t.heading)*t.speed*.72+out*3.4+Vector3.UP*2.6+dir*.6
 body.angular_velocity=t.root.global_basis.x*(-t.speed*1.8)+Vector3.UP*side
 t.loose[i]=body
 t.awake=2.5
 t.bites[i]=0
 t.hubs[i].show()
 if not land().map.moving or t.k.kind=="wagon": t.speed*=.43
 land().map.wheel_gone(t,i)
 body.set_meta("made","wheel")
 land().gibs.append([body,-1e6])
 ctx.sound.hear("wheel_off",body.global_position)
 if me==t or (t.root.position.distance_to(ctx.origin)<12. and t.k.kind=="wagon"): ctx.say(CORNERS[i]+" WHEEL LOST",2.)

# Pack hunters worry at the tires of an occupied truck.
func bite(t,p):
 if ctx.party.wire.mirror(t,"bite",[p]): return
 var best=-1
 var d=INF
 for i in 4:
  if t.loose.has(i): continue
  var far=t.wheels[i].global_position.distance_to(p)
  if far<d:
   d=far
   best=i
 if best<0: return
 t.bites[best]+=1
 ctx.sound.hear("bite",t.wheels[best].global_position,2.,.9)
 ctx.sound.hear("panel",t.wheels[best].global_position,-4.)
 if t.bites[best]>=4: lose_wheel(t,best,Vector3.ZERO)
 else: ctx.say("%s TIRE   %d / 4"%[CORNERS[best],4-t.bites[best]],.9)

# ---------------------------------------------------------------- rolling

func rammed(t,from,way):
 if ctx.party.wire.mirror(t,"rammed",[from,way]): return
 if t.air: return
 var q=local(t,from+Vector3.UP*.95)
 var at=shell(t,q)
 # Same numbers as the original: a flat out Titan sends it properly flying.
 var closing=clampf(19.-(ahead(t.heading)*t.speed).dot(way),8.,30.)
 hit(t,at,t.root.global_basis.inverse()*way,closing*.036)
 var aboard=me==t and (bed or gunner!=0)
 launch(t,at,way,closing)
 clang(t.root.global_transform*at,.49,3.)
 ctx.sound.hear("ram",t.root.global_transform*at,3.)
 for i in 8: puff(t.root.global_transform*at,land().random_unit()*3.+Vector3.UP*1.5,Color("cdb486"),.25,.9,.8,.55)
 if aboard:
  leave(true)
  land().fling((way+t.root.global_basis.x*signf(at.x)*.3).normalized(),15.,11.)
  land().wound(18.,Vector3.ZERO)

func launch(t,at,way,closing,motion=null):
 if not ctx.party.wire.drives(t): return
 t.rolling=motion!=null
 t.grip=0.
 var body=RigidBody3D.new()
 body.mass=t.k.weight
 body.set_meta("truck",true)
 body.collision_layer=0
 body.collision_mask=1
 body.continuous_cd=true
 body.angular_damp=.36
 body.linear_damp=.12
 body.gravity_scale=1.85
 body.physics_material_override=PhysicsMaterial.new()
 body.physics_material_override.friction=.8
 body.physics_material_override.bounce=.1
 body.center_of_mass_mode=RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
 body.center_of_mass=t.k.mass
 body.inertia=Vector3(10500,9100,6500)*(1. if t.k.kind=="wagon" else t.k.weight/3000.)
 ctx.world.add_child(body)
 body.global_transform=t.root.global_transform.orthonormalized()
 for b in boxes(t):
  var c=CollisionShape3D.new()
  c.shape=BoxShape3D.new()
  c.shape.size=b[1]
  c.position=b[0]
  body.add_child(c)
 for i in 4:
  if t.loose.has(i): continue
  var c=CollisionShape3D.new()
  c.shape=SphereShape3D.new()
  c.shape.radius=t.k.radius-.01
  c.position=t.k.axles[i]
  body.add_child(c)
 body.linear_velocity=ahead(t.heading)*t.speed+Vector3(-cos(t.heading),0,sin(t.heading))*t.slip
 var push=way*closing*.67+Vector3.UP*clampf(closing*.61,8.,13.)
 body.linear_velocity+=push
 var twist=(at-t.k.mass).cross(t.root.global_basis.inverse()*push*t.k.weight)
 body.angular_velocity=t.root.global_basis*(twist/body.inertia)+Vector3.UP*t.spin
 if motion!=null:
  # Coming off the springs: keep the motion it has, add no kick of its own.
  body.gravity_scale=Physics.GRAVITY/float(ProjectSettings.get_setting("physics/3d/default_gravity"))
  body.linear_velocity=motion
  body.angular_velocity=t.core.air_spin+Vector3.UP*(t.core.steering_yaw+t.spin)
 t.core.reset()
 body.angular_velocity=body.angular_velocity.limit_length(9.)
 t.air=body
 t.last=body.linear_velocity
 t.rest=0.
 t.speed=0.
 t.slip=0.
 t.spin=0.
 t.lean=Vector2.ZERO

func tumble(t,dt):
 var b=t.air
 t.root.global_transform=b.global_transform
 var axis=-t.root.global_basis.z
 if absf(axis.y)<.96:
  var h=atan2(-axis.x,-axis.z)
  if me==t and seat: ctx.yaw+=angle_difference(t.heading,h)
  t.heading=h
 # Wedged between trees the solver can fire it into the sky. Keep it earthly.
 if b.linear_velocity.y>14. or b.linear_velocity.length()>27.: b.linear_velocity=Vector3(b.linear_velocity.x,minf(b.linear_velocity.y,13.5),b.linear_velocity.z).limit_length(26.)
 if b.angular_velocity.length()>10.: b.angular_velocity=b.angular_velocity.limit_length(9.6)
 # A sharp change in speed is a landing. Fold the corner that is lowest.
 var jolt=b.linear_velocity-t.last
 t.last=b.linear_velocity
 t.cool=maxf(0.,t.cool-dt)
 if jolt.length()>2.6 and t.cool<=0. and not t.wrecked:
  t.cool=.16
  var low=null
  var deep=INF
  var K=t.k
  var mid=(K.cab[0]+K.cab[1])*.5
  for x in [.12-K.wide,K.wide-.12]:
   for z in [K.nose+.17,mid,K.tail-.22]:
    for y in [K.sill,K.belt,K.roof]:
     if y==K.roof and z!=mid: continue
     var w=t.root.global_transform*Vector3(x,y,z)
     var gap=w.y-land().height(w)
     if gap<deep:
      deep=gap
      low=Vector3(x,y,z)
  var n=t.root.global_basis.inverse()*jolt.normalized()
  var power=clampf((jolt.length()-2.)*.072,.05,.85)
  if low.y<=t.k.sill+.1 and n.y>.65: power*=.25
  hit(t,low,n,power)
  clang(t.root.global_transform*low,.7,0.)
  for i in 5: puff(t.root.global_transform*low,Vector3(rng.randf_range(-2,2),rng.randf_range(.5,1.8),rng.randf_range(-2,2)),Color("cdb486"),.25,.9,.8,.5)
  if me==t and seat: land().shake=1.
 var rim=land().map.rim(b.position,2.)
 if rim:
  var n=rim[1]
  if b.linear_velocity.dot(n)>0.: b.linear_velocity-=n*b.linear_velocity.dot(n)*1.4
 # Down on its tires and still moving: hand it back to the springs and drive on.
 if t.rolling and not t.wrecked and b.get_contact_count()+int(b.linear_velocity.y>-1.)>0:
  var count=t.core.standing(shared(t.root.transform),b.angular_velocity,land().height,t.loose)
  t.grip=t.grip+dt if count>=2 else 0.
  if t.grip>=(.045 if count>=3 else .09):
   t.core.supported=count
   t.core.crest_air=false
   t.core.crest_velocity=b.linear_velocity.y
   t.core.steering_yaw=b.angular_velocity.y
   t.core.air_spin=b.angular_velocity.slide(Vector3.UP)
   t.handoff=.12
   t.speed=b.linear_velocity.dot(ahead(t.heading))
   t.slip=b.linear_velocity.dot(Vector3(-cos(t.heading),0,sin(t.heading)))
   t.root.transform=t.root.transform.orthonormalized()
   t.awake=1.5
   b.queue_free()
   t.air=null
   return
 var slow=b.linear_velocity.length()<.7 and b.angular_velocity.length()<.5
 t.rest=t.rest+dt if slow else 0.
 if t.rest<.4: return
 t.over=t.root.global_basis.y.y<.6
 b.queue_free()
 t.air=null
 t.core.reset()
 t.awake=1.5
 if not t.over: t.root.transform=pose(t,t.root.position,t.heading)

# ---------------------------------------------------------------- wreck and repair

func destroy(t):
 if t.wrecked: return
 land().map.car_gone(t)
 t.wrecked=true
 flush(t)
 var middle=t.root.global_transform*Vector3(0,t.k.mass.y,-.55)
 var aboard=me==t
 for name in PANES: shatter(t,name)
 for side in [-1,1]: lose_door(t,side)
 var motion=ahead(t.heading)*t.speed
 for i in 4:
  if t.loose.has(i): continue
  lose_wheel(t,i,Vector3.ZERO)
  var w=t.loose[i]
  w.linear_velocity=(w.global_position-middle).normalized()*9.+Vector3.UP*(8.+i)+motion*.5
  w.angular_velocity=Vector3(10.-i,5.*i,16.)
 for name in ["roof","hood","bumper","lamp_l","lamp_r","mirror_l","mirror_r"]:
  var b=tear(t,name,3.)
  if b and name in ["roof","hood"]: b.linear_velocity=Vector3(rng.randf_range(-2,2),9. if name=="hood" else 12.,rng.randf_range(-2,2))+motion*.5
 for g in t.guns.values():
  g.e.root.hide()
  g.cache.root.hide()
 for name in t.parts:
  var p=t.parts[name]
  if p.lost or not is_instance_valid(p.mesh) or name in PANES: continue
  char_part(p)
 t.speed=0.
 t.slip=0.
 t.spin=0.
 for beam in t.beams: beam.hide()
 if aboard:
  leave(true)
  land().fling(ahead(t.heading).cross(Vector3.UP),17.,9.)
  land().wound(400.,Vector3.ZERO)
 explode(middle,8.5,260.,true)
 var flame=land().off(land().piece("flame",t.parts.frame.node))
 flame.position=Vector3(0,t.k.belt-.3,t.k.nose+1.1)
 flame.scale=Vector3.ONE*1.5
 fires.append([flame,24.,t])
 if t.k.kind=="wagon": ctx.say(("ARMORED" if t.armored else "CLASSIC")+" DESTROYED   /   HOLD H NEAR WRECK",3.5)

# Burnt metal: soot with patches of raw rust, picked face by face.
func char_part(p):
 var arrays=p.mesh.mesh.surface_get_arrays(0)
 var hue=arrays[Mesh.ARRAY_COLOR]
 for i in range(0,hue.size(),3):
  var v=arrays[Mesh.ARRAY_VERTEX][i]
  var ash=.5+.5*sin(v.x*7.+v.z*5.3)*sin(v.y*9.+v.z*3.1)
  var c=Color("191716").lerp(Color("33302d"),ash)
  if ash>.72: c=Color("7a3f22").lerp(Color("4c2a1c"),fposmod(i*.37,1.))
  c.a=1.
  for j in 3: hue[i+j]=c
 p.hue=hue
 p.mesh.mesh=land().build(p.tris,arrays[Mesh.ARRAY_NORMAL],hue)
 for n in p.mesh.get_children(): n.queue_free()

func explode(at,radius,power,wreck=false):
 ctx.sound.blast(at,radius,wreck)
 for i in 16: puff(at+land().random_unit()*.8,land().random_unit()*rng.randf_range(2.,6.)+Vector3.UP*2.,[Color("ffe08a"),Color("ff9a35"),Color("e8542a")][i%3],.5,1.9,.55,1.,true)
 for i in 16: puff(at+land().random_unit(),land().random_unit()*rng.randf_range(.8,2.6)+Vector3.UP*2.4,Color("2b2928"),.7,2.6,2.4,.85)
 for i in 26: land().chip(at,land().random_unit()*rng.randf_range(4.,11.)+Vector3.UP*4.,Color("2a2a2c") if i%2 else Color("ffab3d"),rng.randf_range(.04,.12))
 var flash=OmniLight3D.new()
 flash.light_color=Color("ffb458")
 flash.omni_range=24.
 flash.light_energy=14.
 ctx.world.add_child(flash)
 flash.position=at+Vector3.UP
 flash.create_tween().tween_property(flash,"light_energy",0.,.45)
 flash.create_tween().tween_callback(flash.queue_free).set_delay(.5)
 var boss=ctx.party.wire.boss()
 if boss: land().startle(60.,at)
 for e in land().actors.duplicate():
  if e.dead or not boss: continue
  var d=e.p.distance_to(at)
  if d>radius: continue
  var force=power*pow(1.-d/radius,1.4)
  var way=((e.p-at)*Vector3(1,0,1)).normalized()
  e.hp-=force
  e.fear=9.
  if force>90.:
   for name in e.parts.keys():
    if (name.begins_with("leg") or name.begins_with("arm")) and rng.randf()<.4: land().sever(e,name,way)
  if e.hp<=0. and not e.dead: land().kill(e,way)
  elif not e.dead: e.push=way*4.
 var gap=ctx.origin.distance_to(at)
 if gap<radius and land().down<=0.:
  var strength=pow(1.-gap/radius,1.2)
  # A car going up next to yours shakes you, it does not pull you out of the seat.
  if land().map.moving and in_cab(): strength*=.3
  elif strength>.12: land().fling(((ctx.origin-at)*Vector3(1,0,1)).normalized(),6.+strength*10.,5.+strength*10.)
  land().wound(110.*strength,Vector3.ZERO)
 land().shake=maxf(land().shake,1.-gap/40.)
 for t in trucks:
  if t.wrecked or t.asleep: continue
  var q=local(t,at)
  var near=shell(t,q)
  if q.distance_to(near)<radius*.6 and (boss or ctx.party.wire.depth>0): hit(t,near,(near-q).normalized() if q.distance_to(near)>.05 else Vector3.UP,.7*(1.-q.distance_to(near)/(radius*.6)))

func fixable(t):
 if t.k.kind!="wagon": return false
 if me or carried or t.air or t.over or ctx.vertical!=0. or land().arms.loading>0.: return false
 if not t.wrecked and t.wear<=0. and t.doors[-1] and t.doors[1] and alive(t.parts.windshield): return false
 return near_box(t,ctx.origin+Vector3.UP*.85,1.3)

func rebuild(t):
 if ctx.party.wire.mirror(t,"rebuild",[]): return
 var spot=t.root.position
 var keep={}
 for i in t.loose: keep[i]=t.loose[i]
 var wheels=t.wheels
 var guns={}
 for d in t.guns: guns[d]=t.guns[d].belt
 land().pads.erase(t.pad)
 fires=fires.filter(func(f): return f[2]!=t)
 t.root.queue_free()
 var fresh=create(spot,t.heading,t.armored,t.k.kind,t.hue)
 for i in keep:
  fresh.wheels[i].queue_free()
  fresh.wheels[i]=wheels[i]
  fresh.loose[i]=keep[i]
  fresh.hubs[i].show()
 for d in guns: fresh.guns[d].belt=guns[d]
 trucks[trucks.find(t)]=fresh
 ctx.sound.hear("gate",fresh.root.position+Vector3.UP)
 ctx.sound.own("job")
 ctx.say("BODY RESTORED   /   %d WHEELS MISSING"%keep.size(),2.5)

# A car for the chase takes over place i in the list, fresh out of the shop.
func wake(t,kind,hue,at,heading,speed,foe):
 if ctx.party.wire.mirror(t,"wake",[kind,hue,at,heading,speed,foe]): return
 var i=trucks.find(t)
 scrap(t)
 var c=create(at,heading,false,kind,hue)
 c.foe=foe
 c.speed=speed
 c.name=i
 if foe:
  for name in ARMOR:
   var p=c.parts[name]
   if name!="cage" or kind=="ute":
    p.lost=false
    p.node.show()
 trucks[i]=c
 land().map.woken(c)

# Off the road and out of the way until it is needed again.
func rest(t):
 if ctx.party.wire.mirror(t,"rest",[]): return
 land().map.clear_crew(t)
 t.asleep=true
 t.root.hide()
 t.hull.collision_layer=0
 follow_pad(t)
 if t.air:
  t.air.queue_free()
  t.air=null
 for b in t.loose.values():
  if is_instance_valid(b): b.queue_free()

# A truck left somewhere, wrecked or not, stands in the garage again.
func recall(t,at,heading):
 if ctx.party.wire.mirror(t,"recall",[at,heading]): return
 if me==t: leave(true)
 var i=trucks.find(t)
 scrap(t)
 trucks[i]=create(at,heading,t.armored,t.k.kind,t.hue)

func scrap(t):
 land().map.clear_crew(t)
 for b in t.loose.values():
  if is_instance_valid(b): b.queue_free()
 if t.air: t.air.queue_free()
 land().pads.erase(t.pad)
 fires=fires.filter(func(f): return not is_same(f[2],t))
 t.root.queue_free()

func reset():
 if me: leave(true)
 drop()
 for t in trucks:
  for b in t.loose.values():
   if is_instance_valid(b): b.queue_free()
  if t.air: t.air.queue_free()
  land().pads.erase(t.pad)
  t.root.queue_free()
 fires=[]
 trucks=[]
 for row in land().map.parked: trucks.append(create(row[0],row[1],row[2]))

# ---------------------------------------------------------------- smoke

func puff(at,v,color,from,to,life,alpha,glow=false):
 var n
 for p in puffs:
  if not p[0].visible:
   n=p
   break
 if n==null:
  if puffs.size()>110: return
  var m=MeshInstance3D.new()
  m.mesh=land().lib.puff[0].mesh
  var mat=StandardMaterial3D.new()
  mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
  mat.roughness=1.
  mat.metallic_specular=0.
  m.material_override=mat
  ctx.world.add_child(land().off(m))
  n=[m]
  n.resize(8)
  puffs.append(n)
 n[1]=v
 n[2]=0.
 n[3]=life*rng.randf_range(.8,1.2)
 n[4]=from
 n[5]=to
 n[6]=color
 n[7]=alpha
 n[0].material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED if glow else BaseMaterial3D.SHADING_MODE_PER_PIXEL
 n[0].position=at
 n[0].rotation=land().random_unit()*3.
 n[0].scale=Vector3.ONE*from
 n[0].show()

func drift_smoke(dt):
 for p in puffs:
  if not p[0].visible: continue
  p[2]+=dt
  var u=p[2]/p[3]
  if u>=1.:
   p[0].hide()
   continue
  p[1]*=exp(-dt*2.2)
  p[1].y+=dt*.9
  p[0].position+=p[1]*dt
  p[0].scale=Vector3.ONE*lerpf(p[4],p[5],sqrt(u))
  var c=p[6]
  c.a=p[7]*(1.-smoothstep(.35,1.,u))
  p[0].material_override.albedo_color=c

# ---------------------------------------------------------------- the player

# The left hand stays on the wheel, the other one shoots.
func draw_gun(dt):
 var may=seat and crossing<=0. and land().map.gun_at_wheel() and land().limbs.arms()>0
 var A=land().arms
 var want=may and not ctx.party.overlay and (ctx.party.mouse_down(MOUSE_BUTTON_RIGHT) or ctx.party.mouse_down(MOUSE_BUTTON_LEFT) or A.loading>0.)
 if want: bring_up()
 elif seat==-1 and may and not chase: gun_up=.1
 else: gun_up=maxf(0.,gun_up-dt)
 if not may: gun_up=0.
 var turn=wrapf(ctx.yaw-me.heading,-PI,PI)*seat if me else 0.
 var far=maxf(smoothstep(.45,1.2,turn),smoothstep(1.9,2.5,-turn)) if gun_up>0. and may else 0.
 if seat==-1 and not land().map.gun_at_wheel(): far=0.
 leaning=lerpf(leaning,far,1.-exp(-dt*9.))
 if leaning<.002: leaning=0.

func bring_up():
 if gun_up<=0.:
  land().arms.raise=.55
  ctx.sound.own("cloth",2.)
  if chase:
   ctx.yaw=ctx.cam.global_rotation.y
   ctx.pitch=ctx.cam.global_rotation.x+.12
 gun_up=2.4

# Where a round meets whoever sits in the cab, seen from the inside.
func cab_hit(a,b):
 var q=me.root.global_transform.affine_inverse()
 var from=q*a
 var to=q*b
 var middle=Vector3(-seat*(.56+.75*leaning),1.4,-.5)
 var at=AABB(middle-Vector3(.25,.42,.2),Vector3(.5,.9,.4)).intersects_segment(from,to)
 if at==null: return {}
 var name="body"
 if at.y>1.68: name="head"
 elif at.y<1.18: name="leg_l" if seat==1 else "leg_r"
 elif absf(at.x-middle.x)>.17: name="arm_l" if at.x<middle.x else "arm_r"
 return {"d":from.distance_to(at),"at":me.root.global_transform*at,"n":(a-b).normalized(),"name":name}

func riding():
 return me!=null and (seat!=0 or gunner!=0 or crossing>0. or climb>0.)

func in_cab():
 return me!=null and seat!=0

func can_shoot():
 return not land().map.hub and not (land().map.home and land().map.swim!=null and land().map.swim.on) and not land().kit.busy() and land().map.climbing<=0. and not land().map.riding and carried==null and land().haul.hold==null and land().limbs.carry==null and ctx.party.wire.helping<=0. and land().puppet==null and not (me and ((seat==1 and gun_up<=0.) or gunner or crossing>0. or climb>0. or feeding>0.)) and not (seat==-1 and chase and gun_up<=0.)

func action():
 if gunner: return ["release"]
 if seat: return ["exit"]
 if land().down>0.: return []
 if bed:
  var q=local(me,ctx.origin)
  if me.armored and not me.wrecked and absf(q.x)>.25:
   if q.z<1.05: return ["cache",me,signi(int(q.x*100.))]
   if q.z<2.4 and not ctx.party.wire.taken(me,2*signi(int(q.x*100.))): return ["gun",me,signi(int(q.x*100.))]
  if q.z>2.4: return ["gate",me]
  return []
 if carried:
  var t=carried[0]
  if t.air or t.over or t.wrecked: return ["blocked","FLIP TRUCK FIRST" if t.over else "REPAIR BODY FIRST"]
  for i in t.loose:
   if t.hubs[i].global_position.distance_to(ctx.origin+Vector3.UP*.5)<1.9: return ["fit",t,i]
  return ["carry"]
 var best=2.3
 var got=[]
 for t in trucks:
  if t.k.kind!="wagon": continue
  for i in t.loose:
   var d=t.loose[i].global_position.distance_to(ctx.origin+Vector3.UP*.6)
   if d<best:
    best=d
    got=["lift",t,i]
 if got: return got
 for t in trucks:
  if t.air or t.k.kind!="wagon": continue
  if t.over:
   if (t.root.global_transform*MASS).distance_to(ctx.origin)<4.4: return ["flip",t]
   continue
  if t.wrecked: continue
  var q=local(t,ctx.origin)
  if absf(q.y)>1.4: continue
  if q.z>-2.1 and q.z<.4 and absf(q.x)>1.2 and absf(q.x)<3.:
   var side=-1 if q.x>0. else 1
   if ctx.party.wire.taken(t,side): return ["taken"]
   return ["cab",t,side]
  if q.z>3.4 and q.z<5.4 and absf(q.x)<1.7: return ["gate",t]
 return []

func use():
 var a=action()
 if a.is_empty() or crossing>0. or climb>0.: return
 var why=land().limbs.refuse(a)
 if why:
  ctx.say(why,1.4)
  return
 match a[0]:
  "release": release_gun()
  "exit": step_out()
  "cab": enter(a[1],a[2])
  "gate":
   set_gate(a[1],not a[1].gate)
  "flip":
   flip(a[1])
   ctx.origin=land().slide(ctx.origin,.4)
  "lift":
   carried=[a[1],a[2]]
   var b=a[1].loose[a[2]]
   b.freeze=true
   b.collision_layer=0
   b.collision_mask=0
   land().arms.loading=0.
   ctx.sound.own("wheel_drop",-6.)
   ctx.sound.own("cloth",3.)
  "fit":
   var t=a[1]
   var mine=carried[1]
   fit_wheel(t,mine,a[2])
   carried=null
   ctx.say("WHEEL SECURED",1.6)
  "blocked": ctx.say(a[1],1.4)
  "gun":
   gunner=a[2]
   ctx.ads=0.
   land().arms.loading=0.
   ctx.recoil.clear()
   # The gun starts out over its own side of the truck.
   ctx.yaw=me.heading-gunner*.35
   ctx.pitch=-.05
   ctx.sound.own("draw")
   ctx.sound.own("cover_shut",-9.)

func set_gate(t,down):
 if ctx.party.wire.mirror(t,"set_gate",[down]): return
 t.gate=down
 ctx.sound.hear("gate",t.root.global_transform*Vector3(0,1.,3.5))

func flip(t):
 if ctx.party.wire.mirror(t,"flip",[]): return
 t.over=false
 t.root.transform=pose(t,(t.root.global_transform*t.k.mass)*Vector3(1,0,1),t.heading)
 t.erase("net")
 ctx.sound.hear("flip_truck",t.root.position+Vector3.UP)
 follow_pad(t)

func fit_wheel(t,mine,i):
 if ctx.party.wire.mirror(t,"fit_wheel",[mine,i]): return
 if not t.loose.has(mine): return
 var body=t.loose[mine]
 var wheel=t.wheels[mine]
 if i!=mine:
  t.wheels[mine]=t.wheels[i]
  t.loose[mine]=t.loose[i]
  t.wheels[i]=wheel
 t.loose.erase(i)
 t.awake=2.5
 t.bites[i]=0
 wheel.reparent(t.parts.frame.node,false)
 wheel.transform=Transform3D(Basis.IDENTITY,t.k.axles[i])
 wheel.get_child(0).rotation=Vector3(0,PI if i%2==0 else 0.,0)
 t.hubs[i].hide()
 ctx.sound.hear("wheel_on",wheel.global_position)
 body.queue_free()

func belt_full(t,side):
 if ctx.party.wire.mirror(t,"belt_full",[side]): return
 t.guns[side].belt=BELT

func drop():
 if not carried: return
 var b=carried[0].loose[carried[1]]
 b.freeze=false
 b.collision_layer=land().BODIES
 b.collision_mask=1
 b.linear_velocity=-ctx.cam.global_basis.z*1.8
 ctx.sound.own("cloth",3.)
 carried=null

func release_gun():
 if not gunner: return
 gunner=0
 feeding=0.
 ctx.recoil.clear()
 ctx.sound.own("attach_off",-4.)

func enter(t,side):
 me=t
 seat=side
 bed=false
 crossing=.72
 leaving=false
 cross_from=ctx.cam.global_transform
 chase=false
 ctx.ads=0.
 ctx.speed=Vector3.ZERO
 ctx.vertical=0.
 ctx.yaw=t.heading
 ctx.pitch=-.12
 land().arms.loading=0.
 ctx.recoil.clear()
 look=Vector2.ZERO
 orbit=t.heading
 ctx.sound.door(t,side,.62)

func door_spot(t,side):
 # Drivers leave on the left. Try the other side, then the back.
 for s in [-side,side]:
  for z in [-.8,.6,-2.]:
   var p=t.root.global_transform*Vector3(s*2.15,0,z)
   if t.over: p=(t.root.global_transform*MASS)+Vector3(cos(t.heading),0,-sin(t.heading))*s*2.7+ahead(t.heading)*-z
   p.y=land().height(p)
   var clean=land().slide(p,.4)
   if clean.distance_to(p)<.12: return p
 return t.root.global_transform*Vector3(0,0,4.6)

func step_out():
 if me.air or me.get("flying",false) or Vector2(me.speed,me.slip).length()>8. or me.core.crest_air:
  bail()
  return
 var fast=absf(me.speed)>3.
 var p=door_spot(me,seat)
 var t=me
 var way=ahead(t.heading)*t.speed
 var side=seat
 if seat==1 and (fast or t.core.crest_air): ctx.party.wire.keep(t)
 leave()
 ctx.origin=p
 ctx.origin.y=land().height(p)
 if fast:
  land().shove=way*.7
  ctx.vertical=1.6
 crossing=.4
 leaving=true
 cross_side=side
 me=t
 cross_from=ctx.cam.global_transform
 ctx.sound.door(t,side,.36)

# Out of the door at speed, or while the truck goes over and over.
func bail():
 var t=me
 var side=seat
 var g=t.root.global_transform
 var arm=Vector3(-side*1.95,1.,-.5)
 var p=g*arm
 var v=ahead(t.heading)*t.speed+Vector3(-cos(t.heading),0,sin(t.heading))*t.slip+Vector3.UP*t.core.crest_velocity
 if t.air: v=t.air.linear_velocity+t.air.angular_velocity.cross(p-g.origin)
 # Never into the ground or under the roof: the door that is up is the way out.
 var low=land().height(p)+.35
 if t.air and p.y<low: p=g*Vector3(side*1.95,1.,-.5)
 if p.y<land().height(p)+.35: p=g.origin+Vector3(cos(t.heading),0,-sin(t.heading))*-side*2.6+Vector3.UP
 p.y=maxf(p.y,land().height(p)+.15)
 if land().step.ready() and not land().step.room(p,1.2): p=door_spot(t,side)
 if side==1: ctx.party.wire.keep(t)
 leave()
 ctx.origin=p
 var out=((p-g.origin)*Vector3(1,0,1)).normalized()*2.4
 var flat=v*Vector3(1,0,1)+out
 ctx.speed=Vector3.ZERO
 land().fling(flat.normalized(),clampf(v.y*.6+2.6,1.5,7.),minf(flat.length()*.85,16.))
 ctx.sound.door(t,side,0.)
 ctx.sound.own("cloth",5.)

func leave(force=false):
 if me and is_instance_valid(me.root):
  me.beams[0].hide()
  me.beams[1].hide()
 seat=0
 gun_up=0.
 leaning=0.
 gunner=0
 bed=false
 chase=false
 feeding=0.
 crossing=0.
 climb=0.
 me=null
 if rider: rider.root.hide()
 ctx.recoil.clear()

# Space next to the bed or an open tailgate climbs in.
func vault():
 if seat or gunner or climb>0. or bed or carried: return bool(riding())
 for t in trucks:
  if t.air or t.over or t.wrecked or t.k.kind!="wagon" or absf(t.speed)>1.5: continue
  var q=local(t,ctx.origin)
  if absf(q.y)>1.2: continue
  var rear=q.z>3.3 and q.z<(4.9 if t.gate else 4.4) and absf(q.x)<1.3
  var side=q.z>.2 and q.z<3.3 and absf(q.x)>1.2 and absf(q.x)<2.3
  if not rear and not side: continue
  var to=Vector3(clampf(q.x,-.55,.55),DECK,clampf(q.z,.6,2.75))
  var flat=t.root.global_basis*(to-q)
  # Only when the player is looking toward the truck.
  if flat.normalized().dot(-ctx.cam.global_basis.z)<.2: continue
  me=t
  climb=.6
  climb_from=q
  climb_to=to
  ctx.speed=Vector3.ZERO
  ctx.vertical=0.
  ctx.sound.own("cloth",4.)
  ctx.sound.own("step_metal",-3.)
  return true
 return false

func press(k):
 if seat and k in [KEY_R,KEY_1,KEY_2] and land().map.gun_at_wheel() and land().limbs.arms()>0: bring_up()
 match k:
  KEY_F: use()
  KEY_V:
   if seat: chase=not chase
   elif climb<=0. and feeding<=0.: land().body.toggle()
  KEY_E:
   var why=land().limbs.refuse(["cab",me,1]) if seat==-1 else ""
   if why: ctx.say(why,1.4)
   elif seat==-1 and me.speed<1. and not ctx.party.wire.taken(me,1): seat=1; ctx.sound.own("cloth",4.); ctx.yaw=me.heading
  KEY_L:
   if seat==1:
    me.lights=not me.lights
    ctx.sound.own("switch",3.)
  KEY_Q: drop()

# Walking on the bed: the deck is the floor and the rails are the walls.
func bed_step(next,dt):
 var q=local(me,next)
 var above=q.y-DECK
 var back=3.9 if me.gate else 3.3
 if above<.55:
  q.x=clampf(q.x,-.86,.86)
  # Ammo boxes are solid.
  if me.armored and not me.wrecked and q.z<1.05: q.x=clampf(q.x,-.42,.42)
 q.z=maxf(q.z,.28)
 if above<.42: q.z=minf(q.z,back)
 if absf(q.x)>1.3 or q.z>(3.85 if me.gate else 3.6):
  bed=false
  var t=me
  me=null
  follow_pad(t)
  return next
 if q.y<=DECK or (ctx.vertical<=0. and above<.06):
  q.y=DECK
  ctx.vertical=0.
 return me.root.global_transform*q

func ride(dt):
 var t=me
 var g=t.root.global_transform
 ctx.speed=Vector3.ZERO
 if climb>0.:
  climb=maxf(0.,climb-dt)
  var u=1.-climb/.6
  ctx.origin=g*(climb_from.lerp(climb_to,smoothstep(0.,1.,u))+Vector3.UP*.75*sin(PI*u))
  ctx.cam.position=ctx.origin+Vector3.UP*(1.68-.35*sin(PI*u))
  ctx.cam.rotation=Vector3(ctx.pitch,ctx.yaw,.08*sin(PI*u))
  if climb<=0.: bed=true
  return
 if gunner:
  man_gun(dt)
  return
 draw_gun(dt)
 var armed=seat==-1 or gun_up>0.
 var spring=Basis.from_euler(Vector3(t.lean.x,0,t.lean.y))
 ctx.origin=g*Vector3(-seat*.56,.4,-.7)
 var eye=Vector3(-seat*.56,1.83,-.43)
 var turn=ctx.yaw-t.heading
 # Lean out a little toward the window when a passenger turns to shoot.
 if leaning>0.: eye+=Vector3(-seat*.98,.06,-.12)*leaning
 elif seat==-1:
  var bent=clampf(sin(-turn),0.,1.)
  eye+=Vector3(.36*bent,.02,-.08*bent)
 eye.z-=.08*(1.-cos(turn))
 ctx.cam.fov=lerpf(76.,land().arms.zoom(),smoothstep(0.,1.,ctx.ads)) if armed else 78.
 if armed and (not chase or gun_up>0.):
  var aim=ctx.party.mouse_down(MOUSE_BUTTON_RIGHT) and land().arms.loading<=0.
  ctx.ads=move_toward(ctx.ads,float(aim and not land().arms.working()),dt*5.5)
  ctx.recoil.cool(dt)
  ctx.recoil.tick(dt)
 else: ctx.ads=0.
 if chase:
  follow_view(t,dt)
 else:
  var f=t.parts.frame.node.global_transform
  ctx.cam.global_position=f*eye
  ctx.cam.global_basis=(f.basis*Basis(Vector3.UP,turn+(ctx.kick_yaw if armed else 0.))*Basis(Vector3.RIGHT,ctx.pitch+(ctx.kick if armed else 0.))).orthonormalized()
  ctx.cam.global_position+=ctx.cam.global_basis*Vector3(sin(ctx.elapsed*47.),sin(ctx.elapsed*59.),0)*.012*land().shake
 land().shake=maxf(0.,land().shake-dt*1.8)

var over=0.
func follow_view(t,dt):
 # Gun out: the camera looks where you point it, over the roof.
 if gun_up>0.:
  var way=Basis(Vector3.UP,ctx.yaw+ctx.kick_yaw)*Basis(Vector3.RIGHT,ctx.pitch+ctx.kick)
  var from=t.root.global_transform*Vector3(0,1.5,.2)+Vector3.UP*1.35
  var back=way*Vector3(0,.25,lerpf(6.4,4.2,ctx.ads))
  var wall=ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+back,1))
  if wall: back=back.limit_length(maxf(.6,from.distance_to(wall.position)-.35))
  over=minf(1.,over+dt*5.)
  var to=Transform3D(way,from+back)
  to.origin.y=maxf(to.origin.y,land().height(to.origin)+.7)
  ctx.cam.global_transform=ctx.cam.global_transform.interpolate_with(to,1. if over>=1. else 1.-exp(-dt*16.))
  ctx.cam.fov=lerpf(76.,lerpf(76.,land().arms.zoom(),.6),smoothstep(0.,1.,ctx.ads))
  ctx.cam.global_position+=ctx.cam.global_basis*Vector3(sin(ctx.elapsed*47.),sin(ctx.elapsed*59.),0)*.02*land().shake
  look=Vector2(wrapf(ctx.yaw-orbit,-PI,PI),clampf(-ctx.pitch-.25,-.3,.8))
  look_hold=.25
  return
 over=0.
 var fast=Vector2(t.speed,t.slip).length()
 var slide=atan2(t.slip,maxf(2.,t.speed))*smoothstep(1.,6.,t.speed)
 var want=t.heading+clampf(slide,-1.12,1.12)
 orbit=lerp_angle(orbit,want,1.-exp(-lerpf(9.,5.4,smoothstep(3.,12.,fast))*dt))
 look_hold=maxf(0.,look_hold-dt)
 if look_hold<=0.: look*=exp(-dt*5.2)
 var focus=t.root.global_transform*Vector3(0,1.25,.3)
 var boom=Vector3(0,3.4,7.9).rotated(Vector3.UP,orbit+look.x)
 boom=boom.rotated(boom.cross(Vector3.UP).normalized(),look.y)
 var hit_at=ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(focus,focus+boom,1))
 if hit_at: boom=boom.limit_length(maxf(1.6,focus.distance_to(hit_at.position)-.35))
 ctx.cam.position=focus+boom
 ctx.cam.position.y=maxf(ctx.cam.position.y,land().height(ctx.cam.position)+.9)
 ctx.cam.fov=72.+smoothstep(5.,14.,fast)*7.
 ctx.cam.look_at(focus)

# ---------------------------------------------------------------- miniguns

func man_gun(dt):
 var t=me
 var g=t.guns[gunner]
 var rel=wrapf(ctx.yaw-t.heading,-PI,PI)
 # Each gun covers its own side, nose to tail.
 rel=clampf(rel,-PI*.98,.12) if gunner>0 else clampf(rel,-.12,PI*.98)
 ctx.yaw=t.heading+rel
 ctx.pitch=clampf(ctx.pitch,-.6,.62)
 g.turn=rel
 g.tip=ctx.pitch
 aim_mount(g)
 var axis=g.e.parts.pivot.node.global_basis
 ctx.origin=t.root.global_transform*Vector3(gunner*.6,DECK,2.35)
 var zoom=ctx.party.mouse_down(MOUSE_BUTTON_RIGHT)
 ctx.cam.fov=lerpf(ctx.cam.fov,46. if zoom else 74.,minf(1.,dt*13.))
 var eye=g.e.parts.pivot.node.global_position+axis*Vector3(0,.42,1.2)
 ctx.cam.global_transform=Transform3D(axis.orthonormalized(),eye)
 ctx.cam.rotate_object_local(Vector3.RIGHT,-.035)
 ctx.cam.position+=ctx.cam.global_basis*Vector3(sin(ctx.elapsed*61.),cos(ctx.elapsed*73.),0)*.006*g.flash*20.
 land().body.view(dt)
 if ctx.party.mouse_down(MOUSE_BUTTON_LEFT) and not ctx.party.overlay: spray_fire(t,g)

func aim_mount(g):
 g.e.parts.pivot.node.basis=Basis(Vector3.UP,g.turn)*Basis(Vector3.RIGHT,g.tip)

func spray_fire(t,g):
 g.spin=minf(29.,g.spin+3.)
 if t.wrecked or g.belt<=0 or g.locked or g.spin<14.: return
 while g.get("wait",0.)<=0. and g.belt>0 and not g.locked:
  g.wait=g.get("wait",0.)+.055
  g.belt-=1
  g.advance+=1.
  g.spin=29.
  g.heat=minf(1.,g.heat+.018*land().map.heat())
  g.delay=.24
  if g.heat>=1.:
   g.locked=true
   ctx.sound.own("dry",6.)
   ctx.sound.own("patch",-6.,.6)
  var muzzle=g.e.parts.rotor.node.global_transform*Vector3(0,.088,-1.04)
  var eye=ctx.cam.global_position
  var fwd=-ctx.cam.global_basis.z
  var far=land().arms.reach(eye+fwd*2.2,fwd,160.)+2.2
  var dir=(eye+fwd*maxf(6.,far)-muzzle).normalized()
  dir=(dir+land().random_unit()*.004).normalized()
  var s={"p":muzzle,"v":dir*205.,"age":0.,"power":32.,"row":ctx.PIERCE["5.56 NATO"],"passed":0,"through":[],"skip":t}
  if g.belt%3==0: s.streak=tracer()
  land().shots.append(s)
  ctx.party.wire.shot(-1,false,muzzle,[s.v])
  g.flash=.04
  ctx.sound.report_layer(-1,false,muzzle,true,90.)
  ctx.pitch=clampf(ctx.pitch+rng.randf_range(-.0005,.0026),-.6,.62)
  ctx.yaw+=rng.randf_range(-.0022,.0022)
  var brass=MeshInstance3D.new()
  brass.mesh=land().arms.gear("small")
  brass.material_override=land().skin
  ctx.world.add_child(land().off(brass))
  brass.global_transform=g.e.parts.pivot.node.global_transform*Transform3D(Basis.IDENTITY,Vector3(.2*gunner,-.12,.05))
  land().drops.append([brass,g.e.parts.pivot.node.global_basis*Vector3(1.4*gunner,.4,.3)+land().random_unit()*.4,false,1.2])
 land().startle(40.)

func tracer():
 if not hot:
  hot=StandardMaterial3D.new()
  hot.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  hot.albedo_color=Color(1.1,2.6,1.)
  hot.disable_fog=true
 var n=MeshInstance3D.new()
 n.mesh=BoxMesh.new()
 n.mesh.size=Vector3(.035,.035,2.6)
 n.material_override=hot
 ctx.world.add_child(land().off(n))
 return n

func tick_guns(t,dt):
 for d in t.guns:
  var g=t.guns[d]
  g.wait=maxf(-.018,g.get("wait",0.)-dt)
  g.delay=maxf(0.,g.delay-dt)
  if g.delay<=0.: g.heat=maxf(0.,g.heat-dt*.18)
  if g.locked and g.heat<=.24: g.locked=false
  g.spin=move_toward(g.spin,0.,dt*24.)
  g.e.parts.rotor.node.rotation.z+=dt*g.spin
  g.flash=maxf(0.,g.flash-dt)
  var glow=smoothstep(.42,1.,g.heat)
  g.e.parts.rotor.mesh.material_override.set_shader_parameter("heat",glow)
  if not g.has("fire"):
   g.fire=land().off(MeshInstance3D.new())
   g.fire.mesh=land().lib.view.filter(func(r): return r.name=="flash")[0].mesh
   g.fire.material_override=land().skin
   g.e.parts.pivot.node.add_child(g.fire)
   g.fire.position=Vector3(0,.088,-1.36)
   g.fire.scale=Vector3.ONE*.34
   g.light=OmniLight3D.new()
   g.light.light_color=Color("ffb45a")
   g.light.omni_range=8.
   g.e.parts.pivot.node.add_child(g.light)
   g.light.position=Vector3(0,.1,-1.6)
  g.fire.visible=g.flash>0.
  g.fire.rotation.z+=dt*60.
  g.light.light_energy=g.flash*60.
  g.smoke-=dt
  if g.heat>.6 and g.smoke<=0. and not t.wrecked:
   g.smoke=lerpf(.2,.07,glow)
   puff(g.e.parts.rotor.node.global_transform*Vector3(0,.1,rng.randf_range(-.95,-.3)),Vector3(0,.7,0),Color("c9c6c2"),.05,.32,1.,.5)
  # Unmanned guns settle back to facing forward.
  if not (me==t and gunner==d) and g.get("manned",0.)<ctx.party.wire.clock:
   g.turn=move_toward(g.turn,0.,dt*.9)
   g.tip=move_toward(g.tip,0.,dt*.6)
   aim_mount(g)
  show_reload(t,g,d,dt)

# Every round left is a real one: some on the way to the gun, the rest stacked in
# the can, two rows of eight to a layer. side is the way from the gun to its can.
const ROW=16
const PITCH=.0262
const FLOOR=-.113
const HUNG=24
const CAN=Vector3(.46,-.205,0)

func stack(parent):
 var mm=MultiMesh.new()
 mm.transform_format=MultiMesh.TRANSFORM_3D
 mm.mesh=land().lib.belt[0].mesh
 mm.instance_count=BELT
 for i in BELT:
  var c=i%ROW
  mm.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3((c%8-3.5)*.0268,FLOOR+i/ROW*.0236,-.1 if c<8 else .102)))
 var n=MultiMeshInstance3D.new()
 n.multimesh=mm
 n.material_override=land().skin
 parent.add_child(n)
 return n

# A can on its own, with the origin in its middle.
func loose_can(parent,g):
 var n=ctx.group(parent)
 var box=g.e.parts.box
 var shell=MeshInstance3D.new()
 shell.mesh=box.mesh.mesh
 shell.material_override=land().skin
 shell.position=box.pivot-CAN*Vector3(g.side,1,1)
 n.add_child(shell)
 return {"node":n,"pile":stack(n)}

func load_can(g,side):
 var hold=g.e.parts.box.node
 g.side=side
 g.links=[]
 for i in HUNG+1: g.links.append(land().piece("belt",hold))
 g.pile=stack(hold)
 g.pile.position=CAN*Vector3(side,1,1)-g.e.parts.box.pivot
 g.shown=Vector2(-1,0)
 g.pull=1.
 show_belt(g,g.belt)
 # One waiting in the crate, one for carrying and one for the empty.
 g.spare=loose_can(g.cache.root,g)
 g.spare.node.position=Vector3(0,.212,0)
 g.fresh=loose_can(g.e.root.get_parent(),g)
 g.fresh.node.hide()
 g.old=loose_can(g.e.root.get_parent(),g)
 g.old.node.hide()
 g.drop=0.
 g.fall=0.

# Straight out of the feed housing, over an arc, then down into the can.
func chute(run):
 const R=.11
 const FLAT=.13
 if run<FLAT: return [Vector3(.175+run,.066,0),0.]
 var a=(run-FLAT)/R
 if a<PI*.5: return [Vector3(.175+FLAT+R*sin(a),.066-R*(1.-cos(a)),0),-a]
 return [Vector3(.175+FLAT+R,.066-R-(run-FLAT-R*PI*.5),0),-PI*.5]

func hang(left):
 # As the stack sinks, more of the same belt hangs down to reach it.
 var n=12
 while n<HUNG and chute((n+1)*PITCH)[0].y>CAN.y+FLOOR+ceili(maxf(0.,left-n)/ROW)*.0236+.01: n+=1
 return mini(n,left)

func show_belt(g,left):
 var key=Vector2(left+g.advance,g.pull)
 if key==g.shown: return
 g.shown=key
 var hung=hang(left)
 g.pile.multimesh.visible_instance_count=left-hung
 var lib=land().lib.belt
 for i in g.links.size():
  var n=g.links[i]
  n.visible=i<hung and i>=hung*(1.-g.pull)
  if not n.visible: continue
  var at=chute((i+g.advance)*PITCH)
  n.position=Vector3(at[0].x*g.side,at[0].y,0)-g.e.parts.box.pivot
  n.rotation.z=at[1]*g.side
  # Every third round is a tracer, and wears the green tip to prove it.
  n.mesh=lib[1 if (left-i-1)%3==0 else 0].mesh

# Reloading a minigun, in seconds: lid up, can out, across to the gun, the empty
# knocked off, the new one hooked on, then the belt dragged over into the housing.
const OPEN=[.3,.7]
const LIFT=[1.,1.4]
const CARRY=[1.3,1.95]
const SEAT=[1.95,2.2]
const DRAG=[2.4,2.85]
const DONE=2.95
var feed_side=0
var feed_mix=0.
var feed_eye=Vector3.ZERO
var feed_at=Vector3.ZERO
var feed_was=0.
var feed_hold=[Vector3.ZERO,Vector3.ZERO,0.]

func passed(at):
 return feed_was<at and feeding>=at

func feed(dt):
 var a=action() if bed else []
 var on=bed and not gunner and land().down<=0. and (feeding>=DONE or (held_e and land().limbs.arms()==2 and a and a[0]=="cache" and ctx.speed.length()<.4 and me.guns[a[2]].belt<BELT))
 if on:
  if feeding==0.: feed_side=a[2]
  feed_was=feeding
  feeding+=dt
  var g=me.guns[feed_side]
  if passed(OPEN[0]): ctx.sound.own("box_out",1.,.9)
  if passed(LIFT[0]): ctx.sound.own("belt",-2.)
  if passed(SEAT[0]-.05):
   ctx.sound.own("box_in",2.,.9)
   g.drop=.01
   g.fall=0.
   g.old.node.transform=seat_at(g)
   g.old.pile.multimesh.visible_instance_count=maxi(0,g.belt-hang(g.belt))
  if passed(SEAT[1]): ctx.sound.own("cover_open")
  for i in 4:
   if passed(lerpf(DRAG[0],DRAG[1],i/4.+.1)): ctx.sound.own("belt",-3.)
  if passed(DONE):
   belt_full(me,feed_side)
   ctx.sound.own("cover_shut")
   ctx.say("5.56 BELT LOADED",1.2)
  if feeding>=FEED: feeding=0.
 else: feeding=0.
 feed_mix=move_toward(feed_mix,float(feeding>0. and feeding<FEED-.32),dt/.3)
 if me==null or not me.guns.has(feed_side) or gunner or seat or not bed: feed_mix=0.
 # Seen from outside there is a body to watch, so the eye stays where it is.
 if feed_mix<=0. or land().body.third: return
 var g=me.guns[feed_side]
 if feeding>0.:
  # Watch the can, and lean over the housing while the belt goes in.
  var can=can_at(g).origin
  var look_at=can+Vector3(0,.1,0)
  look_at=look_at.lerp(g.e.root.transform*(g.e.parts.pivot.node.transform*Vector3(g.side*.36,.0,0)),smoothstep(SEAT[1],DRAG[0],feeding))
  var eye=look_at+Vector3(g.side*.56,.58,.0)
  var ease=1. if feeding<=dt*1.5 else 1.-exp(-dt*9.)
  feed_eye=feed_eye.lerp(eye,ease)
  feed_at=feed_at.lerp(look_at,ease)
 var view=me.parts.frame.node.global_transform*Transform3D(Basis.looking_at(feed_at-feed_eye,Vector3.UP),feed_eye)
 ctx.cam.global_transform=ctx.cam.global_transform.interpolate_with(view.orthonormalized(),smoothstep(0.,1.,feed_mix))
 ctx.cam.fov=lerpf(ctx.cam.fov,74.,feed_mix)

func seat_at(g):
 return g.e.root.transform*g.e.parts.pivot.node.transform*Transform3D(Basis.IDENTITY,CAN*Vector3(g.side,1,1))

# Where the new can is, in the truck's own space.
func can_at(g):
 var start=Transform3D(Basis.IDENTITY,g.cache.root.position+Vector3(0,.212,0))
 var end=seat_at(g)
 var up=smoothstep(LIFT[0],LIFT[1],feeding)
 var over=smoothstep(CARRY[0],CARRY[1],feeding)
 var push=smoothstep(SEAT[0]-.1,SEAT[1],feeding)
 var at=start.origin+Vector3(g.side*.12,.5,0)*up
 at=at.lerp(end*Vector3(g.side*.26,.03,0),over)+Vector3.UP*.12*sin(PI*over)
 at=at.lerp(end.origin,push)
 return Transform3D(start.basis.slerp(end.basis,over)*Basis(Vector3.RIGHT,.14*sin(PI*over)),at)

func show_reload(t,g,d,dt):
 var on=me==t and feeding>0. and feed_side==d
 var now=feeding if on else 0.
 g.cache.parts.lid.node.rotation.z=move_toward(g.cache.parts.lid.node.rotation.z,-1.62 if now>OPEN[0] and now<CARRY[1] else 0.,dt*4.6)
 g.spare.node.visible=now<LIFT[0]
 g.fresh.node.visible=now>=LIFT[0] and now<SEAT[1]
 if g.fresh.node.visible: g.fresh.node.transform=can_at(g)
 var gone=now>=SEAT[0]-.05 and now<SEAT[1]
 g.e.parts.box.node.visible=not gone
 g.pull=smoothstep(DRAG[0],DRAG[1],now) if now>=SEAT[1] else 1.
 g.advance=maxf(0.,g.advance-dt/.05)
 show_belt(g,BELT if now>=SEAT[1] else g.belt)
 # The empty tumbles onto the boards and is gone a moment later.
 g.old.node.visible=g.drop>0. and not t.wrecked
 if g.drop>0.:
  g.drop+=dt
  var n=g.old.node
  var floor_y=DECK+.15
  if n.position.y>floor_y:
   g.fall+=dt*9.8
   n.position+=Vector3(g.side*-.05,-g.fall,.35)*dt
   n.rotation+=Vector3(1.6,.9,g.side*.8)*dt
   if n.position.y<=floor_y:
    n.position.y=floor_y
    n.rotation=Vector3(0,n.rotation.y,0)
    ctx.sound.hear("box_out",n.global_position,2.,.8)
  if g.drop>2.4: g.drop=0.

# Both mitts for the reload, in camera space.
func reload_hands():
 var g=me.guns[feed_side]
 var frame=me.parts.frame.node.global_transform
 var inv=ctx.cam.global_transform.affine_inverse()*frame
 var can=can_at(g)
 # Facing the side of the truck, the right hand is toward the tail on one side
 # and toward the nose on the other.
 var tail=-g.side
 var now=feeding
 var rest_r=Vector3(.3,-.62,-.4)
 var rest_l=rest_r*Vector3(-1,1,1)
 if land().body.third:
  # Hands start and end at the body's own sides, not at the camera's.
  var own=ctx.cam.global_transform.affine_inverse()*land().shade.root.global_transform
  rest_r=own*Vector3(.33,.82,-.2)
  rest_l=own*Vector3(-.33,.82,-.2)
 var ends=[inv*(can*Vector3(0,.107,.245*tail)),inv*(can*Vector3(0,.107,-.245*tail))]
 var lid=inv*(g.cache.root.transform*(g.cache.parts.lid.node.transform*Vector3(-.35,.0,.1)))
 var right=rest_r.lerp(lid,smoothstep(0.,OPEN[0],now)).lerp(ends[0],smoothstep(OPEN[1]-.05,LIFT[0]-.02,now))
 var left=rest_l.lerp(ends[1],smoothstep(OPEN[1]-.2,LIFT[0]-.02,now))
 # The right hand takes the end of the belt over and then slaps the housing shut.
 var hung=hang(BELT)
 var lead=chute(maxf(0.,hung*(1.-smoothstep(DRAG[0],DRAG[1],now)))*PITCH)[0]
 var gun=g.e.root.transform*g.e.parts.pivot.node.transform
 var grip=inv*(gun*Vector3(lead.x*g.side,lead.y+.035,.03))
 right=right.lerp(grip,smoothstep(SEAT[1],DRAG[0],now))
 var top=inv*(gun*Vector3(g.side*.2,.17+.09*sin(PI*clampf((now-DRAG[1])/(DONE-DRAG[1]),0.,1.)),.02))
 right=right.lerp(top,smoothstep(DRAG[1],DONE,now))
 var away=smoothstep(DONE+.05,FEED,now)
 right=right.lerp(rest_r,away)
 left=left.lerp(rest_l,smoothstep(DRAG[1],DONE+.2,now))
 var near=minf(-.12,maxf(right.z,left.z)+.36)
 var out=inv.affine_inverse()
 # The body on the outside holds on to the same places.
 feed_hold=[out*right,out*left,float(now>=LIFT[0] and now<SEAT[1])]
 land().arms.grab(right,left,Vector3(.3,-.42,near))

# ---------------------------------------------------------------- every frame

# A few hundred metres off the road and she needs a wash. Deep water gives her one.
func dirty(t,dt):
 var M=land().map
 var p=t.root.position
 var gone_by=absf(t.speed)*dt
 if M.wet(p)>.55: t.mud=maxf(0.,t.mud-gone_by/45.)
 elif not M.paved_at(p): t.mud=minf(1.,t.mud+gone_by/(700. if M.wet(p)<=0. else 90.))
 if absf(t.mud-t.mud_shown)<.012: return
 t.mud_shown=t.mud
 var red=M.home and M.paint_at(p) in [21,22,23]
 for m in t.painted:
  if not is_instance_valid(m): continue
  m.set_instance_shader_parameter("mud",t.mud)
  m.set_instance_shader_parameter("soilc",Vector3(.68,.38,.25) if red else Vector3(.60,.47,.32))

func tick(dt):
 held_e=ctx.key(KEY_F)
 for t in trucks.duplicate():
  if t.asleep: continue
  var mine=me==t and seat==1 and crossing<=0. and land().down<=0.
  var throttle=float(ctx.key(KEY_W))-float(ctx.key(KEY_S)) if mine else 0.
  var turn=float(ctx.key(KEY_D))-float(ctx.key(KEY_A)) if mine else 0.
  var stop=ctx.key(KEY_SPACE) if mine else false
  if t.foe and ctx.party.wire.drives(t):
   var want=land().map.steer_car(t,dt)
   throttle=want[0]
   turn=want[1]
   stop=want[2]
  if not ctx.party.wire.drives(t): ctx.party.wire.follow_truck(t,dt)
  elif mine or throttle!=0. or t.air or absf(t.speed)+absf(t.slip)+absf(t.spin)>.04 or t.awake>0. or t.core.crest_air or t.lean.length()+t.lean_rate.length()>.002: drive(t,dt,throttle,turn,stop)
  if t.mud_shown<0. or absf(t.speed)>1.: dirty(t,dt)
  var frame=t.parts.frame.node
  frame.rotation=Vector3(t.lean.x,0,t.lean.y)
  t.gate_turn=move_toward(t.gate_turn,PI*.5 if t.gate else 0.,dt*4.5)
  if not t.parts.gate.lost and is_instance_valid(t.parts.gate.node): t.parts.gate.node.rotation.x=t.gate_turn
  if t.popped and not t.parts.hood.lost and is_instance_valid(t.parts.hood.node): t.parts.hood.node.rotation.x=lerpf(t.parts.hood.node.rotation.x,.26+.03*sin(ctx.elapsed*9.)*minf(1.,absf(t.speed)*.1),1.-exp(-dt*9.))
  for side in [-1,1]:
   var want=0.
   if me==t and crossing>0. and (cross_side if leaving else seat)==-side: want=sin(PI*clampf(crossing/(.4 if leaving else .72),0.,1.))*1.15
   t.swing[side]=lerpf(t.swing[side],want,1.-exp(-dt*18.))
   if t.doors[side]: t.parts["door_l" if side<0 else "door_r"].node.rotation.y=-side*t.swing[side]*-1.
  var lit=(mine or (ctx.party.active and ctx.party.wire.taken(t,1))) and t.lights and not t.wrecked
  for k in t.beams.size(): t.beams[k].visible=lit and not t.parts[["lamp_l","lamp_r"][k]].lost and (not t.hang.has(["lamp_l","lamp_r"][k]) or sin(ctx.elapsed*31.)*sin(ctx.elapsed*7.3)>-.3)
  tick_guns(t,dt)
  if not t.wrecked and t.wear>=t.k.limit*.7:
   t.smoke-=dt
   var heat=clampf((t.wear/t.k.limit-.7)/.3,0.,1.)
   if t.smoke<=0.:
    t.smoke=lerpf(.17,.08,heat)
    var shade=.34-.2*heat
    puff(t.root.global_transform*Vector3(rng.randf_range(-.4,.4),t.k.belt,t.k.nose+.82+t.front*.6),Vector3(rng.randf_range(-.25,.25),1.5,rng.randf_range(-.25,.25)),Color(shade,shade,shade),.2,1.15,1.7,.6)
  # Your own seat is never in the way when you look over your shoulder.
  for side in [-1,1]:
   var own=t.parts.get("seat_l" if side>0 else "seat_r")
   if own and is_instance_valid(own.mesh): own.mesh.visible=not (me==t and seat==side and not chase)
  # Glass clears up for whoever is looking through it.
  for name in PANES:
   if not t.parts[name].lost and is_instance_valid(t.parts[name].mesh): t.parts[name].mesh.transparency=.8 if me==t and seat and not chase else 0.
  flush(t)
  if not t.hang.is_empty(): rattle(t)
  follow_pad(t)
  # Repair.
  if fixable(t) and ctx.key(KEY_H):
   t.fix+=dt*land().map.mending()
   if int(t.fix*2.)!=int((t.fix-dt)*2.): ctx.sound.hear("wrench",t.root.position+Vector3.UP)
   if t.fix>=REPAIR:
    t.fix=0.
    rebuild(t)
  elif t.fix>0. and not fixable(t): t.fix=0.
 for f in fires.duplicate():
  f[1]-=dt
  if f[1]<=0. or not is_instance_valid(f[0]):
   if is_instance_valid(f[0]): f[0].queue_free()
   fires.erase(f)
   continue
  f[0].scale=Vector3(1.4,1.5+.25*sin(ctx.elapsed*13.),1.4)*minf(1.,f[1]*.25)
  f[2].smoke-=dt
  if f[2].smoke<=0.:
   f[2].smoke=.12
   puff(f[0].global_position+Vector3.UP,Vector3(rng.randf_range(-.4,.4),2.,rng.randf_range(-.4,.4)),Color("2b2928"),.35,1.7,2.4,.6)
 drift_smoke(dt)
 if rider and not (seat and chase): rider.root.hide()
 feed(dt)
 if carried:
  var b=carried[0].loose[carried[1]]
  b.global_transform=ctx.cam.global_transform*Transform3D(Basis(Vector3.UP,-.5),Vector3(.48,-.56,-1.1))
 if crossing>0.:
  crossing=maxf(0.,crossing-dt)
  var u=smoothstep(0.,1.,1.-crossing/(.4 if leaving else .72))
  var there=ctx.cam.global_transform
  ctx.cam.global_transform=cross_from.interpolate_with(there,u)
  if leaving and crossing<=0.:
   leaving=false
   if not seat and not bed: me=null

# Mitts on the wheel or on the gun's handles, in first person only.
func hands():
 if me==null or land().puppet or crossing>0. or climb>0. or land().down>0.: return
 var inv=ctx.cam.global_transform.affine_inverse()
 if feeding>0.: reload_hands()
 elif gunner:
  var g=me.guns[gunner].e.parts.pivot.node.global_transform
  land().arms.grab(inv*(g*Vector3(.235,-.02,.54)),inv*(g*Vector3(-.235,-.02,.54)),Vector3(.34,-.62,-.3))
 elif seat==1 and not chase and is_instance_valid(me.parts.steer.node):
  var g=me.parts.steer.node.global_transform
  land().arms.grab(inv*(g*Vector3(.185,.045,.0)),inv*(g*Vector3(-.185,.045,.0)),Vector3(.3,-.5,.0))

func mouse(e):
 if not (seat and chase) or gun_up>0.: return false
 look.x=wrapf(look.x-e.relative.x*.0023*ctx.data.sens,-PI,PI)
 look.y=clampf(look.y+e.relative.y*.0023*ctx.data.sens,-.3,.8)
 look_hold=.7
 return true

func bar(y,text,fill,color):
 ctx.rect(466,y,348,55,ctx.INK)
 ctx.center(y+24,text,16,ctx.WHITE)
 ctx.rect(482,y+36,316,6,Color("354349"))
 ctx.rect(482,y+36,316*clampf(fill,0.,1.),6,color)

func hint(text):
 ctx.rect(415,495,450,41,ctx.INK)
 ctx.center(522,text,16,ctx.GOLD)

func hud():
 if gunner:
  var g=me.guns[gunner]
  ctx.rect(411,18,458,56,ctx.INK)
  ctx.txt(423,45,"%03d / %d"%[g.belt,BELT],16,ctx.WHITE)
  ctx.txt(536,45,"OVERHEATED" if g.locked else ("EMPTY   /   F, THEN HOLD F AT THE AMMO BOX" if g.belt<=0 else "HEAT"),15 if g.belt>0 else 12,ctx.RED if g.locked or g.belt<=0 else ctx.GOLD)
  ctx.rect(423,55,434,7,ctx.DIM)
  ctx.rect(423,55,434*g.heat,7,ctx.RED if g.locked or g.heat>.8 else ctx.GOLD)
  ctx.rect(315,674,650,36,ctx.INK)
  ctx.center(698,("RIGHT" if gunner>0 else "LEFT")+" MINIGUN     LMB  FIRE     RMB  ZOOM     F  RELEASE",16,ctx.GOLD)
  for i in 4:
   var v=Vector2.from_angle(i*PI*.5)
   ctx.ui.draw_line(Vector2(640,360)+v*5,Vector2(640,360)+v*13,ctx.WHITE,2)
  return
 if seat:
  var t=me
  var health=1.-t.wear/LIMIT
  bar(20,"BODY   %d%%"%ceili(health*100.),health,ctx.GOLD if health>.3 else ctx.RED)
  if t.over: hint("F   CLIMB OUT")
  elif t.air or t.get("flying",false): hint("F   JUMP OUT")
  elif seat==1:
   ctx.rect(303,676,674,38,ctx.INK)
   ctx.txt(318,701,("DRIFT" if absf(t.slip)>3. else ("ARMORED" if t.armored else "CLASSIC"))+"   %02d km/h"%int(Vector2(t.speed,t.slip).length()*3.6),17,ctx.GOLD)
   ctx.txt(520,701,"WASD DRIVE    SPACE DRIFT    L LIGHTS    V CAMERA    F EXIT" if not land().map.gun_at_wheel() else "WASD DRIVE    RMB AIM    LMB SHOOT    V CAMERA    F EXIT",14,ctx.WHITE)
  else:
   ctx.rect(839,130,416,38,ctx.INK)
   ctx.txt(855,155,"PASSENGER    E  DRIVE    V  VIEW    F  EXIT",15,ctx.GOLD)
  return
 for t in trucks:
  if fixable(t):
   if t.fix>0.: bar(414,"REPAIRING   %d%%"%int(t.fix*100./REPAIR),t.fix/REPAIR,ctx.GOLD)
   else: bar(414,("WRECK" if t.wrecked else "BODY   %d%%"%ceili((1.-t.wear/LIMIT)*100.))+"    /    HOLD H   REPAIR",0. if t.wrecked else 1.-t.wear/LIMIT,ctx.GOLD)
 var a=action()
 if a.is_empty() or climb>0.: return
 match a[0]:
  "cab": hint(("F   DRIVE "+("ARMORED" if a[1].armored else "CLASSIC")) if a[2]==1 else "F   PASSENGER SEAT")
  "gate": hint("F   %s TAILGATE%s"%["CLOSE" if a[1].gate else "LOWER","" if bed else "      SPACE   CLIMB IN"])
  "flip": hint("F   FLIP TRUCK")
  "taken": hint("SOMEBODY SITS THERE")
  "lift": hint("F   PICK UP WHEEL")
  "fit": hint("F   FIT %s WHEEL"%CORNERS[a[2]])
  "carry": hint("CARRY IT TO A BARE HUB      Q   DROP")
  "blocked": hint(a[1]+"      Q   DROP")
  "gun": hint("F   MAN %s MINIGUN     %d / %d"%["RIGHT" if a[2]>0 else "LEFT",a[1].guns[a[2]].belt,BELT])
  "cache":
   if feeding>0.:
    # Down out of the way of the work.
    ctx.rect(515,690,250,12,ctx.INK)
    ctx.rect(518,693,244*minf(1.,feeding/DONE),6,ctx.GOLD)
   else: hint("HOLD F   RELOAD %s     %d / %d"%["RIGHT" if a[2]>0 else "LEFT",a[1].guns[a[2]].belt,BELT])
