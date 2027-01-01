extends "res://systems/system.gd"

# Birds of the open country. Small flocks sit in the grass and fly up when somebody,
# or something, comes too close. Vultures circle high over places with many hogs.
# Everybody sees birds of their own: nothing of this is shared.
const MOST=3
const SIZE=11
var mesh
var flocks=[]
var gliders=[]
var wait=3.
var look=0.
var rng=RandomNumberGenerator.new()
var mat

func world(): return ctx.lowland.map

func start():
 rng.randomize()
 flocks=[]
 gliders=[]
 mat=ShaderMaterial.new()
 mat.shader=Shader.new()
 mat.shader.code="""shader_type spatial;
render_mode cull_disabled,shadows_disabled;
varying float tone;
void vertex(){
 // Wings beat from the shoulder: custom data holds how fast, how far and when.
 float beat=sin(TIME*INSTANCE_CUSTOM.x*40.+INSTANCE_CUSTOM.z*20.);
 VERTEX.y+=abs(VERTEX.x)*beat*INSTANCE_CUSTOM.y*1.5;
}
void fragment(){ALBEDO=COLOR.rgb*COLOR.rgb;ROUGHNESS=.9;}"""

func stop():
 flocks=[]
 gliders=[]

func batch(n):
 var m=MultiMesh.new()
 m.transform_format=MultiMesh.TRANSFORM_3D
 m.use_custom_data=true
 m.mesh=ctx.lowland.lib.bird[0].mesh
 m.instance_count=n
 var node=MultiMeshInstance3D.new()
 node.multimesh=m
 node.material_override=mat
 node.custom_aabb=AABB(Vector3(-400,-100,-400),Vector3(800,400,800))
 ctx.world.add_child(ctx.lowland.off(node))
 return node

func settle():
 var M=world()
 for i in 8:
  var a=rng.randf()*TAU
  var p=ctx.origin+Vector3(sin(a),0,cos(a))*rng.randf_range(55.,120.)
  if M.sheltered(p) or M.soil(p)<M.water_level(p)+.3 or M.cover_at(p)==0 or M.rim(p,20.): continue
  p.y=M.height(p)
  var f={"at":p,"up":false,"age":0.,"birds":[],"node":batch(SIZE)}
  f.node.position=p
  for k in SIZE:
   var q=p+Vector3(rng.randf_range(-4,4),0,rng.randf_range(-4,4))
   q.y=M.height(q)+.12
   f.birds.append({"p":q,"v":Vector3.ZERO,"yaw":rng.randf()*TAU,"lag":rng.randf()*.7,"s":rng.randf_range(.55,.8),"z":rng.randf()})
  draw(f)
  flocks.append(f)
  return

func draw(f):
 for k in f.birds.size():
  var b=f.birds[k]
  f.node.multimesh.set_instance_transform(k,Transform3D(Basis(Vector3.UP,b.yaw).rotated(Vector3.UP,0.).scaled(Vector3.ONE*b.s),b.p-f.node.position))
  f.node.multimesh.set_instance_custom_data(k,Color(.9 if f.up and f.age>b.lag else 0.,.9 if f.up and f.age>b.lag else .12,b.z,0))

func fly_up(f,from):
 if f.up: return
 f.up=true
 var away=((f.at-from)*Vector3(1,0,1)).normalized()
 for b in f.birds: b.v=(away*rng.randf_range(4,8)+Vector3(rng.randf_range(-3,3),rng.randf_range(4.5,7.5),rng.randf_range(-3,3)))
 for i in 5: ctx.sound.later(i*.085,ctx.sound.hear.bind("swing",f.at+Vector3.UP*(1.+i*.4),4.,1.25+.1*i))
 ctx.sound.later(.3,ctx.sound.hear.bind("crow",f.at+Vector3.UP*3.))

func scared(f):
 if ctx.origin.distance_to(f.at)<(14. if ctx.speed.length()<2.5 else 24.): return ctx.origin
 var T=ctx.lowland.trucks
 if T.me and ctx.origin.distance_to(f.at)<55. and absf(T.me.speed)>3.: return ctx.origin
 for h in ctx.party.wire.hunters(): if h.p.distance_to(f.at)<20.: return h.p
 for e in ctx.lowland.actors:
  if not e.dead and e.v>2.5 and e.p.distance_squared_to(f.at)<190.: return e.p
 return null

# A shot sends everything up that hears it.
func bang(at,radius):
 for f in flocks: if f.at.distance_to(at)<radius*3.: fly_up(f,at)

func circle():
 # The busiest places around you get their vultures.
 var M=world()
 var want=[]
 for s in M.places_of:
  if s[3]<3 and s[1]!="titan" or s[3]==0: continue
  var d=Vector2(s[0].x-ctx.origin.x,s[0].z-ctx.origin.z).length()
  if d>120. and d<900. and (int(absf(s[0].x))%3==0): want.append([d,s])
 want.sort_custom(func(a,b): return a[0]<b[0])
 want=want.slice(0,4).map(func(w): return w[1])
 for g in gliders.duplicate():
  if not want.any(func(s): return is_same(s,g.site)):
   g.node.queue_free()
   gliders.erase(g)
 for s in want:
  if gliders.any(func(g): return is_same(s,g.site)): continue
  var g={"site":s,"node":batch(4),"z":rng.randf()*9.}
  g.node.position=Vector3(s[0].x,M.soil(s[0]),s[0].z)
  for k in 4: g.node.multimesh.set_instance_custom_data(k,Color(.05,.10,k*.3,0))
  gliders.append(g)

func tick(dt):
 look-=dt
 if look<=0.:
  look=1.5
  if world().sky()<.6: circle()
  else:
   for g in gliders: g.node.queue_free()
   gliders=[]
 for g in gliders:
  for k in 4:
   var a=ctx.elapsed*(.16+.02*k)+k*1.7+g.z
   var r=20.+7.*k
   var at=Vector3(sin(a)*r,42.+6.*k+3.*sin(a*.7),cos(a)*r)
   g.node.multimesh.set_instance_transform(k,Transform3D(Basis(Vector3.UP,a+PI*.5+PI)*Basis(Vector3.BACK,.35)*Basis.from_scale(Vector3.ONE*2.3),at))
 wait-=dt
 if wait<=0.:
  wait=rng.randf_range(5.,11.)
  if flocks.size()<MOST and world().sky()<.8: settle()
 for f in flocks.duplicate():
  if not f.up:
   var from=scared(f)
   if from!=null: fly_up(f,from)
   elif ctx.origin.distance_to(f.at)>190.:
    f.node.queue_free()
    flocks.erase(f)
   continue
  f.age+=dt
  for b in f.birds:
   if f.age<b.lag: continue
   b.v.y=lerpf(b.v.y,2.,dt*.5)
   b.v+=Vector3(b.v.x,0,b.v.z).normalized()*dt*3.5
   b.v=b.v.limit_length(15.)
   b.p+=b.v*dt
   b.yaw=atan2(-b.v.x,-b.v.z)
  draw(f)
  if f.age>14.:
   f.node.queue_free()
   flocks.erase(f)
