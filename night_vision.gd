extends RefCounted

# Normalized from the beginning of the hand reach to the return to the grip.
const DURATION=.78
var overlay:ColorRect
var view:Node3D
var gain=0.
var latched=false
var exterior:Node3D
var baseline=Vector3.ZERO
var baseline_world=0
var glare=0.
var glare_uv=Vector2(.5,.5)

func setup(g):
 overlay=ColorRect.new()
 overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
 overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 var mat=ShaderMaterial.new()
 mat.shader=Shader.new()
 mat.shader.code="""
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float power;
uniform float daylight;
uniform bool own_beam;
uniform float direct;
uniform vec2 emitter;
float spread(vec2 uv,float level){
 return dot(textureLod(scene,uv,level).rgb,vec3(.26,.64,.1));
}
float lum(vec2 uv){
 return dot(textureLod(scene,uv,0.).rgb, vec3(.26,.64,.1));
}
varying vec2 source;
varying float hot;
void vertex(){
 // The same metering grid serves every pixel. Compute once per quad vertex.
 float lod=log2(float(textureSize(scene,0).y)/720.)+2.8;
 vec2 sum=vec2(0.);
 float weight=0.;
 hot=0.;
 for(int y=-3;y<=3;y++){
  for(int x=-3;x<=3;x++){
   vec2 tap=vec2(.5)+vec2(float(x)*.024,float(y)*.042);
   float value=spread(tap,lod);
   // Meter only near-saturated highlights. Amplified moonlight on ivory
   // and body paint can otherwise flood both tubes from a single tap.
   float w=pow(smoothstep(.84,.99,value),4.);
   sum+=tap*w;
   weight+=w;
   hot=max(hot,value);
  }
 }
 source=(sum+vec2(.00005))/(weight+.0001);
}
void fragment(){
 vec2 q=SCREEN_UV*2.-1.;
 q.x*=SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x;
 vec2 tube=vec2(abs(q.x)-.34,q.y);
 float r=length(tube);
 vec2 uv=SCREEN_UV+(SCREEN_UV-.5)*(.012*r*r-.012);
 float l=lum(uv);
 // Sample progressively wider areas so glare follows bright surfaces.
 float level=log2(1./(720.*SCREEN_PIXEL_SIZE.y));
 float near_light=spread(uv,3.+level);
 float halo=spread(uv,5.5+level);
 float veil=spread(uv,7.2+level);
 float glow=smoothstep(.84,.99,near_light);
 float overload=max(smoothstep(.86,1.,l),glow);
 overload+=.85*smoothstep(.78,.97,halo)+.54*smoothstep(.74,.95,veil);
 vec2 offset=(uv-source)*vec2(SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x,1.);
 overload+=smoothstep(.89,.99,hot)*smoothstep(.62,.87,halo)*(.16+1.22*exp(-dot(offset,offset)*13.));
 // Hold the wearer's halo across distance, limiting close reflections.
 // Only allow a small drift toward the brightest part of the beam.
 if(own_beam && daylight<.5){
  vec2 center=mix(vec2(.5,.555),source,.25);
  vec2 delta=(uv-center)*vec2(SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x,1.);
  float radius2=dot(delta,delta);
  float flare=.105+.58*exp(-radius2*10.)+.32*exp(-radius2*45.);
  overload=min(.965,flare+.075*clamp(overload,0.,1.));
 }
 // Direct illumination overloads the tubes independently of surface bloom.
 vec2 ray=(SCREEN_UV-emitter)*vec2(SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x,1.);
 overload=max(overload,direct*(.78+.34*exp(-dot(ray,ray)*6.)));
 // Roll off amplified surface highlights before the phosphor turns white.
 // Actual light overload, direct beams and daylight are composited separately.
 float detail=l;
 if(daylight<.5 && !own_beam){
  float excess=max(l-.34,0.);
  detail=min(l,.34)+excess/(1.+2.9*excess);
 }
 float signal=1.-exp(-detail*2.55);
 if(own_beam && daylight<.5){
  signal=min(signal,.65+.035*smoothstep(.45,.95,l));
 }
 float grain=fract(52.982*fract(dot(FRAGCOORD.xy+floor(TIME*32.),vec2(.06711056,.00583715))))-.5;
 float edge=1.-smoothstep(.72,1.12,r);
 float mask=1.-smoothstep(.989,1.014,r);
 float v=clamp((signal+.23*overload+.026+grain*(.07+.05*(1.-signal)))*(.55+.45*edge),0.,1.);
 vec3 phosphor=vec3(.35,1.,.49)*v+vec3(.54,0.,.38)*pow(v,6.);
 float saturation=clamp(overload+daylight*(.94+.15*veil),0.,1.);
 phosphor=mix(phosphor,vec3(.947,1.,.949)*(.925+.075*edge),saturation);
 COLOR=vec4(mix(textureLod(scene,SCREEN_UV,0.).rgb,phosphor*mask,power),1.);
}
"""
 overlay.material=mat
 g.add_child(overlay)
 overlay.hide()

