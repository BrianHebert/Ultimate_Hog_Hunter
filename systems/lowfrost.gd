extends "res://systems/lowtown.gd"

# Frostbite: blizzards that roll in, a cold that gets into your hands, a lake that does not
# hold everything, sleds, harpoon guns, and the White Tusk that only walks in a storm.
# The storm, the ice and the beast belong to the host. Sleds belong to whoever sits on them.
const STORM=210.
const TUSK_PAY=1500
const TOW_SPEED=7.
const WOMEN=["SIGRID","OLD UNNI","RUNA","TORA","ASTRID","YRSA"]
var ice_y=0.
var lake
var box=Vector2.ZERO
var ride=null            # sled, hop, tow, gun, fish, fly
var storm=[0,150]        # on, seconds left
var warned=false
var blow=0.              # how hard it blows around you, eased
var roof=0.              # under a roof, eased
var roof_in=0.
var cold=0.
var shake_t=0.
var breath=2.
var thin=[]              # seconds until it is frozen over again, 0 is a lid
var stress=[]
var lids=[]
var pools=[]
var sheet
var guns=[]
var bolts=[]
var flames=[]
var parked=[]
var sleds={}             # friend -> his sled
var mine_sled
var chest_open=-1        # the day somebody emptied it
var days=0
var was_clock=0.
var tusk=[0,-1,100]      # 0 none 1 about 2 dead, its number on the line, ice left
var hurt_at=-99.
var spawn_in=-1.
var shells=[]
var prints
var print_at=null
var print_n=0
var print_age=PackedFloat32Array()
var veil
var gusts
var rod=[]
var wailed=0.

func _init(session):
 super(session)
 key="frost"
 mine="fr_"

func q3(q): return Vector3(q[0]-1552.,center.y+q[1],q[2]-2168.)
func flat3(q,y): return Vector3(q[0]-1552.,y,q[1]-2168.)

func rope(a,b,wide,color,dip=0.):
 var list=[]
 var d=(b-a).normalized()
 var s=d.cross(Vector3.UP if absf(d.y)<.9 else Vector3.RIGHT).normalized()*wide
 var u=s.cross(d).normalized()*wide
 for i in 6:
  var p=a.lerp(b,i/6.)+Vector3.DOWN*dip*sin(PI*i/6.)
  var q=a.lerp(b,(i+1)/6.)+Vector3.DOWN*dip*sin(PI*(i+1)/6.)
  for e in [s,u]: list.append_array([[p-e,q-e,q+e,color],[p-e,q+e,p+e,color],[p-e,q+e,q-e,color],[p-e,p+e,q+e,color]])
 var m=MeshInstance3D.new()
 m.mesh=land().faces(list)
 m.material_override=land().skin
 m.visibility_range_end=320.
 ctx.world.add_child(m)
 return m

func firm_put(id,p,yaw=0.):
 var n=put(id,p,yaw)
 map().firm(id,n.transform*Transform3D(Basis(Vector3.UP,PI*.25 if id in ["fr_gunfoot","fr_brazier"] else 0.),Vector3.ZERO),.4 if id in ["fr_gunfoot","fr_brazier"] else .8)
 return n

func things():
 ride=null
 storm=[0,150]
 blow=0.
 cold=0.
 lids=[]
 pools=[]
 thin=[]
 stress=[]
 guns=[]
 bolts=[]
 flames=[]
 parked=[]
 sleds={}
 shells=[]
 rod=[]
 tusk=[0,-1,100]
 spawn_in=-1.
 mine_sled=null
 print_at=null
 lake=q3([G.lake[0],G.lake[2],G.lake[1]])
 ice_y=lake.y
 box=Vector2(G.shore.max()+6.,G.shore.max()+6.)
 ice()
 for q in G.guns:
  var at=q3(q)
  firm_put("fr_gunfoot",at,q[3]+PI)
  var n=put("fr_gun",at+Vector3.UP*1.32,q[3]+PI)
  guns.append([n,at,wrapf(q[3]+PI,-PI,PI),0.])
 for q in G.beacons:
  var at=q3(q)
  firm_put("fr_brazier",at)
  var n=put("fr_blaze",at)
  var l=OmniLight3D.new()
  l.light_color=Color("ff9040")
  l.omni_range=17.
  l.light_energy=4.5
  l.distance_fade_enabled=true
  l.distance_fade_begin=170.
  l.distance_fade_length=40.
  ctx.world.add_child(l)
  l.position=at+Vector3.UP*2.
  flames.append([n,l,at])
 firm_put("fr_horn",q3(G.horn),G.horn[3])
 firm_put("fr_chest",q3(G.chest),G.chest[3])
 for spot in [[flat3(G.top,0.),G.top[2]],[flat3(G.shed,0.),G.shed[2]]]:
  for i in 3:
   var p=spot[0]+Vector3(cos(spot[1]),0,-sin(spot[1]))*(i-1)*1.5
   p.y=floor_at(Vector3(p.x,map().soil(p)+1.,p.z))[0]
   put("fr_sled",p,spot[1]+.1*(i-1))
  parked.append([spot[0],spot[1]])
 # The rope that pulls you back up.
 var over=Vector3.UP*3.8
 for i in G.tow.size()-1:
  var a=flat3(G.tow[i],0.)
  var b=flat3(G.tow[i+1],0.)
  a.y=map().soil(a)
  b.y=map().soil(b)
  rope(a+over,b+over,.03,Color("2b2f33"))
 prints=MultiMeshInstance3D.new()
 var many=MultiMesh.new()
 many.transform_format=MultiMesh.TRANSFORM_3D
 many.use_colors=true
 var disc=PlaneMesh.new()
 disc.size=Vector2(.42,.52)
 many.mesh=disc
 many.instance_count=180
 for i in 180: many.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*.001),Vector3(0,-900,0)))
 prints.multimesh=many
 var pm=ShaderMaterial.new()
 pm.shader=Shader.new()
 pm.shader.code="""shader_type spatial;
render_mode blend_mix,depth_draw_never,cull_disabled,shadows_disabled;
void fragment(){vec2 q=(UV-.5)*2.;float split=smoothstep(.02,.10,abs(q.x));float d=length(q*vec2(1.15,1.));ALBEDO=COLOR.rgb;ROUGHNESS=1.;ALPHA=COLOR.a*split*(1.-smoothstep(.62,.95,d));}"""
 prints.material_override=pm
 prints.custom_aabb=AABB(lake-Vector3(700,120,700),Vector3(1400,400,1400))
 ctx.world.add_child(land().off(prints))
 print_age=PackedFloat32Array()
 print_age.resize(180)
 print_age.fill(0.)
 curtain()

# ---------------------------------------------------------------- the lake

