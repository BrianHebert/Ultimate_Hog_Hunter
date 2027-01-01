extends "res://systems/system.gd"

# All light on the low poly level: sun and moon, sky, bounce light, haze, lamps,
# lens and the graphics quality steps. The two looks live in looks/*.tres.
const DAY=preload("res://looks/low_day.tres")
const NIGHT=preload("res://looks/low_night.tres")
const TURN=3.2
const NAMES=["LOW","MEDIUM","HIGH","ULTRA"]
# What each step switches. native: draw at the monitor's own resolution.
const STEPS=[
 {"native":false,"scale":1.,"msaa":Viewport.MSAA_DISABLED,"aa":Viewport.SCREEN_SPACE_AA_FXAA,"atlas":2048,"soft":1,"spots":1024,"gi":false,"gi_half":true,"ssao":0,"ssil":false,"ssr":false,"volume":0,"probe":false,"far":70.,"lamp_shadows":false,"splits":2},
 {"native":true,"scale":.8,"msaa":Viewport.MSAA_2X,"aa":Viewport.SCREEN_SPACE_AA_DISABLED,"atlas":4096,"soft":2,"spots":2048,"gi":false,"gi_half":true,"ssao":1,"ssil":false,"ssr":false,"volume":64,"probe":true,"far":90.,"lamp_shadows":true,"splits":4},
 {"native":true,"scale":1.,"msaa":Viewport.MSAA_4X,"aa":Viewport.SCREEN_SPACE_AA_DISABLED,"atlas":4096,"soft":3,"spots":4096,"gi":true,"gi_half":true,"ssao":2,"ssil":true,"ssr":false,"volume":96,"probe":true,"far":110.,"lamp_shadows":true,"splits":4},
 {"native":true,"scale":1.,"msaa":Viewport.MSAA_4X,"aa":Viewport.SCREEN_SPACE_AA_SMAA,"atlas":8192,"soft":4,"spots":4096,"gi":true,"gi_half":false,"ssao":3,"ssil":true,"ssr":true,"volume":144,"probe":true,"far":130.,"lamp_shadows":true,"splits":4}]
const SKY="""shader_type sky;
uniform vec3 zenith; uniform vec3 horizon; uniform vec3 halo; uniform float stars=0.; uniform float moon=0.; uniform float disc=1.;
float spark(vec3 d){
 vec3 q=d*70.;
 vec3 cell=floor(q);
 float h=fract(sin(dot(cell,vec3(12.99,78.23,37.72)))*43758.5);
 return step(.986,h)*(1.-smoothstep(.1,.32,length(fract(q)-.5)))*(.3+.7*fract(h*917.));
}
void sky(){
 float up=max(EYEDIR.y,0.);
 float s=max(dot(EYEDIR,LIGHT0_DIRECTION),0.);
 vec3 c=mix(horizon,zenith,1.-pow(1.-up,3.2));
 // Warm air banks up around the sun and along the skyline below it.
 c=mix(c,halo,(pow(s,5.)*.42+pow(s,48.)*.4)*(1.-.55*up));
 c+=halo*pow(s,300.)*mix(1.2,.5,moon);
 if(EYEDIR.y<0.) c=mix(c,horizon*.55,smoothstep(0.,.25,-EYEDIR.y));
 if(!AT_CUBEMAP_PASS){
  c+=vec3(.72,.84,1.)*spark(EYEDIR)*stars*smoothstep(.03,.28,up)*1.3;
  vec3 a=normalize(cross(LIGHT0_DIRECTION,vec3(0.,1.,0.)));
  vec3 b=cross(a,LIGHT0_DIRECTION);
  vec2 p=vec2(dot(EYEDIR,a),dot(EYEDIR,b))/mix(.034,.047,moon);
  float inside=(1.-smoothstep(.96,1.,length(p)))*step(0.,dot(EYEDIR,LIGHT0_DIRECTION));
  // A cartoon moon: flat disc with three soft craters.
  float pit=max(max(1.-smoothstep(.2,.24,length(p-vec2(.3,.25))),1.-smoothstep(.13,.17,length(p-vec2(-.35,-.1)))),1.-smoothstep(.1,.14,length(p-vec2(.1,-.45))));
  vec3 face=mix(vec3(9.,7.4,4.6),vec3(1.9,2.1,2.5)*(1.-.24*pit),moon);
  c=mix(c,face,inside*disc);
 }
 COLOR=c;
}"""
# Drifting glow specks drawn by the graphics card alone: fireflies and embers.
const SPECKS="""shader_type spatial;
render_mode unshaded,shadows_disabled,cull_disabled,fog_disabled;
uniform vec3 tint; uniform float power=1.; uniform float rise=0.; uniform float roam=1.;
varying float alive;
void vertex(){
 vec4 r=INSTANCE_CUSTOM;
 float t=TIME*(.25+.35*r.x)+r.y*40.;
 vec3 way=vec3(sin(t*1.3+r.z*6.),sin(t*2.1+r.w*6.)*.45,cos(t*1.1+r.x*6.))*roam;
 float life=fract(TIME*(.22+.2*r.x)+r.y);
 way+=vec3(sin(life*7.+r.z*9.)*.18,life*2.6,cos(life*6.+r.w*9.)*.18)*rise;
 alive=mix(smoothstep(.1,.8,sin(TIME*(1.1+r.z)+r.w*30.)),(1.-life)*(1.-life),rise);
 vec3 at=MODEL_MATRIX[3].xyz+way;
 POSITION=PROJECTION_MATRIX*(VIEW_MATRIX*vec4(at,1.)+vec4(VERTEX*alive,0.));
}
void fragment(){ALBEDO=tint*power*alive;}"""
var turn=0.
var want=0.
var saved={}
var bounce
var lamps=[]
var fire
var bulbs
var flies
var embers
var clouds
var cloud_mat
var mists=[]
var step=2
var auto_wait=0.
var auto_sum=0.
var auto_count=0
var last={}
var flick=1.
var always=[]
var dash
var told=false

