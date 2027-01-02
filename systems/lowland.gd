extends "res://systems/system.gd"

# Low poly test level. A closed sandbox with its own models, joints, animation,
# rifle, gore and ragdolls, so nothing here reaches the other maps. Solo only.
# Which map file runs each level number.
const MAPS={0:"ridge",1:"range",2:"ridge",3:"farm",4:"yard",5:"city",6:"test",7:"chase",8:"basics"}
const FILE="res://models/lowland.bin"
const BODIES=1<<11
const PEOPLE=1<<13      # your bodies, for dead hogs to bump into and lie on
# What bullets, lasers and eyes meet: the drawn shapes themselves. The plain
# boxes on layer 1 only hold up loose bodies and the camera.
const SHOT=1<<17
const LEAFY=["pine","birch","dead","apple","bush","reeds","lily","tuft","flame","skyline","medkit","scarecrow"]
const BULLET=150.
const SMALL=["ear_l","ear_r","tail","jaw"]
const LEGS=["leg_fl","leg_fr","leg_bl","leg_br"]
# health, head, leg, walk, run, bump radius, hip height
const KIND={
 "forager":[70.,90.,60.,1.1,6.4,.55,.5],
 "pack":[130.,140.,110.,1.8,8.2,.7,.58],
 "titan":[1050.,480.,290.,1.5,10.5,1.35,1.02],
 "hunter":[100.,60.,55.,1.35,4.6,.38,.86],
 "pal":[100.,60.,55.,1.25,4.4,.38,.86],
 "scout":[100.,60.,55.,1.45,4.8,.38,.86],
 "gunman":[100.,95.,60.,1.5,4.6,.38,.86]}

var step=preload("res://systems/lowstep.gd").new(null)
var arms
var kit
var foes
var looks
var trucks
var limbs
var haul
var map
var cells={}
var loose_from=0
var body
var board
var lights
var lib={}
var skin:ShaderMaterial
var near_skin:ShaderMaterial
var living:ShaderMaterial
var actors=[]
var gibs=[]
var chunks={}
var drops=[]
var stains=[]
var pads=[]
var shots=[]
var timers=[]
var rng=RandomNumberGenerator.new()
var flame
var fire_light
var shade
var carried
var hits=0
var kick=Vector2.ZERO
var kick_rate=Vector2.ZERO
var scare=0.
var down=0.
var peek=0.              # leaning: -1 left, 1 right
var peek_to=0.
var e_taken=false        # this press of E did something else
var hurt=0.
var mark=0.
var shove=Vector3.ZERO
# The first hit rocks you. More right behind it hurt but do not pin you down.
var rocked=0.
var sting=0.
var shake=0.
var held=false
var running=false
var gait=4.2
var stain_mesh
var drop_mesh

func _init(game):
 super(game)
 arms=preload("res://systems/lowguns.gd").new(game)
 kit=preload("res://systems/lowkit.gd").new(game)
 foes=preload("res://systems/lowfoes.gd").new(game)
 looks=preload("res://systems/lowlook.gd").new(game)
 trucks=preload("res://systems/lowtruck.gd").new(game)
 limbs=preload("res://systems/lowlimbs.gd").new(game)
 haul=preload("res://systems/lowhaul.gd").new(game)
 body=preload("res://systems/lowbody.gd").new(game)
 board=preload("res://systems/lowboard.gd").new(game)
 lights=preload("res://systems/lowlight.gd").new(game)

func wire():
 return ctx.party.wire

func active():
 return map!=null and (ctx.mode in ["hunt","pause"] or (map.hub and ctx.mode=="menu"))

func off(n):
 n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 return n

# ---------------------------------------------------------------- models

const SHADER="""shader_type spatial;
render_mode cull_disabled%s;
uniform float dim=1.;
uniform float heat=0.;
uniform float edge=0.;
uniform float cover=0.;
varying vec3 spot;
varying vec3 side;
varying float sunny;
uniform sampler2D shade_map:filter_linear,repeat_disable,hint_default_white;uniform float hills=0.;
float behind(vec3 p){return hills<.5?1.:textureLod(shade_map,(p.xz+vec2(1552.,2168.)+2816.)/5632.,0.).r;}
vec3 lin(vec3 c){return mix(pow((c+.055)/1.055,vec3(2.4)),c/12.92,lessThan(c,vec3(.04045)));}
void vertex(){side=(MODELVIEW_MATRIX*vec4(NORMAL,0.)).xyz;spot=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;sunny=behind(spot);
 // Thin things have a front and a back in the very same place. The one that looks
 // away from you goes a hair further off, or the two would flicker through each other.
 vec3 eye=(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
 POSITION=PROJECTION_MATRIX*vec4(eye,1.);
 if(abs(PROJECTION_MATRIX[3][3])<.5&&dot(side,eye)>0.)POSITION.z*=.99997;
}
// Big soft cloud shadows sliding over the whole valley.
float cloud(vec2 p){
 p=p*.021+TIME*vec2(.012,.007);
 float a=sin(p.x*2.1+1.7*sin(p.y*1.3))+sin(p.y*2.7+1.9*sin(p.x*1.1+2.))+.6*sin((p.x+p.y)*3.9);
 return smoothstep(.15,.95,a);
}
void fragment(){
 vec3 n=normalize(side);
 NORMAL=dot(n,VIEW)<0.?-n:n;
 vec3 c=lin(COLOR.rgb);
 float lit=1.-step(COLOR.a,.02);
 ALBEDO=c*lit*dim*(1.-cover*cloud(spot.xz-spot.y*vec2(.9,.6)))*mix(vec3(.48,.53,.61),vec3(1.),sunny);
 EMISSION=c*(1.-lit)*1.25+vec3(1.,.13,.01)*heat*1.3;
 // The colour alpha says how dull a facet is. Shiny greys are bare metal,
 // shiny colours are paint, and dull greens are leaves that let light through.
 float dull=smoothstep(.5,1.,COLOR.a);
 float top=max(COLOR.r,max(COLOR.g,COLOR.b));
 float grey=1.-smoothstep(.1,.3,(top-min(COLOR.r,min(COLOR.g,COLOR.b)))/max(top,.02));
 METALLIC=(1.-dull)*grey*.55*lit;
 ROUGHNESS=mix(mix(.4,.33,grey),.93,dull);
 SPECULAR=mix(.5,.16,dull);
 BACKLIGHT=c*dull*smoothstep(.02,.16,COLOR.g-max(COLOR.r,COLOR.b)*.92)*.85*sunny;
 RIM=edge;
 RIM_TINT=.7;
}"""

func paint(modes=""):
 var m=ShaderMaterial.new()
 m.shader=Shader.new()
 m.shader.code=SHADER%modes
 return m

# Painted detail for everything that is not alive and not a gun. No pictures: the
# graphics card draws it from where a spot is, which way it faces and its colour.
# 0 stains, 1 bricks, 2 planks, 3 wood, 4 plants and rocks, 5 roads, 6 trucks, 7 rusty metal
var coats={}
const PAINTED="""
 float gunk=0.;float pool=0.;
 {
 vec3 w=normalize(wall);float away=length(spot-CAMERA_POSITION_WORLD);float near=1.-smoothstep(25.,90.,away);
 bool up=abs(w.y)>.5;float u=dot(spot.xz,normalize(vec2(-w.z,w.x)+.0001));vec2 q=up?spot.xz:vec2(u,spot.y);
 float most=max(COLOR.r,max(COLOR.g,COLOR.b));float full=(most-min(COLOR.r,min(COLOR.g,COLOR.b)))/max(most,.02);
 bool brown=COLOR.r>COLOR.g&&COLOR.g>COLOR.b&&full>.16;bool leaf=(COLOR.g>COLOR.r*.93&&COLOR.g>COLOR.b*1.12&&full>.16)||(brown&&most>.74&&full>.5);bool plain=COLOR.a<.985&&COLOR.a>.955;bool slope=w.y>.5&&w.y<.965;
 if(sort<2.5&&COLOR.a>.95){
  c*=.86+.26*soft(q*.35)+.10*(soft(q*1.7)-.5);
  if(slope&&!plain&&sort>.5){float row=floor(spot.y/.17);float one=dot1(vec2(row,floor((spot.x+spot.z)/.42+.5*mod(row,2.))));c*=1.+near*((one-.5)*.22-(1.-step(.22,fract(spot.y/.17)))*.30);}
  if(!up){c*=1.-.18*smoothstep(.55,.9,soft(vec2(u*1.3,spot.y*.11)));
   if(sort>.5&&sort<1.5&&!plain){float row=floor(spot.y/.32);vec2 b=vec2(u/.85+.5*mod(row,2.),spot.y/.32);vec2 f=fract(b);float gap=1.-step(.07,f.y)*step(.03,f.x);c*=1.+near*((dot1(vec2(floor(b.x),row))-.5)*.16-gap*.20);}
   if(sort>1.5&&!plain){float row=floor(spot.y/.26);c*=1.+near*((dot1(vec2(row,floor(u/3.1+row*.37)))-.5)*.14-(1.-step(.10,fract(spot.y/.26)))*.22);}
  }else if(sort<1.5){c=mix(c,c*vec3(.62,.72,.50),.55*smoothstep(.60,.80,soft(spot.xz*.5+3.)*.7+soft(spot.xz*2.1)*.3)*near);}
 }else if(sort>2.5&&sort<3.5&&COLOR.a>.9){
  c*=.90+.18*soft(q*.8);
  if(brown){
   vec2 g=up?vec2(spot.x,spot.z):vec2(u,spot.y);float wide=up?.24:.30;
   float row=floor(g.y/wide);float one=dot1(vec2(row,floor(g.x/2.7+row*.37)));
   float grain=soft(vec2(g.x*1.6+one*9.,g.y*34.))*.6+soft(vec2(g.x*5.,g.y*80.+one*5.))*.4;
   float knot=smoothstep(.16,.04,length((vec2(fract(g.x/1.9+one*3.)*1.9-.9,(fract(g.y/wide)-.5)*wide))*vec2(.7,1.6)))*step(.55,one);
   c*=1.+near*((one-.5)*.20+(grain-.5)*.26-knot*.30-(1.-step(.06,fract(g.y/wide)))*.30);
  }else c*=1.+near*(soft(q*5.)-.5)*.09;
  if(!up)c*=1.-.22*(1.-smoothstep(0.,.9,soft(vec2(u*.7,2.))*.9+max(spot.y-floor(spot.y),0.)*.0+.35));
 }else if(sort>3.5&&sort<4.5){
  if(leaf||(brown&&up)||COLOR.a<.9){
   // Light and dark clumps, then single leaves.
   vec3 a=abs(w);vec2 z=a.y>max(a.x,a.z)?spot.xz:(a.x>a.z?spot.zy:spot.xy);
   float clump=soft(z*1.5);float one=soft(z*7.);
   c*=1.+near*((clump-.5)*.30+(one-.5)*.34);c=mix(c,c*vec3(1.18,1.06,.70),near*.5*smoothstep(.62,.85,one));
  }else if(full<.15&&most<.78){
   float lay=soft(vec2(spot.y*3.2+soft(spot.xz*.7),(spot.x+spot.z)*.4));
   float crack=smoothstep(.035,.0,abs(soft(q*.95+soft(q*2.3)*.5)-.5));
   c*=(.84+.28*lay)*(1.-.38*crack*near)*(.95+.1*soft(q*9.));
   float moss=smoothstep(.15,.75,w.y)*smoothstep(.42,.62,soft(spot.xz*1.1)*.7+soft(spot.xz*4.)*.3);
   c=mix(c,lin(vec3(.43,.52,.25))*(.75+.5*soft(q*8.)),moss*.8);
  }else{
   float bark=soft(vec2(u*11.,spot.y*1.3))*.6+soft(vec2(u*23.,spot.y*3.1))*.4;
   c*=1.+near*((bark-.5)*(brown?.75:.28));
   if(brown)c=mix(c,lin(vec3(.36,.45,.22)),.45*near*smoothstep(.1,.8,w.z*-1.)*smoothstep(.45,.7,soft(vec2(u*3.,spot.y*.9))));
  }
 }else if(sort>4.5&&sort<5.5){
  bool dirt=full>.2&&most<.92;
  float broad=soft(spot.xz*.16)*.6+soft(spot.xz*.6)*.4;
  float fine=soft(spot.xz*7.);
  if(dirt){
   c*=(.86+.26*broad)*(1.+near*((fine-.5)*.20+step(.965,dot1(spot.xz*9.))*.25));
   pool=smoothstep(.655,.70,soft(spot.xz*.13+50.)*.62+soft(spot.xz*.55+9.)*.38)*(1.-smoothstep(60.,140.,away));
   c*=1.-.30*smoothstep(.58,.655,soft(spot.xz*.13+50.)*.62+soft(spot.xz*.55+9.)*.38);
   c=mix(c,lin(vec3(.27,.22,.17)),pool);
  }else{
   float crack=max(smoothstep(.022,.006,abs(soft(spot.xz*.42+soft(spot.xz*1.7)*.35)-.5)),.7*smoothstep(.02,.005,abs(soft(spot.xz*1.05+20.+soft(spot.xz*3.)*.3)-.5))*smoothstep(.45,.6,broad));
   c*=(.84+.28*broad)*(1.+near*((dot1(spot.xz*22.)-.5)*.12));
   c*=1.-near*.55*crack;
   c*=1.-.22*smoothstep(.62,.8,soft(spot.xz*.37+80.));
   pool=.75*smoothstep(.70,.75,soft(spot.xz*.11+31.)*.65+soft(spot.xz*.47+4.)*.35)*(1.-smoothstep(60.,140.,away));
   c*=1.-.5*pool;
  }
 }else if(sort>5.5&&sort<6.5){
  // Mud comes up from the wheels, dust lies on top.
  vec3 k=local;float n=soft(k.zy*3.1+k.x*2.)*.55+soft(k.xz*6.3+k.y*5.)*.45;
  float splash=mud*(1.-smoothstep(mix(-.3,.72,mud),mix(.1,1.5,mud),k.y-(n-.5)*1.5));
  float specks=step(1.-.10*mud,dot1(vec2(k.z*17.+k.x*5.,k.y*19.)))*smoothstep(1.7,.5,k.y);
  gunk=max(splash,specks*mud);
  vec3 soil=lin(soilc);
  c=mix(c,soil*(.7+.55*n),gunk*.94);
  c=mix(c,soil*1.35,mud*.26*(.4+.6*max(w.y,0.))*(.5+n));
 }else if(sort>7.5){
  float warp=soft(spot.xz*.12)*2.5+soft(spot.xz*.5)*.5;float band=soft(vec2((spot.y+warp)*1.1,3.))*.6+soft(vec2((spot.y+warp)*4.7,9.))*.4;
  c*=.72+.56*band;c*=1.-near*.35*smoothstep(.03,.0,abs(soft(vec2(u*.8,spot.y*.25))-.5));c*=.95+.1*soft(q*8.);
 }else if(sort>6.5&&!plain){
  float r1=soft(q*1.1)*.6+soft(q*4.3)*.4;float run=soft(vec2(u*5.,spot.y*.35));
  float rust=smoothstep(.52,.68,r1*.7+(up?.5:run)*.3+.03);
  gunk=rust*.9;
  c*=.88+.2*soft(q*.5);
  c=mix(c,lin(mix(vec3(.45,.24,.13),vec3(.62,.36,.19),soft(q*9.))),rust*.75);
 }
 }
"""
func coat(sort):
 if coats.has(sort): return coats[sort]
 var m=ShaderMaterial.new()
 m.shader=Shader.new()
 var code=SHADER%""
 code=code.replace("varying vec3 spot;","varying vec3 spot;varying vec3 wall;varying vec3 local;uniform float sort=0.;"+("instance uniform float mud=0.;instance uniform vec3 seat=vec3(0.);instance uniform vec3 soilc=vec3(.42,.32,.21);" if sort==6 else "const float mud=0.;const vec3 seat=vec3(0.);const vec3 soilc=vec3(0.);")+"""
float dot1(vec2 p){ivec2 i=ivec2(floor(p));uvec2 u=uvec2(i+ivec2(65536));uint b=u.x*374761393u+u.y*668265263u;b=(b^(b>>13u))*1274126177u;return float((b^(b>>16u))&1023u)/1023.;}
float soft(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(dot1(i),dot1(i+vec2(1.,0.)),f.x),mix(dot1(i+vec2(0.,1.)),dot1(i+vec2(1.,1.)),f.x),f.y);}""")
 code=code.replace("void vertex(){","void vertex(){local=VERTEX+seat;wall=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);")
 code=code.replace("vec3 c=lin(COLOR.rgb);","vec3 c=lin(COLOR.rgb);"+PAINTED)
 code=code.replace(" RIM=edge;"," METALLIC*=1.-gunk;ROUGHNESS=mix(mix(ROUGHNESS,.95,gunk),.07,pool);SPECULAR=mix(SPECULAR,.75,pool);\n RIM=edge;")
 m.shader.code=code
 m.set_shader_parameter("sort",float(sort))
 coats[sort]=m
 return m