func ice():
 sheet=MeshInstance3D.new()
 var v=PackedVector3Array()
 var n=G.shore.size()
 for i in n:
  var a=i*TAU/n
  var b=(i+1)*TAU/n
  v.append_array([Vector3.ZERO,Vector3(cos(a),0,sin(a))*(G.shore[i]+3.),Vector3(cos(b),0,sin(b))*(G.shore[(i+1)%n]+3.)])
 var arr=[]
 arr.resize(Mesh.ARRAY_MAX)
 arr[Mesh.ARRAY_VERTEX]=v
 var up=PackedVector3Array()
 up.resize(v.size())
 up.fill(Vector3.UP)
 arr[Mesh.ARRAY_NORMAL]=up
 sheet.mesh=ArrayMesh.new()
 sheet.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
 var m=ShaderMaterial.new()
 m.shader=Shader.new()
 m.shader.code="""shader_type spatial;
render_mode cull_disabled;
uniform vec4 thin[8];uniform float crack[8];varying vec2 w;
float h1(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
vec2 h2(vec2 p){return vec2(h1(p),h1(p+19.7));}
float ns(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h1(i),h1(i+vec2(1,0)),f.x),mix(h1(i+vec2(0,1)),h1(i+vec2(1,1)),f.x),f.y);}
float edge(vec2 p){vec2 i=floor(p),f=fract(p);float a=9.,b=9.;for(int y=-1;y<2;y++)for(int x=-1;x<2;x++){vec2 g=vec2(float(x),float(y));float d=length(g+h2(i+g)-f);if(d<a){b=a;a=d;}else if(d<b)b=d;}return b-a;}
void vertex(){w=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}
void fragment(){
 float dist=length(VERTEX);
 vec2 q=w+2.2*vec2(ns(w*.11),ns(w*.11+7.));
 float big=edge(q*.075),small=edge(q*.33);
 float near=1.-smoothstep(25.,90.,dist);
 float line=(1.-smoothstep(.0,.014+.00022*dist,big))*.75+(1.-smoothstep(.0,.03,small))*.32*near*step(.45,ns(w*.06));
 float snow=smoothstep(.52,.70,ns(w*.045)*.65+ns(w*.19)*.35);
 vec3 c=mix(vec3(.13,.33,.46),vec3(.30,.55,.68),ns(w*.09+3.));
 float deep=0.;float broke=0.;
 for(int i=0;i<8;i++){
  float r=thin[i].z;if(r<=0.)continue;
  float d=length(w-thin[i].xy)+(ns(w*.5+float(i))-.5)*2.4;
  if(thin[i].w>.5&&d<r)discard;
  float k=1.-smoothstep(r*.72,r+1.5,d);deep=max(deep,k);broke=max(broke,k*crack[i]);
 }
 snow*=1.-deep;c=mix(c,vec3(.035,.10,.16),deep*.85);
 float web=(1.-smoothstep(0.,.05,edge(w*.62)))*broke;
 c=mix(c,vec3(.80,.92,.97),clamp(line,0.,1.)*.8);c=mix(c,vec3(.90,.94,.97),snow);c=mix(c,vec3(.95),web);
 ALBEDO=c;ROUGHNESS=mix(.10,.9,max(snow,web));SPECULAR=.6;
}"""
 sheet.material_override=m
 sheet.set_meta("id","skyline")
 sheet.set_meta("loose",true)
 ctx.world.add_child(land().off(sheet))
 sheet.position=Vector3(lake.x,ice_y+.035,lake.z)
 for q in G.thin:
  thin.append(0.)
  stress.append(0.)
  var at=Vector3(q[0]-1552.,ice_y,q[1]-2168.)
  var b=StaticBody3D.new()
  var c=CollisionShape3D.new()
  c.shape=CylinderShape3D.new()
  c.shape.radius=q[2]+3.5
  c.shape.height=.3
  c.position.y=-.15
  b.add_child(c)
  b.collision_layer=1|land().SHOT|land().step.SOLID
  b.collision_mask=0
  ctx.world.add_child(b)
  b.position=at
  lids.append([b,at,q[2]])
  var p=MeshInstance3D.new()
  p.mesh=PlaneMesh.new()
  p.mesh.size=Vector2.ONE*(q[2]*2.+7.)
  p.material_override=map().lake.material_override.duplicate()
  p.material_override.set_shader_parameter("level",ice_y-.25)
  p.set_meta("id","skyline")
  ctx.world.add_child(land().off(p))
  p.position=at-Vector3.UP*.25
  p.hide()
  pools.append(p)
 tell_ice()

func tell_ice():
 var a=[]
 var c=[]
 for i in 8:
  if i<lids.size():
   a.append(Vector4(lids[i][1].x,lids[i][1].z,lids[i][2],float(thin[i]>0.)))
   c.append(clampf(stress[i],0.,1.))
  else:
   a.append(Vector4.ZERO)
   c.append(0.)
 sheet.material_override.set_shader_parameter("thin",a)
 sheet.material_override.set_shader_parameter("crack",c)
 for i in lids.size():
  pools[i].visible=thin[i]>0.
  lids[i][0].collision_layer=0 if thin[i]>0. else 1|land().SHOT|land().step.SOLID

# What the ground is where a lid lies over a bowl. Asked very often, so it says no fast.
func lid(p):
 if absf(p.x-lake.x)>box.x or absf(p.z-lake.z)>box.y: return -INF
 for i in lids.size():
  if thin[i]>0.: continue
  var q=lids[i]
  var x=p.x-q[1].x
  var z=p.z-q[1].z
  if x*x+z*z<(q[2]+3.4)*(q[2]+3.4): return ice_y
 return -INF

func hole(p):
 if lake==null or absf(p.x-lake.x)>box.x or absf(p.z-lake.z)>box.y: return -1
 for i in lids.size():
  if thin[i]>0. and Vector2(p.x-lids[i][1].x,p.z-lids[i][1].z).length()<lids[i][2]: return i
 return -1

func water(p): return ice_y-.25 if hole(p)>=0 else -INF

func on_ice(p):
 if lake==null or absf(p.y-ice_y)>.3: return false
 var x=p.x-lake.x
 var z=p.z-lake.z
 var d=sqrt(x*x+z*z)
 if d>box.x: return false
 var n=G.shore.size()
 return d<G.shore[int(fposmod(atan2(z,x),TAU)/TAU*n)%n]-1. and hole(p)<0

# How quickly your feet do what you want.
func grip(p): return .085 if on_ice(p) and land().step.stand else 1.

func crowd():
 # Who weighs how much where the ice is thin.
 var L=land()
 for i in lids.size():
  if thin[i]>0.:
   thin[i]-=.3
   if thin[i]<=0.:
    var busy=wire().hunters().any(func(h): return at_lid(h.p,i,3.)) or L.actors.any(func(e): return at_lid(e.p,i,4.))
    if busy: thin[i]=6.
    else:
     thin[i]=0.
     say("ice",[i,0])
   continue
  var load=0.
  for h in wire().hunters(): if absf(h.p.y-ice_y)<1.5 and at_lid(h.p,i,0.): load+=1.
  for e in L.actors: if absf(e.p.y-ice_y)<2.5 and not e.person and at_lid(e.p,i,0.): load+={"titan":6.,"pack":2.,"forager":.8}.get(e.kind,1.)
  for t in L.trucks.trucks: if is_instance_valid(t.root) and absf(t.root.position.y-ice_y)<2. and at_lid(t.root.position,i,1.): load+=7.
  var old=stress[i]
  stress[i]=clampf(old+(load*.045 if load>0. else -.05),0.,1.)
  if load>0. and int(stress[i]*4.)!=int(old*4.): say("crack",[i,snappedf(stress[i],.01)])
  elif load<=0. and old>0. and stress[i]<=0.: say("crack",[i,0.])
  if stress[i]>=1.:
   stress[i]=0.
   thin[i]=80.
   say("ice",[i,80])

func at_lid(p,i,more): return Vector2(p.x-lids[i][1].x,p.z-lids[i][1].z).length()<lids[i][2]+more

func say(what,a):
 wire().spread("town",[what,a])
 heard(what,a)

# ---------------------------------------------------------------- the weather