func land():
 return ctx.lowland

func fields(o):
 return o.get_property_list().filter(func(p): return p.usage&PROPERTY_USAGE_STORAGE and not p.name in ["script","sky"] and not p.name.begins_with("resource")).map(func(p): return p.name)

func root():
 return ctx.get_tree().root

# ---------------------------------------------------------------- start and stop

func start():
 # Everything the other maps rely on is kept whole and put back on the way out.
 saved={"env":{},"sun":{},"sky":ctx.env.sky}
 for k in fields(ctx.env): saved.env[k]=ctx.env.get(k)
 for k in fields(ctx.sun):
  if not k in ["position","rotation","scale","transform"]: saved.sun[k]=ctx.sun.get(k)
 saved.turn=ctx.sun.rotation
 var v=root()
 saved.view=[v.content_scale_mode,v.msaa_3d,v.screen_space_aa,v.scaling_3d_scale,v.scaling_3d_mode,v.positional_shadow_atlas_size,v.use_debanding]
 lamps=[]
 mists=[]
 last={}
 told=false
 if not ctx.get_tree().node_added.is_connected(on_add): ctx.get_tree().node_added.connect(on_add)
 var mat=ShaderMaterial.new()
 mat.shader=Shader.new()
 mat.shader.code=SKY
 var sky=Sky.new()
 sky.sky_material=mat
 sky.radiance_size=Sky.RADIANCE_SIZE_256
 sky.process_mode=Sky.PROCESS_MODE_REALTIME
 var fixed={"background_mode":Environment.BG_SKY,"sky":sky,"ambient_light_source":Environment.AMBIENT_SOURCE_SKY,"ambient_light_sky_contribution":1.,"reflected_light_source":Environment.REFLECTION_SOURCE_SKY,
  "tonemap_mode":Environment.TONE_MAPPER_FILMIC,"tonemap_white":5.,
  "ssao_radius":1.1,"ssao_intensity":2.4,"ssao_power":1.6,"ssao_detail":.4,"ssao_light_affect":.12,"ssil_radius":4.,"ssil_intensity":.9,
  "sdfgi_use_occlusion":true,"sdfgi_read_sky_light":true,"sdfgi_bounce_feedback":.45,"sdfgi_cascades":4,"sdfgi_min_cell_size":.2,"sdfgi_y_scale":Environment.SDFGI_Y_SCALE_75_PERCENT,"sdfgi_energy":1.,"sdfgi_normal_bias":1.1,"sdfgi_probe_bias":1.1,
  "ssr_max_steps":56,"ssr_fade_in":.15,"ssr_fade_out":2.,"ssr_depth_tolerance":.2,
  "fog_enabled":true,"fog_mode":Environment.FOG_MODE_EXPONENTIAL,"fog_sky_affect":.0,"fog_sun_scatter":.18,"fog_height":-50.,"fog_height_density":0.,
  "volumetric_fog_length":90.,"volumetric_fog_detail_spread":1.8,"volumetric_fog_anisotropy":.55,"volumetric_fog_gi_inject":.6,"volumetric_fog_ambient_inject":.25,"volumetric_fog_sky_affect":.0,"volumetric_fog_temporal_reprojection_enabled":false,"volumetric_fog_temporal_reprojection_amount":.9,
  "glow_enabled":true,"glow_normalized":false,"glow_strength":1.,"glow_bloom":0.,"glow_blend_mode":Environment.GLOW_BLEND_MODE_SOFTLIGHT,"glow_hdr_threshold":1.,"glow_hdr_scale":2.,"glow_hdr_luminance_cap":8.,
  "adjustment_enabled":true,"adjustment_brightness":1.,"adjustment_color_correction":grade()}
 for k in fixed: ctx.env.set(k,fixed[k])
 for i in 7: ctx.env.set("glow_levels/%d"%(i+1),[0.,.5,1.,.9,.6,.3,0.][i])
 var sun={"shadow_enabled":true,"visible":true,"shadow_blur":1.1,"shadow_bias":.035,"shadow_normal_bias":1.2,"directional_shadow_blend_splits":true,"directional_shadow_fade_start":.86,"light_specular":.55,"sky_mode":DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY}
 for k in sun: ctx.sun.set(k,sun[k])
 # Stand-in for light thrown up off the ground when real bounce light is off.
 bounce=DirectionalLight3D.new()
 bounce.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
 bounce.light_specular=0.
 bounce.light_volumetric_fog_energy=0.
 ctx.world.add_child(bounce)
 bounce.rotation_degrees=Vector3(62,20,0)
 want=land().map.sky()
 turn=want