const GROWN=["pine","snowpine","palm","mega","cactus","birch","dead","apple","bush","oak","giant","cypress","burnt","juniper","rock","redrock","mossrock","crag","spire","fern","thicket","hedge","drywall","stump","fallen"]
const WOODEN=["lodge","garage","cabin","barn","farmhouse","bench","fence","wfence","workbench","wardrobe","bookcase","maptable","logs","logpile","sawbuck","dock","sign","table","shack","stand","lookout","gunwall","trophy","plinth","stall","trough","stilt"]
const RUSTY=["silo","tractor","genset","machine","windmill","barrel","hopper"]
func coat_for(id):
 if id=="barrier": return skin
 if id.begins_with("redrock"): return coat(8)
 if GROWN.any(func(k): return id.begins_with(k)): return coat(4)
 if id=="crate" or WOODEN.any(func(k): return id.begins_with(k)): return coat(3)
 if RUSTY.any(func(k): return id.begins_with(k)): return coat(7)
 return skin
func painted(m): return m==skin or (m!=null and m in coats.values())

func read():
 if not lib.is_empty(): return
 skin=paint()
 near_skin=paint(",shadows_disabled")
 # Bodies get a thin bright edge so they stand off the scenery.
 living=paint()
 living.set_shader_parameter("edge",.35)
 read_file(FileAccess.open(FILE,FileAccess.READ))
 read_wild()
 drop_mesh=gore_lump()
 stain_mesh=[]
 for i in 4: stain_mesh.append(splat(i))

# The big world's models come packed and ready made. Parts called trim and leaf are
# only for looks. A "new" part takes over from a plain model of the same name, which
# stays around as the far off version.
func read_wild():
 var f=FileAccess.open("res://models/wild.bin",FileAccess.READ)
 var size=f.get_32()
 var d=f.get_buffer(f.get_length()-4).decompress(size,FileAccess.COMPRESSION_DEFLATE)
 var at=4
 for k in d.decode_u32(0):
  var id=d.slice(at,at+16).get_string_from_ascii()
  var part=d.slice(at+16,at+32).get_string_from_ascii()
  var n=d.decode_u32(at+32)*3
  at+=36
  var points=d.slice(at,at+n*12).to_vector3_array()
  at+=n*12
  var normals=d.slice(at,at+n*12).to_vector3_array()
  at+=n*12
  var colors=d.slice(at,at+n*16).to_color_array()
  at+=n*16
  var mesh=build(points,normals,colors)
  if part=="new":
   lib[id+"_far"]=lib[id]
   lib[id]=[]
   part="body"
  if not lib.has(id): lib[id]=[]
  lib[id].append({"name":part,"parent":"","pivot":Vector3.ZERO,"mesh":mesh,"tris":points,"box":mesh.get_aabb()})

func read_file(f):
 for k in f.get_32():
  var id=f.get_buffer(16).get_string_from_ascii()
  var part=f.get_buffer(16).get_string_from_ascii()
  var parent=f.get_buffer(16).get_string_from_ascii()
  var pivot=Vector3(f.get_float(),f.get_float(),f.get_float())
  var count=f.get_32()
  var at=f.get_buffer(count*36).to_float32_array()
  var hue=f.get_buffer(count*16).to_float32_array()
  var points=PackedVector3Array()
  var normals=PackedVector3Array()
  var colors=PackedColorArray()
  for i in count:
   var a=Vector3(at[i*9],at[i*9+1],at[i*9+2])
   var b=Vector3(at[i*9+3],at[i*9+4],at[i*9+5])
   var c=Vector3(at[i*9+6],at[i*9+7],at[i*9+8])
   var n=(b-a).cross(c-a).normalized()
   points.append_array([a,b,c])
   normals.append_array([n,n,n])
   var tint=Color(hue[i*4],hue[i*4+1],hue[i*4+2],hue[i*4+3])
   colors.append_array([tint,tint,tint])
  var mesh=build(points,normals,colors)
  if not lib.has(id): lib[id]=[]
  lib[id].append({"name":part,"parent":parent,"pivot":pivot,"mesh":mesh,"tris":points,"box":mesh.get_aabb()})

func build(points,normals,colors):
 var arrays=[]
 arrays.resize(Mesh.ARRAY_MAX)
 arrays[Mesh.ARRAY_VERTEX]=points
 arrays[Mesh.ARRAY_NORMAL]=normals
 arrays[Mesh.ARRAY_COLOR]=colors
 var mesh=ArrayMesh.new()
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
 return mesh

func faces(list):
 var points=PackedVector3Array()
 var normals=PackedVector3Array()
 var colors=PackedColorArray()
 for t in list:
  var n=(t[1]-t[0]).cross(t[2]-t[0]).normalized()
  points.append_array([t[0],t[1],t[2]])
  normals.append_array([n,n,n])
  colors.append_array([t[3],t[3],t[3]])
 return build(points,normals,colors)

func gore_lump():
 var t=[Vector3(0,.6,0),Vector3(.5,-.3,.3),Vector3(-.5,-.3,.35),Vector3(0,-.3,-.55)]
 var red=Color("9d1414",.55)
 return faces([[t[0],t[1],t[2],red],[t[0],t[2],t[3],red.darkened(.2)],[t[0],t[3],t[1],red.darkened(.1)],[t[1],t[3],t[2],red.darkened(.35)]])

# Flat blood patch in the plane facing +y, one unit across.
func splat(seed_id):
 var r=RandomNumberGenerator.new()
 r.seed=seed_id+31
 var list=[]
 var ring=[]
 for i in 9: ring.append(Vector3(sin(i*TAU/9.),0,cos(i*TAU/9.))*r.randf_range(.3,.55))
 for i in 9: list.append([Vector3.ZERO,ring[i],ring[(i+1)%9],Color("7d1010",.55).lightened(r.randf()*.04)])
 for i in 4:
  var c=Vector3.FORWARD.rotated(Vector3.UP,r.randf()*TAU)*r.randf_range(.6,.85)
  var s=r.randf_range(.04,.1)
  list.append([c+Vector3(-s,0,-s),c+Vector3(s,0,-s*.5),c+Vector3(0,0,s),Color("7d1010",.55)])
 return faces(list)

# Severed end: a flesh collar, a dark ring and a splintered bone pointing along +y.
func stump(radius,bone):
 var list=[]
 var rows=[[1.02,-.12,Color("6e0f10",.55)],[.98,.1,Color("a51c1a",.55)],[.62,.2,Color("c4352c",.55)],[.3,.12,Color("8c1614",.55)]]
 var n=8
 for k in 3:
  for i in n:
   var p=[]
   for q in [[k,i],[k,i+1],[k+1,i+1],[k+1,i]]:
    var a=TAU*q[1]/n
    var row=rows[q[0]]
    p.append(Vector3(sin(a)*row[0],row[1]+.07*sin(i*2.4)*float(q[0]==1),cos(a)*row[0])*radius)
   list.append([p[0],p[1],p[2],rows[k+1][2]])
   list.append([p[0],p[2],p[3],rows[k+1][2]])
 var tip=.75 if bone else .3
 for i in 6:
  var a=TAU*i/6.
  var b=TAU*(i+1)/6.
  var lo=[Vector3(sin(a),0,cos(a))*radius*.27,Vector3(sin(b),0,cos(b))*radius*.27]
  var hi=[lo[0]*.95+Vector3.UP*radius*(tip+.2*sin(i*2.1)),lo[1]*.95+Vector3.UP*radius*(tip+.2*sin(fposmod(i+1,6)*2.1))]
  list.append([lo[0],lo[1],hi[1],Color("efe3c8")])
  list.append([lo[0],hi[1],hi[0],Color("e2d3b2")])
  list.append([hi[0],hi[1],Vector3.UP*radius*tip*.8,Color("a8433a")])
 return faces(list)

func piece(id,parent,mat=null):
 var n=MeshInstance3D.new()
 n.mesh=lib[id][0].mesh
 n.material_override=mat if mat else coat_for(id)
 n.set_meta("id",id)
 parent.add_child(n)
 return n

# Builds a jointed copy. Every part is a node at its joint with the mesh inside.
func assemble(id,parent,mat=null):
 var e={"kind":id,"root":ctx.group(parent),"parts":{}}
 for row in lib[id]:
  var holder=e.root if row.parent=="" else e.parts[row.parent].node
  var base=Vector3.ZERO if row.parent=="" else e.parts[row.parent].pivot
  var node=ctx.group(holder,row.pivot-base)
  var mesh=MeshInstance3D.new()
  mesh.mesh=row.mesh
  mesh.material_override=mat if mat else (living if id in KIND or id=="you" else skin)
  node.add_child(mesh)
  e.parts[row.name]={"node":node,"mesh":mesh,"rest":node.position,"pivot":row.pivot,"parent":row.parent,"tris":row.tris,"box":row.box,"lost":false,"hp":1.}
 return e

# ---------------------------------------------------------------- world

func height(p):
 return map.height(p)

func trail(p):
 return map.trail(p)

func hosts(level):
 return MAPS.has(level)

func slope(p):
 var d=map.smooth
 return Vector3(height(p-Vector3(d,0,0))-height(p+Vector3(d,0,0)),2.*d,height(p-Vector3(0,0,d))-height(p+Vector3(0,0,d))).normalized()

func build_world(place=""):
 rng.seed=77
 map=load("res://maps/%s.gd"%(place if place!="" else MAPS[ctx.level_id])).new(ctx)
 map.level(ctx.level_id)
 for list in [actors,gibs,drops,stains,pads,shots,timers]: list.clear()
 read()
 lights.start()
 if not map.moving and not map.own_ground: land()
 if map.board: board.build()
 map.build()
 if not map.hub: solidify()
 index_pads()
 player()
 trucks.start()
 step.ctx=ctx
 step.build()
 lights.sky_life()
 lights.choose(lights.choice())
 lights.paint()
 if wire().boss() or map.hub:
  for row in map.herd: add(row)
 map.begin()

func leave():
 face_front()
 gaze=Vector2.ZERO
 prone=false
 pinned=null
 if lights.saved.is_empty(): return
 lights.finish()
 ctx.sound.hush_all()
 if map: map.stop()
 for list in [actors,gibs,drops,stains,pads,shots,timers]: list.clear()
 puppet=null
 ctx.limbs.clear()
 arms.stop()
 haul.stop()
 kit.stop()
 looks.stop()
 trucks.stop()
 shade=null
 map=null
 flame=null
 fire_light=null
 cells={}
 carried=null
 ctx.hurt=0.

func land():
 var points=PackedVector3Array()
 var normals=PackedVector3Array()
 var colors=PackedColorArray()
 var solid=PackedVector3Array()
 var grass=map.grass
 var r=RandomNumberGenerator.new()
 r.seed=5
 var span=int(ceilf((map.edge+62.)*.5))
 var wide=span*2+1
 # Height and slope of every corner, worked out once and shared by its facets.
 var tall=PackedFloat32Array()
 var lean=PackedVector3Array()
 tall.resize(wide*wide)
 lean.resize(wide*wide)
 for iz in wide:
  for ix in wide:
   var p=Vector3((ix-span)*2.,0,(iz-span)*2.)
   var i=iz*wide+ix
   tall[i]=map.bed(p)
   if Vector2(p.x,p.z).length()<map.edge+5.: lean[i]=slope(p)
 for ix in range(-span,span):
  for iz in range(-span,span):
   var c=[]
   var e=[]
   for q in [[0,0],[1,0],[1,1],[0,1]]:
    var i=(iz+q[1]+span)*wide+ix+q[0]+span
    c.append(Vector3((ix+q[0])*2.,tall[i],(iz+q[1])*2.))
    e.append(lean[i])
   var flip=(ix+iz)%2==0
   for t in ([[0,1,2],[0,2,3]] if flip else [[0,1,3],[1,2,3]]):
    var m=(c[t[0]]+c[t[1]]+c[t[2]])/3.
    var far=Vector2(m.x,m.z).length()
    # Colour patches come in broad soft areas, never single dark tiles.
    var patch=.5+.5*sin(m.x*.11+2.*sin(m.z*.07))*cos(m.z*.09)
    var tint=grass[1].lerp(grass[2],patch)
    var width=map.track_width()
    var off_track=trail(m)
    if off_track<width and far<map.edge+6.: tint=map.dirt
    elif off_track<width+1. and far<map.edge+6.: tint=tint.lerp(map.dirt,.4)
    if m.distance_to(map.camp)<map.camp_size: tint=Color("bd9862")
    tint=map.tint(m,tint)
    tint=tint.lerp(Color("7f9d5c"),smoothstep(map.edge-2.,map.edge+26.,far))
    tint=tint.lightened(r.randf()*.035)
    tint.a=1.
    for j in t:
     points.append(c[j])
     normals.append(e[j] if far<map.edge+2. else -(c[t[1]]-c[t[0]]).cross(c[t[2]]-c[t[0]]).normalized())
     colors.append(tint)
     if far<map.edge+12.: solid.append(c[j])
 var node=MeshInstance3D.new()
 node.mesh=build(points,normals,colors)
 node.material_override=skin
 ctx.world.add_child(off(node))
 lights.fixed_part(node)
 var body=StaticBody3D.new()
 var col=CollisionShape3D.new()
 col.shape=ConcavePolygonShape3D.new()
 col.shape.backface_collision=true
 col.shape.set_faces(solid)
 body.add_child(col)
 body.collision_layer=1|SHOT
 ctx.world.add_child(body)
 # Two rings of distant mountains.
 var peaks=[]
 for ring in [[map.edge+96.,17.+(map.edge-54.)*.12,Color("6f8f86"),36],[map.edge+161.,38.+(map.edge-54.)*.12,Color("8aa3ad"),30]]:
  var n=ring[3]
  var crest=[]
  for i in n: crest.append(ring[1]*r.randf_range(.45,1.)*(1. if i%2 else .62))
  for i in n:
   var a=[]
   for q in [i,i+1]:
    var turn=TAU*q/n
    var out=Vector3(sin(turn),0,cos(turn))
    a.append([out*(ring[0]-34.)-Vector3.UP*4.,out*ring[0]+Vector3.UP*crest[q%n]])
   var hue=ring[2]
   peaks.append([a[0][0],a[1][0],a[1][1],hue])
   peaks.append([a[0][0],a[1][1],a[0][1],hue.darkened(.07)])
 node=MeshInstance3D.new()
 node.mesh=faces(peaks)
 node.material_override=skin
 node.set_meta("id","skyline")
 ctx.world.add_child(off(node))
 lights.fixed_part(node)

