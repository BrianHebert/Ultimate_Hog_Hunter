extends "res://systems/system.gd"

# Swimming. Where the water is deep you lie in it and pull yourself along: a crawl on top,
# breast strokes below. Look down and swim, or hold C, to dive; space brings you up. Under
# water there is air for half a minute.
const AIR=35.
const TOP=.17            # the eye over the water
const TALL=1.42          # from the feet to the eye while you float
var on=false
var mix=0.
var eye_y=0.
var u=0.                 # where the stroke is
var pace=0.              # 0 treading water, 1 all out
var under=0.             # 0 on top, 1 below
var air=AIR
var v=Vector3.ZERO
var gulp=0.
var last=Vector3.INF
var plunge=0.           # just fell in: the water throws you back up
var veil
var gone=0.

func land(): return ctx.lowland
func map(): return ctx.lowland.map

func at_liberty():
 var L=land()
 var T=L.trucks
 return not (T.riding() or T.bed or T.seat or T.carried or L.haul.hold or L.limbs.carry or L.puppet or L.down>0. or map().climbing>0. or map().riding or L.step.busy())

# Deep enough to lose the ground, and in it.
func wants():
 var M=map()
 var p=ctx.origin
 if not at_liberty() or M.on_bridge(p)>-INF and p.y>M.on_bridge(p)-.4: return false
 if M.frost!=null and M.frost.lake!=null and M.frost.hole(p)>=0: return false
 var w=M.water_level(p)
 var deep=w-M.soil(p)
 if on: return deep>1.28 and p.y<w-.2
 return deep>1.45 and p.y<w-1.05

# Instead of a walk: answers where the body ends up.
func move(dt):
 var M=map()
 var p=ctx.origin
 var w=M.water_level(p)
 if on and p.distance_to(last)>2.5: on=false
 if not on:
  on=true
  eye_y=minf(p.y+ctx.height,w+.6)
  v=Vector3(ctx.speed.x,minf(0.,ctx.vertical)*.5,ctx.speed.z).limit_length(6.)
  land().prone=false
  plunge=2.5
  splash(p,w,10)
 var ahead=float(ctx.key(KEY_W))-float(ctx.key(KEY_S))
 var side=float(ctx.key(KEY_D))-float(ctx.key(KEY_A))
 var fast=ctx.key(KEY_SHIFT) and ahead>0.
 var dip=clampf(ctx.pitch,-1.2,1.2)
 var below=eye_y<w-.12
 var nose=dip if below or dip<-.55 else 0.
 var to=(Vector3(0,sin(nose),-cos(nose))*ahead+Vector3(side,0,0)).limit_length(1.).rotated(Vector3.UP,ctx.yaw)
 var hands=land().limbs.arms()
 to*=(4.1 if fast else 2.5)*[.35,.65,1.][hands]
 plunge=maxf(0.,plunge-dt) if eye_y<w else 0.
 if ctx.key(KEY_SPACE): to.y+=2.
 if ctx.key(KEY_CTRL) or ctx.key(KEY_C): to.y-=2.
 elif plunge>0.: to.y+=2.6
 elif below and absf(to.y)<.3: to.y+=.35
 v=v.move_toward(to,dt*(7. if to.length()>.1 else 3.))
 var flat=Vector3(v.x,0,v.z)
 pace=lerpf(pace,clampf(v.length()/3.2,0.,1.),1.-exp(-dt*5.))
 var was=u
 u+=dt*lerpf(1.7,5.2 if fast else 3.9,pace)
 under=move_toward(under,float(eye_y<w-.1),dt*2.5)
 # The body is a short thing around the eyes, so that it fits under docks and ledges.
 var low=.46
 var q=Vector3(p.x,eye_y-low,p.z)
 var S=land().step
 if S.ready():
  S.stand=false
  q=S.go(q,flat*dt,v.y*dt if v.y>0. else minf(-.0001,v.y*dt),.64)[0]
  S.stand=false
 else: q+=v*dt
 var wall=M.rim(q,.36)
 if wall: q=wall[0]
 w=M.water_level(q)
 var ground=M.soil(q)
 eye_y=q.y+low
 # On top you ride the waves.
 var roof=w+TOP+.035*sin(ctx.elapsed*1.9)+.03*pace*sin(u*2.)
 if eye_y>roof or (v.y>=0. and eye_y>w-.1): 
  if eye_y<w-.02 and under>.5: ctx.sound.own("splash",-11.,1.25)
  eye_y=lerpf(eye_y,roof,1.-exp(-dt*9.)) if eye_y<roof else maxf(roof,eye_y-dt*3.)
  v.y=minf(v.y,0.) if eye_y>=roof-.02 else v.y
 eye_y=maxf(eye_y,ground+.5)
 var feet=maxf(eye_y-TALL,ground+.04)
 ctx.speed=flat
 ctx.vertical=0.
 breathe(dt,w)
 strokes(was,w)
 last=Vector3(q.x,feet,q.z)
 return last