# Shadows lean a touch blue, highlights a touch gold. Black and white stay put.
func grade():
 var g=Gradient.new()
 g.offsets=PackedFloat32Array([0.,.22,.5,.8,1.])
 g.colors=PackedColorArray([Color(0,0,0),Color(.2,.216,.238),Color(.5,.5,.498),Color(.812,.8,.782),Color(1,1,1)])
 var t=GradientTexture1D.new()
 t.gradient=g
 t.width=256
 t.use_hdr=false
 return t

# Things that move take bounce light but never feed it, or it would smear.
func on_add(n):
 if n is GeometryInstance3D: n.gi_mode=GeometryInstance3D.GI_MODE_DISABLED

func fixed_part(n):
 n.gi_mode=GeometryInstance3D.GI_MODE_STATIC
 return n

func finish():
 if saved.is_empty(): return
 if ctx.get_tree().node_added.is_connected(on_add): ctx.get_tree().node_added.disconnect(on_add)
 for k in saved.env: ctx.env.set(k,saved.env[k])
 ctx.env.sky=saved.sky
 for k in saved.sun: ctx.sun.set(k,saved.sun[k])
 ctx.sun.rotation=saved.turn
 var v=root()
 var w=saved.view
 v.content_scale_mode=w[0]
 v.msaa_3d=w[1]
 v.screen_space_aa=w[2]
 v.scaling_3d_scale=w[3]
 v.scaling_3d_mode=w[4]
 v.positional_shadow_atlas_size=w[5]
 v.use_debanding=w[6]
 RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),false)
 var get_it=func(k): return ProjectSettings.get_setting("rendering/"+k)
 RenderingServer.directional_shadow_atlas_set_size(int(get_it.call("lights_and_shadows/directional_shadow/size")),bool(get_it.call("lights_and_shadows/directional_shadow/16_bits")))
 RenderingServer.directional_soft_shadow_filter_set_quality(int(get_it.call("lights_and_shadows/directional_shadow/soft_shadow_filter_quality")))
 RenderingServer.positional_soft_shadow_filter_set_quality(int(get_it.call("lights_and_shadows/positional_shadow/soft_shadow_filter_quality")))
 var e="environment/ssao/"
 RenderingServer.environment_set_ssao_quality(int(get_it.call(e+"quality")),bool(get_it.call(e+"half_size")),float(get_it.call(e+"adaptive_target")),int(get_it.call(e+"blur_passes")),float(get_it.call(e+"fadeout_from")),float(get_it.call(e+"fadeout_to")))
 RenderingServer.environment_set_volumetric_fog_volume_size(int(get_it.call("environment/volumetric_fog/volume_size")),int(get_it.call("environment/volumetric_fog/volume_depth")))
 RenderingServer.gi_set_use_half_resolution(bool(get_it.call("global_illumination/gi/use_half_resolution")))
 saved={}
 lamps=[]
 mists=[]
 for n in ["bounce","fire","bulbs","flies","embers","clouds","dash"]: set(n,null)