func block(at,size,yaw=0.,layer=1):
 var body=StaticBody3D.new()
 var col=CollisionShape3D.new()
 col.shape=BoxShape3D.new()
 col.shape.size=size
 body.add_child(col)
 body.collision_layer=layer
 ctx.world.add_child(body)
 body.position=at
 body.rotation.y=yaw

func place(id,p,yaw,scale,radius=0.,tall=1.):
 var n=lights.fixed_part(piece(id,ctx.world))
 n.position=Vector3(p.x,height(p)-.03,p.z)
 n.rotation.y=yaw
 n.scale=Vector3.ONE*scale
 if radius>0.:
  pads.append([Vector2(p.x,p.z),radius])
  block(n.position+Vector3.UP*tall*.5,Vector3(radius*1.6,tall,radius*1.6),yaw,1|SHOT if leafy(id) and id!="bush" else 1)
 return n

func leafy(id): return LEAFY.any(func(k): return id.begins_with(k))

# Gives everything the map has put up a skin exactly as big as it looks. Leaves
# let bullets through, their trunks have a block of their own.
func solidify():
 var made={}
 for m in ctx.world.find_children("*","MeshInstance3D",true,false):
  if m.mesh==null or not painted(m.material_override) or not m.is_visible_in_tree() or leafy(m.get_meta("id","")): continue
  if m.get_meta("id","")=="target" or m.get_meta("id","")=="bull": continue
  var size=m.global_basis.get_scale()
  var key=[m.mesh,size.snapped(Vector3.ONE*.001)]
  if not made.has(key):
   var tris=m.mesh.get_faces()
   if tris.is_empty(): continue
   var grow=Basis.from_scale(size)
   for i in tris.size(): tris[i]=grow*tris[i]
   var shape=ConcavePolygonShape3D.new()
   shape.backface_collision=true
   shape.set_faces(tris)
   made[key]=shape
  var body=StaticBody3D.new()
  body.collision_layer=SHOT
  body.set_meta("stuff",ctx.sound.stuff(m.get_meta("id","")))
  body.collision_mask=0
  var col=CollisionShape3D.new()
  col.shape=made[key]
  body.add_child(col)
  m.add_child(body)
  body.global_transform=m.global_transform.orthonormalized()

func clear_spot(p,gap):
 if p.distance_to(map.camp)<map.camp_size+6.8 or p.distance_to(map.start)<6. or trail(p)<map.track_width()+1.3 or not map.open_ground(p,gap): return false
 for row in map.herd:
  if Vector2(p.x-row[1],p.z-row[2]).length()<2.6: return false
 for q in pads:
  if q[0].distance_to(Vector2(p.x,p.z))<q[1]+gap: return false
 return true

func scatter(id,count,mesh_list,shadow):
 for mesh_id in mesh_list:
  var many=MultiMesh.new()
  many.transform_format=MultiMesh.TRANSFORM_3D
  many.mesh=lib[mesh_id][0].mesh
  var spots=[]
  for i in count:
   var p=Vector3.FORWARD.rotated(Vector3.UP,rng.randf()*TAU)*sqrt(rng.randf())*map.edge
   if trail(p)<map.track_width()+.2 or p.distance_to(map.camp)<map.camp_size+.4 or not map.open_ground(p,-1.): continue
   p.y=height(p)-.02
   spots.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.8,1.5)),p))
  many.instance_count=spots.size()
  for i in spots.size(): many.set_instance_transform(i,spots[i])
  var n=MultiMeshInstance3D.new()
  n.multimesh=many
  n.material_override=skin
  if not shadow: off(n)
  ctx.world.add_child(n)

# Turned rectangle that people and hogs walk around.
func wall(n,center,half):
 pads.append([Vector2(n.position.x,n.position.z),half.length()*n.scale.x,n.global_transform.affine_inverse(),n.global_transform,center,half])

# Sort everything that never moves into 8 m cells, so a big map costs no more to
# walk around in than a small one. Trucks come later and are always checked.
func index_pads():
 cells={}
 loose_from=pads.size()
 for q in pads:
  var far=q[1]+1.6
  for x in range(floori((q[0].x-far)/8.),floori((q[0].x+far)/8.)+1):
   for z in range(floori((q[0].y-far)/8.),floori((q[0].y+far)/8.)+1):
    var key=Vector2i(x,z)
    if not cells.has(key): cells[key]=[]
    cells[key].append(q)

func pads_near(p):
 var list=cells.get(Vector2i(floori(p.x/8.),floori(p.z/8.)),[])
 if map.own_ground: list=list+map.pads_at(p)
 return list+pads.slice(loose_from) if pads.size()>loose_from else list

func standing(): return step.stand if step.ready() else ctx.origin.y<=maxf(height(ctx.origin),map.deck(ctx.origin))+.02

func slide(p,r):
 for q in pads_near(p):
  var flat=Vector2(p.x,p.z)
  if q.size()==8:
   if p.y+.35>q[7] or p.y+1.6<q[6]: continue
  elif q.size()==3 or q.size()==7:
   if p.y<q[-1]-1.3 or p.y>q[-1]+4.: continue
  if q.size()<4:
   var gap=flat-q[0]
   var need=q[1]+r
   if gap.length_squared()<need*need and gap.length_squared()>.00001:
    flat=q[0]+gap.normalized()*need
    p.x=flat.x
    p.z=flat.y
   continue
  if flat.distance_to(q[0])>q[1]+r: continue
  var l=q[2]*Vector3(p.x,q[3].origin.y,p.z)
  var pad=r/q[3].basis.x.length()
  var d=Vector2(l.x,l.z)-q[4]
  var near=d.clamp(-q[5],q[5])
  var out=d-near
  if out.length_squared()>.000001:
   if out.length()>=pad: continue
   d=near+out.normalized()*pad
  else:
   var depth=q[5]-d.abs()
   if depth.x<depth.y: d.x=(q[5].x+pad)*(1. if d.x>=0. else -1.)
   else: d.y=(q[5].y+pad)*(1. if d.y>=0. else -1.)
  d+=q[4]
  var w=q[3]*Vector3(d.x,0,d.y)
  p.x=w.x
  p.z=w.z
 var reach=map.rim(p,r)
 return reach[0] if reach else p

# ---------------------------------------------------------------- characters

func add(row):
 var e=assemble(row[0],ctx.world)
 var k=KIND[row[0]]
 var p=Vector3(row[1],0,row[2])
 p=slide(p,k[5])
 p.y=map.hog_floor(p)
 e.merge({"home":row,"person":k[6]==.86,"hp":k[0],"max":k[0],"p":p,"yaw":rng.randf()*TAU,"v":0.,"beat":rng.randf()*TAU,"dead":false,"age":0.,"bleed":0.,"mode":"idle","left":rng.randf_range(.5,4.),"goal":p,"fear":0.,"alert":0.,"bite":0.,"jolt":0.,"push":Vector3.ZERO,"sink":0.,"tilt":Vector2.ZERO,"marks":0,"side":1. if rng.randf()<.5 else -1.,"wave":0.,"lunge":0.,"drip":0.,"tick":0.,"puff":0.,"dir":0.,"run":.6,"range":rng.randf_range(8.,12.)})
 for name in e.parts:
  var part=e.parts[name]
  part.hp=k[1] if name=="head" else (1. if name in SMALL else (INF if name=="body" else k[2]))
 e.root.position=p
 e.root.rotation.y=e.yaw
 actors.append(e)
 if not wire().applying and not map.hub: wire().born(e,row)
 return e

func missing(e,names):
 var n=0
 for name in names: n+=int(e.parts[name].lost)
 return n

func legs_lost(e):
 return missing(e,["leg_l","leg_r"] if e.person else LEGS)+.5*short_shins(e)

func short_shins(e):
 var n=0
 for name in e.parts:
  if name.begins_with("shin_") and e.parts[name].lost and not e.parts["leg_"+name.substr(5)].lost: n+=1
 return n

func steer(e,goal,pace,dt,turn=4.):
 var to=goal-e.p
 to.y=0.
 if to.length()<.05:
  e.v=move_toward(e.v,0.,dt*12.)
  return
 e.yaw=rotate_toward(e.yaw,atan2(-to.x,-to.z),turn*dt)
 var ahead=Vector3(-sin(e.yaw),0,-cos(e.yaw))
 e.v=move_toward(e.v,pace*maxf(.15,ahead.dot(to.normalized())),dt*(14. if pace>3. else 5.))

func think(e,dt):
 if not wire().boss():
  wire().follow(e,dt)
  return
 if map.mind(e,dt): return
 var q=wire().prey(e)
 var k=KIND[e.kind]
 var to=q.p-e.p
 to.y=0.
 var gap=to.length()
 var stumps=legs_lost(e)
 var limp=1.
 var fast=e.get("fast",1.)*map.haste()
 if e.person: limp=1. if stumps==0. else (.42 if stumps<=1. else .16)
 else: limp=[1.,.62,.13,.1,.06][mini(4,ceili(stumps))]
 e.left-=dt
 e.fear=maxf(0.,e.fear-dt)
 e.bite=maxf(0.,e.bite-dt)
 e.lunge=maxf(0.,e.lunge-dt)
 if e.person:
  if e.fear>0.:
   if e.left<=0. or e.p.distance_to(e.goal)<1.:
    e.left=rng.randf_range(1.,2.2)
    e.goal=slide(e.p-to.normalized().rotated(Vector3.UP,rng.randf_range(-.9,.9))*10.,.5)
   steer(e,e.goal,k[4]*limp,dt,7.)
  elif e.mode=="walk":
   steer(e,e.goal,k[3]*limp,dt)
   if Vector2(e.goal.x-e.p.x,e.goal.z-e.p.z).length()<.6 or e.left<=0.:
    e.mode="idle"
    e.left=rng.randf_range(3.,8.)
  else:
   e.v=move_toward(e.v,0.,dt*6.)
   if gap<8. and not q.down:
    e.yaw=rotate_toward(e.yaw,atan2(-to.x,-to.z),2.6*dt)
    if e.wave<=-6.: e.wave=2.2
   if e.left<=0.:
    e.mode="walk"
    e.left=14.
    e.goal=map.stroll[rng.randi()%map.stroll.size()]
  e.wave-=dt
 elif e.kind=="forager":
  if e.fear>0.:
   if e.left<=0. or e.p.distance_to(e.goal)<1.5:
    e.left=rng.randf_range(.7,1.6)
    e.goal=slide(e.p-to.normalized().rotated(Vector3.UP,rng.randf_range(-1.,1.))*13.,.6)
   steer(e,e.goal,k[4]*limp,dt,6.)
  elif e.mode=="walk":
   steer(e,e.goal,k[3]*limp,dt,2.4)
   if e.left<=0. or Vector2(e.goal.x-e.p.x,e.goal.z-e.p.z).length()<.7:
    e.mode="graze" if rng.randf()<.65 else "idle"
    e.left=rng.randf_range(2.5,7.)
  else:
   e.v=move_toward(e.v,0.,dt*5.)
   # Curious: it turns to look at whoever comes close.
   if gap<6.5 and e.mode!="graze": e.yaw=rotate_toward(e.yaw,atan2(-to.x,-to.z),1.8*dt)
   if e.left<=0.:
    e.mode="walk"
    e.left=9.
    var home=Vector3(e.home[1],0,e.home[2])
    e.goal=slide(home+Vector3.FORWARD.rotated(Vector3.UP,rng.randf()*TAU)*rng.randf_range(2.,8.),.6)
    if gap<16. and rng.randf()<.4: e.goal=q.p-to.normalized()*3.
 else:
  var titan=e.kind=="titan"
  if q.down: e.alert=0.
  elif gap<(30. if titan else 21.) and e.alert<=0.: wake(e)
  if e.alert>0.:
   e.alert-=dt
   if gap<30.: e.alert=maxf(e.alert,4.)
   if titan: charge(e,to,gap,limp,dt,q)
   else: harry(e,to,gap,limp*fast,dt,q)
  else:
   if e.mode not in ["idle","walk"]: e.mode="idle"
   if e.mode=="walk":
    steer(e,e.goal,k[3]*limp,dt,2.)
    if e.left<=0. or Vector2(e.goal.x-e.p.x,e.goal.z-e.p.z).length()<1.2:
     e.mode="idle"
     e.left=rng.randf_range(2.,6.)
   else:
    e.v=move_toward(e.v,0.,dt*5.)
    if e.left<=0.:
     e.mode="walk"
     e.left=10.
     e.goal=slide(Vector3(e.home[1],0,e.home[2])+Vector3.FORWARD.rotated(Vector3.UP,rng.randf()*TAU)*rng.randf_range(3.,10.),1.)
 var ahead=Vector3(-sin(e.yaw),0,-cos(e.yaw))
 e.push=e.push.move_toward(Vector3.ZERO,dt*14.)
 var next=e.p+(ahead*e.v+e.push)*dt
 for o in actors:
  if o==e or o.dead or o.has("fly") or e.mode=="rush": continue
  var apart=Vector2(next.x-o.p.x,next.z-o.p.z)
  var need=k[5]+KIND[o.kind][5]
  if apart.length()<need and apart.length()>.01:
   var shift=apart.normalized()*minf(need-apart.length(),dt*3.)
   next+=Vector3(shift.x,0,shift.y)
 next=slide(next,k[5])
 if map.home: next=map.no_climb(e.p,next,2.6)
 e.p=next
 e.p.y=map.hog_floor(e.p)
 e.beat+=e.v*dt*(4.4 if e.person else [3.9,3.3,1.75][["forager","pack","titan"].find(e.kind)])
 if e.bleed>0.:
  e.hp-=e.bleed*dt
  e.drip-=dt
  if e.drip<=0.:
   e.drip=.35
   stain(e.p+Vector3(rng.randf_range(-.3,.3),0,rng.randf_range(-.3,.3)),rng.randf_range(.2,.45))
  if e.hp<=0.: kill(e,Vector3.ZERO)

func wake(e):
 for o in actors:
  if o.kind==e.kind and not o.dead and o.p.distance_to(e.p)<20.:
   if o.alert<=0.: o.mode="stalk"
   o.alert=12.
   o.left=rng.randf_range(.8,2.4) if o.kind=="pack" else 1.5