const MOUNT=Vector3(0,.896,-.438)
const SWING=1.98

func strap(g,parent,a,b,width,height,color):
 var bar=g.shape(parent,(a+b)*.5,Vector3(width,height,a.distance_to(b)+.006),color)
 bar.basis=Basis.looking_at(b-a,Vector3.FORWARD if is_equal_approx(a.z,b.z) and is_equal_approx(a.x,b.x) else Vector3.UP).scaled_local(bar.scale)

func harness(g,rig,cut):
 var web="242e2b"
 var trim="535a47"
 var band=g.group(rig,-MOUNT)
 var y=MOUNT.y
 # Match each octagonal head cross-section while leaving the optical pivot fixed.
 var thick=cut in [0,2,9,10]
 var crew=cut in [1,5,6,7,8,11,12,13]
 var width=.347 if thick else (.314 if crew else .309)
 var front=-.355 if thick else (-.324 if crew else -.319)
 var back=.338 if thick else (.232 if crew else .226)
 var top=1.047 if thick else (1.026 if crew else 1.006)
 for d in [-1,1]:
  var side=width*d
  var loop=[Vector3(0,y,front),Vector3(side*.414,y,front),Vector3(side,y,lerpf(front,back,.293)),Vector3(side,y,lerpf(front,back,.707)),Vector3(side*.414,y,back),Vector3(0,y,back)]
  for j in 5:
   var a=loop[j]
   var b=loop[j+1]
   strap(g,band,a,b,.030,.078,web)
   strap(g,band,a,b,.033,.037,trim)
  var z=lerpf(front,back,.405)
  g.shape(band,Vector3((width+.01)*d,y,z),Vector3(.052,.093,.111),"131b1b")
  g.shape(band,Vector3((width+.039)*d,y,z),Vector3(.008,.056,.072),"77806a")
  g.shape(band,Vector3((width+.044)*d,y,z),Vector3(.005,.038,.049),web)
  g.shape(band,Vector3((width+.01)*d,y,z+.122),Vector3(.049,.088,.027),"151f20")
  g.shape(band,Vector3(.102*d,y,front-.005),Vector3(.038,.092,.051),"161d1b")
 # Split the strap either side of a mohawk.
 for x in ([-.129,.129] if cut==3 else [0.]):
  var w=.049 if cut==3 else .094
  var crown=[Vector3(x,y,front),Vector3(x,.947,front+(.018 if thick else .012)),Vector3(x,top,front+(.127 if thick else .083)),Vector3(x,top,back-(.049 if thick else .077)),Vector3(x,.931,back-.003),Vector3(x,y,back)]
  if cut>=5: crown=preload("res://strap_profile.gd").path(cut)
  if cut in [0,2]:
   crown=[Vector3(x,y,front),Vector3(x,.959,-.294),Vector3(x,1.016,-.21),Vector3(x,top,-.113),Vector3(x,top,.091),Vector3(x,1.016,.19),Vector3(x,.963,.279),Vector3(x,y,back)]


  for j in range(crown.size()-1):
   strap(g,band,crown[j],crown[j+1],w,.023,web)
   strap(g,band,crown[j],crown[j+1],w*.63,.027,trim)
 g.shape(band,Vector3(0,y,back+.016),Vector3(.221,.096,.041),web)
 for i in 5: g.shape(band,Vector3((i-2)*.036,y,back+.038),Vector3(.019,.068,.008),"434c41")
 g.shape(band,Vector3(0,y,(-.38+front)*.5),Vector3(.155,.088,front+.39),web)
 g.shape(rig,Vector3(0,0,.043),Vector3(.17,.115,.044),"151c1c")
 g.shape(rig,Vector3(0,0,.022),Vector3(.109,.09,.056),trim)
 for d in [-1,1]:
  g.rod(rig,Vector3(.058*d,0,0),Vector3(.092*d,0,0),.065,"1c2224")
  g.rod(rig,Vector3(.092*d,0,0),Vector3(.096*d,0,0),.033,"c18c48")