# ---------------------------------------------------------------- lights with a source

func omni(at,color,far,power,shadow=false):
 var n=OmniLight3D.new()
 n.light_color=Color(color)
 n.omni_range=far
 n.omni_attenuation=1.6
 n.light_size=.12
 n.position=at
 n.shadow_bias=.06
 n.shadow_normal_bias=1.4
 n.light_volumetric_fog_energy=1.2
 n.distance_fade_enabled=true
 n.distance_fade_begin=55.
 n.distance_fade_shadow=30.
 n.distance_fade_length=12.
 ctx.world.add_child(n)
 lamps.append([n,power,shadow])
 return n

func cone(at,to,color,far,wide,power,shadow=true):
 var n=SpotLight3D.new()
 n.light_color=Color(color)
 n.spot_range=far
 n.spot_angle=wide
 n.spot_attenuation=1.3
 n.spot_angle_attenuation=.7
 n.light_size=.1
 n.shadow_bias=.05
 n.shadow_normal_bias=1.4
 n.light_volumetric_fog_energy=2.4
 n.distance_fade_enabled=true
 n.distance_fade_begin=60.
 n.distance_fade_shadow=36.
 n.distance_fade_length=12.
 ctx.world.add_child(n)
 n.look_at_from_position(at,to,Vector3.UP if absf((to-at).normalized().y)<.95 else Vector3.FORWARD)
 lamps.append([n,power,shadow])
 return n

func hearth(at):
 fire=omni(at,"ff8c3a",13.,0.,true)
 fire.light_size=.25
 lamps.pop_back()
 embers=specks(26,at-Vector3.UP*.5,Vector3(.28,.1,.28),Color(3.2,1.1,.25),.014,1.,0.)
 return fire

# Lamp light falls out of the windows and onto the porch and grass.
func cabin(home):
 for x in [-1.08,1.08]:
  var pane=home.transform*Vector3(x,1.03,-1.46)
  cone(pane,home.transform*Vector3(x*1.25,-.15,-5.),"ffb861",10.,52.,7.,x>0.)
  omni(home.transform*Vector3(x,1.05,-1.85),"ffb050",3.2,1.1)
 string_lights(home)

# A line of bulbs from the cabin roof out over the fire.
func string_lights(home):
 var posts=[home.transform*Vector3(1.5,2.02,-2.2)]
 for p in [Vector3(1.4,0,2.),Vector3(3.3,0,8.6)]:
  var ground=land().height(p)
  posts.append(Vector3(p.x,ground+3.05,p.z))
  var pole=stick(Vector3(p.x,ground-.2,p.z),Vector3(p.x,ground+3.1,p.z),.055,Color("6d4128"))
  fixed_part(pole)
  land().pads.append([Vector2(p.x,p.z),.12])
 var spots=[]
 for s in 2:
  var a=posts[s]
  var b=posts[s+1]
  var n=9
  var from=a
  for i in range(1,n+1):
   var u=float(i)/n
   var p=a.lerp(b,u)+Vector3.DOWN*4.*u*(1.-u)*.55
   stick(from,p,.009,Color("20242a"))
   from=p
   if i<n: spots.append(p-Vector3.UP*.07)
 var many=MultiMesh.new()
 many.transform_format=MultiMesh.TRANSFORM_3D
 var ball=SphereMesh.new()
 ball.radius=.052
 ball.height=.13
 ball.radial_segments=6
 ball.rings=3
 many.mesh=ball
 many.instance_count=spots.size()
 for i in spots.size(): many.set_instance_transform(i,Transform3D(Basis.IDENTITY,spots[i]))
 bulbs=MultiMeshInstance3D.new()
 bulbs.multimesh=many
 var m=StandardMaterial3D.new()
 m.albedo_color=Color("d9c9a4")
 m.roughness=.3
 m.emission_enabled=true
 m.emission=Color("ffb347")
 bulbs.material_override=m
 ctx.world.add_child(land().off(bulbs))
 # A few lights stand in for the whole string.
 for i in [2,6,10,14]: omni(spots[i]-Vector3.UP*.12,"ffb45c",6.,.85)