func harry(e,to,gap,limp,dt,q):
 # Circle, dash in for one bite, then break off.
 if e.mode=="dash":
  steer(e,q.p,KIND.pack[4]*limp,dt,5.5)
  if gap<(2.9 if q.cab else 1.75) and e.bite<=0. and absf(q.p.y-e.p.y)<1.7:
   e.bite=1.1
   e.lunge=.35
   if q.cab:
    if not map.guard(e.p): trucks.bite(q.truck,e.p)
   else: wire().hurt(q,11.*map.hide()*(1.6 if e.get("special",0)==3 else 1.),to.normalized()*(6. if e.get("special",0)==3 else 2.5))
   e.mode="break"
   e.left=1.5
   e.goal=slide(q.p+to.normalized().rotated(Vector3.UP,e.side*.6)*9.,1.)
  elif e.left<=0.:
   e.mode="stalk"
   e.left=1.
 elif e.mode=="break":
  steer(e,e.goal,KIND.pack[4]*.85*limp,dt,5.)
  if e.left<=0.:
   e.mode="stalk"
   e.left=rng.randf_range(1.2,3.)
 else:
  var ring=q.p-to.normalized().rotated(Vector3.UP,e.side*.45)*(8.5 if gap<14. else 6.)
  steer(e,slide(ring,1.),(4.4 if gap<14. else 7.2)*limp,dt,4.)
  if e.left<=0.:
   e.mode="dash"
   e.left=3.5
   e.side*=-1.

# The Titan, straight from the other maps: it closes in, snorts red smoke for a
# beat, then goes flat out in the line it picked. Whatever it meets, flies.
const WINDUP=.6
const STUN=2.3

func titan_pace(e):
 return [19.,16.5,13.,9.,9.][mini(4,ceili(legs_lost(e)))]

func charge(e,to,gap,limp_by,dt,q):
 var facing=Vector3(-sin(e.yaw),0,-cos(e.yaw))
 match e.mode:
  "stun":
   e.v=0.
   if e.left<=0.: e.mode="stalk"
  "windup":
   e.v=0.
   e.yaw=rotate_toward(e.yaw,e.dir,4.6*dt)
   e.puff-=dt
   if e.puff<=0.:
    e.puff=.105
    snort(e)
   if e.left<=0.:
    e.mode="rush"
    e.left=e.run
    flare(e,0.)
  "rush":
   e.yaw=e.dir
   var beat=sin(TAU*(e.run-e.left)/(.34 if legs_lost(e)>=2. else .255))
   e.v=titan_pace(e)*(1.+beat*(.26 if legs_lost(e)>=2. else (.12 if legs_lost(e)>=1. else 0.)))
   shake=maxf(shake,(1.-ctx.origin.distance_to(e.p)/20.)*.5)
   if smash(e,facing,dt): return
   var ahead_by=to.dot(facing)
   if ahead_by>=-.3 and ahead_by<2.9 and absf(to.dot(facing.cross(Vector3.UP)))<1.25 and absf(q.p.y-e.p.y)<1.6 and e.bite<=0. and not q.down and not q.limp and not q.cab and not q.bed:
    e.bite=1.06
    e.lunge=.45
    e.mode="recover"
    e.left=.85
    e.v=2.
    ctx.sound.hear("ram",e.p,2.)
    wire().throw(q,facing,9.5,14.,26.)
    return
   if e.left<=0.:
    e.mode="recover"
    e.left=.46
  "recover":
   e.v=move_toward(e.v,2.1*limp_by,dt*30.)
   if e.left<=0.: e.mode="stalk"
  _:
   e.mode="stalk"
   # Leads a moving target a little, like the original.
   var aim_at=to+q.v.limit_length(8.)*minf(gap/19.,.66)*.64
   if q.cab: aim_at=to
   var want=aim_at.normalized()
   steer(e,e.p+want*4.,8.*limp_by,dt,4.6)
   if gap<e.range and facing.dot(want)>.84 and e.bite<=0. and not q.down and not q.limp:
    e.mode="windup"
    e.left=WINDUP
    e.puff=.105
    e.dir=atan2(-want.x,-want.z)
    e.run=clampf((aim_at.length()+4.)/titan_pace(e),.45,.95 if legs_lost(e)<2. else 1.4)
    e.range=rng.randf_range(8.,12.)
    snort(e)

func snout(e,side):
 var h=e.parts.head
 return h.mesh.global_transform*Vector3(side*.13,-.6,h.box.position.z)

# Red smoke from both nostrils: the warning that it is about to come.
func snort(e):
 if e.parts.head.lost: return
 var facing=Vector3(-sin(e.yaw),0,-cos(e.yaw))
 var side=facing.cross(Vector3.UP)
 for d in [-1,1]:
  var at=snout(e,d)+facing*.15
  for i in 2: trucks.puff(at,facing*rng.randf_range(2.,3.4)+side*d*rng.randf_range(1.6,2.6)+Vector3.UP*rng.randf_range(1.4,3.2),Color("f02a14") if i else Color("ff5a2a"),.09,rng.randf_range(.22,.34),.62,.85,true)
 flare(e,4.+(1.-e.left/WINDUP)*6.)

func flare(e,energy):
 if not e.has("flare"):
  e.flare=OmniLight3D.new()
  e.flare.light_color=Color("ff1905")
  e.flare.omni_range=4.5
  e.parts.head.node.add_child(e.flare)
  e.flare.position=Vector3(0,-.5,e.parts.head.box.position.z-.4)
 if is_instance_valid(e.flare): e.flare.light_energy=energy

func daze(e):
 e.mode="stun"
 e.left=STUN
 e.v=0.
 flare(e,0.)
 if not e.has("stars"):
  e.stars=ctx.group(ctx.world)
  var list=[]
  for i in 10:
   var u=Vector3.UP.rotated(Vector3.BACK,i*TAU/10.)*(.13 if i%2 else .3)
   var w=Vector3.UP.rotated(Vector3.BACK,(i+1)*TAU/10.)*(.3 if i%2 else .13)
   list.append([Vector3(0,0,.05),w,u,Color("ffdf57" if i%2 else "ffad22",0.)])
   list.append([Vector3(0,0,-.05),u,w,Color("ffdf57" if i%2 else "ffad22",0.)])
  for i in 3:
   var n=MeshInstance3D.new()
   n.mesh=faces(list)
   n.material_override=skin
   e.stars.add_child(off(n))
 e.stars.show()

func star_ring(e):
 if not e.has("stars") or not is_instance_valid(e.stars): return
 var on=not e.dead and e.mode=="stun" and not e.parts.head.lost
 e.stars.visible=on
 if not on: return
 var age=STUN-e.left
 var strength=smoothstep(0.,.31,e.left)
 e.stars.global_position=e.parts.head.node.global_position+Vector3.UP*.95+Vector3(-sin(e.yaw),0,-cos(e.yaw))*.7
 for star in e.stars.get_children():
  var a=age*5.7+star.get_index()*TAU/3.
  star.position=Vector3(.95*cos(a),.14*sin(2.*a),.7*sin(a))
  star.rotation=Vector3(0,ctx.cam.global_rotation.y,age*3.+a)
  star.scale=Vector3.ONE*maxf(.001,strength*(1.+.12*sin(a*3.+age)))

# Checks what the rush runs into. True when it stops there.
func smash(e,facing,dt):
 var nose=e.p+facing*(1.9+e.v*dt)
 for t in trucks.trucks:
  if not t.air and trucks.near_box(t,nose+Vector3.UP*.9,.45):
   trucks.rammed(t,e.p,facing)
   shake=1.
   daze(e)
   return true
 for o in actors:
  if o==e or o.dead or o.has("fly"): continue
  var q=o.p-e.p
  q.y=0.
  if q.dot(facing)>0. and q.dot(facing)<2.9+KIND[o.kind][5]*.5 and absf(q.dot(facing.cross(Vector3.UP)))<1.15+KIND[o.kind][5]*.5: toss(o,facing,q.normalized())
 var probe=e.p+facing*(1.5+e.v*dt)
 var clean=slide(probe,.75)
 if Vector2(clean.x-probe.x,clean.z-probe.z).length()>.12:
  for i in 9: trucks.puff(snout(e,0.),random_unit()*2.5+Vector3.UP,Color("ac804d"),.2,.8,.7,.6)
  ctx.sound.hear("tree_ram",e.p+Vector3.UP)
  shake=maxf(shake,.7)
  knock_off(e,facing)
  daze(e)
  return true
 return false

# Sitting in a deer stand does not help when a Titan runs into its legs.
func knock_off(e,facing):
 for q in wire().hunters():
  if q.limp or q.down or q.p.y<height(q.p)+1.5 or q.p.y>height(q.p)+5.: continue
  if Vector2(q.p.x-e.p.x,q.p.z-e.p.z).length()>4.6 or map.deck(q.p)==-INF: continue
  wire().throw(q,facing,4.5,6.,12.)

func toss(e,forward,normal):
 var way=(forward+normal*.65).normalized()
 e.fly={"v":way*12.8+Vector3.UP*10.8,"at":e.p,"spin":0.,"side":1. if forward.cross(normal).y>=0. else -1.,"yaw":e.yaw}
 e.fear=8.
 ctx.sound.hear("ram",e.p+Vector3.UP*.5)
 e.hp-=18.

func tumble_pose(e):
 var f=e.fly
 var p=f.at
 var up=maxf(0.,p.y-height(p))
 var tilt=Basis(Vector3.UP,f.yaw)*Basis(Vector3.BACK,f.side*f.spin)*Basis(Vector3.RIGHT,f.spin*.51)
 if f.v.y<0.: tilt=tilt.slerp(Basis(Vector3.UP,f.yaw),1.-smoothstep(0.,1.12,up))
 var hub=Vector3.UP*KIND[e.kind][6]
 e.root.transform=Transform3D(tilt,p+hub-tilt*hub)
 for name in e.parts:
  if (name.begins_with("leg") or name.begins_with("arm")) and not e.parts[name].lost: e.parts[name].node.rotation.x=.9*sin(f.spin*1.8+name.length()*2.+e.parts[name].pivot.x*9.+e.parts[name].pivot.z*5.)
 e.p=Vector3(p.x,height(p),p.z)

func airborne(e,dt):
 if not wire().boss():
  wire().follow(e,dt)
  return
 var f=e.fly
 f.v.y-=21.*dt
 var p=f.at+f.v*dt
 var clean=slide(p,.4)
 if Vector2(clean.x-p.x,clean.z-p.z).length()>.05:
  f.v.x*=-.28
  f.v.z*=-.28
  p.x=clean.x
  p.z=clean.z
 f.at=p
 f.spin+=dt*7.4
 tumble_pose(e)
 if p.y>height(p) or f.v.y>0.: return
 e.erase("fly")
 for i in 5: trucks.puff(e.p,Vector3(rng.randf_range(-2,2),.6,rng.randf_range(-2,2)),Color("cdb486"),.15,.6,.6,.5)
 if e.hp<=0.: kill(e,Vector3.ZERO)

# ---------------------------------------------------------------- flying players

var puppet=null
var flown=0.
var settled=0.
var told_noise=0.
var trail_dir=Vector3.BACK

# The player goes limp and sails off, camera trailing behind.
func fling(away,up,out):
 trucks.drop()
 prone=false
 pinned=null
 if trucks.me: trucks.leave(true)
 arms.loading=0.
 ctx.ads=0.
 if puppet==null:
  puppet=looks.build(ctx.world)
  puppet.merge({"person":true,"dead":true,"marks":0,"kind":"mate"},true)
  puppet.root.position=ctx.origin
  puppet.root.rotation.y=ctx.yaw
  looks.hinge(puppet,float(ctx.nv_down))
  body.hand_over(puppet)
  limp(puppet,Vector3.UP*up+away*out+ctx.speed*.23,away.cross(Vector3.UP)*-5.5,"flung")
  body.weigh(puppet)
  # Feet are under the grass at take-off, so clear the ground first.
  for p in puppet.parts.values():
   if p.has("body") and is_instance_valid(p.body): p.body.gravity_scale=1.35
 else:
  for p in puppet.parts.values():
   if p.has("body") and is_instance_valid(p.body): p.body.linear_velocity=p.body.linear_velocity*.44+Vector3.UP*up+away*out
 trail_dir=-away
 flown=0.
 settled=0.
 ctx.speed=Vector3.ZERO
 ctx.vertical=0.

func sail(dt):
 flown+=dt
 var chest=puppet.parts.body.body
 var at=chest.global_position
 var ground=height(at)
 ctx.origin=Vector3(at.x,ground,at.z)
 if down>0. and limbs.head_view(dt): return
 var want=at+trail_dir*4.18+Vector3.UP*1.43
 var hit=ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.3,want,1))
 if hit: want=hit.position.lerp(at,.095)
 want.y=maxf(want.y,height(want)+.4)
 ctx.cam.position=want
 ctx.cam.fov=69.
 if want.distance_to(at)>.05: ctx.cam.look_at(at)
 shake=maxf(0.,shake-dt*1.8)
 if flown>.5 and at.y-ground<.75 and chest.linear_velocity.length()<1.6: settled+=dt
 else: settled=0.
 if down<=0. and (settled>.25 or flown>7.): stand()

func stand():
 if puppet==null: return
 var at=puppet.parts.body.body.global_position
 var spot=slide(Vector3(at.x,0,at.z),.4)
 spot.y=maxf(height(spot),map.deck(spot+Vector3.UP*.5)) if map.home else height(spot)
 clear_puppet()
 ctx.origin=spot
 ctx.height=.7
 ctx.vertical=0.
 ctx.pitch=clampf(ctx.pitch,-.5,.5)
 arms.raise=1.
 body.rise=1.

# A limb went back on a body that lies there: the same body again, one piece more.
func remake_puppet():
 if puppet==null: return
 var old=puppet
 var spots={}
 for name in old.parts:
  var p=old.parts[name]
  if not p.lost and is_instance_valid(p.node): spots[name]=p.node.global_transform
 var e=looks.build(ctx.world)
 e.merge({"person":true,"dead":true,"marks":0,"kind":"mate"},true)
 e.root.position=ctx.origin
 e.root.rotation.y=ctx.yaw
 looks.hinge(e,float(ctx.nv_down))
 for name in e.parts:
  if spots.has(name) and not rider(name): e.parts[name].node.global_transform=spots[name].orthonormalized()
 puppet=e
 for p in old.parts.values():
  if p.has("joint") and is_instance_valid(p.joint): p.joint.queue_free()
  if p.has("body") and is_instance_valid(p.body) and not p.body in limbs.loose.values():
   p.body.collision_layer=0
   p.body.collision_mask=0
   p.body.queue_free()
 if is_instance_valid(old.root): old.root.queue_free()
 limp(e,Vector3.ZERO,Vector3.ZERO,"flung")

func clear_puppet():
 limbs.gazing=false
 if puppet==null: return
 for p in puppet.parts.values():
  if p.has("joint") and is_instance_valid(p.joint): p.joint.queue_free()
  if p.has("body") and is_instance_valid(p.body): p.body.queue_free()
 if is_instance_valid(puppet.root): puppet.root.queue_free()
 puppet=null

func turn(part,to,dt,rate=14.):
 if part.lost or not is_instance_valid(part.node): return
 part.node.rotation=part.node.rotation.lerp(to,1.-exp(-dt*rate))

func animate(e,dt):
 var P=e.parts
 var t=ctx.elapsed
 var k=KIND[e.kind]
 var stride=clampf(e.v/k[4],0.,1.)
 var walk=clampf(e.v/k[3],0.,1.)
 e.jolt=maxf(0.,e.jolt-dt*3.)
 var ahead=e.root.global_basis.z*-1.
 e.root.position=e.p
 if e.person: person(e,dt,stride,walk,t)
 else: beast(e,dt,stride,walk,t)
 var up=slope(e.p)
 var pitch=asin(clampf(ahead.dot(up),-.5,.5))*-1.
 e.root.rotation=Vector3(-pitch*.0 if e.person else pitch,e.yaw,0)