func curtain():
 veil=CanvasLayer.new()
 veil.layer=-1
 var r=ColorRect.new()
 r.set_anchors_preset(Control.PRESET_FULL_RECT)
 r.mouse_filter=Control.MOUSE_FILTER_IGNORE
 var m=ShaderMaterial.new()
 m.shader=Shader.new()
 m.shader.code="""shader_type canvas_item;
uniform float cold=0.;uniform float day=1.;
float h1(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
vec2 h2(vec2 p){return vec2(h1(p),h1(p+19.7));}
float edge(vec2 p){vec2 i=floor(p),f=fract(p);float a=9.,b=9.;for(int y=-1;y<2;y++)for(int x=-1;x<2;x++){vec2 g=vec2(float(x),float(y));float d=length(g+h2(i+g)-f);if(d<a){b=a;a=d;}else if(d<b)b=d;}return b-a;}
void fragment(){
 vec2 q=(UV-.5)*vec2(1.78,1.);float d=max(abs(UV.x-.5),abs(UV.y-.5)*1.02)*2.;
 float f=edge(q*5.)*.6+edge(q*13.+3.)*.4;
 float reach=mix(1.25,.50,cold);
 float a=smoothstep(reach,reach+.42,d+(.45-f)*.42);
 float fern=1.-smoothstep(.02,.16,edge(q*9.+f));
 COLOR=vec4(mix(vec3(.60,.74,.84),vec3(.95,.98,1.),fern)*mix(.35,1.,day),a*(.42+.42*fern)*smoothstep(.02,.25,cold));
}"""
 r.material=m
 veil.add_child(r)
 ctx.world.add_child(veil)
 veil.hide()
 gusts=MultiMeshInstance3D.new()
 var many=MultiMesh.new()
 many.transform_format=MultiMesh.TRANSFORM_3D
 many.use_custom_data=true
 var quad=QuadMesh.new()
 quad.size=Vector2.ONE
 many.mesh=quad
 many.instance_count=3200
 var rng=RandomNumberGenerator.new()
 rng.seed=5
 for i in 3200:
  many.set_instance_transform(i,Transform3D.IDENTITY)
  many.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
 gusts.multimesh=many
 gusts.custom_aabb=AABB(Vector3(-9000,-500,-9000),Vector3(18000,1500,18000))
 var g=ShaderMaterial.new()
 g.shader=Shader.new()
 g.shader.code="""shader_type spatial;
render_mode unshaded,shadows_disabled,cull_disabled,depth_draw_never,fog_disabled;
uniform float much=0.;uniform vec3 tint=vec3(1.);varying float a;
void vertex(){
 vec3 box=vec3(34.,13.,34.);float s=INSTANCE_CUSTOM.w;vec3 vel=vec3(15.+9.*s,-2.6-1.5*s,6.+4.*s);
 vec3 p=INSTANCE_CUSTOM.xyz*box+vel*TIME+vec3(0.,sin(TIME*2.+s*50.)*.5,0.);
 vec3 c=CAMERA_POSITION_WORLD;p=mod(p-c+box*.5,box)-box*.5;
 a=step(s,much)*(1.-smoothstep(9.,16.5,length(p)))*smoothstep(.6,2.,length(p));
 vec3 v=(VIEW_MATRIX*vec4(c+p,1.)).xyz;vec3 dir=normalize((VIEW_MATRIX*vec4(vel,0.)).xyz);vec3 side=normalize(cross(dir,normalize(v)));
 v+=dir*VERTEX.y*(.16+.30*s)+side*VERTEX.x*(.028+.03*s);
 POSITION=PROJECTION_MATRIX*vec4(v,1.);
}
void fragment(){vec2 q=UV-.5;ALBEDO=tint;ALPHA=a*.62*smoothstep(.5,.1,length(q));}"""
 gusts.material_override=g
 ctx.world.add_child(land().off(gusts))
 gusts.hide()

# For the light and the fog: 0 clear, 1 you can't see the gate from the hall.
func white(): return blow*(1.-.72*roof)

func weather(dt):
 var out=clampf(map().snowing*1.4-.2,0.,1.)
 blow=move_toward(blow,out if storm[0] else 0.,dt*.09 if storm[0] else dt*.06)
 roof_in-=dt
 if roof_in<=0. and out>0.:
  roof_in=.25
  sheltered=indoors(ctx.cam.global_position)
 if out<=0.: sheltered=false
 roof=move_toward(roof,float(sheltered),dt*2.2)
 var day=clampf(1.-land().lights.turn,0.,1.)
 gusts.visible=blow>.02 and roof<.95
 if gusts.visible:
  gusts.material_override.set_shader_parameter("much",blow*(1.-roof))
  gusts.material_override.set_shader_parameter("tint",Vector3(.10,.13,.19).lerp(Vector3(.93,.96,1.),day))
 if is_instance_valid(map().flakes) and roof>.5: map().flakes.visible=false
 # Cold: no harm in it, but it gets in your eyes and your hands.
 var rate=-.05
 if out>.3 and not land().trucks.riding():
  rate=.0
  if storm[0]: rate=.013
  elif map().sky()>.6: rate=.0055
  else: rate=-.012
  if roof>.5: rate-=.008
  if hole(ctx.origin)>=0 and ctx.origin.y<ice_y-.3: rate=.30
  elif wire().hunters().any(func(h): return h.id!=wire().me() and h.p.distance_to(ctx.origin)<2.4): rate*=.35 if rate>0. else 1.5
 var w=warmth(ctx.origin)
 if w>0. and rate<.2: rate=-.16*w
 cold=clampf(cold+rate*dt,0.,1.)
 if land().down>0.: cold=minf(cold,.5)
 veil.visible=cold>.03 and ctx.mode=="hunt" and not land().looks.open
 if veil.visible:
  veil.get_child(0).material.set_shader_parameter("cold",cold)
  veil.get_child(0).material.set_shader_parameter("day",lerpf(.25,1.,day))
 shake_t+=dt*(5.+5.*cold)
 breath-=dt
 if out>.4 and breath<0. and land().puppet==null and land().down<=0. and not land().body.third:
  breath=randf_range(2.4,3.6)-1.1*cold
  var f=-ctx.cam.global_basis.z
  for i in 2: land().trucks.puff(ctx.cam.global_position+f*(.75+.1*i)-ctx.cam.global_basis.y*.30,f*(.35+.2*i)+Vector3(0,.12,0)+Vector3.RIGHT*blow*1.5,Color("dfe9ee"),.018,.035,.8,.22)
var sheltered=false

# A roof straight above and on every side. An arch, a ledge or a tree is no shelter.
func indoors(p):
 var space=ctx.get_world_3d().direct_space_state
 var open=0
 for i in 13:
  var way=Vector3.UP if i==0 else Vector3(cos(i*PI/6.),.6,sin(i*PI/6.)).normalized()
  var q=PhysicsRayQueryParameters3D.create(p,p+way*16.,land().step.SOLID)
  q.hit_back_faces=true
  if space.intersect_ray(q).is_empty():
   if i==0: return false
   open+=1
   if open>3: return false
 return true

func warmth(p):
 var best=0.
 for q in G.fires:
  var d=q3(q).distance_to(p)
  if d<7.5: best=maxf(best,1.-d/11.)
 if lit():
  for f in flames:
   var d=f[2].distance_to(p)
   if d<7.: best=maxf(best,1.-d/10.)
 return best

func lit(): return storm[0]==1 or map().sky()>.35

# Cold hands don't hold still.
func shiver():
 if cold<.2: return Vector3.ZERO
 var k=pow((cold-.2)/.8,1.4)*(.0125 if ctx.ads>.5 else .008)
 return Vector3(sin(shake_t*2.3)*.6+sin(shake_t*5.1+1.)*.4,sin(shake_t*1.9+2.)*.6+sin(shake_t*4.3)*.4,sin(shake_t*3.1)*.5)*k

func horn():
 for i in 3: ctx.sound.later(i*1.5,func(): if center!=null: ctx.sound.hear("titan_snort",q3(G.horn)+Vector3.UP,16.,.34+.03*i,12.))
 for f in folk: if f.e and is_instance_valid(f.e.root) and f.e.root.visible: f.says=5.; f.shout="STORM!" if int(f.long)%2 else "GET TO THE FIRES!"

# ---------------------------------------------------------------- getting about

func hang(): return ride!=null and ride.kind=="tow"
func seated(): return ride!=null and ride.kind in ["sled","hop"]
func rig():
 var side=Vector3(cos(ctx.yaw),0,-sin(ctx.yaw))
 var ahead=Vector3(-sin(ctx.yaw),0,-cos(ctx.yaw))
 if ride.kind=="gun":
  var g=guns[ride.i][0].global_transform
  return [g*Vector3(.24,-.06,.95),g*Vector3(-.24,-.06,.95)]
 var at=ctx.origin+Vector3.UP*1.325+ahead*.55
 return [at+side*.06,at-side*.06+Vector3.DOWN*.18-ahead*.1]

# For the body others see.
func pose(out):
 if ride==null: return
 match ride.kind:
  "sled","hop":
   var back=Transform3D(Basis(Vector3.UP,ride.yaw),ctx.origin)
   out.doing="drive"
   out.seat=Transform3D(Basis(Vector3.UP,ride.yaw),ctx.origin+Vector3.UP*.02)
   out.grab=[back*Vector3(.2,.72,-.52),back*Vector3(-.2,.72,-.52)]
   out.flat=true
   if ride.kind=="sled": out.sled=mine_sled.global_transform
  "tow","gun": out.grab=rig(); out.air=false
  "fish": out.grab=[ride.hand,ride.hand+Vector3.DOWN*.12+ride.way*-.22]

func hands():
 var out={}
 pose(out)
 if not out.has("grab"): return
 var inv=ctx.cam.global_transform.affine_inverse()
 var list=[]
 for q in out.grab:
  var l=inv*q
  l.z=minf(l.z,-.42)
  l.y=maxf(l.y,l.z*.66)
  list.append(l)
 land().arms.grab(list[0],list[1],Vector3(.3,-.45,.1))
 if land().body.back>0.: land().arms.root.visible=false