func stick(a,b,wide,color):
 var n=MeshInstance3D.new()
 var c=CylinderMesh.new()
 c.top_radius=wide
 c.bottom_radius=wide
 c.height=a.distance_to(b)
 c.radial_segments=6
 c.rings=1
 n.mesh=c
 var m=StandardMaterial3D.new()
 m.albedo_color=color
 m.roughness=.9
 n.material_override=m
 ctx.world.add_child(n)
 n.transform=Transform3D(land().aim((b-a).normalized()),(a+b)*.5)
 return n

func board_lamp(root_at):
 always=[cone(root_at*Vector3(0,2.03,-.42),root_at*Vector3(0,.9,-.02),"ffcf86",5.,64.,3.4),omni(root_at*Vector3(0,1.7,-.8),"ffcf86",3.,.5)]

func specks(count,at,spread,tint,size,rise,roam):
 var many=MultiMesh.new()
 many.transform_format=MultiMesh.TRANSFORM_3D
 many.use_custom_data=true
 var quad=QuadMesh.new()
 quad.size=Vector2.ONE*size*2.
 many.mesh=quad
 many.instance_count=count
 var r=RandomNumberGenerator.new()
 r.seed=count
 for i in count:
  var p=Vector3(r.randf_range(-1.,1.)*spread.x,r.randf()*spread.y,r.randf_range(-1.,1.)*spread.z)+at
  if roam>0.: p.y=land().height(p)+r.randf_range(.5,2.2)
  many.set_instance_transform(i,Transform3D(Basis.IDENTITY,p))
  many.set_instance_custom_data(i,Color(r.randf(),r.randf(),r.randf(),r.randf()))
 var n=MultiMeshInstance3D.new()
 n.multimesh=many
 n.custom_aabb=AABB(-Vector3(60,10,60),Vector3(120,40,120))
 var m=ShaderMaterial.new()
 m.shader=Shader.new()
 m.shader.code=SPECKS
 m.set_shader_parameter("tint",Vector3(tint.r,tint.g,tint.b))
 m.set_shader_parameter("rise",rise)
 m.set_shader_parameter("roam",roam)
 n.material_override=m
 ctx.world.add_child(land().off(n))
 return n

# ---------------------------------------------------------------- sky furniture