func beast(e,dt,stride,walk,t):
 var P=e.parts
 var k=KIND[e.kind]
 var big=e.kind=="titan"
 var b=e.beat
 var swing=lerpf(.42,.78,stride)*walk
 # Walk uses four beats, the run gathers and stretches like a gallop.
 var phases={"leg_fl":0.,"leg_br":.6,"leg_fr":PI,"leg_bl":PI+.6}
 var gallop={"leg_fl":0.,"leg_fr":.55,"leg_bl":PI-.2,"leg_br":PI+.35}
 var run=smoothstep(.45,.75,stride)
 var tilt=Vector2.ZERO
 var gone=0.
 for name in LEGS:
  var shin="shin_"+name.substr(4)
  var ph=b+lerpf(phases[name],gallop[name],run)
  var front=name in ["leg_fl","leg_fr"]
  if P[name].lost or P[shin].lost:
   gone+=1.
   tilt+=Vector2(-1. if front else 1.,1. if name.ends_with("l") else -1.)
  var lift=maxf(0.,cos(ph))
  var a=sin(ph)*swing
  var c=-lift*lerpf(.7,1.25,stride)*walk
  if gone>=2. or legs_lost(e)>=2.:
   # Belly down, the legs that are left still scrabble.
   a=(1.15 if front else -1.15)+.35*sin(t*7.+phases[name])*walk
   c=-.9-.4*sin(t*7.+phases[name])*walk
  elif e.mode=="windup" and big and front:
   a=.5*maxf(0.,sin(t*7.+phases[name]))
   c=-1.1*maxf(0.,sin(t*7.+phases[name]))
  turn(P[name],Vector3(a,0,0),dt,20.)
  turn(P[shin],Vector3(c,0,0),dt,20.)
 var belly=legs_lost(e)>=2.
 e.sink=lerpf(e.sink,k[6]*.72 if belly else (.1*k[6] if gone else 0.),1.-exp(-dt*7.))
 e.tilt=e.tilt.lerp(tilt*(.08 if belly else .17),1.-exp(-dt*6.))
 var bob=absf(sin(b))*.035*walk*k[6]*2.+run*.07*k[6]*sin(b*2.)
 var breath=.006*sin(t*2.1+e.home[1])*k[6]*2.
 var body=P.body.node
 body.position=P.body.rest+Vector3(0,bob+breath-e.sink,-.25*sin(PI*clampf(e.lunge/.35,0.,1.)))
 body.rotation=Vector3(e.tilt.x+run*.09*sin(b+.7)+.12*e.jolt,0,e.tilt.y+.035*sin(b)*walk+.1*e.jolt*sin(t*31.))
 var look=Vector3(.05*sin(b*2.)*walk+.03*sin(t*1.3),.06*sin(t*.7+e.home[2]),0)
 var jaw=0.
 if e.mode=="graze": look=Vector3(-.62+.05*sin(t*8.),.15*sin(t*1.1),0)
 elif e.kind=="forager" and e.fear<=0. and ctx.origin.distance_to(e.p)<6.5: look=Vector3(.16,0,.2*sin(t*.9))
 if e.alert>0.:
  look=Vector3(-.14,.0,.04*sin(t*3.))
  jaw=.12
  if e.mode=="windup":
   look=Vector3(-.42+.1*sin(t*22.),.08*sin(t*15.),0)
   jaw=.2
   e.sink=lerpf(e.sink,.13*k[6],1.-exp(-dt*12.))
  elif e.mode=="stun":
   look=Vector3(-.2+.2*sin(t*7.6),.45*sin(t*5.1),.3*sin(t*7.6+1.))
   body.rotation.z+=.13*sin(t*7.6)
   jaw=.4
  elif e.mode in ["rush","dash"]: look.x=-.34
 if e.lunge>0.:
  look.x=.55*sin(PI*e.lunge/.4)
  jaw=.6
 turn(P.head,look,dt,9.)
 if P.has("jaw"): turn(P.jaw,Vector3(-jaw,0,0),dt,16.)
 for d in ["ear_l","ear_r"]:
  var s=1. if d=="ear_l" else -1.
  var flick=.5*maxf(0.,sin(t*1.7+s*2.+e.home[1])-.93)/.07
  turn(P[d],Vector3(.18*sin(b*2.)*walk+flick*.5,0,s*(.1+.12*run+flick)),dt,18.)
 turn(P.tail,Vector3(-.5*run,.45*sin(t*(9. if e.kind=="forager" else 4.)),0),dt,14.)

func person(e,dt,stride,walk,t):
 var P=e.parts
 var b=e.beat
 var l=P.leg_l.lost or P.shin_l.lost
 var r=P.leg_r.lost or P.shin_r.lost
 var crawl=l and r
 var hop=(l or r) and not crawl
 e.sink=lerpf(e.sink,.7 if crawl else 0.,1.-exp(-dt*7.))
 var body=P.body.node
 var bob=absf(sin(b))*.05*walk
 if hop: bob=absf(sin(b*1.4))*.17*walk
 var lean=-1.35 if crawl else lerpf(-.03,-.2,stride)*walk-.04
 body.position=P.body.rest+Vector3(0,bob-e.sink+.006*sin(t*1.9),0)
 body.rotation=body.rotation.lerp(Vector3(lean+.2*e.jolt,.09*sin(b)*walk,(.13 if l else -.13) if hop else .035*sin(b)*walk),1.-exp(-dt*12.))
 for s in ["l","r"]:
  var ph=b+(0. if s=="l" else PI)
  var a=sin(ph)*lerpf(.42,.85,stride)*walk
  var c=-(.1+maxf(0.,cos(ph))*lerpf(.75,1.5,stride))*walk
  if hop:
   a=.35*sin(b*1.4)*walk
   c=-.5*absf(cos(b*1.4))*walk
  if crawl:
   a=0.
   c=0.
  turn(P["leg_"+s],Vector3(a,0,0),dt,20.)
  turn(P["shin_"+s],Vector3(c,0,0),dt,20.)
  var out=1. if s=="l" else -1.
  var arm=Vector3(-sin(ph)*lerpf(.4,.95,stride)*walk+.04*sin(t*1.4+out),0,out*.07)
  var fore=Vector3(lerpf(.14,1.45,stride*float(e.fear>0.)),0,0)
  if crawl:
   arm=Vector3(2.5+.55*sin(t*4.+out),0,0)
   fore=Vector3(.6-.5*sin(t*4.+out),0,0)
  elif hop:
   arm.z=out*.65
   fore.x=.5
  elif s=="r" and e.wave>0. and walk<.2:
   arm=Vector3(.35,0,-2.55)
   fore=Vector3(.2,0,.35*sin(t*10.))
  turn(P["arm_"+s],arm,dt,12.)
  turn(P["fore_"+s],fore,dt,12.)
 var look=Vector3(.02*sin(t*.8),.25*sin(t*.45+e.home[1]),0)
 if crawl: look=Vector3(.9,0,0)
 elif e.wave>0.: look=Vector3(.05,0,.08)
 turn(P.head,look,dt,6.)

# ---------------------------------------------------------------- damage

func trace_part(part,a,b):
 if not is_instance_valid(part.mesh) or not part.mesh.is_inside_tree(): return {}
 var inv=part.mesh.global_transform.affine_inverse()
 var u=inv*a
 var v=inv*b
 if part.box.grow(.01).intersects_segment(u,v)==null: return {}
 var best={}
 var tris=part.tris
 for i in range(0,tris.size(),3):
  var p=Geometry3D.segment_intersects_triangle(u,v,tris[i],tris[i+1],tris[i+2])
  if p==null: continue
  var d=u.distance_squared_to(p)
  if best.is_empty() or d<best.d:
   best={"d":d,"local":p,"n":(tris[i+1]-tris[i]).cross(tris[i+2]-tris[i]).normalized()}
 if best.is_empty(): return best
 best.d=sqrt(best.d)
 best.at=part.mesh.global_transform*best.local
 best.n=part.mesh.global_basis*best.n
 if best.n.dot(b-a)>0.: best.n=-best.n
 return best

func trace_actor(e,a,b):
 var best={}
 var reach=9. if e.kind=="titan" else 3.5
 for name in e.parts:
  var part=e.parts[name]
  # Haircuts and beards that are not worn stop nothing.
  if not is_instance_valid(part.mesh) or not is_instance_valid(part.node) or not part.node.visible: continue
  var c=part.mesh.global_position
  if c.distance_squared_to(Geometry3D.get_closest_point_to_segment(c,a,b))>reach: continue
  var h=trace_part(part,a,b)
  if h.is_empty() or (not best.is_empty() and h.d>=best.d): continue
  h.name=name
  h.e=e
  best=h
 # A hat, hair, a beard or goggles: that was a headshot.
 if best and worn(best.name) and is_instance_valid(e.parts.head.mesh):
  best.name="head"
  best.local=e.parts.head.mesh.global_transform.affine_inverse()*best.at
 return best

# Other hunters your rounds and blade can reach, the ones lying down included.
func rivals():
 var out=[]
 if map==null or not map.pvp: return out
 for m in wire().mates.values():
  if m.has("view") and m.figure and is_instance_valid(m.figure.root) and m.figure.root.visible: out.append(m.figure)
 return out

# Things on a head that never come off by themselves.
func worn(name): return rider(name) and not name in SMALL

func fly(dt):
 for s in shots.duplicate():
  # Fired from something on the move: the round takes that motion along.
  if s.age==0. and map.moving:
   var from=s.get("skip")
   if from:
    var way=trucks.ahead(from.heading)*from.speed+Vector3(-cos(from.heading),0,sin(from.heading))*from.slip
    s.p+=way*dt
    s.v+=way
  var a=s.p
  var b=a+s.v*dt
  s.v.y-=9.81*dt
  s.age+=dt
  var stop=ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,SHOT))
  var limit=a.distance_to(stop.position) if stop else INF
  var steel={}
  for t in trucks.trucks:
   # They do not shoot each other up.
   if s.get("skip")==t or (t.foe and s.has("foe")): continue
   var h=trucks.trace(t,a,b)
   # Glass breaks and lets the round through.
   while h and h.name in trucks.PANES and h.d<limit and not s.has("ghost"):
    if s.has("foe") and not wire().boss(): h=trucks.trace(t,a,b,true)
    else:
     trucks.shot(h,s,(b-a).normalized())
     h=trucks.trace(t,a,b)
   if h and h.d<limit:
    limit=h.d
    steel=h
  var list=[]
  for e in actors:
   if e in s.through: continue
   var h=trace_actor(e,a,b)
   if h and h.d<limit: list.append(h)
  if s.has("foe"):
   # Their rounds go for you and leave each other alone.
   list=list.filter(func(h): return h.e.kind!="gunman")
   if down<=0. and puppet==null and not map.riding and (shade.root.visible or trucks.in_cab()):
    var h=trace_actor(shade,a,b) if shade.root.visible else trucks.cab_hit(a,b)
    if h and h.d<limit:
     foes.hit_player(h,s,(b-a).normalized())
     limit=-1.
     list=[]
  else:
   for f in rivals():
    if f in s.through: continue
    var h=trace_actor(f,a,b)
    if h and h.d<limit: list.append(h)
  list.sort_custom(func(x,y): return x.d<y.d)
  if s.has("ghost"):
   # Somebody else's round: it is only here to be seen.
   if list or steel: limit=-1.
   list=[]
   steel={}
  var done=limit<0.
  for h in list:
   s.through.append(h.e)
   strike(h,s,(b-a).normalized())
   # Same rules as the other maps: calibre, body size and limb decide what is left.
   s.passed+=1
   s.power*=pow(s.row[0],{"forager":1.15,"pack":1.3,"titan":2.4}.get(h.e.kind,1.)*(1. if h.name in ["body","head"] else .5))
   if s.passed>s.row[1] or s.power<4.:
    done=true
    break
  if done: pass
  elif steel and s.has("foe") and not wire().boss(): done=true
  elif steel:
   trucks.shot(steel,s,(b-a).normalized())
   done=true
  elif not done and stop and map.ping(stop.collider,stop.position,s): done=true
  elif not done and stop:
   ctx.sound.struck(stop.position,stop.collider,s.power)
   for i in 5: chip(stop.position,(stop.normal+random_unit()*.8).normalized()*rng.randf_range(1.,3.5),Color("b8925c"),rng.randf_range(.03,.07))
   done=true
  # The crack of one that goes past your head.
  if s.has("foe") or s.has("ghost"): ctx.sound.passing(s,a,b)
  s.p=b
  if s.has("streak"):
   s.streak.position=(a+b)*.5
   s.streak.look_at(b+s.v.normalized()*.01,Vector3.UP if absf(s.v.normalized().y)<.98 else Vector3.RIGHT)
  if done or s.age>1.6:
   if s.has("streak"): s.streak.queue_free()
   shots.erase(s)

func strike(h,s,dir):
 var e=h.e
 var part=e.parts[h.name]
 if not s.has("by"):
  hits+=1
  if not e.dead:
   mark=.16
   ctx.sound.own("hitmark")
 var power=s.power*(map.force(h,s) if s.has("mine") else 1.)
 if e.kind=="mate":
  wound_marks(h,s.power,dir)
  wire().hit_hunter(h,s,dir,power)
  return
 wound_marks(h,s.power,dir)
 # A guest shows the blood and leaves the damage to the host.
 if not wire().boss():
  wire().claim(h,s,dir,power)
  return
 wire().echo("hit",e,[h.name,h.local,h.n,dir,s.power])
 if e.has("white"): power=map.frost.chip(e,power)
 var share=1.
 if h.name=="head": share=2.1
 elif h.name=="jaw": share=.8
 elif h.name in SMALL: share=.1
 elif h.name!="body": share=.42
 if not e.dead:
  e.hp-=power*share
  e.jolt=1.
  e.push=(e.push+dir*Vector3(1,0,1)*{"titan":.3,"pack":2.}.get(e.kind,2.)*s.power/BULLET).limit_length(2.2)
  e.fear=9.
  if e.kind!="titan": e.left=0.
  if e.kind in ["pack","titan"]:
   if e.alert<=0.: wake(e)
   e.alert=20.
   if e.kind=="titan" and e.mode in ["windup","rush","stun"]: e.left=maxf(e.left,.01)
 if e.kind=="gunman" and not e.dead: foes.struck(e)
 part.hp-=power
 var fatal=not e.dead and e.hp<=0.
 if part.hp<=0. and h.name!="body": sever(e,h.name,dir)
 if fatal and not e.dead: kill(e,dir)

func mark_hit(e,name,local,n,dir,power):
 if e.parts.has(name) and is_instance_valid(e.parts[name].mesh): wound_marks({"e":e,"name":name,"local":local,"n":n,"at":e.parts[name].mesh.global_transform*local},power,dir)

func wound_marks(h,power,dir):
 var e=h.e
 var part=e.parts[h.name]
 if not is_instance_valid(part.mesh): return
 spray(h.at,h.n*1.4-dir*.5,9)
 gash(part,h.local,h.at,h.n,.05 if not e.person else .036,e)
 # Look back from the far side for the way out.
 var far=trace_part(part,h.at+dir*2.4,h.at+dir*.02)
 if far:
  gash(part,far.local,far.at,far.n,.1 if not e.person else .075,e)
  spray(far.at,dir*3.2,14)
 ctx.sound.wounded(e,h.at,power,h.name)
 if part.has("body") and is_instance_valid(part.body): nudge(part.body,dir,power)