func busy(): return ride!=null and ride.kind!="fly"

func able():
 var T=land().trucks
 return ride==null and (map().knot==null or map().knot.ride==null) and not(T.riding() or T.carried or T.bed or land().haul.hold or land().limbs.carry or land().puppet or land().down>0. or land().looks.open) and ctx.limbs.arms(ctx.lost)>0

func floor_at(p,low=5.):
 var q=PhysicsRayQueryParameters3D.create(p+Vector3.UP*1.1,p+Vector3.DOWN*low,land().step.SOLID)
 var hit=ctx.get_world_3d().direct_space_state.intersect_ray(q)
 if hit and hit.normal.y>.4: return [hit.position.y,hit.normal]
 var e=1.
 var y=map().soil(p)
 return [y,Vector3(map().soil(p-Vector3(e,0,0))-map().soil(p+Vector3(e,0,0)),2.*e,map().soil(p-Vector3(0,0,e))-map().soil(p+Vector3(0,0,e))).normalized()]

func offer():
 if lake==null or ride!=null or not land().active(): return ""
 if Vector2(ctx.origin.x-lake.x,ctx.origin.z-lake.z).length()>700.: return ""
 if not able(): return ""
 for i in guns.size(): if within(guns[i][1],1.9): return "gun"
 if within(q3(G.horn),1.9): return "horn"
 for id in sleds: if is_instance_valid(sleds[id]) and sleds[id].visible and sleds[id].position.distance_to(ctx.origin)<2.2: return "hop"
 for s in parked: if Vector2(ctx.origin.x-s[0].x,ctx.origin.z-s[0].z).length()<3.1: return "sled"
 if Vector2(ctx.origin.x-G.tow[0][0]+1552.,ctx.origin.z-G.tow[0][1]+2168.).length()<3.: return "tow"
 for q in G.holes: if Vector2(ctx.origin.x-q[0]+1552.,ctx.origin.z-q[1]+2168.).length()<1.9 and absf(ctx.origin.y-ice_y)<1.: return "fish"
 if within(q3(G.chest),1.8): return "chest"
 return "talk" if near and facing() else ""

func press(k):
 if lake==null: return false
 if ride!=null:
  if k==KEY_F and ride.kind=="fish" and ride.bite>0.:
   wire().ask("map",["fish",[ride.n]])
   ctx.sound.own("cloth",3.)
   let_go()
   return true
  if k in [KEY_SPACE,KEY_F]: let_go()
  return k in [KEY_SPACE,KEY_F,KEY_Z,KEY_C,KEY_V,KEY_Q,KEY_R,KEY_G,KEY_B,KEY_1,KEY_2,KEY_3,KEY_4]
 if k!=KEY_F: return false
 match offer():
  "gun":
   for i in guns.size():
    if within(guns[i][1],1.9):
     hands_up()
     ride={"kind":"gun","i":i,"load":.4}
     ctx.yaw=guns[i][2]
     ctx.pitch=-.12
     break
  "horn":
   if storm[0]: ctx.say("IT'S ALREADY HERE",2.)
   elif tusk[0]==2: ctx.say("BRING IN THE ONE YOU GOT FIRST",2.5)
   else: wire().ask("map",["blow",[]])
  "sled":
   for s in parked:
    if Vector2(ctx.origin.x-s[0].x,ctx.origin.z-s[0].z).length()<3.1: sit(s[1])
  "hop":
   for id in sleds:
    if is_instance_valid(sleds[id]) and sleds[id].visible and sleds[id].position.distance_to(ctx.origin)<2.2:
     hands_up()
     ride={"kind":"hop","id":id,"yaw":sleds[id].global_rotation.y,"v":Vector3.ZERO}
     ctx.sound.own("cloth",3.)
     break
  "tow":
   hands_up()
   ride={"kind":"tow","d":0.}
   ctx.sound.own("gear",2.)
  "fish": cast()
  "chest":
   if chest_open==days: ctx.say("EMPTY   /   COME BACK TOMORROW",2.)
   else: wire().ask("map",["chest",[]])
  "talk":
   var f=facing()
   f.line+=1
   f.says=4.6
   ctx.sound.hear("man_notice",f.e.p+Vector3.UP*1.6,-13.,1.35 if f.name in WOMEN else .92+.02*fposmod(f.long,7.))
  _: return false
 return true

func hands_up():
 land().kit.tool=""
 land().arms.loading=0.
 land().prone=false
 ctx.ads=0.
 ctx.vertical=0.

func sit(yaw):
 hands_up()
 if not is_instance_valid(mine_sled): mine_sled=put("fr_sled",ctx.origin,yaw)
 mine_sled.show()
 ride={"kind":"sled","p":ctx.origin,"yaw":yaw,"v":Vector3(-sin(yaw),0,-cos(yaw))*1.5,"vy":0.,"air":0.,"lean":0.,"n":Vector3.UP,"fast":0.}
 ctx.yaw=yaw
 ctx.sound.own("cloth",3.)

func cast():
 var n=0
 var best=INF
 for i in G.holes.size():
  var d=Vector2(ctx.origin.x-G.holes[i][0]+1552.,ctx.origin.z-G.holes[i][1]+2168.).length()
  if d<best:
   best=d
   n=i
 var at=Vector3(G.holes[n][0]-1552.,ice_y,G.holes[n][1]-2168.)
 var way=(at-ctx.origin)*Vector3(1,0,1)
 if way.length()<.5: way=Vector3(-sin(ctx.yaw),0,-cos(ctx.yaw))
 way=way.normalized()
 hands_up()
 ctx.yaw=atan2(-way.x,-way.z)
 var hand=ctx.origin+Vector3.UP*.95+way*.42
 var tip=at+Vector3.UP*.95-way*.05
 for r in rod: if is_instance_valid(r): r.queue_free()
 rod=[rope(hand-way*.25-Vector3.UP*.06,tip,.016,Color("7a5c40")),rope(tip,at-Vector3.UP*.1,.005,Color("e8eef2"))]
 ride={"kind":"fish","n":n,"t":randf_range(4.,13.),"bite":0.,"hand":hand,"way":way,"at":at}
 ctx.sound.own("cloth",1.)

func let_go():
 if ride==null or ride.kind=="fly": return
 var was=ride
 ride=null
 match was.kind:
  "sled":
   mine_sled.hide()
   ctx.speed=was.v*Vector3(1,0,1)*.6
   if was.air>.15: ride={"kind":"fly"}; ride=null; ctx.vertical=was.vy
  "hop": ctx.speed=was.v*.6
  "fish":
   for r in rod: if is_instance_valid(r): r.queue_free()
   rod=[]
 ctx.sound.own("cloth",2.)

func crash(v,what):
 ride=null
 if is_instance_valid(mine_sled): mine_sled.hide()
 var way=v*Vector3(1,0,1)
 ctx.speed=Vector3.ZERO
 land().fling(way.normalized() if way.length()>.1 else Vector3.FORWARD,4.2,minf(way.length()*.55,11.))
 ctx.sound.own("hit_wood",4.)
 ctx.sound.own("land",4.)
 if what!="": ctx.say(what,1.6)
 for i in 14: land().trucks.puff(ctx.origin+Vector3(randf_range(-.6,.6),.3,randf_range(-.6,.6)),way*.2+Vector3(randf_range(-2,2),randf_range(1,3),randf_range(-2,2)),Color("f2f8fb"),.12,.3,1.1,.7)