# Low poly clouds: clumps of the same faceted ball the smoke is made of.
func sky_life():
 var r=RandomNumberGenerator.new()
 r.seed=21
 var rows=[]
 for i in 17:
  var a=TAU*i/17.+r.randf()*.3
  var far=r.randf_range(170.,290.)
  var at=Vector3(sin(a)*far,r.randf_range(58.,108.),cos(a)*far)
  var size=r.randf_range(9.,19.)
  var side=Vector3(cos(a),0,-sin(a))
  for k in 6:
   var u=(k-2.5)/2.5
   var w=size*(1.-.55*u*u)*r.randf_range(.75,1.1)
   rows.append(Transform3D(Basis(Vector3.UP,r.randf()*TAU).scaled(Vector3(w,w*.5,w*.75)),at+side*u*size*1.5+Vector3.UP*w*.22))
 var many=MultiMesh.new()
 many.transform_format=MultiMesh.TRANSFORM_3D
 many.mesh=land().lib.puff[0].mesh
 many.instance_count=rows.size()
 for i in rows.size(): many.set_instance_transform(i,rows[i])
 # The gauges light the cab of whichever truck you sit in.
 dash=omni(Vector3.ZERO,"ffd79a",2.1,0.)
 lamps.pop_back()
 dash.light_volumetric_fog_energy=0.
 clouds=MultiMeshInstance3D.new()
 clouds.multimesh=many
 cloud_mat=ShaderMaterial.new()
 cloud_mat.shader=Shader.new()
 cloud_mat.shader.code="""shader_type spatial;
render_mode unshaded,shadows_disabled,fog_disabled,cull_back;
uniform vec3 lit; uniform vec3 shade; uniform vec3 toward; uniform vec3 far; varying vec3 n; varying float low;
void vertex(){n=normalize(mat3(MODEL_MATRIX)*NORMAL);low=(MODEL_MATRIX*vec4(VERTEX,1.)).y;}
void fragment(){
 float d=dot(normalize(n),toward);
 // Three flat tones, like the facets everywhere else.
 vec3 c=mix(shade,lit,smoothstep(-.25,-.1,d)*.45+smoothstep(.2,.4,d)*.55);
 ALBEDO=mix(far,c,smoothstep(20.,85.,low)*.75);
}"""
 clouds.material_override=cloud_mat
 ctx.world.add_child(land().off(clouds))
 flies=specks(90,Vector3.ZERO,Vector3(34,0,34),Color(1.5,2.3,.5),.022,0.,1.1)
 for p in [Vector3(-24,0,-20),Vector3(22,0,-26),Vector3(-28,0,20),Vector3(27,0,17),Vector3(-2,0,-34)]:
  var v=FogVolume.new()
  v.size=Vector3(30,5,30)
  v.shape=RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
  v.material=FogMaterial.new()
  v.material.edge_fade=.6
  v.material.height_falloff=.6
  v.position=Vector3(p.x,land().height(p)+.4,p.z)
  ctx.world.add_child(v)
  mists.append(v)
 # No reflection probe: it draws the place once and keeps that picture, so one
 # bad capture coloured everything around it until the next map. The sky does it.

# ---------------------------------------------------------------- quality

func testing():
 return ctx.testing()

func choice():
 return int(ctx.data.get("low_gfx",4))

func choose(c):
 ctx.data.low_gfx=c
 ctx.profile.save()
 auto_wait=4.
 auto_sum=0.
 auto_count=0
 quality(c if c<4 else int(ctx.data.get("low_auto",2)))

func quality(s):
 step=clampi(s,0,3)
 var q=STEPS[step]
 var v=root()
 var headless=DisplayServer.get_name()=="headless"
 v.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS if q.native else Window.CONTENT_SCALE_MODE_VIEWPORT
 v.scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR if q.scale<1. else Viewport.SCALING_3D_MODE_BILINEAR
 v.scaling_3d_scale=q.scale
 v.msaa_3d=q.msaa
 v.screen_space_aa=q.aa
 v.use_debanding=true
 v.positional_shadow_atlas_size=q.spots
 if headless: return
 var S=RenderingServer
 S.directional_shadow_atlas_set_size(q.atlas,false)
 S.directional_soft_shadow_filter_set_quality(q.soft)
 S.positional_soft_shadow_filter_set_quality(mini(q.soft,3))
 S.environment_set_ssao_quality(q.ssao,step<2,.5,2,50.,300.)
 S.environment_set_ssil_quality(1 if step<3 else 2,true,.5,4,50.,300.)
 if q.volume: S.environment_set_volumetric_fog_volume_size(q.volume,64 if step<3 else 96)
 S.environment_set_volumetric_fog_filter_active(true)
 S.gi_set_use_half_resolution(q.gi_half)
 S.environment_set_sdfgi_ray_count(1 if step<3 else 3)
 S.environment_set_sdfgi_frames_to_converge(2)
 S.environment_set_sdfgi_frames_to_update_light(1)
 S.screen_space_roughness_limiter_set_active(true,.25,.18)
 S.viewport_set_measure_render_time(v.get_viewport_rid(),true)
 var e=ctx.env
 e.ssao_enabled=true
 # Bounced light that reads its own last frame (SDFGI, SSIL, reused haze) stays off: one bad
 # frame would never leave the screen. The bounce lamp stands in for it.
 e.ssil_enabled=false
 e.ssr_enabled=q.ssr
 e.sdfgi_enabled=false
 e.volumetric_fog_enabled=q.volume>0
 ctx.sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q.splits==4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
 ctx.sun.directional_shadow_max_distance=q.far
 ctx.sun.directional_shadow_split_1=.07 if q.splits==4 else .16
 ctx.sun.directional_shadow_split_2=.19
 ctx.sun.directional_shadow_split_3=.46
 for m in mists: m.visible=q.volume>=96
 last={}