# A hit jolts a body. It is spread over the whole piece, never on one edge,
# because eight pellets on a small part used to spin it out of the map.
func nudge(body,dir,power):
 var kick_by=1.5*clampf(power/BULLET,.08,1.)
 body.linear_velocity=(body.linear_velocity+dir*kick_by).limit_length(maxf(3.2,minf(body.linear_velocity.length(),6.)))
 body.angular_velocity=(body.angular_velocity+random_unit()*kick_by).limit_length(6.)

func random_unit():
 return Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()

func aim(n,forward=null):
 var x=n.cross(Vector3.FORWARD if absf(n.z)<.9 else Vector3.RIGHT).normalized()
 return Basis(x,n,x.cross(n))

# Bloody patch stuck to the surface that was hit, so it moves with the body.
func gash(part,local,at,n,size,e):
 if e.marks>=26 or not is_instance_valid(part.mesh): return
 e.marks+=1
 var m=MeshInstance3D.new()
 m.mesh=stain_mesh[rng.randi()%4]
 m.material_override=skin
 m.set_meta("gash",true)
 part.mesh.add_child(off(m))
 m.global_transform=Transform3D(aim(n).rotated(n,rng.randf()*TAU).scaled(Vector3.ONE*size*(3.4 if e.kind=="titan" else 2.4)),at+n*.006)

# Patched up: the blood comes off.
func wash(e):
 e.marks=0
 for p in e.parts.values():
  if not is_instance_valid(p.mesh): continue
  for n in p.mesh.get_children():
   if n.has_meta("gash"): n.queue_free()

func chip(p,v,color,size):
 var n=MeshInstance3D.new()
 n.mesh=drop_mesh
 n.material_override=skin
 if color!=null:
  if not ctx.mats.has("low"+color.to_html()):
   var m=StandardMaterial3D.new()
   m.albedo_color=color
   m.roughness=.9
   ctx.mats["low"+color.to_html()]=m
  n.material_override=ctx.mats["low"+color.to_html()]
 ctx.world.add_child(off(n))
 n.position=p
 n.scale=Vector3.ONE*size
 n.rotation=random_unit()*3.
 drops.append([n,v,color==null,1.6])

func spray(p,v,count):
 for i in count:
  if drops.size()>150: return
  chip(p,v*rng.randf_range(.4,1.3)+random_unit()*rng.randf_range(.3,1.5)+Vector3.UP*.8,null,rng.randf_range(.025,.075))

func stain(p,size):
 var n=MeshInstance3D.new()
 n.mesh=stain_mesh[rng.randi()%4]
 n.material_override=skin
 ctx.world.add_child(off(n))
 var up=slope(p)
 n.transform=Transform3D(aim(up).rotated(up,rng.randf()*TAU).scaled(Vector3(size,size,size)),Vector3(p.x,height(p)+.012+rng.randf()*.008,p.z))
 stains.append(n)
 if stains.size()>130: stains.pop_front().queue_free()

func subtree(e,name):
 var list=[name]
 for other in e.parts:
  if e.parts[other].parent in list and not e.parts[other].lost: list.append(other)
 return list

# Cross-section of a part close to its joint, and which way it runs from there.
func section(part,name):
 var mid=part.box.get_center()
 var way=Vector3.DOWN if name.begins_with("leg") or name.begins_with("shin") or name.begins_with("arm") or name.begins_with("fore") else mid.normalized()
 var span=0.
 for p in part.tris: span=maxf(span,p.dot(way))
 var wide=.02
 for p in part.tris:
  var along=p.dot(way)
  if along>-.02 and along<span*.45: wide=maxf(wide,(p-way*along).length())
 return [way,wide*(.72 if name=="head" else .86)]

func cap(parent,at,way,radius,bone):
 var n=MeshInstance3D.new()
 n.mesh=stump(radius,bone)
 n.material_override=skin
 parent.add_child(n)
 n.transform=Transform3D(aim(way),at)

func sever(e,name,dir):
 var part=e.parts[name]
 if part.lost or name=="body" or worn(name): return
 if not wire().applying: wire().echo("sever",e,[name,dir])
 var cut=section(part,name)
 var holder=e.parts[part.parent]
 var bone=name not in ["ear_l","ear_r"]
 var at=part.node.global_position
 var way=(part.node.global_basis*cut[0]).normalized()
 if is_instance_valid(holder.node):
  # The wound sits where the limb left the skin, arms leave through the side.
  var out=way
  if name.begins_with("arm"): out=(holder.node.global_basis*Vector3(signf(part.pivot.x),-.25,0)).normalized()
  var exit=trace_part(holder,at+out*cut[1]*6.,at-out*.05)
  var spot=exit.at if exit else at
  var inv=holder.node.global_transform.affine_inverse()
  cap(holder.node,inv*spot,(inv.basis*out).normalized(),cut[1],bone)
 # The far side of the cut closes the loose piece at its very end.
 var back=0.
 for p in part.tris: back=minf(back,p.dot(cut[0]))
 var girth=.02
 for p in part.tris:
  if p.dot(cut[0])<back+.03: girth=maxf(girth,(p-cut[0]*p.dot(cut[0])).length())
 cap(part.node,cut[0]*(back+girth*.05),-cut[0],girth*.96,bone)
 var list=subtree(e,name)
 for other in list: e.parts[other].lost=true
 if name=="head" and not e.person:
  burst(e,list,at,way,dir)
  if not e.dead: kill(e,dir)
  return
 if part.has("joint") and is_instance_valid(part.joint): part.joint.queue_free()
 if not part.has("body"): loosen(e,name,list)
 var body=part.body
 body.freeze=false
 body.remove_meta("whole")
 body.linear_velocity=body.linear_velocity+dir*rng.randf_range(1.5,3.5)+Vector3.UP*rng.randf_range(1.5,3.)
 body.angular_velocity=random_unit()*rng.randf_range(3.,9.)
 gibs.append([body,0.])
 if not e.person: ctx.sound.hear("tear" if name not in SMALL else "bone",at,0. if name not in SMALL else -5.)
 spray(at,way*2.5+Vector3.UP,18 if bone else 5)
 if name in SMALL: return
 stain(at,rng.randf_range(.5,.9))
 if e.dead: return
 if name=="head" or (e.person and missing(e,["arm_l","arm_r","leg_l","leg_r"])==4): kill(e,dir)
 else: e.bleed+=e.max*(.028 if legs_lost(e)<2. else .06)

# A hog head shatters into pieces cut from its own mesh. Skin on the outside,
# raw inside, with the tusks and eyes thrown clear in one piece.
func shards(kind):
 if chunks.has(kind): return chunks[kind]
 var row=lib[kind].filter(func(x): return x.name=="head")[0]
 var hue=row.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
 var tris=row.tris
 var groups={}
 var middles=[]
 var plain=[]
 for i in range(0,tris.size(),3):
  var m=(tris[i]+tris[i+1]+tris[i+2])/3.
  var c=hue[i]
  if c.a<.02 or (c.r>.85 and c.g>.78):
   var tag=("eye" if c.a<.02 else "tusk")+str(m.x>0.)
   if not groups.has(tag): groups[tag]=[]
   groups[tag].append(i)
  else:
   plain.append(i)
   middles.append(m)
 # Spread the seeds as far apart as they go, then hand each face to the nearest.
 var seeds=[middles[0]]
 while seeds.size()<13:
  var best=0
  var reach=-1.
  for k in middles.size():
   var d=INF
   for q in seeds: d=minf(d,middles[k].distance_squared_to(q))
   if d>reach:
    reach=d
    best=k
  seeds.append(middles[best])
 for k in plain.size():
  var near=0
  for q in seeds.size():
   if middles[k].distance_squared_to(seeds[q])<middles[k].distance_squared_to(seeds[near]): near=q
  if not groups.has(near): groups[near]=[]
  groups[near].append(plain[k])
 var list=[]
 for tag in groups:
  var solid=tag is String
  var core=Vector3.ZERO
  for i in groups[tag]: core+=(tris[i]+tris[i+1]+tris[i+2])/(3.*groups[tag].size())
  var inner=core*.72+row.box.get_center()*.28
  var out=[]
  for i in groups[tag]:
   out.append([tris[i]-core,tris[i+1]-core,tris[i+2]-core,hue[i]])
   if solid: continue
   for j in 3: out.append([tris[i+j]-core,tris[i+(j+1)%3]-core,inner-core,Color("a3201b",.55) if (i/3+j)%3 else Color("e6d8ba")])
  var mesh=faces(out)
  list.append([core,mesh,mesh.get_aabb()])
 chunks[kind]=list
 return list

func burst(e,list,at,way,dir):
 var part=e.parts.head
 var frame=part.mesh.global_transform
 var carried=part.body.linear_velocity if part.has("body") and is_instance_valid(part.body) else Vector3.ZERO
 var big=e.kind=="titan"
 var heart=frame*part.box.get_center()
 for name in list:
  if name=="head": continue
  var bit=loosen(e,name,[name])
  bit.linear_velocity=carried+dir*3.+(bit.global_position-heart).normalized()*rng.randf_range(2.5,5.)+Vector3.UP*2.5
  bit.angular_velocity=random_unit()*14.
  gibs.append([bit,20.])
 for row in shards(e.kind):
  var body=RigidBody3D.new()
  body.collision_layer=BODIES
  body.collision_mask=1
  body.continuous_cd=true
  body.angular_damp=1.4
  body.linear_damp=.2
  var col=CollisionShape3D.new()
  col.shape=BoxShape3D.new()
  col.shape.size=(row[2].size*.7).max(Vector3.ONE*.035)
  col.position=row[2].get_center()
  body.add_child(col)
  var n=MeshInstance3D.new()
  n.mesh=row[1]
  n.material_override=skin
  body.add_child(n)
  ctx.world.add_child(body)
  body.global_transform=Transform3D(frame.basis,frame*row[0])
  var out=(body.global_position-heart).normalized()
  body.linear_velocity=carried+out*rng.randf_range(2.2,5.)+dir*rng.randf_range(1.,4.5)+Vector3.UP*rng.randf_range(1.,3.6)
  body.angular_velocity=random_unit()*rng.randf_range(6.,18.)
  gibs.append([body,20.])
 for i in 34: chip(heart+random_unit()*part.box.size.length()*.16,random_unit()*rng.randf_range(1.,5.5)+dir*rng.randf_range(0.,4.)+Vector3.UP*1.5,null,rng.randf_range(.04,.13)*(1.7 if big else 1.))
 for i in 6: stain(heart+random_unit()*rng.randf_range(.3,1.7)+dir*rng.randf_range(0.,1.6),rng.randf_range(.3,.8)*(1.5 if big else 1.))
 spray(at,way*3.5+Vector3.UP,14)
 part.mesh.queue_free()
 if part.has("body") and is_instance_valid(part.body): part.body.queue_free()
 ctx.sound.hear("burst",heart,2. if big else 0.,.86 if big else 1.)

# One rigid body that carries the listed parts, shaped by their boxes.
func loosen(e,name,list):
 var part=e.parts[name]
 var at=part.node.global_transform
 var body=RigidBody3D.new()
 body.collision_layer=BODIES
 body.collision_mask=1|(1<<12)|(PEOPLE if haul.HANDS.has(e.kind) else 0)
 body.continuous_cd=true
 body.linear_damp=.25
 body.angular_damp=1.6
 var material=PhysicsMaterial.new()
 material.friction=.95
 body.physics_material_override=material
 ctx.world.add_child(body)
 body.global_transform=at.orthonormalized()
 var mass=0.
 for other in list:
  var p=e.parts[other]
  if not is_instance_valid(p.node): continue
  var col=CollisionShape3D.new()
  col.shape=BoxShape3D.new()
  var size=(p.box.size*Vector3(.78,.78,.86)).max(Vector3.ONE*.05)
  col.shape.size=size
  body.add_child(col)
  col.transform=body.global_transform.affine_inverse()*p.node.global_transform*Transform3D(Basis.IDENTITY,p.box.get_center())
  mass+=size.x*size.y*size.z*600.
  p.body=body
 body.mass=clampf(mass,.4,400.)
 part.node.reparent(body)
 return body

func kill(e,dir):
 if e.dead: return
 # Somebody in a car either slumps where he sits or falls out of it.
 var car=map.unseat(e) if e.has("car") else null
 if not wire().applying: wire().echo("kill",e,[dir])
 e.dead=true
 e.age=0.
 e.hp=0.
 ctx.sound.died(e)
 if e.has("stars") and is_instance_valid(e.stars): e.stars.queue_free()
 if e.has("flare"): flare(e,0.)
 e.erase("fly")
 var ahead=Vector3(-sin(e.yaw),0,-cos(e.yaw))*e.v
 if e.kind=="gunman": foes.fell(e)
 if e.kind=="gunman" and e.has("gun"): e.erase("mem")
 if car==null: limp(e,ahead.limit_length(7.)*.6+dir*(.5 if e.kind=="titan" else 1.1),Vector3.ZERO,"whole")
 elif car: limp(e,car[0]+dir,car[1],"flung")
 if not wire().boss(): return
 timers.append([14. if e.kind!="titan" else 20.,e.home])
 map.killed(e)

# Parts that stay on whatever they are attached to when a body goes limp.
func rider(name):
 return name in SMALL or name.begins_with("cut") or name.begins_with("beard") or name.begins_with("flat") or name.begins_with("strap") or name=="nvg" or name=="helmet"

# Splits a jointed character into bodies that share one motion.
func limp(e,motion,spin,tag):
 var middle=e.parts.body.node.global_position
 # Detach from the tips inward so each limb gets its own body and joint.
 var order=[]
 for name in e.parts:
  if name!="body" and not e.parts[name].lost and not rider(name): order.push_front(name)
 var groups={}
 for name in order+["body"]:
  var list=[name]
  for small in e.parts:
   if rider(small) and e.parts[small].parent==name and not e.parts[small].lost and e.parts[small].node.visible: list.append(small)
  groups[name]=list
 var parents={}
 for name in order: parents[name]=e.parts[name].parent
 for name in order+["body"]:
  # Children have already moved out, so the node now holds this part alone.
  var body=loosen(e,name,groups[name])
  body.set_meta(tag,true)
  var arm=body.global_position-middle
  body.linear_velocity=motion+spin.cross(arm)+random_unit()*.2
  body.angular_velocity=spin+random_unit()*(.8 if tag=="whole" else 2.2)
 for name in order:
  var part=e.parts[name]
  var joint=ConeTwistJoint3D.new()
  joint.swing_span=.5 if name=="head" else (1.05 if name.begins_with("arm") else .8)
  joint.twist_span=.3
  # A player can be thrown from any pose, and tight stops tear that apart.
  if tag=="flung":
   joint.swing_span=1.3 if name=="head" else 1.9
   joint.twist_span=3.1
  joint.softness=.8
  ctx.world.add_child(joint)
  joint.global_position=part.node.global_position
  var way=(part.node.global_basis*section(part,name)[0]).normalized()
  var y=way.cross(Vector3.RIGHT if absf(way.x)<.8 else Vector3.UP).normalized()
  joint.global_basis=Basis(way,y,way.cross(y))
  joint.node_a=e.parts[parents[name]].body.get_path()
  joint.node_b=part.body.get_path()
  part.joint=joint

func bury(e):
 if e.has("stars") and is_instance_valid(e.stars): e.stars.queue_free()
 for name in e.parts:
  var part=e.parts[name]
  if part.has("joint") and is_instance_valid(part.joint): part.joint.queue_free()
  if part.has("body") and is_instance_valid(part.body) and not part.lost: part.body.queue_free()
 e.root.queue_free()
 actors.erase(e)

