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
uniform vec3 zenith; uniform vec3 horizon; uniform vec3 halo; uniform vec3 veil; uniform float stars=0.; uniform float moon=0.; uniform float disc=1.;
uniform vec3 to_sun=vec3(0.,1.,0.); uniform vec3 to_moon=vec3(0.,1.,0.); uniform float low=0.; uniform float drift=0.;
float dot1(vec2 p){return fract(sin(dot(floor(p),vec2(12.9898,78.233)))*43758.5453);}
float soft(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(dot1(i),dot1(i+vec2(1.,0.)),f.x),mix(dot1(i+vec2(0.,1.)),dot1(i+vec2(1.,1.)),f.x),f.y);}
float wisps(vec2 p){p=mat2(vec2(.8,.6),vec2(-.6,.8))*p;p.x*=.38;float a=0.,w=.55;for(int i=0;i<5;i++){a+=w*soft(p);p=p*2.13+vec2(1.7,3.1)+a*.55;w*=.5;}return a;}
float spark(vec3 d){
 vec3 q=d*70.;
 vec3 cell=floor(q);
 float h=fract(sin(dot(cell,vec3(12.99,78.23,37.72)))*43758.5);
 return step(.986,h)*(1.-smoothstep(.1,.32,length(fract(q)-.5)))*(.3+.7*fract(h*917.));
}
void sky(){
 float up=max(EYEDIR.y,0.);
 float s=max(dot(EYEDIR,to_sun),0.);
 // Thin air overhead, thick air along the ground.
 float air=pow(1.-up,3.6);
 vec3 c=mix(zenith,horizon,air);
 // The glow around the sun widens and flattens as it goes down.
 vec3 flat_eye=normalize(vec3(EYEDIR.x,EYEDIR.y*mix(1.,2.2,low),EYEDIR.z));
 float wide=max(dot(flat_eye,normalize(vec3(to_sun.x,max(to_sun.y,0.)*mix(1.,2.2,low),to_sun.z))),0.);
 float show=1.-moon;
 c=mix(c,halo,show*(pow(wide,3.)*.30*low+pow(wide,9.)*.34+pow(s,40.)*.35)*(1.-.45*up));
 // Away from a low sun the sky stands in the shadow of the earth, a bit violet.
 c=mix(c,c*vec3(.72,.70,.92),low*show*smoothstep(.1,-.8,dot(normalize(EYEDIR.xz+.0001),normalize(to_sun.xz+.0001)))*air);
 // High thin clouds that catch the light first and keep it longest.
 if(EYEDIR.y>.015){
  vec2 q=EYEDIR.xz/(EYEDIR.y+.16)*1.15+vec2(drift,drift*.6);
  float w=wisps(q)*.75+.25*soft(q*.35+4.);
  float body=smoothstep(.53,.80,w)*smoothstep(.015,.16,EYEDIR.y)*.66;
  vec3 lit=mix(veil,veil*1.25+halo*.5,pow(s,6.)*show);
  c=mix(c,lit,body);
  c+=halo*body*pow(s,24.)*.8*show;
 }
 c+=halo*pow(s,300.)*1.2*show;
 if(EYEDIR.y<0.) c=mix(c,horizon*.55,smoothstep(0.,.25,-EYEDIR.y));
 if(!AT_CUBEMAP_PASS){
  c+=vec3(.72,.84,1.)*spark(EYEDIR)*stars*smoothstep(.03,.28,up)*1.3;
  // A pale river of stars across the night.
  float band=exp(-pow(dot(EYEDIR,normalize(vec3(.5,.45,-.74)))*3.4,2.));
  c+=vec3(.10,.13,.20)*band*stars*smoothstep(.05,.4,up)*(.35+.9*soft(EYEDIR.xy*9.)*soft(EYEDIR.yz*21.));
  for(int k=0;k<2;k++){
   vec3 L=k==0?to_sun:to_moon; float m=float(k);
   vec3 a=normalize(cross(L,vec3(0.,1.,.01)));
   vec3 b=cross(a,L);
   vec2 p=vec2(dot(EYEDIR,a),dot(EYEDIR,b))/mix(mix(.030,.042,low),.047,m);
   float inside=(1.-smoothstep(.94,1.,length(p)))*step(0.,dot(EYEDIR,L))*smoothstep(-.03,.005,EYEDIR.y);
   float pit=max(max(1.-smoothstep(.2,.24,length(p-vec2(.3,.25))),1.-smoothstep(.13,.17,length(p-vec2(-.35,-.1)))),1.-smoothstep(.1,.14,length(p-vec2(.1,-.45))));
   vec3 face=k==0?mix(vec3(11.,9.6,7.4),vec3(7.,3.0,1.1),low):vec3(.40,.43,.48)*(1.-.34*pit)*(.80+.28*soft(p*3.1+7.));
   c=mix(c,face,inside*(k==0?disc:stars));
  }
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
  "tonemap_mode":Environment.TONE_MAPPER_AGX,"tonemap_white":8.,
  "ssao_radius":1.9,"ssao_intensity":2.9,"ssao_power":1.5,"ssao_detail":.55,"ssao_light_affect":.18,"ssil_radius":4.,"ssil_intensity":.9,
  "sdfgi_use_occlusion":true,"sdfgi_read_sky_light":true,"sdfgi_bounce_feedback":.45,"sdfgi_cascades":4,"sdfgi_min_cell_size":.2,"sdfgi_y_scale":Environment.SDFGI_Y_SCALE_75_PERCENT,"sdfgi_energy":1.,"sdfgi_normal_bias":1.1,"sdfgi_probe_bias":1.1,
  "ssr_max_steps":56,"ssr_fade_in":.15,"ssr_fade_out":2.,"ssr_depth_tolerance":.2,
  "fog_enabled":true,"fog_mode":Environment.FOG_MODE_EXPONENTIAL,"fog_sky_affect":.0,"fog_sun_scatter":.07,"fog_height":-50.,"fog_height_density":0.,
  "volumetric_fog_length":170.,"volumetric_fog_detail_spread":2.2,"volumetric_fog_anisotropy":.68,"volumetric_fog_gi_inject":.6,"volumetric_fog_ambient_inject":.25,"volumetric_fog_sky_affect":.0,"volumetric_fog_temporal_reprojection_enabled":false,"volumetric_fog_temporal_reprojection_amount":.9,
  "glow_enabled":true,"glow_normalized":false,"glow_strength":1.1,"glow_bloom":.02,"glow_blend_mode":Environment.GLOW_BLEND_MODE_SOFTLIGHT,"glow_hdr_threshold":1.,"glow_hdr_scale":2.,"glow_hdr_luminance_cap":8.,
  "adjustment_enabled":true,"adjustment_brightness":1.,"adjustment_color_correction":grade()}
 for k in fixed: ctx.env.set(k,fixed[k])
 lens()
 for i in 7: ctx.env.set("glow_levels/%d"%(i+1),[0.,.35,.8,1.,.9,.7,.4][i])
 var sun={"shadow_enabled":true,"visible":true,"shadow_blur":1.7,"shadow_bias":.035,"shadow_normal_bias":1.2,"directional_shadow_blend_splits":true,"directional_shadow_fade_start":.86,"light_specular":.55,"sky_mode":DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY}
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
 if is_instance_valid(glass): glass.hide()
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
 ctx.sun.directional_shadow_max_distance=q.far*(1.4 if land().map and land().map.home else 1.)
 ctx.sun.directional_shadow_split_1=.05 if q.splits==4 else .16
 ctx.sun.directional_shadow_split_2=.15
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

# Light through a lens: beams that fan out from the sun, a darker rim, a little
# grain, cool shade and warm light. Drawn over the picture, under the screen text.
var glass
func lens():
 if not is_instance_valid(glass):
  glass=ColorRect.new()
  glass.mouse_filter=Control.MOUSE_FILTER_IGNORE
  glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
  var m=ShaderMaterial.new()
  m.shader=Shader.new()
  m.shader.code="""shader_type canvas_item;
render_mode unshaded;
uniform sampler2D shot:hint_screen_texture,filter_linear,repeat_disable;
uniform vec2 sun=vec2(.5);uniform float beams=0.;uniform vec3 tint=vec3(1.,.8,.5);
uniform vec3 shade=vec3(1.);uniform vec3 light=vec3(1.);uniform float rim=.3;uniform float grain=.02;uniform int taps=18;uniform float dark=0.;
float noise(vec2 p){return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);}
void fragment(){
 vec2 uv=SCREEN_UV;
 vec3 c=texture(shot,uv).rgb;
 if(beams>.005){
  vec2 d=(sun-uv)/float(taps)*.92;
  vec2 p=uv+d*noise(FRAGCOORD.xy+fract(TIME)*61.);
  float sum=0.,w=1.;
  for(int i=0;i<taps;i++){
   vec3 s=texture(shot,clamp(p,vec2(.002),vec2(.998))).rgb;
   float l=dot(s,vec3(.3,.5,.2));
   sum+=smoothstep(.80,1.,l)*w;w*=.955;p+=d;
  }
  float reach=1.-smoothstep(.25,1.25,length((uv-sun)*vec2(1.6,1.)));
  vec3 b=tint*sum/float(taps)*beams*reach*.55;
  c=1.-(1.-c)*(1.-clamp(b,0.,.45));
 }
 float l=dot(c,vec3(.3,.55,.15));
 c*=mix(shade,light,smoothstep(.08,.72,l));
 // At night eyes lose colour first, and what is left turns blue.
 c=mix(c,l*vec3(.72,.92,1.25),dark*.42*(1.-smoothstep(.02,.30,l)));
 vec2 q=uv-.5;
 c*=1.-rim*smoothstep(.18,.82,dot(q,q)*1.7);
 c+=(noise(FRAGCOORD.xy*.5+fract(TIME*7.)*91.)-.5)*grain*(1.-l*.6);
 COLOR=vec4(c,1.);
}"""
  glass.material=m
  ctx.add_child(glass)
 ctx.move_child(glass,0)
 glass.show()

# ---------------------------------------------------------------- the day

# What the air and the light are like for every height of the sun, in degrees.
# zenith, horizon, glow, sun colour, sun strength, light from the sky, air, how thick
# it is, beams in it, their colour, high clouds, cloud light, cloud shade.
const AIR=[
 [-15.,"040611","0b1426","121c30","8fb0ff",0.,.125,"080d18",.0036,.0060,"8796b4","090d16","141a2a","070a12"],
 [-8.,"0a1230","2a3050","4a3a52","8fb0ff",0.,.17,"1a2036",.0030,.0060,"9ab0e0","2a3050","35406a","141a30"],
 [-3.,"16264e","b0667a","e0684a","ff7a3a",.0,.50,"4e4a68",.0020,.0050,"e0a0a0","c87a80","b87a86","3a3a5c"],
 [0.5,"24467c","f29866","ff7a34","ff7c3a",1.9,.85,"9a7c86",.0016,.0042,"ffb080","ff9a70","ffa882","6a5a7c"],
 [5.,"2c5f9a","ffc48c","ffa04a","ffa35c",3.4,.68,"b89c90",.0013,.0034,"ffcf9a","ffd0a0","ffd8b0","8a7c98"],
 [14.,"2a6cae","f2dcc0","ffc880","ffd2a0",3.6,.48,"b0b4ba",.0011,.0024,"ffe6c4","fff0dc","fff2de","a8a6be"],
 [32.,"2268b4","b4d4ee","ffe6bc","ffeed6",3.0,.44,"a6bccc",.0011,.0020,"fff2de","ffffff","fffaf0","b2b8d0"],
 [60.,"1c62b4","a2cbee","fff2d8","fff4e6",2.95,.46,"9cb8d0",.0010,.0016,"fff8ec","ffffff","ffffff","b6bed6"]]

func air(el,k):
 var i=0
 while i<AIR.size()-2 and el>AIR[i+1][0]: i+=1
 var a=AIR[i]
 var b=AIR[i+1]
 var u=clampf((el-a[0])/(b[0]-a[0]),0.,1.)
 return Color(a[k]).lerp(Color(b[k]),u) if a[k] is String else lerpf(a[k],b[k],u)

# The time of day. Maps without a clock hang in the late afternoon and go through
# sunset into the night when they get dark.
func hour():
 var M=land().map
 if M.home: return M.day_hour()
 return lerpf(16.4,20.75,turn*2.) if turn<.5 else lerpf(20.75,24.4,turn*2.-1.)

# Up in the east, over the south, down in the west.
const RISE=5.25
const SET=20.75
func sun_way(h):
 var u=(h-RISE)/(SET-RISE)*PI if h>=RISE and h<=SET else PI+fposmod(h-SET,24.)/(24.-SET+RISE)*PI
 return Vector3(cos(u),sin(u)*.86,sin(u)*.51).normalized()
func moon_way(h):
 var u=clampf(fposmod(h-SET+1.,24.)/(24.-SET+RISE+2.),0.,1.)*PI
 return Vector3(cos(u),sin(u)*.66+.03,sin(u)*.75).normalized()
var el=40.
var toward=Vector3.UP
var eyes=1.
var clear=1.
var seen=Vector3.FORWARD
# How much of the sun clears the hills from where you stand.
func open_to(way):
 var M=land().map
 if not M.home: return 1.
 var best=1.
 var far=30.
 for i in 14:
  var p=ctx.cam.global_position+way*far
  best=minf(best,.5+(p.y-M.soil(p))/(far*.05+3.))
  far*=1.38
 return clampf(best,0.,1.)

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
 var h=hour()
 var s=sun_way(h)
 clear=move_toward(clear,open_to(toward),ctx.get_process_delta_time()*.8)
 el=rad_to_deg(asin(s.y))
 var m=moon_way(h)
 var morning=s.x>0.
 var moon=el<-3.5
 var low=1.-smoothstep(4.,24.,absf(el+1.))
 var height=smoothstep(-1.,6.,el)
 toward=m if moon else Vector3(s.x,maxf(s.y,.022),s.z).normalized()
 # Shadows crawl along their edges when the sun turns a hair every frame. So it
 # stands still and catches up in small steps, best while you are looking around.
 var look=ctx.cam.global_basis.z
 var turning=look.angle_to(seen)/maxf(ctx.get_process_delta_time(),.001)
 seen=look
 var behind=rad_to_deg(toward.angle_to(ctx.sun.global_basis.z))
 if behind>1.2 or (behind>.3 and turning>1.2):
  ctx.sun.global_basis=Basis.looking_at(-toward,Vector3.UP)
 var strength=NIGHT.energy*1.9*smoothstep(-3.5,-9.,el) if moon else air(el,5)*smoothstep(-1.2,1.,el)
 put(ctx.sun,"light_color",NIGHT.color if moon else air(el,4))
 var gust=land().map.white() if land().map.home else 0.
 put(ctx.sun,"light_energy",strength*lerpf(1.,.16,gust)*lerpf(1.,mix("tube_sun",t)*lerpf(1.,.55,t),tubes))
 put(ctx.sun,"light_angular_distance",.45 if moon else .55)
 put(ctx.sun,"light_indirect_energy",1.)
 put(ctx.sun,"light_volumetric_fog_energy",(NIGHT.shafts*.12 if moon else lerpf(.8,.75,low))*lerpf(.12,1.,clear))
 put(ctx.sun,"shadow_opacity",.95 if moon else 1.)
 var sky=e.sky.sky_material
 var hor=air(el,2)
 var halo=air(el,3)
 # Mornings are pink and misty, evenings orange and clear.
 if morning:
  hor=hor.lerp(Color("f0a0a0") if el<6. else hor,low*.45)
  halo=halo.lerp(Color("ffb08a"),low*.35)
 put(sky,"zenith",rgb(air(el,1)))
 put(sky,"horizon",rgb(hor))
 put(sky,"halo",rgb(halo))
 put(sky,"veil",rgb(air(el,11)))
 put(sky,"to_sun",s)
 put(sky,"to_moon",m)
 put(sky,"low",snappedf(low,.01))
 put(sky,"drift",snappedf(ctx.elapsed*.0016,.0004))
 put(sky,"stars",snappedf(smoothstep(-4.,-12.,el),.01))
 put(sky,"moon",snappedf(smoothstep(-2.,-9.,el),.01))
 put(sky,"disc",smoothstep(-3.,-.5,el))
 # Eyes get used to the dark of a room, and to the glare outside after it.
 var inside=1. if land().map.indoors(ctx.origin) else 0.
 eyes=move_toward(eyes,lerpf(1.,1.45,inside*(1.-t)),ctx.get_process_delta_time()*.5)
 put(e,"ambient_light_energy",air(el,6)*(lerpf(1.95,1.,t) if land().map.home else lerpf(2.1 if ctx.level_id==1 else 1.5,1.,t))*lerpf(1.,mix("tube_sky",t)*lerpf(1.,.6,t),tubes))
 # Shade is lit by the blue above, not by the fire at the horizon.
 put(e,"ambient_light_sky_contribution",lerpf(lerpf(.20,.26,low),1.,t))
 put(e,"ambient_light_color",Color("c4c4c4").lerp(Color("a0a9bf"),low))
 put(bounce,"light_color",Color("c9b27a").lerp(NIGHT.ground_color,t))
 put(bounce,"light_energy",lerpf(NIGHT.ground_energy,.10+.34*height,1.-t))
 put(bounce,"visible",true)
 # Light comes back up from the sunny side of the ground.
 bounce.global_basis=Basis.looking_at(Vector3(-toward.x*.5,.8,-toward.z*.5).normalized(),Vector3.FORWARD)
 var thick=land().map.clear_air()
 var mist=(1.7 if morning else 1.)*lerpf(1.,1.3,low)
 put(e,"fog_light_color",air(el,7).lerp(hor,.12).lerp(Color("b9c9d4").lerp(Color("131b27"),t),gust))
 if land().map.home: put(e,"fog_sky_affect",snappedf(gust,.01))
 put(e,"fog_sun_scatter",0. if moon else .07)
 put(e,"fog_density",lerpf(air(el,8)*thick*mist,.034,gust*gust))
 put(e,"fog_aerial_perspective",lerpf(.62,.5,t)*(1.-gust))
 put(e,"volumetric_fog_density",air(el,9)*mist*(1. if land().map.home else 1.25))
 put(e,"volumetric_fog_albedo",air(el,10))
 if land().map.home:
  # Fog lies on the water and in the low ground until the sun burns it off.
  put(e,"fog_height",lerpf(-31.,-13.,low if morning or el<0. else low*.3))
  put(e,"fog_height_density",.055*(low if morning or el<0. else low*.3)+.0)
 for q in mists: put(q.material,"density",mix("ground_mist",t)+.02*low*float(morning))
 put(e,"tonemap_exposure",lerpf(lerpf(.84,1.12,t)*eyes,mix("tube_exposure",t),tubes))
 put(e,"adjustment_contrast",lerpf(1.18,1.08,t))
 put(e,"adjustment_saturation",lerpf(lerpf(1.28,1.26,low),1.16,t))
 put(e,"glow_intensity",lerpf(lerpf(.30,.36,low),.8,t))
 if tubes>0.:
  ctx.nv.overlay.material.set_shader_parameter("daylight",1.-t)
  ctx.nv.overlay.material.set_shader_parameter("own_beam",false)
 if is_instance_valid(glass):
  glass.visible=tubes<=0.
  var g=glass.material
  var ahead=-ctx.cam.global_basis.z
  var facing=ahead.dot(toward)
  var at=Vector2(.5,.5)
  if facing>.05:
   var view=ctx.get_viewport().get_visible_rect().size
   at=ctx.cam.unproject_position(ctx.cam.global_position+toward*900.)/view
  g.set_shader_parameter("sun",at)
  g.set_shader_parameter("beams",(0. if moon or step==0 else smoothstep(.15,.75,facing)*lerpf(.45,1.,low)*smoothstep(-1.5,2.,el)*(1.-inside*.4)*lerpf(.15,1.,clear)))
  g.set_shader_parameter("taps",[8,12,18,26][step])
  put(g,"tint",Vector3(halo.r,halo.g,halo.b))
  put(g,"shade",Vector3(.93,.98,1.07).lerp(Vector3(.90,.96,1.12),low).lerp(Vector3(.95,.99,1.06),t))
  put(g,"light",Vector3(1.02,1.0,.965).lerp(Vector3(1.05,.995,.93),low).lerp(Vector3.ONE,t))
  put(g,"rim",lerpf(.22,.32,maxf(low,t)))
  put(g,"grain",lerpf(.016,.034,t))
  put(g,"dark",t)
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
  put(cloud_mat,"lit",rgb(air(el,12)))
  put(cloud_mat,"shade",rgb(air(el,13)))
  put(cloud_mat,"far",rgb(hor))
  put(cloud_mat,"toward",ctx.sun.global_basis.z)
  clouds.rotation.y=ctx.elapsed*.0016
  if land().map.home:
   clouds.scale=Vector3.ONE*7.
   clouds.position=Vector3(ctx.cam.global_position.x,30.,ctx.cam.global_position.z)
 for w in [land().skin,land().near_skin,land().living]+land().coats.values():
  put(w,"cover",.55*height*(1.-t))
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