func build(g,parent,fp):
 var rig=g.group(parent)
 rig.name="NightOptics"
 var hinge=g.group(rig)
 hinge.name="Hinge"
 var rubber="10181c"
 var shell="414f45"
 var bevel="647264"
 if not fp: harness(g,rig,parent.get_meta("haircut",g.data.look[4]))
 g.rod(hinge,Vector3(-.06,0,0),Vector3(.06,0,0),.052,bevel)
 g.shape(hinge,Vector3(0,-.021,-.046),Vector3(.087,.053,.104),rubber).rotation.x=-.38
 g.shape(hinge,Vector3(0,-.051,-.088),Vector3(.12,.048,.083),shell)
 g.shape(hinge,Vector3(0,-.031,-.092),Vector3(.063,.019,.042),"bb8741")
 g.rod(hinge,Vector3(-.125,-.077,-.081),Vector3(.125,-.077,-.081),.049,rubber)
 for d in [-1,1]:
  var p=Vector3(.114*d,-.16,-.084)
  g.shape(hinge,p+Vector3(0,.078,0),Vector3(.065,.05,.083),shell)
  g.rod(hinge,p+Vector3(.03*d,.08,0),p+Vector3(.041*d,.08,0),.033,bevel)
  # Stepped eyecup, battery housing, focus collar and recessed objective.
  for row in [[.105,.073,.179,rubber],[.075,.047,.154,"202c2b"],[.05,-.037,.166,shell],[-.036,-.05,.174,bevel],[-.05,-.094,.153,rubber],[-.094,-.103,.156,"b08b56"],[-.103,-.136,.167,"243031"],[-.135,-.148,.158,rubber]]:
   g.rod(hinge,p+Vector3.BACK*row[0],p+Vector3.BACK*row[1],row[2],row[3])
  for j in 12:
   var a=TAU*j/12.
   var rib=g.shape(hinge,p+Vector3(.076*sin(a),.076*cos(a),-.071),Vector3(.014,.011,.039),"35403d")
   rib.rotation.z=-a
  g.rod(hinge,p+Vector3.FORWARD*.148,p+Vector3.FORWARD*.15,.128,"12606a")
  g.rod(hinge,p+Vector3.FORWARD*.15,p+Vector3.FORWARD*.152,.11,"0c2837")
  g.rod(hinge,p+Vector3.FORWARD*.152,p+Vector3.FORWARD*.154,.074,"071623")
  g.shape(hinge,p+Vector3(-.024,.032,-.155),Vector3(.032,.01,.003),"68b4be").rotation.z=.49
  g.shape(hinge,p+Vector3(.031,-.027,-.155),Vector3(.014,.006,.003),"267886").rotation.z=.49
  g.rod(hinge,p+Vector3(.065*d,0,.013),p+Vector3(.102*d,0,.013),.066,rubber)
  g.rod(hinge,p+Vector3(.102*d,0,.013),p+Vector3(.108*d,0,.013),.047,bevel)
  if fp:
   var glass=g.rod(hinge,p+Vector3.BACK*.105,p+Vector3.BACK*.108,.133,"12392e")
   var coat=StandardMaterial3D.new()
   coat.albedo_color=Color("15322d")
   coat.emission_enabled=true
   coat.emission=Color("113a2c")
   coat.emission_energy_multiplier=.42
   glass.material_override=coat
 if fp:
  hinge.scale=Vector3.ONE*.68
  for part in rig.find_children("*","GeometryInstance3D",true,false):
   part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 else:
  rig.position=MOUNT
  g.hunter_layer(rig,parent.get_meta("hunter_layer",g.LOCAL_HUNTER_LAYER))
 return rig

func amount(down,phase):
 var f=smoothstep(.24,.72,phase)
 return f if down else 1.-f

func reach(phase):
 return smoothstep(0.,.275,phase)*(1.-smoothstep(.68,1.,phase))

func rotate_hinge(rig,f):
 rig.get_node("Hinge").rotation.x=(1.-f)*SWING

func attach_to_head(g,rig):
 if not g.has_goggles(): return
 var visor=build(g,rig,false)
 rotate_hinge(visor,float(g.nv_down))
 visor.reparent(rig.get_child(2),true)

func pose(g,rig,down,phase):
 var visor=rig.get_node_or_null("NightOptics")
 if visor==null: visor=build(g,rig,false)
 rotate_hinge(visor,amount(down,phase))
 var weight=reach(phase)
 if weight>0.:
  var hand=rig.get_child(10)
  var point=visor.get_node("Hinge").transform*Vector3(-.204,-.15,-.075)+visor.position
  hand.position=hand.position.lerp(point,weight)
  var elbow=rig.get_child(8).position*2.-Vector3(-.23,.42,0)
  elbow=elbow.lerp(Vector3(-.387,.43,-.35),weight)
  g.cin_limb(rig.get_child(8),Vector3(-.23,.42,0),elbow,.155)
  g.cin_limb(rig.get_child(9),elbow,hand.position,.112)