func remains(dt):
 # Fast pieces can slip through the thin ground, so put them back on top.
 for body in ctx.world.get_children():
  if not body is RigidBody3D or body.freeze or body.has_meta("truck"): continue
  # Whole bodies crumple. Only loose pieces may fly, and only so fast.
  var whole=body.has_meta("whole")
  # Write only when over the cap: setting it every frame would cancel gravity.
  var flung=body.has_meta("flung")
  var top=26. if flung else (6. if whole else 9.)
  var spin=13. if flung else (9. if whole else 22.)
  # A limb somebody threw may go as fast as it was thrown.
  top=maxf(top,body.get_meta("fast",0.))
  if body.linear_velocity.length_squared()>top*top: body.linear_velocity=body.linear_velocity.limit_length(top*.96)
  if body.angular_velocity.length_squared()>spin*spin: body.angular_velocity=body.angular_velocity.limit_length(spin*.96)
  var low=height(body.position)
  if body.position.y<low-.12:
   body.position.y=low+.12
   body.linear_velocity=Vector3(body.linear_velocity.x*.3,0,body.linear_velocity.z*.3)
 for e in actors.duplicate():
  if not e.dead: continue
  e.age+=dt
  if e.age>.5 and e.age-dt<=.5: stain(e.parts.body.node.global_position,2.2 if e.kind=="titan" else 1.2)
  if e.age>7. and e.age-dt<=7. and not map.hauling:
   for name in e.parts:
    var part=e.parts[name]
    if part.has("body") and is_instance_valid(part.body) and not part.lost: part.body.freeze=true
  if e.age>45. and not map.hauling: bury(e)
 for g in gibs.duplicate():
  if not is_instance_valid(g[0]):
   gibs.erase(g)
   continue
  g[1]+=dt
  if g[1]>50.:
   g[0].queue_free()
   gibs.erase(g)
 for t in timers.duplicate():
  t[0]-=dt
  if t[0]>0. or not map.respawns or map.hauling or not wire().boss(): continue
  # Newcomers never appear next to the player.
  if wire().nearest(Vector3(t[1][1],0,t[1][2]))<11.: continue
  timers.erase(t)
  add(t[1])

# A truck went through it. Fast enough and something comes off under the bumper.
func run_over(e,damage,way,fast):
 e.hp-=damage
 e.fear=9.
 e.jolt=1.
 if e.kind in ["pack","titan"]: e.alert=20.
 if e.kind=="gunman": foes.struck(e)
 if e.hp>0.:
  e.push=(way*fast*.7).limit_length(1.5 if e.kind=="titan" else 7.)
  return
 if fast>8.:
  var names=e.parts.keys().filter(func(n): return n.begins_with("leg") or n.begins_with("arm"))
  if names: sever(e,names[rng.randi()%names.size()],way)
 if not e.dead: kill(e,way)
 for p in e.parts.values():
  if p.has("body") and is_instance_valid(p.body) and not p.lost: p.body.linear_velocity=(way*fast*.45+Vector3.UP*1.6).limit_length(6.)

func droplets(dt):
 for d in drops.duplicate():
  d[3]-=dt
  d[1].y-=dt*10.
  d[0].position+=d[1]*dt
  d[0].rotate_object_local(Vector3.RIGHT,dt*(d[4] if d.size()>4 else 9.))
  var low=height(d[0].position)
  if d[0].position.y<=low or d[3]<=0.:
   if d[2] and d[3]>0. and rng.randf()<.4:
    stain(d[0].position,rng.randf_range(.08,.24))
    ctx.sound.hear("drip",d[0].position)
   d[0].queue_free()
   drops.erase(d)

# ---------------------------------------------------------------- player and rifle

func player():
 ctx.weapon=null
 ctx.avatar=null
 ctx.origin=map.start
 ctx.origin.y=height(map.start)
 ctx.yaw=map.start_yaw
 ctx.pitch=-.03
 ctx.vertical=0.
 ctx.speed=Vector3.ZERO
 ctx.height=1.68
 ctx.stride=0.
 ctx.hp=100.
 ctx.hurt=0.
 ctx.puppet=null
 ctx.limbs.clear()
 ctx.swing=0.
 ctx.ads=0.
 ctx.elapsed=0.
 ctx.recoil.clear()
 ctx.cam.fov=74.
 down=0.
 peek=0.
 peek_to=0.
 hurt=0.
 hits=0
 shove=Vector3.ZERO
 kick=Vector2.ZERO
 kick_rate=Vector2.ZERO
 held=false
 # Unseen body whose only job is to give the player a real shadow.
 shade=looks.build(ctx.world)
 for part in shade.parts.values(): part.mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
 looks.start()
 arms.start()
 kit.start()
 foes.start()
 looks.hinge(shade,0.)
 body.start()
 ctx.say(map.tip,map.free_look)

func mesh_in(parent,mesh):
 var n=MeshInstance3D.new()
 n.mesh=mesh
 n.material_override=near_skin
 parent.add_child(off(n))
 return n

func lodge_guns():
 if map and (map.porch() or map.home): map.hang_guns()

func world_root():
 return ctx.world

# Repaint the arms and the shadow after an outfit change.
func wear():
 looks.dress(shade)
 arms.repaint()

# The body picks the new gun up by itself, see lowbody.gd.
func carry(_id):
 pass

func wound(amount,force):
 if down>0.: return
 ctx.hp-=amount
 hurt=.5
 var jar=1. if rocked<=0. else .12
 if rocked<=0.: rocked=1.4
 sting=maxf(sting,.5*maxf(jar,.3))
 shove+=Vector3(force.x,0,force.z)*jar
 if force.y>0.:
  ctx.vertical=force.y
  shake=1.
 kick_rate+=Vector2(-3.,2.*(1. if rng.randf()<.5 else -1.))*jar
 ctx.sound.own("ram" if force.length()>9. else "punch",-4.)
 ctx.sound.hurt_self()
 if ctx.hp<=0.:
  ctx.hp=0.
  down=wire().down_time()
  if puppet==null: fling(Vector3(sin(ctx.yaw),0,cos(ctx.yaw)),3.2,2.6)
  arms.loading=0.
  ctx.say("DOWNED",3.)

func fire():
 face_front()
 shoot()
 if map: turn_head()

func shoot():
 if haul.hold:
  haul.heave()
  return
 if limbs.carry:
  limbs.toss()
  return
 if down>0. or puppet or looks.open: return
 if kit.busy() and not trucks.riding(): kit.use()
 elif trucks.can_shoot(): arms.fire()

func startle(radius,at=null):
 if at==null: at=ctx.origin
 if map.home and map.wild:
  map.wild.bang(at,radius)
  map.town.bang(at,radius)
  map.knot.bang(at,radius)
  map.frost.bang(at,radius)
 if not wire().boss():
  if ctx.elapsed>told_noise:
   told_noise=ctx.elapsed+.25
   wire().ask("noise",[at,radius])
  return
 foes.hear(at,radius*2.4)
 for e in actors:
  if e.dead: continue
  if e.kind=="forager" and e.p.distance_to(at)<radius:
   e.fear=maxf(e.fear,rng.randf_range(3.,6.))
   e.left=0.
  elif e.kind in ["pack","titan"] and e.p.distance_to(at)<radius and e.alert<=0.: wake(e)

func press(k):
 face_front()
 pressed(k)
 if map: turn_head()

func pressed(k):
 if k==KEY_O and ctx.party.active: return
 if (k==KEY_O and puppet==null and not trucks.riding() or (k==KEY_ESCAPE and looks.open)) and down<=0.: looks.toggle()
 if looks.open or (puppet and k!=KEY_T): return
 if k==KEY_N and arms.loading<=0. and trucks.feeding<=0.: ctx.appearance.flip_visor()
 # F does things. E leans, unless something here wants it for itself.
 if k==KEY_E: e_taken=true
 if limbs.press(k): return
 if haul.press(k): return
 if k==KEY_Z and not map.hub and down<=0. and puppet==null and not trucks.riding() and not trucks.bed and map.climbing<=0. and ctx.vertical<=0.:
  if prone and pinned!=null: ctx.say("IT IS LYING ON YOU   /   CRAWL OUT",1.)
  else:
   prone=not prone
   ctx.sound.own("cloth",2.)
   if prone: ctx.sound.own("step_"+ctx.sound.surface(ctx.origin),-4.,.7)
  return
 if k==KEY_SPACE and prone:
  if pinned==null: prone=false
  return
 if down<=0. and (map.press(k) or board.press(k)): return
 if k==KEY_E: e_taken=false
 if ctx.data.get("lean_toggle",false) and can_lean():
  if k==KEY_E: peek_to=0. if peek_to>0. else 1.
  elif k==KEY_Q and not trucks.carried: peek_to=0. if peek_to<0. else -1.
 if down<=0. and kit.press(k): return
 if down<=0.: trucks.press(k)
 if trucks.can_shoot() and not (k==KEY_L and trucks.seat): arms.press(k)
 if k==KEY_T and map.free_guns and not ctx.party.active:
  for e in actors.duplicate(): bury(e)
  for g in gibs:
   if is_instance_valid(g[0]): g[0].queue_free()
  for n in stains: n.queue_free()
  gibs.clear()
  stains.clear()
  timers.clear()
  trucks.reset()
  limbs.clear()
  for row in map.herd: add(row)
  ctx.say("EVERYTHING RESET",1.4)
 elif k==KEY_SPACE and down<=0. and limbs.legs()>0 and not (limbs.arms()>0 and trucks.vault()) and not step.try() and (trucks.bed or standing()) and ctx.vertical<=0.: ctx.vertical=4.7*(.72 if limbs.legs()==1 else 1.)

const LEAN=.4             # metres the head goes to the side

func can_lean():
 return not map.hub and limbs.carry==null and haul.hold==null and wire().helping<=0. and down<=0. and puppet==null and limbs.legs()==2 and not prone and not trucks.riding() and trucks.carried==null and map.climbing<=0. and not kit.crouched()>0.

# Where the head is, sideways from the feet.
func peek_off(): return Vector3(cos(ctx.yaw),0,-sin(ctx.yaw))*LEAN*peek

func lean(dt):
 if not ctx.key(KEY_E): e_taken=false
 if not can_lean() or (ctx.key(KEY_SHIFT) and ctx.speed.length()>4.5): peek_to=0.
 elif not ctx.data.get("lean_toggle",false):
  peek_to=float(ctx.key(KEY_E) and not e_taken)-float(ctx.key(KEY_Q))
 var goal=peek_to
 if goal!=0.:
  # Never put the head into a wall.
  var side=Vector3(cos(ctx.yaw),0,-sin(ctx.yaw))*goal
  var eye=ctx.origin+Vector3.UP*ctx.height
  goal*=body.clear(eye,side*LEAN,.17).distance_to(eye)/LEAN
 if absf(goal)>.5 and absf(peek)<.05: ctx.sound.own("cloth",-3.)
 peek=lerpf(peek,goal,1.-exp(-dt*11.))
 if absf(peek)<.002 and goal==0.: peek=0.

# The solid core of a part, without the bristles and arrows that stick out of it.
var cores={}
func core(part):
 var key=part.mesh.mesh if is_instance_valid(part.mesh) else null
 if key==null: return part.box
 if not cores.has(key):
  var x=[]
  var y=[]
  var z=[]
  for p in part.tris:
   x.append(p.x)
   y.append(p.y)
   z.append(p.z)
  for list in [x,y,z]: list.sort()
  var a=int(x.size()*.08)
  var b=maxi(a,x.size()-1-a)
  var low=Vector3(x[a],y[a],z[a])
  cores[key]=AABB(low,Vector3(x[b],y[b],z[b])-low)
 return cores[key]

const GIRTH=.27          # how wide you are against a hog

# Trunk, head and every leg stand in your way, on their feet or lying in the grass.
func around_hogs(next,dt):
 var from=next
 var foot=ctx.origin.y
 var tall=clampf(ctx.height,.45,1.68)
 for e in actors:
  if e.person or is_same(e,pinned) or haul.lifted(e) or not is_instance_valid(e.parts.body.node): continue
  var middle=e.parts.body.node.global_position
  var reach=4.6 if e.kind=="titan" else 2.7
  if Vector2(middle.x-next.x,middle.z-next.z).length_squared()>reach*reach: continue
  for name in e.parts:
   var p=e.parts[name]
   if p.lost or name in SMALL or not is_instance_valid(p.node): continue
   # A snout that comes for you is a bite, not a wall.
   if name=="head" and not e.dead and e.kind!="forager": continue
   var at=p.node.global_transform
   var back=at.affine_inverse()
   var box=core(p)
   for h in [.28,.75,1.2,1.55]:
    if h>tall: break
    var c=Vector3(next.x,foot+h,next.z)
    var l=back*c
    var q=l.clamp(box.position,box.end)
    var off=c-at*q
    var gap=off.length()
    if gap>=GIRTH: continue
    var way=off*Vector3(1,0,1)
    if gap<.001: way=(c-at*box.get_center())*Vector3(1,0,1)
    if way.length()<.001: way=Vector3(sin(ctx.yaw),0,cos(ctx.yaw))
    way=way.normalized()
    next+=way*(GIRTH-gap)
    # What lies there loose gives a little.
    if e.dead and wire().boss() and p.has("body") and is_instance_valid(p.body) and not p.body.freeze and ctx.speed.length()>.6:
     var give=clampf(9./p.body.mass,.03,.5)
     p.body.sleeping=false
     p.body.linear_velocity-=way*give*minf(3.,ctx.speed.length())*dt*14.
 return from+((next-from)*Vector3(1,0,1)).limit_length((ctx.speed.length()+3.)*dt)