func glide(dt):
 if lake==null or ride==null: return false
 if land().puppet or land().down>0.:
  if ride.kind=="sled" and is_instance_valid(mine_sled): mine_sled.hide()
  for r in rod: if is_instance_valid(r): r.queue_free()
  rod=[]
  ride=null
  return false
 match ride.kind:
  "sled": return slide_on(dt)
  "hop":
   var n=sleds.get(ride.id)
   if n==null or not is_instance_valid(n) or not n.visible:
    let_go()
    return true
   var old=ctx.origin
   ctx.origin=n.global_transform*Vector3(0,.08,.72)
   ride.v=((ctx.origin-old)/maxf(dt,.001)).limit_length(26.)
   ctx.yaw+=wrapf(n.global_rotation.y-ride.yaw,-PI,PI)
   ride.yaw=n.global_rotation.y
   look(1.02,-.0,dt,ride.v.length())
  "tow":
   ride.d+=TOW_SPEED*dt
   var left=ride.d
   var done=true
   for i in G.tow.size()-1:
    var a=flat3(G.tow[i],0.)
    var b=flat3(G.tow[i+1],0.)
    var l=a.distance_to(b)
    if left<l:
     var p=a.lerp(b,left/l)
     var way=(b-a)/l
     p.y=floor_at(Vector3(p.x,map().soil(p)+.3,p.z))[0]
     if ride.d<.5: ctx.yaw=atan2(-way.x,-way.z)
     ctx.origin=ctx.origin.lerp(p,1.-exp(-dt*12.))
     done=false
     break
    left-=l
   ctx.stride+=dt*3.
   if int(ride.d/4.)!=int((ride.d-TOW_SPEED*dt)/4.): ctx.sound.own("gear",-9.,1.3)
   if done:
    let_go()
    ctx.say("SLEDS ON YOUR LEFT   /   F",2.)
   look(1.6+.02*sin(ctx.stride*2.),0.,dt,0.)
  "gun": man_gun(dt)
  "fish":
   if ride.bite>0.:
    ride.bite-=dt
    if ride.bite<=0.: ride.t=randf_range(4.,11.)
   else:
    ride.t-=dt
    if ride.t<=0.:
     ride.bite=1.5
     ctx.sound.own("splash" if ctx.sound.has_method("own") else "land",2.)
   var tug=.10*sin(ctx.elapsed*26.) if ride.bite>0. else .012*sin(ctx.elapsed*1.7)
   for r in rod: if is_instance_valid(r): r.position.y=-maxf(0.,tug)*.8
   look(1.02,0.,dt,0.)
 if ride!=null: ctx.speed=Vector3.ZERO
 ctx.vertical=0.
 return true

func look(high,roll,dt,fast):
 ctx.height=lerpf(ctx.height,high,1.-exp(-dt*9.))
 land().shake=maxf(0.,land().shake-dt*1.8)
 var j=Vector3(sin(ctx.elapsed*47.),sin(ctx.elapsed*59.),0)*.012*land().shake
 ctx.cam.position=ctx.origin+Vector3.UP*ctx.height+j
 ctx.cam.rotation=Vector3(ctx.pitch,ctx.yaw,roll)+shiver()
 ctx.cam.fov=lerpf(ctx.cam.fov,74.+minf(fast,26.)*.55,1.-exp(-dt*4.))

# A sled: it goes where the slope wants, and the runners bite a little.
func slide_on(dt):
 var r=ride
 var S=land().step
 var turn=int(ctx.key(KEY_A))-int(ctx.key(KEY_D))
 var speed=Vector2(r.v.x,r.v.z).length()
 var ground=r.air<=.06
 var slick=on_ice(r.p+Vector3.DOWN*maxf(0.,r.p.y-ice_y)) if absf(r.p.y-ice_y)<.5 else false
 r.lean=lerpf(r.lean,turn*clampf(speed/10.,.15,1.),1.-exp(-dt*6.))
 var spin=r.lean*(2.0 if ground else .8)*clampf(speed/5.,.25,1.)*dt
 r.yaw+=spin
 ctx.yaw+=spin
 var ahead=Vector3(-sin(r.yaw),0,-cos(r.yaw))
 var side=ahead.cross(Vector3.UP)
 if ground:
  var pull=Vector3(0,-11.,0).slide(r.n)
  r.v+=Vector3(pull.x,0,pull.z)*dt
  var f=r.v.dot(ahead)
  var s=r.v.dot(side)
  s*=exp(-dt*(1.1 if slick else 5.2))
  var snow=map().paint_at(r.p)==9 or slick
  f-=signf(f)*minf(absf(f),(.22 if slick else (.45 if snow else 5.))*dt+f*f*.0052*dt)
  if ctx.key(KEY_S): f=move_toward(f,0.,(3.5 if slick else 8.)*dt)
  if ctx.key(KEY_W) and f<3.6: f+=5.5*dt
  r.v=ahead*f+side*s
 S.stand=ground
 var was=r.p
 var got=S.go(was,Vector3(r.v.x,0,r.v.z)*dt,-.02 if ground else r.vy*dt,1.15)
 var p=got[0]
 var low=map().soil(p)
 if p.y<low:
  p.y=low
  S.stand=true
 var real=(p-was)/maxf(dt,.0001)
 var flat=Vector2(real.x,real.z).length()
 if speed>7.5 and flat<speed*.45:
  ctx.origin=p
  crash(r.v,["WIPEOUT","THAT'S GOING TO BRUISE","TREE: 1, YOU: 0"][randi()%3])
  return true
 if flat<speed*.8: r.v*=flat/maxf(speed,.01)
 if S.stand:
  if r.air>.35:
   # Only what goes straight into the slope hurts.
   var under=floor_at(p,2.)[1]
   if -(Vector3(r.v.x,r.vy,r.v.z).dot(under))>12.5:
    ctx.origin=p
    crash(r.v,"STUCK THE LANDING   /   WITH YOUR FACE")
    return true
   land().shake=maxf(land().shake,clampf(r.air*.5,.2,.8))
   ctx.sound.own("land",3.)
   if r.air>1.1: ctx.say("%.1f SECONDS OF AIR"%r.air,1.6)
  r.air=0.
  # What it climbs on a ramp it keeps when the ramp ends.
  r.vy=lerpf(r.vy,clampf(real.y,-14.,11.),1.-exp(-dt*16.))
 else:
  r.air+=dt
  r.vy-=12.*dt
 r.p=p
 ctx.origin=p
 var q=floor_at(p,2.)
 r.n=r.n.lerp(q[1] if r.air<.06 else Vector3(0,1,0),1.-exp(-dt*9.)).normalized()
 var up=r.n
 var z=-(ahead.slide(up)).normalized()
 mine_sled.global_transform=Transform3D(Basis(up.cross(z),up,z)*Basis(Vector3.BACK,r.lean*.16),p)
 r.fast+=speed*dt
 if r.air<=0. and speed>6. and int(r.fast/1.6)!=int((r.fast-speed*dt)/1.6):
  for i in [-.4,.4]: land().trucks.puff(p+side*i-ahead*-.9,-r.v*.1+Vector3.UP*randf_range(.6,1.6)+side*(-turn*2.),Color("f2f8fb"),.06,.22,.6,.5)
 if int(r.fast/5.)!=int((r.fast-speed*dt)/5.) and r.air<=0.: ctx.sound.own("cloth",-6.+minf(speed*.3,7.),.7)
 land().shake=maxf(land().shake,clampf((speed-9.)*.012,0.,.16) if r.air<=0. else 0.)
 if hole(p)>=0 and p.y<ice_y-.2: let_go()
 look(1.0,r.lean*.10,dt,speed)
 ctx.speed=Vector3.ZERO
 ctx.vertical=0.
 if speed<.3 and ctx.key(KEY_S) and ground: let_go()
 return true

# ---------------------------------------------------------------- the harpoon guns

func man_gun(dt):
 var g=guns[ride.i]
 ctx.yaw=g[2]+clampf(wrapf(ctx.yaw-g[2],-PI,PI),-1.35,1.35)
 ctx.pitch=clampf(ctx.pitch,-.62,.42)
 var b=Basis(Vector3.UP,ctx.yaw)*Basis(Vector3.RIGHT,ctx.pitch)
 var n=g[0]
 ride.load=maxf(0.,ride.load-dt)
 var back=smoothstep(2.2,2.6,ride.load)*.35
 n.global_transform=Transform3D(b,g[1]+Vector3.UP*1.32+b.z*back)
 var foot=g[1]+Basis(Vector3.UP,ctx.yaw)*Vector3(0,0,1.25)
 ctx.origin=ctx.origin.lerp(Vector3(foot.x,g[1].y,foot.z),1.-exp(-dt*14.))
 ctx.height=1.68
 land().shake=maxf(0.,land().shake-dt*1.8)
 ctx.cam.position=g[1]+Vector3.UP*1.32+b*Vector3(0,.36,1.05)+Vector3(sin(ctx.elapsed*47.),sin(ctx.elapsed*59.),0)*.012*land().shake
 ctx.cam.rotation=Vector3(ctx.pitch,ctx.yaw,0)+shiver()*.5
 ctx.cam.fov=lerpf(ctx.cam.fov,48. if ctx.party.mouse_down(MOUSE_BUTTON_RIGHT) else 70.,1.-exp(-dt*9.))
 if ctx.party.mouse_down(MOUSE_BUTTON_LEFT) and ride.load<=0. and ctx.mode=="hunt":
  ride.load=2.6
  land().shake=.9
  loose(ride.i,ctx.yaw,ctx.pitch,true)
  wire().ask("map",["bolt",[ride.i,ctx.yaw,ctx.pitch,wire().me()]])