func teammate_glare(g,dt):
 var peak=0.
 var cam=g.cam
 if g.party.active:
  for rig in g.party.avatars.values():
   if not is_instance_valid(rig) or not rig.is_visible_in_tree(): continue
   for j in 2:
    var lamp=rig.get_child(22+j).get_node_or_null("Beam")
    if not lamp or not lamp.is_visible_in_tree(): continue
    var lens=lamp.global_position
    var delta=cam.global_position-lens
    var dist=delta.length()
    if dist<.05 or dist>=lamp.spot_range or cam.is_position_behind(lens): continue
    var angle=(-lamp.global_basis.z).angle_to(delta)
    # Allow for the small offset between the remote muzzle and eye line.
    var core=deg_to_rad(lamp.spot_angle)*.36+atan2(.17,dist)
    var strength=1.-smoothstep(core,core+deg_to_rad(lamp.spot_angle)*.55,angle)
    if strength<=peak: continue
    var uv=cam.unproject_position(lens)/cam.get_viewport().get_visible_rect().size
    var q=(uv-Vector2(.5,.5))*Vector2(3.55556,2.)
    strength*=1.-smoothstep(.72,1.02,Vector2(absf(q.x)-.34,q.y).length())
    strength*=1.-smoothstep(10.,lamp.spot_range,dist)
    if strength<=peak: continue
    var test=PhysicsRayQueryParameters3D.create(lens,cam.global_position,1)
    if not cam.get_world_3d().direct_space_state.intersect_ray(test).is_empty(): continue
    if not g.practice and is_instance_valid(g.truck) and g.blocked_before(lens): continue
    peak=strength
    glare_uv=uv
 glare=lerpf(glare,peak,1.-exp(-dt*(22. if peak>glare else 6.)))
 overlay.material.set_shader_parameter("direct",glare)
 overlay.material.set_shader_parameter("emitter",glare_uv)

func update(g,dt):
 if g.mode=="pause": return
 var lodge=g.mode=="menu" and g.lowland.active() and g.porch.sheet=="" and not g.lowland.looks.open and g.porch.intro<=0.
 var cinematic=g.mode=="flight" or (g.mode=="hunt" and g.puppet!=null)
 var active=g.has_goggles() and (lodge or cinematic or (g.mode=="hunt" and not g.party.watching and g.hp>0))
 if is_instance_valid(exterior): exterior.hide()
 if g.has_goggles() and g.mode=="hunt" and g.chase and g.avatar.visible:
  if not is_instance_valid(exterior): exterior=build(g,g.world,false)
  exterior.show()
  exterior.global_transform=g.avatar.global_transform*Transform3D(Basis.IDENTITY,MOUNT)
  rotate_hinge(exterior,amount(g.nv_down,g.nv_phase))
 var f=amount(g.nv_down,g.nv_phase) if active else 0.
 if cinematic: f=float(active and g.nv_down)
 if is_instance_valid(view): view.hide()
 if active and not cinematic and not g.chase and g.nv_phase<1. and f<.81:
  var parent=g.world
  if not is_instance_valid(view) or view.get_parent()!=parent: view=build(g,parent,true)
  view.show()
  view.global_transform=g.cam.global_transform
  view.position+=g.cam.global_basis*Vector3(0,.108+.094*(1.-smoothstep(.02,.32,f)),-.158+.059*smoothstep(.59,.81,f))
  rotate_hinge(view,f)
 var power=smoothstep(.81,.995,f)
 if latched!=(power>.5):
  latched=power>.5
  if active: g.sound.own("attach_on" if latched else "attach_off",-7.,1.25)
 if not lodge and power>0. and is_instance_valid(g.world) and baseline_world!=g.world.get_instance_id():
  gain=0.
 var farm=not lodge and not g.lowland.active() and g.level_id==g.farm.LEVEL and g.mode in ["hunt","flight"]
 var night=smoothstep(.62,.95,g.horde.dusk) if farm else float(not lodge and not g.lowland.active() and g.level_id==2)
 if power!=gain or (farm and power>0.):
  if g.mode in ["hunt","flight"] and is_instance_valid(g.world):
   if gain==0.:
    baseline=Vector3(g.env.tonemap_exposure,g.env.ambient_light_energy,g.sun.light_energy)
    baseline_world=g.world.get_instance_id()
   if baseline_world==g.world.get_instance_id():
    if farm: baseline=g.lights.farm_levels
    var amplified=Vector3(1.5,baseline.y,baseline.z).lerp(Vector3(4.6,.14,.215),night)
    var levels=baseline.lerp(amplified,power)
    g.env.tonemap_exposure=levels.x
    g.env.ambient_light_energy=levels.y
    g.sun.light_energy=levels.z
    if farm or g.level_id==2: g.sun.light_specular=lerpf(1.,.18,power*night)
  gain=power
  overlay.material.set_shader_parameter("daylight",1.-night)
  overlay.material.set_shader_parameter("power",power)
 if power>0.:
  overlay.material.set_shader_parameter("own_beam",not lodge and is_instance_valid(g.field_lamp) and g.field_lamp.is_visible_in_tree())
  teammate_glare(g,dt)
 else:
  glare=0.
 overlay.visible=power>0.