func gpu():
 return RenderingServer.viewport_get_measured_render_time_gpu(root().get_viewport_rid())

# Auto watches the real cost on this machine and steps down until it fits 60 FPS.
func watch(dt):
 if choice()!=4 or testing(): return
 auto_wait-=dt
 if auto_wait>0.: return
 auto_sum+=gpu()
 auto_count+=1
 if auto_count<150: return
 var cost=auto_sum/auto_count
 auto_sum=0.
 auto_count=0
 if cost>14.2 and step>0:
  quality(step-1)
  ctx.data.low_auto=step
  ctx.profile.save()
  auto_wait=3.

# ---------------------------------------------------------------- every frame

func mix(k,t):
 return lerp(DAY.get(k),NIGHT.get(k),t)

func put(o,key,value):
 var id=str(o.get_instance_id())+key
 if last.get(id)==value: return
 last[id]=value
 if o is ShaderMaterial: o.set_shader_parameter(key,value)
 else: o.set(key,value)

func rgb(c):
 c=c.srgb_to_linear()
 return Vector3(c.r,c.g,c.b)

func flicker(t):
 flick=1.+.13*sin(t*9.)+.08*sin(t*20.7)+.05*sin(t*33.1+1.)

func tick(dt):
 var goal=land().map.sky()
 var was=turn
 turn=move_toward(turn,goal,dt/TURN)
 if goal==1. and was<.9 and turn>=.9 and not told:
  told=true
  ctx.say("L   FLASHLIGHT      N   NIGHT VISION",4.)
 paint()
 watch(dt)