func walk(dt):
 lean(dt)
 var low=ctx.key(KEY_CTRL) or ctx.key(KEY_C)
 if prone and (down>0. or trucks.bed or haul.hold or (low and pinned==null)): prone=false
 if pinned!=null and (not pinned in actors or (haul.raised(pinned)>.45 and ctx.elapsed-pinned_at>1.) or (not haul.on_top(pinned) and ctx.elapsed-pinned_at>1.)):
  pinned=null
  ctx.say("FREE",.9)
 var aiming=ctx.party.mouse_down(MOUSE_BUTTON_RIGHT) and trucks.can_shoot() and arms.loading<=0. and down<=0. and limbs.arms()>0
 # The scope comes off the eye while the bolt is worked.
 var working=arms.working()
 ctx.ads=move_toward(ctx.ads,float(aiming and not working and arms.crowd<.4),dt*(6.8 if arms.id<2 else 5.5))
 # Pulling the trigger ends a run. It picks up again shortly after the last shot.
 var run=ctx.key(KEY_SHIFT) and not low and not aiming and not trucks.carried and arms.steady<=0. and haul.hold==null
 var dir=Vector3(int(ctx.key(KEY_D))-int(ctx.key(KEY_A)),0,int(ctx.key(KEY_S))-int(ctx.key(KEY_W))).normalized().rotated(Vector3.UP,ctx.yaw)
 if down>0.: dir=Vector3.ZERO
 if prone:
  run=false
  low=true
 var pace=2.1 if low else (6.4*map.stride() if run else (2.4 if aiming else 4.2))
 if limbs.legs()<2: pace=ctx.limbs.pace(pace,run,aiming)
 elif absf(peek_to)>0. and not run: pace=minf(pace,2.4)
 if prone: pace=minf(pace,(.7 if aiming else 1.25)*(.8+.25*cos(ctx.stride*2.)))
 if pinned!=null: pace=.46*(.6+.4*absf(sin(ctx.elapsed*4.)))
 # Ease between a walk and a run instead of snapping from one to the other.
 pace=haul.pace(pace)
 gait=move_toward(gait,pace,dt*(8.5 if pace>4.2 or gait>4.3 else 30.))
 if limbs.legs()<2: gait=pace
 ctx.speed=ctx.speed.move_toward(dir*gait,dt*32.*(map.frost.grip(ctx.origin) if map.home and map.frost!=null and map.frost.lake!=null else 1.))
 running=run and dir!=Vector3.ZERO and gait>4.6 and limbs.legs()==2
 shove=shove.move_toward(Vector3.ZERO,dt*16.)
 var next=ctx.origin+(ctx.speed+shove)*dt
 next=around_hogs(next,dt)
 for e in actors:
  if e.dead or not e.person: continue
  var gap=Vector2(next.x-e.p.x,next.z-e.p.z)
  var need=KIND[e.kind][5]+.34
  if gap.length()<need and gap.length()>.001:
   gap=gap.normalized()*need
   next.x=e.p.x+gap.x
   next.z=e.p.z+gap.y
 if haul.hold: next=haul.tether(next)
 var real=step.ready() and not trucks.bed
 var swims=map.home and map.swim!=null and map.swim.wants()
 if map.home and map.swim!=null and not swims: map.swim.leave()
 if not swims and step.stand==false and step.catch(dt): return
 if not trucks.bed and not real: next=slide(next,.36)
 if map.home and not trucks.bed and not real: next=map.no_climb(ctx.origin,next)
 if not swims: ctx.vertical-=dt*13.
 next.y=ctx.origin.y+ctx.vertical*dt
 if trucks.bed: next=trucks.bed_step(next,dt)
 if swims: next=map.swim.move(dt)
 elif real: next=step.walk(next,dt)
 var floor_y=next.y if real else maxf(height(next),map.deck(next))
 # Wading is slow going.
 var deep=map.wet(next)
 if deep>0. and not swims: ctx.speed=ctx.speed.limit_length(lerpf(4.6,2.1,clampf(deep,0.,1.)))
 if trucks.bed or real or swims: pass
 elif next.y<=floor_y or (ctx.vertical<0. and next.y-floor_y<.14 and ctx.origin.y<=maxf(height(ctx.origin),map.deck(ctx.origin))+.02):
  next.y=floor_y
  ctx.vertical=0.
 ctx.origin=next
 var before=ctx.limbs.beat(ctx.stride,ctx.lost)
 if ctx.vertical==0. and not swims: ctx.stride+=ctx.speed.length()*dt*1.9 if limbs.legs()==2 and not prone else (dt*5.2*minf(1.3,ctx.speed.length()/1.15) if prone else ctx.limbs.advance(dt))
 if ctx.limbs.beat(ctx.stride,ctx.lost)!=before: ctx.sound.footstep(low,run)
 var eye=.45 if down>0. else (1.08 if low else 1.68)
 if down<=0. and limbs.legs()<2: eye=ctx.limbs.eye(low)
 if prone and down<=0. and limbs.legs()>0: eye=.4
 eye=lerpf(eye,.86,kit.crouched())
 if wire().helping>0. or limbs.low_work(): eye=minf(eye,.95)
 if real and not swims: eye=step.headroom(eye)
 ctx.height=lerpf(ctx.height,eye,1.-exp(-dt*(4. if down>0. else 11.)))
 if swims: ctx.height=map.swim.height()
 var bob=clampf(ctx.speed.length()/5.,0.,1.) if limbs.legs()==2 and not swims else 0.
 kick_rate+=(-190.*kick-17.*kick_rate)*dt
 kick+=kick_rate*dt
 shake=maxf(0.,shake-dt*1.8)
 ctx.recoil.cool(dt)
 ctx.recoil.tick(dt)
 var jitter=Vector3(sin(ctx.elapsed*47.),sin(ctx.elapsed*59.),0)*.012*shake
 ctx.cam.position=ctx.origin+Vector3.UP*(ctx.height+.028*cos(ctx.stride*2.)*bob)+jitter
 ctx.cam.rotation=Vector3(ctx.pitch+ctx.kick+kick.x*.35,ctx.yaw+ctx.kick_yaw+kick.y*.25,(.5 if down>0. else 0.)*(1.-clampf((down-2.7)*2.,0.,1.)))
 if map.home and map.frost!=null: ctx.cam.rotation+=map.frost.shiver()
 if peek!=0.:
  ctx.cam.position+=peek_off()+Vector3.DOWN*.06*absf(peek)
  if not body.third: ctx.cam.rotation.z-=.17*peek
 var stoop=kit.crouched()
 if stoop>0.:
  var over=ctx.origin.lerp(kit.spot,.5)+Vector3.UP*(ctx.height+.02)
  ctx.cam.position=ctx.cam.position.lerp(over,stoop)
  var way=(kit.spot-over).normalized()
  ctx.cam.basis=ctx.cam.basis.slerp(Basis.looking_at(way,Vector3(way.x,0,way.z).normalized()),stoop*.9)
 ctx.limbs.apply_view(dt)
 haul.sway(dt)
 limbs.look_to_work()
 ctx.cam.fov=lerpf(74.+4.*smoothstep(0.,1.,arms.sprint)*bob,arms.zoom(),smoothstep(0.,1.,ctx.ads))

# Dims the gun when the player stands in something's shadow.
func shade_gun(dt):
 var sunward=ctx.cam.global_position+ctx.sun.global_basis.z*40.
 var blocked=ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ctx.cam.global_position,sunward,SHOT))
 var now=near_skin.get_shader_parameter("dim")
 near_skin.set_shader_parameter("dim",lerpf(1. if now==null else now,.55 if blocked else 1.,1.-exp(-maxf(dt,.001)*7.)))

func cast_player(dt):
 body.tick(dt)

func hold(value):
 if held==value: return
 held=value
 for body in ctx.world.get_children():
  if not body is RigidBody3D: continue
  if value:
   body.set_meta("was",[body.freeze,body.linear_velocity,body.angular_velocity])
   body.freeze=true
  elif body.has_meta("was"):
   var was=body.get_meta("was")
   body.freeze=was[0]
   if not was[0]:
    body.linear_velocity=was[1]
    body.angular_velocity=was[2]

# ---------------------------------------------------------------- looking around

# Hold Alt and only the head turns. Feet, gun and body keep facing the way they did,
# so the camera is put straight for everything that aims with it and turned after.
const NECK=Vector2(2.1,1.2)
var gaze=Vector2.ZERO
var prone=false          # flat on the ground, Z
var pinned_at=0.
var pinned=null          # the dead hog lying on top of you
var straight=null        # the camera before the head turned
var kept=[]              # what hangs on the camera and has to stay with the body

func glancing():
 return ctx.key(KEY_ALT) and map!=null and puppet==null and down<=0. and not looks.open and not held and not ctx.porch.away() and not map.riding and map.climbing<=0. and ctx.ads<.05 and not (trucks.seat and trucks.chase)

# The mouse moves the head instead. True when it did.
func glance(turn):
 if not glancing(): return false
 gaze.x=clampf(gaze.x+turn.x,-NECK.x,NECK.x)
 gaze.y=clampf(ctx.pitch+gaze.y+turn.y,-NECK.y,NECK.y)-ctx.pitch
 return true

func face_front():
 if straight==null: return
 ctx.cam.global_transform=straight
 straight=null
 for row in kept:
  if is_instance_valid(row[0]): row[0].transform=row[1]
 kept=[]

func turn_head():
 if gaze==Vector2.ZERO or map==null: return
 straight=ctx.cam.global_transform
 var swing=Basis(Vector3.UP,gaze.x)
 var face=(swing*straight.basis*Basis(Vector3.RIGHT,gaze.y)).orthonormalized()
 var at=straight.origin
 if body.back>0. and body.outside_view():
  # From outside the camera circles the head.
  var eye=body.standing_eye()
  at=body.clear(eye,face*(straight.basis.inverse()*(straight.origin-eye)),.2)
  at.y=maxf(at.y,height(at)+.22)
 var turned=Transform3D(face,at)
 var back=turned.affine_inverse()*straight
 for n in ctx.cam.get_children():
  if n is Node3D and n!=looks.visor:
   kept.append([n,n.transform])
   n.transform=back*n.transform
 ctx.cam.global_transform=turned

func tick(dt):
 face_front()
 if gaze!=Vector2.ZERO and not glancing():
  gaze*=exp(-dt*15.)
  if gaze.length()<.004: gaze=Vector2.ZERO
 run(dt)
 if map: turn_head()
 haul.clear_view()

func run(dt):
 hold((ctx.mode=="pause" or looks.open or (map.home and ctx.porch.sheet=="SETTINGS")) and not (map.home and ctx.party.active))
 if looks.open and (ctx.mode=="hunt" or map.hub): looks.tick(dt)
 if held: return
 ctx.elapsed+=dt
 mark=maxf(0.,mark-dt)
 hurt=maxf(0.,hurt-dt)
 rocked=maxf(0.,rocked-dt)
 sting=maxf(0.,sting-dt)
 running=false
 if map.carry(dt): pass
 elif puppet: sail(dt)
 elif trucks.riding() and not trucks.leaving: trucks.ride(dt)
 else: walk(dt)
 trucks.tick(dt)
 limbs.tick(dt)
 body.view(dt)
 arms.tick(dt)
 kit.tick(dt)
 if puppet: shade.root.hide()
 if step.busy():
  arms.holster()
  step.hands()
 elif map.home and map.swim!=null and map.swim.on:
  arms.holster()
  if body.back<=0.: map.swim.hands()
 elif map.home and map.frost!=null and map.frost.busy():
  arms.holster()
  map.frost.hands()
 elif map.climbing>0. or map.riding or map.hub or ctx.porch.away():
  arms.holster()
  if map.climbing>0.: map.hands()
  if map.porch() and ctx.porch.sheet=="GUN BENCH": ctx.porch.smith.hands()
 elif haul.hold:
  arms.holster()
  if not body.third: haul.hands()
 elif limbs.carry:
  arms.holster()
  if body.back<=0.: limbs.hands()
 elif wire().helping>0.:
  arms.holster()
  if body.back<=0.: wire().serum_hands()
 elif puppet or not trucks.can_shoot():
  arms.holster()
  if kit.busy(): kit.hands()
  else: trucks.hands()
 if not kit.busy() or map.riding: kit.show_model("")
 shade_gun(dt)
 looks.night(dt)
 cast_player(dt)
 if not active(): return
 map.settle()
 fly(dt)
 foes.tick(dt)
 for e in actors.duplicate():
  if e.dead: continue
  if e.has("fly"):
   airborne(e,dt)
   continue
  if e.kind=="gunman":
   if e.has("car") and wire().boss(): map.seated(e,dt)
   else: foes.step(e,dt)
   continue
  var t=dt
  if map.home and wire().boss() and e.alert<=0. and not e.person:
   # Far from everybody every third frame is plenty.
   e.nap=e.get("nap",rng.randi()%3)+1
   e.owed=e.get("owed",0.)+dt
   if e.nap%30==1: e.remote=wire().nearest_flat(e.p)>110.
   if e.get("remote",false) and e.nap%3: continue
   t=e.owed
   e.owed=0.
  think(e,t)
  if not e.dead and not e.has("fly"): animate(e,t)
  if e.kind=="titan": star_ring(e)
 remains(dt)
 haul.tick(dt)
 droplets(dt)
 var f=ctx.elapsed*9.
 if flame: flame.scale=Vector3(1.+.08*sin(f*1.3),1.+.16*sin(f)+.08*sin(f*2.7),1.+.08*sin(f*1.7))
 if flame: flame.rotation.y=.25*sin(f*.21)
 lights.flicker(ctx.elapsed)
 board.tick(dt)
 lights.tick(dt)
 map.tick(dt)
 if map==null or not (ctx.mode=="hunt" or map.hub): return
 if down>0.:
  down-=dt
  if down<=0.:
   if map.died(): return
   clear_puppet()
   limbs.clear()
   ctx.origin=map.start
   ctx.origin.y=height(map.start)
   ctx.hp=100.
   ctx.height=1.68
   ctx.yaw=map.start_yaw
   ctx.pitch=-.03
   for e in actors:
    e.alert=0.
    if not e.dead and e.kind in ["pack","titan"]: e.mode="idle"
 elif hurt<=0.: ctx.hp=minf(100.,ctx.hp+dt*2.5)

func hud():
 if looks.open:
  looks.hud()
  return
 if sting>0.: ctx.rect(0,0,1280,720,Color(.8,.05,.02,sting*.5))
 if ctx.ads>.62 and arms.kit()[3]==2:
  var open=smoothstep(.62,.93,ctx.ads)
  ctx.ui.draw_arc(Vector2(640,360),lerpf(620.,554.,open),0,TAU,96,Color(0,0,0,open),580)
  var ink=Color(ctx.INK,smoothstep(.83,1.,ctx.ads))
  ctx.line(375,360,905,360,ink,2)
  ctx.line(640,95,640,625,ink,2)
  for i in 6: ctx.line(633,380+i*22,647,380+i*22,ink,2)
 elif ctx.ads>.8 and arms.kit()[3]==1:
  ctx.ui.draw_circle(Vector2(640,360),7,Color(1,0,0,.21))
  ctx.ui.draw_circle(Vector2(640,360),3.2,Color("ff2616"))
 elif down<=0. and gaze==Vector2.ZERO and arms.loading<=0. and arms.crowd<.4 and (ctx.ads<.6 or body.back>0.) and trucks.can_shoot() and (arms.sprint<.5 or body.back>0.):
  var gap=7.+((ctx.limbs.BLOOM+ctx.bloom)*461. if limbs.arms()==1 else 0.)+ctx.gun_heat*461.+ctx.speed.length()*.8
  for d in [Vector2.LEFT,Vector2.UP,Vector2.RIGHT,Vector2.DOWN]:
   ctx.ui.draw_line(Vector2(640,360)+d*gap,Vector2(640,360)+d*(gap+7.),ctx.WHITE,2)
 if mark>0.:
  for i in 4:
   var d=Vector2.ONE.rotated(PI*.5*i)
   ctx.ui.draw_line(Vector2(640,360)+d*7,Vector2(640,360)+d*14,ctx.GOLD,3)
 # While the head is turned a dot shows where the gun still points.
 if gaze!=Vector2.ZERO and straight!=null and down<=0. and trucks.can_shoot() and body.back<=0.:
  var ahead=straight.origin-straight.basis.z*30.
  if not ctx.cam.is_position_behind(ahead): ctx.ui.draw_circle(ctx.cam.unproject_position(ahead)*Vector2(1280./ctx.ui.size.x,720./ctx.ui.size.y),3.,Color(ctx.WHITE,.6))
 map.hud()
 ctx.rect(25,637,224,58,ctx.INK)
 ctx.txt(41,671,"+ %03d"%int(ctx.hp),19)
 ctx.rect(116,657,114,10,Color("423f3b"))
 ctx.rect(116,657,1.14*maxf(ctx.hp,0),10,ctx.RED if ctx.hp<35 else ctx.MINT)
 if down<=0.:
  if puppet:
   ctx.rect(490,637,300,46,ctx.INK)
   ctx.center(667,"IMPACT    /    %d HP"%int(ctx.hp),18,ctx.GOLD)
   return
  if trucks.can_shoot(): arms.hud()
  kit.hud()
  trucks.hud()
 board.hud()
 limbs.hud()
 haul.hud()
 ctx.limbs.hud()