func height(): return eye_y-ctx.origin.y

func leave():
 if not on: return
 on=false
 under=0.
 land().step.stand=true
 ctx.height=maxf(.5,eye_y-ctx.origin.y)

func breathe(dt,w):
 if eye_y<w-.06: air=maxf(0.,air-dt)
 else:
  if air<9.: ctx.sound.own("pant",-3.)
  air=minf(AIR,air+dt*12.)
 if air<=0.:
  gulp-=dt
  if gulp<=0.:
   gulp=1.
   land().wound(12.,Vector3.ZERO)

func strokes(was,w):
 # One splash for every hand that goes in, and a wake behind a fast swimmer.
 if under<.3 and pace>.25 and floori(u/PI)!=floori(was/PI):
  var d=1. if floori(u/PI)%2==0 else -1.
  ctx.sound.own("splash",-15.+4.*pace,randf_range(1.35,1.6))
  var b=Basis(Vector3.UP,ctx.yaw)
  for i in 4: land().trucks.puff(Vector3(ctx.origin.x,w+.03,ctx.origin.z)+b*Vector3(.28*d,0,-.6),b*Vector3(randf_range(-.7,.7),randf_range(.7,1.5),randf_range(-.6,.3)),Color("e4f2f2"),.04,.16,.5,.7)
 if under>.6 and fmod(ctx.elapsed,.5)<.02: land().trucks.puff(ctx.cam.global_position+ctx.cam.global_basis*Vector3(.1,-.16,-.35),Vector3(0,.9,0),Color("cfe9ee"),.02,.05,.9,.55)

func splash(p,w,n):
 for i in n: land().trucks.puff(Vector3(p.x,w+.05,p.z),Vector3(randf_range(-1.6,1.6),randf_range(1.2,2.8),randf_range(-1.6,1.6)),Color("e4f2f2"),.08,.34,.7,.75)

# ---------------------------------------------------------------- how it looks

# Both hands for a stroke, seen from between the eyes: x to the right, -z ahead.
static func hand(t,d,fast,deep):
 var a=t+(0. if d>0. else PI)
 var pull=sin(a)
 var crawl=Vector3(.27*d+.05*d*pull,-.16-.36*maxf(0.,pull)+.20*maxf(0.,-pull),-.26-.46*cos(a))
 var b=t*.8
 var frog=Vector3(d*(.10+.44*maxf(0.,sin(b))),-.14-.10*maxf(0.,sin(b)),-.34-.34*cos(b))
 var tread=Vector3(d*(.42+.11*sin(t*1.3)),-.34+.03*cos(t*1.3),-.36+.06*cos(t*1.3))
 return tread.lerp(crawl.lerp(frog,deep),smoothstep(.12,.5,fast))

func pose(s):
 var e=Transform3D(Basis(Vector3.UP,ctx.yaw)*Basis(Vector3.RIGHT,clampf(ctx.pitch,-1.1,1.1)*under),Vector3(ctx.origin.x,eye_y,ctx.origin.z))
 s.grab=[e*hand(u,1.,pace,under),e*hand(u,-1.,pace,under)]
 s.swim=[u,pace,under,eye_y-ctx.origin.y]
 s.air=true

# First person: your own hands, when they come into view.
func hands():
 var A=land().arms
 var inv=ctx.cam.global_transform.affine_inverse()
 var s={}
 pose(s)
 var a=inv*s.grab[0]
 var b=inv*s.grab[1]
 A.grab(Vector3(a.x,minf(a.y,-.1),minf(a.z,-.18)),Vector3(b.x,minf(b.y,-.1),minf(b.z,-.18)),Vector3(.25,-.30,.16))