func paint():
 var t=smoothstep(0.,1.,turn)
 var tubes=ctx.nv.gain
 var e=ctx.env
 # The sun goes all the way down before the moon comes up.
 var moon=turn>=.5
 var look=NIGHT if moon else DAY
 var height=smoothstep(0.,.42,absf(turn-.5))
 put(ctx.sun,"rotation_degrees",Vector3(lerpf(-3.,look.angle.x,height),look.angle.y,0))
 var low=Color("ff7a3a") if not moon else look.color
 put(ctx.sun,"light_color",low.lerp(look.color,height))
 put(ctx.sun,"light_energy",look.energy*height*lerpf(1.,look.tube_sun,tubes))
 put(ctx.sun,"light_angular_distance",look.softness)
 put(ctx.sun,"light_indirect_energy",look.bounce)
 put(ctx.sun,"light_volumetric_fog_energy",look.shafts)
 put(ctx.sun,"shadow_opacity",look.shadow_opacity)
 var sky=e.sky.sky_material
 # The sky itself only changes while the day is turning: redrawing it costs.
 for k in ["zenith","horizon","halo"]:
  var c=mix(k,t)
  if k!="zenith": c=c.lerp(Color("ff6a3c") if k=="halo" else Color("e8855a"),(1.-height)*.55)
  put(sky,k,rgb(c))
 put(sky,"stars",mix("stars",smoothstep(.55,1.,turn)))
 put(sky,"moon",float(moon))
 put(sky,"disc",smoothstep(.05,.3,height))
 put(e,"ambient_light_energy",mix("sky_fill",t)*lerpf(1.,mix("tube_sky",t),tubes))
 put(bounce,"light_color",mix("ground_color",t))
 put(bounce,"light_energy",mix("ground_energy",t)*maxf(height,.2))
 put(bounce,"visible",true)
 put(e,"fog_light_color",mix("air_color",t).lerp(Color("d9795a"),(1.-height)*.4*(1.-t)))
 put(e,"fog_density",mix("distance_haze",t)*land().map.clear_air())
 put(e,"fog_aerial_perspective",mix("sky_in_haze",t))
 put(e,"volumetric_fog_density",mix("volume_haze",t))
 put(e,"volumetric_fog_albedo",mix("volume_color",t))
 var mist=mix("ground_mist",t)
 for m in mists: put(m.material,"density",mist)
 put(e,"tonemap_exposure",lerpf(mix("exposure",t),mix("tube_exposure",t),tubes))
 put(e,"adjustment_contrast",mix("contrast",t))
 put(e,"adjustment_saturation",mix("saturation",t))
 put(e,"glow_intensity",mix("glow",t))
 if tubes>0.:
  ctx.nv.overlay.material.set_shader_parameter("daylight",1.-t)
  ctx.nv.overlay.material.set_shader_parameter("own_beam",false)
 # Lamps, eased back behind the goggles so they do not wash them out.
 var on=mix("lamps",smoothstep(.35,.8,turn))
 var ease_off=lerpf(1.,.3,tubes)
 var shadows=STEPS[step].lamp_shadows
 for row in lamps:
  # The board faces away from the sun, so its lamp never goes out.
  var lit=maxf(on,1.2*(1.-t)) if row[0] in always else on
  row[0].visible=lit>.01
  row[0].light_energy=row[1]*lit*ease_off
  put(row[0],"shadow_enabled",row[2] and shadows)
 if fire:
  fire.light_energy=2.2*mix("fire",t)*flick*ease_off
  put(fire,"shadow_enabled",shadows)
 if bulbs: put(bulbs.material_override,"emission_energy_multiplier",.15+4.5*on*lerpf(1.,.4,tubes))
 if flies:
  flies.visible=t>.4
  put(flies.material_override,"power",smoothstep(.4,1.,t)*ease_off)
 if embers: put(embers.material_override,"power",lerpf(1.,1.5,t)*ease_off)
 if cloud_mat:
  put(cloud_mat,"lit",rgb(mix("cloud_lit",t).lerp(Color("ff9a6a"),(1.-height)*.6*(1.-t*.7))))
  put(cloud_mat,"shade",rgb(mix("cloud_shade",t)))
  put(cloud_mat,"far",rgb(mix("horizon",t)))
  put(cloud_mat,"toward",ctx.sun.global_basis.z)
  clouds.rotation.y=ctx.elapsed*.0016
  if land().map.home:
   clouds.scale=Vector3.ONE*7.
   clouds.position=Vector3(ctx.cam.global_position.x,30.,ctx.cam.global_position.z)
 for m in [land().skin,land().near_skin,land().living]: put(m,"cover",.6*height*(1.-t))
 var cars=land().trucks
 dash.visible=t>.3 and cars.me!=null and cars.seat!=0
 if dash.visible:
  dash.global_position=cars.me.root.global_transform*Vector3(-.5,1.52,-.86)
  dash.light_energy=.06*t*ease_off
 var beam=mix("headlights",t)*lerpf(1.,.35,tubes)
 for car in land().trucks.trucks:
  for b in car.beams: b.light_energy=10.*beam

# ---------------------------------------------------------------- pause menu

func menu():
 var m=ctx.field_menu
 m.label(0,494,"GRAPHICS",13,m.MUTED,1280,1)
 for i in 5: m.button(388+i*102,506,96,38,(NAMES+["AUTO"])[i],["low_gfx",i],choice()==i,false,14)
 m.label(388,612,"LEAN WITH Q / E",14,m.PAPER)
 for i in 2: m.button(592+i*154,594,150,38,["HOLD","TOGGLE"][i],["lean",i==1],bool(ctx.data.get("lean_toggle",false))==(i==1),false,14)
 var ms=gpu()
 var note="NOW %s     %d FPS     GRAPHICS CARD %.1f MS     %d x %d"%[NAMES[step],int(Engine.get_frames_per_second()),ms,int(root().size.x*root().scaling_3d_scale) if STEPS[step].native else 1280,int(root().size.y*root().scaling_3d_scale) if STEPS[step].native else 720]
 m.label(0,572,note,13,m.MUTED,1280,1)
