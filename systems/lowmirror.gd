extends "res://systems/system.gd"

# The standing mirror in the lodge. A second camera on the far side of the glass
# sees the room and a copy of the hunter that only the mirror shows. While you
# choose clothes that copy turns with the mouse.
const CENTER=Vector3(-8.62,1.75,-3.55)      # middle of the glass, facing into the room
const SIZE=Vector2(1.5,2.1)
const TWIN=1<<15
const DEEP=1.55                            # how far from the glass you stand to dress
var at=Transform3D(Basis(Vector3.UP,PI),CENTER)   # where the glass is: it goes along to the shops
var feet=-1.25
var frame
var view
var lens
var glass
var twin
var skin_key=""
var close=0.
var ragged=false

func land(): return ctx.lowland

func build():
 at=Transform3D(Basis(Vector3.UP,PI),CENTER)
 feet=land().map.FLOOR-CENTER.y
 frame=land().lights.fixed_part(land().piece("mirror",ctx.world))
 frame.position=CENTER-Vector3(.03,1.25,0)
 frame.rotation.y=PI*.5
 view=SubViewport.new()
 view.size=Vector2i(780,1092)
 view.use_hdr_2d=true
 view.msaa_3d=Viewport.MSAA_4X
 view.positional_shadow_atlas_size=2048
 view.render_target_update_mode=SubViewport.UPDATE_DISABLED
 ctx.world.add_child(view)
 lens=Camera3D.new()
 view.add_child(lens)
 lens.cull_mask=1|TWIN
 lens.keep_aspect=Camera3D.KEEP_HEIGHT
 glass=MeshInstance3D.new()
 glass.mesh=QuadMesh.new()
 glass.mesh.size=SIZE
 glass.position=CENTER
 glass.rotation.y=PI*.5
 glass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 glass.layers=1<<14
 var mat=ShaderMaterial.new()
 mat.shader=Shader.new()
 mat.shader.code="""shader_type spatial;
render_mode unshaded,fog_disabled,shadows_disabled;
uniform sampler2D image : filter_linear;
uniform float live=0.;
void fragment(){
 vec2 at=vec2(1.-UV.x,UV.y);
 vec3 c=texture(image,at).rgb*vec3(.95,.985,.98);
 float rim=smoothstep(.0,.03,min(min(UV.x*.71,(1.-UV.x)*.71),min(UV.y,1.-UV.y)));
 vec3 calm=mix(vec3(.20,.26,.28),vec3(.34,.40,.42),smoothstep(.2,.9,UV.x*.6+(1.-UV.y)*.5));
 ALBEDO=mix(calm,c,live)+vec3(.05,.06,.06)*(1.-rim);
}"""
 mat.set_shader_parameter("image",view.get_texture())
 glass.material_override=mat
 ctx.world.add_child(glass)
 ctx.cam.cull_mask&=~TWIN
 # A soft lamp over the glass, for whoever stands in front of it.
 land().lights.always.append(land().lights.omni(CENTER+Vector3(.75,1.05,-.55),"fff1dc",4.2,1.7))
 twin=null
 skin_key=""

func move(to,low):
 at=to
 feet=low
 frame.transform=at*Transform3D(Basis(Vector3.UP,-PI*.5),Vector3(.03,-1.25,0))
 glass.transform=at*Transform3D(Basis(Vector3.UP,-PI*.5),Vector3.ZERO)
func home(): move(Transform3D(Basis(Vector3.UP,PI),CENTER),land().map.FLOOR-CENTER.y)

func stop():
 ctx.cam.cull_mask|=TWIN
 twin=null
 view=null

func dress():
 var key=str(ctx.data.look)+str(ctx.has_goggles())+str(land().looks.fit())
 if twin!=null and is_instance_valid(twin.root) and key==skin_key: return
 skin_key=key
 if twin==null or not is_instance_valid(twin.root):
  twin=land().looks.build(ctx.world)
  twin.merge({"kind":"mate","person":true,"peer":0,"dead":false},true)
 else: land().looks.dress(twin)
 layer()

func layer():
 for n in twin.root.find_children("*","GeometryInstance3D",true,false):
  n.layers=TWIN
  n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Once a frame: whether anybody can see the glass, and from where.
func tick(dt,editing):
 if view==null: return
 var eye=ctx.cam.global_position
 var l=at.affine_inverse()*eye
 var far=-l.x
 var on=editing or (far>.1 and far<9. and absf(l.z)<8. and not ctx.cam.is_position_behind(at.origin) and ctx.porch.sheet=="")
 view.render_target_update_mode=SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
 var mat=glass.material_override
 mat.set_shader_parameter("live",move_toward(mat.get_shader_parameter("live") if mat.get_shader_parameter("live")!=null else 0.,float(on),dt*5.))
 if not on: return
 if lens.environment==null or Engine.get_process_frames()%60==0: lens.environment=still(ctx.env)
 dress()
 var turn=Basis(Vector3.UP,PI*.5)
 if not editing:
  var s=land().body.state()
  land().body.pose(twin,s,dt)
  if twin.has("gun") and is_instance_valid(twin.gun.root): twin.gun.root.hide()
  layer()
  ragged=true
  lens.global_transform=at*Transform3D(turn,Vector3(far,l.y,l.z))
  lens.set_frustum(SIZE.y,Vector2(l.z,-l.y),far+.03,60.)
  return
 # Dressing: full length, or in close on the head.
 close=move_toward(close,float(ctx.preview_zoom),dt*3.)
 var u=smoothstep(0.,1.,close)
 var tall=lerpf(2.5,.98,u)
 var away=2.2
 var up=lerpf(1.62,2.28,u)-CENTER.y+feet+1.25
 lens.global_transform=at*Transform3D(turn,Vector3(away,up,0))
 var near=away+.03
 var middle=lerpf(1.36,2.24,u)-CENTER.y+feet+1.25
 lens.set_frustum(tall*near/(away+DEEP),Vector2(0,(middle-up)*near/(away+DEEP)),near,60.)

# The copy, back in its resting joints and standing in front of the glass.
func pose(spin,t):
 dress()
 var P=twin.parts
 if ragged:
  ragged=false
  for name in P: P[name].node.transform=Transform3D(Basis.IDENTITY,P[name].rest)
  twin.erase("mem")
  land().looks.dress(twin)
  layer()
  if twin.has("gun") and is_instance_valid(twin.gun.root): twin.gun.root.hide()
 twin.root.global_transform=at*Transform3D(Basis(Vector3.UP,-PI*.5+spin),Vector3(-DEEP,feet,0))
 P.body.node.position=P.body.rest+Vector3(0,.006*sin(t*1.9),0)
 for s in ["l","r"]:
  var side=1. if s=="l" else -1.
  P["arm_"+s].node.rotation=Vector3(.05+.025*sin(t*1.4+side),0,side*.1)
  P["fore_"+s].node.rotation=Vector3(.2,0,0)
 P.head.node.rotation=Vector3(.02*sin(t*.8),.1*sin(t*.5),0)

# Same light and sky, without the costly extras. The main view does the grading.
func still(env):
 var e=env.duplicate()
 e.sdfgi_enabled=false
 e.ssr_enabled=false
 e.ssil_enabled=false
 e.volumetric_fog_enabled=false
 e.glow_enabled=false
 e.adjustment_enabled=false
 e.tonemap_mode=Environment.TONE_MAPPER_LINEAR
 e.tonemap_exposure=1.
 return e