func loose(i,yaw,pitch,own):
 var b=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)
 var at=guns[i][1]+Vector3.UP*1.32+b*Vector3(0,.06,-2.)
 var n=put("fr_bolt",at)
 n.global_transform=Transform3D(b,at)
 bolts.append({"n":n,"p":at,"v":-b.z*95.,"t":0.,"own":own})
 if not own: guns[i][0].global_basis=b
 ctx.sound.hear("crossbow" if false else "hit_metal",at,8.,.55,4.)
 ctx.sound.hear("titan_ram" if false else "land",at,8.,.7,4.)
 for k in 8: land().trucks.puff(at,-b.z*randf_range(2,7)+Vector3(randf_range(-1,1),randf_range(0,1),randf_range(-1,1)),Color("d8dde0"),.1,.35,.8,.5)

func fly_bolts(dt):
 for b in bolts.duplicate():
  b.t+=dt
  if not is_instance_valid(b.n):
   bolts.erase(b)
   continue
  if b.has("stuck"):
   if b.has("on") and not is_instance_valid(b.on): b.t=99.
   if b.t>14.:
    b.n.queue_free()
    bolts.erase(b)
   continue
  b.v.y-=7.5*dt
  var to=b.p+b.v*dt
  var hit=ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(b.p,to,land().SHOT))
  var end=hit.position if hit else to
  var got={}
  for e in land().actors:
   if e.person or not is_instance_valid(e.root) or e.p.distance_to(b.p)>16.: continue
   var h=land().trace_actor(e,b.p,end)
   if h and (got.is_empty() or h.at.distance_to(b.p)<got.at.distance_to(b.p)): got=h
  if got:
   ctx.sound.hear("hit_flesh",got.at,8.,.7)
   if b.own: land().strike(got,{"power":700.,"mine":true},b.v.normalized())
   if got.has("name") and got.e.parts.has(got.name) and is_instance_valid(got.e.parts[got.name].mesh):
    var m=got.e.parts[got.name].mesh
    var xf=Transform3D(Basis.looking_at(b.v.normalized()),got.at)
    b.n.reparent(m)
    b.n.global_transform=xf
    b.on=m
   b.stuck=true
   b.t=0.
  elif hit:
   b.n.global_transform=Transform3D(Basis.looking_at(b.v.normalized()),hit.position-b.v.normalized()*.25)
   ctx.sound.hear("hit_wood",hit.position,2.,.8)
   b.stuck=true
   b.t=0.
   for k in 6: land().trucks.puff(hit.position,Vector3(randf_range(-2,2),randf_range(1,4),randf_range(-2,2)),Color("eef6fa"),.1,.25,.7,.7)
  else:
   b.p=to
   b.n.global_transform=Transform3D(Basis.looking_at(b.v.normalized()),to)
   if b.t>6.:
    b.n.queue_free()
    bolts.erase(b)

# ---------------------------------------------------------------- the White Tusk

func beast_here(): return beast!=null and is_instance_valid(beast.root)

# A white winter coat over its whole hide, and on top of that the ice, in three layers.
func coat(e):
 shells=[[],[],[]]
 e.white=true
 var r=RandomNumberGenerator.new()
 r.seed=77
 for name in e.parts:
  var part=e.parts[name]
  if part.lost or not is_instance_valid(part.mesh) or not(name in ["body","head"] or name.begins_with("leg") or name.begins_with("shin") or name.begins_with("ear") or name=="jaw"): continue
  var B=part.box
  var skin=[]
  var plates=[[],[],[]]
  var mid=B.get_center()
  for i in range(0,part.tris.size()-2,3):
   var a=part.tris[i]
   var b=part.tris[i+1]
   var c=part.tris[i+2]
   var n=(c-a).cross(b-a)
   var size=n.length()*.5
   if size<1e-7: continue
   n=n.normalized()
   var m=(a+b+c)/3.
   if n.dot(m-mid)<0.: n=-n
   var tone=Color("e9f0f4",.97).darkened(r.randf()*.10)
   var o=n*.012
   skin.append([a+o,b+o,c+o,tone])
   skin.append([a+o,c+o,b+o,tone])
   if size<.0025 or n.y<-.45 or not name in ["body","head"] and not name.begins_with("leg"): continue
   if r.randf()>.62: continue
   # A slab of ice, and now and then a spike on it.
   var col=Color(["a9d2ea","cfe9f6","8fc2e4","bfe0f2"][r.randi()%4],.5)
   var k=r.randi()%3
   var t=r.randf_range(.05,.11)*(1. if name in ["body","head"] else .6)
   var g=1.12
   var A=m+(a-m)*g+n*t
   var D=m+(b-m)*g+n*t
   var E=m+(c-m)*g+n*t
   for f in [[A,D,E],[a,b,D],[a,D,A],[b,c,E],[b,E,D],[c,a,A],[c,A,E]]:
    plates[k].append([f[0],f[1],f[2],col])
    plates[k].append([f[0],f[2],f[1],col])
   if n.y>.25 and r.randf()<.55 and name in ["body","head"]:
    var tip=m+(n+Vector3.UP*.35+Vector3(0,0,.45)).normalized()*r.randf_range(.25,.62)
    for f in [[A,D],[D,E],[E,A]]:
     plates[k].append([f[0],f[1],tip,Color("d8f0fc",.5)])
     plates[k].append([f[1],f[0],tip,Color("d8f0fc",.5)])
  if name=="head":
   for d in [-1.,1.]:          # tusks of ice, and pale eyes
    var root=Vector3(mid.x+d*B.size.x*.36,B.position.y+B.size.y*.28,B.position.z+B.size.z*.12)
    var P=[root,root+Vector3(d*.22,.05,-.42),root+Vector3(d*.26,.38,-.78),root+Vector3(d*.12,.82,-.92)]
    for j in 3:
     var w0=[.13,.11,.08][j]
     var w1=[.11,.08,.0][j]
     for h in 6:
      var q0=Vector3(cos(h*TAU/6.),sin(h*TAU/6.),0)
      var q1=Vector3(cos((h+1)*TAU/6.),sin((h+1)*TAU/6.),0)
      for f in [[P[j]+q0*w0,P[j]+q1*w0,P[j+1]+q1*w1],[P[j]+q0*w0,P[j+1]+q1*w1,P[j+1]+q0*w1]]:
       skin.append([f[0],f[1],f[2],Color("d4ecf8",.6)])
       skin.append([f[0],f[2],f[1],Color("d4ecf8",.6)])
    var eye=Vector3(mid.x+d*B.size.x*.30,B.end.y-B.size.y*.33,mid.z-B.size.z*.05)
    for h in 6:
     var u=Vector3(0,cos(h*TAU/6.),sin(h*TAU/6.))*.10
     var v=Vector3(0,cos((h+1)*TAU/6.),sin((h+1)*TAU/6.))*.10
     for x in [-.11,.11]:
      skin.append([eye+u,eye+v,eye+Vector3(x,0,0),Color("7fd4ff",.01)])
      skin.append([eye+v,eye+u,eye+Vector3(x,0,0),Color("7fd4ff",.01)])
  for q in [[skin,-1],[plates[0],0],[plates[1],1],[plates[2],2]]:
   if q[0].is_empty(): continue
   var n=MeshInstance3D.new()
   n.mesh=land().faces(q[0])
   n.material_override=land().skin
   part.mesh.add_child(n)
   if q[1]>=0: shells[q[1]].append(n)
 chipped(tusk[2],false)