# The whole figure, for friends, mirrors and third person. s.swim: stroke, pace, under, eye height.
static func body(B,e,s):
 var q=s.swim
 var t=q[0]
 var fast=smoothstep(.1,.6,q[1])
 var flat=lerpf(.28,1.36,fast)
 var roll=.34*sin(t)*fast*(1.-q[2])
 var up=clampf(s.pitch,-1.1,1.1)*q[2]*fast
 var b=Basis(Vector3.RIGHT,up)*Basis(Vector3.RIGHT,-flat)*Basis(Vector3.UP,roll)
 var eyes=Vector3(0,q[3]-.06,0)
 var torso=Transform3D(b,eyes-b*Vector3(0,.74,.02)+Vector3(0,.02*sin(t*2.),0))
 var kick=t*3.
 for right in [true,false]:
  var hip=B.limb(e,"leg_",right)
  var shin=B.limb(e,"shin_",right)
  if hip.lost or shin.lost: continue
  var d=1. if right else -1.
  var wave=sin(kick+(0. if right else PI))
  var frog=maxf(0.,sin(t*.8-.6))*q[2]
  var calm=Vector3(d*(.10+.10*cos(t*1.3+d)),-.66+.07*sin(t*1.3+d),-.10+.16*sin(t*1.3+d))
  var race=Vector3(d*(.05+.20*frog),-.78+.28*frog,.17*wave*(1.-q[2])+.05*q[2]*wave)
  var goal=torso*(hip.rest+calm.lerp(race,fast))
  var made=B.bend(torso,hip,shin,Vector3(.01*d,-.39,0),goal,torso.basis*Vector3(.25*d,0,-1.),Vector3.FORWARD)
  B.seat_boot(e,right,made,torso.basis*Basis(Vector3.RIGHT,lerpf(-.3,-1.25,fast)))
 return torso

# ---------------------------------------------------------------- under water

func tick(dt):
 if on and not wants(): leave()
 if not on: air=minf(AIR,air+dt*12.)
 var c=ctx.cam.global_position
 var M=map()
 var w=M.water_level(c)
 var wet=c.y<w-.01 and M.soil(c)<w-.05 and ctx.porch.sheet==""
 if veil==null or not is_instance_valid(veil): make()
 veil.visible=wet
 if wet:
  veil.material_override.set_shader_parameter("down",w-c.y)
  var day=1.-M.sky()
  veil.material_override.set_shader_parameter("day",clampf(day,.06,1.))

func make():
 if ctx.cam.has_node("veil"): ctx.cam.get_node("veil").free()
 veil=MeshInstance3D.new()
 veil.mesh=QuadMesh.new()
 veil.mesh.size=Vector2(2,2)
 veil.extra_cull_margin=16000.
 veil.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 var m=ShaderMaterial.new()
 m.shader=Shader.new()
 m.shader.code="""shader_type spatial;
render_mode unshaded,fog_disabled,shadows_disabled,depth_test_disabled,depth_draw_never,cull_disabled;
uniform sampler2D seen:hint_screen_texture,filter_linear,repeat_disable;
uniform sampler2D deep:hint_depth_texture,filter_nearest,repeat_disable;
uniform float down=1.;uniform float day=1.;
void vertex(){POSITION=vec4(VERTEX.xy,1.,1.);}
void fragment(){
 vec2 uv=SCREEN_UV+vec2(sin(SCREEN_UV.y*21.+TIME*1.7),cos(SCREEN_UV.x*17.+TIME*1.3))*.0022;
 float z=textureLod(deep,uv,0.).r;vec4 p=INV_PROJECTION_MATRIX*vec4(uv*2.-1.,z,1.);float far=length(p.xyz/p.w);
 vec3 c=textureLod(seen,uv,0.).rgb;
 vec3 look=(INV_VIEW_MATRIX*vec4(normalize(p.xyz/p.w),0.)).xyz;
 vec3 tint=mix(vec3(.02,.12,.15),vec3(.10,.38,.42),clamp(.5+.55*look.y,0.,1.))*mix(1.,.35,smoothstep(0.,18.,down))*day;
 float f=1.-exp(-far*.085);
 ALBEDO=mix(c*vec3(.55,.88,.92),tint,clamp(f,0.,.985));
}"""
 veil.material_override=m
 m.render_priority=100
 ctx.cam.add_child(veil)
 veil.name="veil"
 veil.position=Vector3(0,0,-1.)
 veil.hide()

func hud():
 if air<AIR-.5:
  var full=clampf(air/AIR,0.,1.)
  ctx.rect(540,604,200,26,ctx.INK)
  ctx.rect(545,609,190.*full,16,Color("7fd0dc") if full>.28 else ctx.RED)
  ctx.txt(552,622,"AIR",13,ctx.WHITE)
 elif on and gone<9.:
  gone+=ctx.get_process_delta_time()
  land().trucks.hint("W  SWIM     C  DIVE     SPACE  UP")

# No pockets, no guns, no lying down in the water.
func press(k): return on and k in [KEY_Z,KEY_C,KEY_V,KEY_Q,KEY_E,KEY_R,KEY_G,KEY_B,KEY_1,KEY_2,KEY_3,KEY_4,KEY_T]