# Layer after layer comes off.
func chipped(left,loud=true):
 var want=ceili(clampf(left,0.,100.)/33.4)
 for i in shells.size():
  for n in shells[i]:
   if not is_instance_valid(n) or not n.visible or i<want: continue
   n.hide()
   if loud:
    for k in 5: land().trucks.puff(n.global_transform*(n.get_aabb().position+n.get_aabb().size*Vector3(randf(),randf(),randf())),Vector3(randf_range(-4,4),randf_range(1,5),randf_range(-4,4)),Color("cfe9f6"),.10,.03,1.3,.9)
 if loud and beast_here(): ctx.sound.hear("glass" if false else "hit_metal",beast.p+Vector3.UP,8.,1.7,4.)

# While there is ice on it, most of a shot only goes into the ice. Host only.
func chip(e,power):
 if e!=beast or tusk[2]<=0.: return power
 hurt_at=ctx.elapsed
 var hard=power*(2.2 if power>=500. else 1.)*(2.4 if warmth(e.p)>0. else 1.)
 var was=tusk[2]
 tusk[2]=maxf(0.,tusk[2]-hard/(42.+18.*wire().hunters().size()))
 if ceili(was/33.4)!=ceili(tusk[2]/33.4): say("chip",tusk[2])
 if tusk[2]<=0.: wire().tell("THE ICE IS OFF   /   NOW IT BLEEDS",3.)
 return power*.12

func rouse():
 # Out of the white, a good way off from everybody.
 var best=null
 var far=-1.
 for q in G.lairs:
  var p=flat3(q,0.)
  var d=INF
  for h in wire().hunters(): d=minf(d,Vector2(h.p.x-p.x,h.p.z-p.z).length())
  if d>120. and d<520. and (best==null or randf()<.4 or d<far):
   best=p
   far=d
 if best==null: best=flat3(G.lairs[0],0.)
 var e=land().add(["titan",best.x,best.z])
 if e==null: return
 e.hp*=2.1+.5*wire().hunters().size()
 e.max=e.hp
 e.mode="stalk"
 beast=e
 tusk=[1,e.get("nid",-1),100.]
 hurt_at=-99.
 coat(e)
 wire().spread("map",[map().snapshot(),ctx.earned])
 wire().tell("SOMETHING BIG IS COMING   /   WATCH FOR TRACKS",4.5)
 say("roar",[best.x,best.z])

func mind(e,dt):
 if lake==null: return false
 var h=hole(e.p)
 if h>=0 and not e.person:
  # In the water up to the neck. It won't come out again.
  var bed=map().soil(e.p)
  e.p.y=move_toward(e.p.y,bed-.25,dt*4.)
  e.v=0.
  e.push=Vector3.ZERO
  e.mode="stun"
  e.left=1.
  e.beat+=dt*6.
  e.yaw+=sin(ctx.elapsed*3.+e.p.x)*dt*.8
  e.hp-=(e.get("max",e.hp) if e.has("max") else 900.)*.10*dt
  if e==beast: tusk[2]=maxf(0.,tusk[2]-dt*12.)
  if e.hp<=0.: land().kill(e,Vector3.ZERO)
  return true
 if e!=beast: return false
 var q=null
 var near_by=INF
 for o in wire().hunters():
  if o.down: continue
  var d=Vector2(o.p.x-e.p.x,o.p.z-e.p.z).length()
  if d<near_by:
   near_by=d
   q=o
 if q==null or near_by>420.: return false
 if near_by<48.:
  e.alert=maxf(e.alert,6.)
  return false
 # It knows where you are long before you know where it is.
 var L=land()
 L.steer(e,q.p,7.5,dt,2.6)
 var facing=Vector3(-sin(e.yaw),0,-cos(e.yaw))
 e.mode="stalk"
 var next=map().no_climb(e.p,L.slide(e.p+facing*e.v*dt,1.35),2.6)
 if next.distance_to(e.p)<e.v*dt*.25 and e.v>2.: e.yaw+=1.1*e.side*dt*6.
 e.p=next
 e.p.y=map().hog_floor(e.p)
 e.beat+=e.v*dt*1.75
 return true

func tracks(dt):
 var many=prints.multimesh
 for i in 180:
  if print_age[i]<=0.: continue
  var was=int(print_age[i]*4.)
  print_age[i]-=dt*(1. if storm[0] else .35)
  if int(print_age[i]*4.)==was: continue
  var c=many.get_instance_color(i)
  c.a=clampf(print_age[i]/28.,0.,1.)*.85
  many.set_instance_color(i,c)
  if print_age[i]<=0.: many.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*.001),Vector3(0,-900,0)))
 if tusk[0]!=1 or not beast_here() or beast.dead: return
 if print_at!=null and print_at.distance_to(beast.p)<.85: return
 var way=(beast.p-print_at) if print_at!=null else Vector3(-sin(beast.yaw),0,-cos(beast.yaw))
 print_at=beast.p
 if way.length()>6.: return
 var s=Vector3(way.z,0,-way.x).normalized()*(.48 if print_n%2 else -.48)
 var p=beast.p+s
 p.y=map().soil(p)+.045
 var n=floor_at(p)[1]
 var z=(-way).slide(n).normalized()
 if z.length()<.5: return
 var hurt=beast.hp<beast.get("max",beast.hp)*.985 or tusk[2]<=0.
 many.set_instance_transform(print_n,Transform3D(Basis(n.cross(z).normalized(),n,z),p))
 many.set_instance_color(print_n,Color("7a0f10",.85) if hurt and print_n%3==0 else Color("5f7f9a",.85))
 print_age[print_n]=34.
 print_n=(print_n+1)%180

# ---------------------------------------------------------------- told around

func asked(what,a=[]):
 match what:
  "blow":
   if storm[0] or tusk[0]==2: return
   storm=[0,9]
   warned=true
   say("horn",0)
   wire().tell("YOU CALLED IT   /   GET READY",3.)
  "fish":
   var r=randf()
   if r<.07:
    var q=G.holes[a[0]]
    var e=land().add(["forager",q[0]-1552.+1.6,q[1]-2168.+1.])
    if e: land().startle(25.,e.p)
    wire().tell("THAT'S NOT A FISH",2.5)
   elif r<.22: wire().tell(["A BOOT","ANOTHER BOOT. THE LEFT ONE","SOMEBODY'S HAT"][randi()%3],2.)
   elif r<.90:
    var m=randi_range(12,34)
    wire().pay(m,"NICE FISH   /   +$%d"%m)
   else: wire().pay(120,"THE BIG ONE   /   +$120")
  "chest":
   if chest_open==days: return
   chest_open=days
   wire().pay(250,"THE CAPTAIN'S SHARE   /   +$250")
   wire().spread("map",[map().snapshot(),ctx.earned])
  "bolt":
   say("bolt",a)

func heard(what,a):
 if lake==null: return
 match what:
  "horn": horn()
  "storm":
   if a and near: ctx.sound.own("radio")
  "crack":
   if stress[a[0]]!=a[1]:
    stress[a[0]]=a[1]
   if a[1]>0. and lids[a[0]][1].distance_to(ctx.origin)<60.: ctx.sound.hear("creak",lids[a[0]][1],6.,.5+.5*a[1],3.)
   if a[1]>.4 and at_lid(ctx.origin,a[0],0.): land().shake=maxf(land().shake,.35); ctx.say("THE ICE IS CRACKING",1.2)
   tell_ice()
  "ice":
   thin[a[0]]=float(a[1])
   stress[a[0]]=0.
   tell_ice()
   if a[1]>0:
    var p=lids[a[0]][1]
    ctx.sound.hear("hit_metal",p,10.,.6,5.)
    ctx.sound.hear("creak",p,10.,.4,5.)
    if p.distance_to(ctx.origin)<90.:
     if at_lid(ctx.origin,a[0],1.): land().shake=1.; land().step.stand=false
     for k in 34:
      var q=p+Vector3(randf_range(-1,1),0,randf_range(-1,1))*lids[a[0]][2]*.8
      land().trucks.puff(q,Vector3(randf_range(-2,2),randf_range(2,6),randf_range(-2,2)),Color("cfe9f6" if k%2 else "6fa8c4"),.22,.06,1.5,.9)
  "chip":
   tusk[2]=float(a)
   chipped(float(a))
  "roar":
   ctx.sound.hear("titan_snort",Vector3(a[0],map().soil(Vector3(a[0],0,a[1]))+2.,a[1]),18.,.5,14.)
  "bolt": if a[3]!=wire().me(): loose(a[0],a[1],a[2],false)

func state(): return [storm.duplicate(),thin.map(func(v): return ceili(v)),tusk.duplicate(),chest_open==days]
func receive(s):
 if lake==null: return
 storm=s[0].duplicate()
 var new=false
 for i in thin.size():
  if (thin[i]>0.)!=(s[1][i]>0): new=true
  thin[i]=float(s[1][i])
 if new: tell_ice()
 if s[2][2]!=tusk[2]: chipped(s[2][2],false)
 tusk=s[2].duplicate()
 chest_open=days if s[3] else -1
 if tusk[0]==0: beast=null
 elif tusk[1]>=0 and not beast_here():
  var e=wire().by_id.get(tusk[1])
  if e and is_instance_valid(e.root):
   beast=e
   if not e.has("white"): coat(e)

# ---------------------------------------------------------------- the host looks after it

func watch():
 if lake==null: return
 var who=wire().hunters().filter(func(h): return Vector2(h.p.x-center.x,h.p.z-center.z).length()<620. and h.p.y>center.y-60.)
 if who: crowd()
 var was=storm[0]
 if was==0:
  if who or storm[1]<30.: storm[1]-=.3
  if storm[1]<20. and not warned and who:
   warned=true
   say("horn",0)
   wire().tell("THE HORN   /   STORM COMING",4.)
  if storm[1]<=0.:
   storm=[1,STORM]
   warned=false
   spawn_in=14.
 else:
  var fight=tusk[0]==1 and ctx.elapsed-hurt_at<25.
  if not fight or storm[1]>4.: storm[1]-=.3
  if spawn_in>0.:
   spawn_in-=.3
   if spawn_in<=0. and who and tusk[0]==0: rouse()
  if storm[1]<=0. or who.is_empty() and storm[1]<STORM-60.:
   storm=[0,randf_range(260.,440.)]
   if tusk[0]==1:
    if beast_here() and not beast.dead: wire().vanish([beast])
    beast=null
    tusk=[0,-1,100.]
    wire().tell("THE STORM IS OVER   /   IT GOT AWAY",4.)
 if storm[0]!=was:
  say("storm",storm[0])
  wire().spread("map",[map().snapshot(),ctx.earned])
 if tusk[0]==0: return
 if not beast_here() or not beast in land().actors:
  if tusk[0]==2 or beast==null or not beast_here():
   tusk=[0,-1,100.]
   beast=null
   wire().spread("map",[map().snapshot(),ctx.earned])
  return
 # Any fire it comes near eats into the ice.
 if tusk[0]==1 and tusk[2]>0. and warmth(beast.p)>0.:
  var old=tusk[2]
  tusk[2]=maxf(0.,tusk[2]-2.2)
  if ceili(old/33.4)!=ceili(tusk[2]/33.4): say("chip",tusk[2])
 if beast.dead and tusk[0]==1:
  tusk[0]=2
  tusk[2]=0.
  say("chip",0.)
  wire().tell("IT'S DOWN   /   CARRY IT TO THE FIRE IN TOWN",5.)
  wire().spread("map",[map().snapshot(),ctx.earned])
 if not beast.dead or not land().haul.carcass(beast): return
 var p=land().haul.middle(beast)
 var d=flat3(G.drop,center.y)
 if Vector2(p.x-d.x,p.z-d.z).length()>4.5: return
 var e=beast
 if e.has("nid"): wire().spread("sold",[e.nid])
 beast=null
 tusk=[0,-1,100.]
 map().vanish(e)
 wire().pay(TUSK_PAY,"THE WHITE TUSK   /   +$%d"%TUSK_PAY)
 wire().spread("map",[map().snapshot(),ctx.earned])
 for f in folk: if f.e and is_instance_valid(f.e.root) and f.e.root.visible: f.says=6.; f.shout="THE WHITE TUSK!" if int(f.long)%2 else "DRINKS ON JARL HAAKON!"

func lost(): pass

func always(dt):
 if map().clock<was_clock-600.: days+=1
 was_clock=map().clock
 var far=Vector2(ctx.origin.x-lake.x,ctx.origin.z-lake.z).length()
 weather(dt)
 sheet.visible=far<1500.
 prints.visible=far<700.
 var on=lit()
 for f in flames:
  f[0].visible=on and far<900.
  f[1].visible=f[0].visible
  if f[0].visible:
   var k=.9+.14*sin(ctx.elapsed*11.+f[2].x)+.08*sin(ctx.elapsed*23.+f[2].z)
   f[0].scale=Vector3(k,.92+.2*absf(sin(ctx.elapsed*7.+f[2].z)),k)
   f[0].rotation.y=ctx.elapsed*1.3+f[2].x
   f[1].light_energy=4.6*k
 if far<900. or not bolts.is_empty(): fly_bolts(dt)
 if far<700.: tracks(dt)
 # Friends on sleds.
 for id in wire().mates:
  var m=wire().mates[id]
  var s=m.now.extra.get("sled") if m.now else null
  if s==null:
   if sleds.has(id) and is_instance_valid(sleds[id]): sleds[id].hide()
   continue
  if not sleds.has(id) or not is_instance_valid(sleds[id]): sleds[id]=put("fr_sled",s.origin)
  var n=sleds[id]
  n.show()
  if n.position.distance_to(s.origin)>6.: n.global_transform=s
  else:
   # Between two messages it follows its rider.
   var u=clampf((wire().clock-m.at)/m.span,0.,1.25)
   var a=m.was.extra.get("sled",s) if m.was else s
   n.global_transform=Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(s.basis.get_rotation_quaternion(),minf(u,1.))),a.origin.lerp(s.origin,u))
 for id in sleds.keys(): if not wire().mates.has(id):
  if is_instance_valid(sleds[id]): sleds[id].queue_free()
  sleds.erase(id)

func moves(_dt): pass

func hud():
 if lake==null: return
 if ride!=null:
  match ride.kind:
   "sled": land().trucks.hint("A D   STEER     S   BRAKE     SPACE   BAIL OUT")
   "hop": land().trucks.hint("SPACE   JUMP OFF")
   "tow": land().trucks.hint("SPACE   LET GO")
   "gun": land().trucks.hint("CLICK   FIRE     F   STEP AWAY" if ride.load<=0. else "RELOADING")
   "fish": land().trucks.hint("F   PULL!" if ride.bite>0. else "WAIT FOR IT     SPACE   GIVE UP")
 else:
  match offer():
   "gun": land().trucks.hint("F   USE THE HARPOON GUN")
   "horn": land().trucks.hint("F   BLOW THE HORN   /   CALLS THE STORM" if storm[0]==0 else "THE HORN")
   "sled": land().trucks.hint("F   TAKE A SLED")
   "hop": land().trucks.hint("F   HOP ON BEHIND")
   "tow": land().trucks.hint("F   GRAB THE ROPE   /   UP TO THE RUN")
   "fish": land().trucks.hint("F   DROP A LINE")
   "chest": land().trucks.hint("F   OPEN THE CHEST" if chest_open!=days else "EMPTY TODAY")
   "talk": land().trucks.hint("F   TALK TO "+facing().name)
 if tusk[0]==2 and beast_here():
  var hold=land().haul.hold
  if hold and hold.e==beast: map().point_at(flat3(G.drop,center.y+1.),"BRING IT HERE   $%d"%TUSK_PAY)
  elif land().haul.carcass(beast): map().point_at(land().haul.middle(beast)+Vector3.UP,"THE WHITE TUSK")
 if blow>.25 and storm[0]:
  ctx.rect(440,20,400,40,ctx.INK)
  ctx.center(47,"BLIZZARD" if tusk[0]!=1 else "BLIZZARD   /   THE WHITE TUSK IS OUT",17,ctx.WHITE if tusk[0]!=1 else ctx.GOLD)
 if cold>.45 and ctx.mode=="hunt" and ride==null and offer()=="": land().trucks.hint("YOU'RE FREEZING   /   FIND A FIRE")

func bang(p,radius):
 super(p,radius)
func ping(_body): return false
func marked(_e): pass
func notice(): pass
