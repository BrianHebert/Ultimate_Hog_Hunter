extends "res://maps/lodge.gd"

# The whole country, 5.6 by 5.6 km, with the lodge in its south-east corner. Everything is
# measured from the lodge, so the land runs about 5.2 km west and north of 0,0.
# The shape of it was worked out beforehand (models/world.bin): heights and paint every
# four metres, every tree and stone, roads, and where the hogs live. Only what is near
# somebody is ever built.
const FILE="res://models/world.bin"
const N=1408
const CELL=4.
const HALF=2816.
const OFF=Vector2(1552,2168)
const LEVEL=28.          # height of the lodge yard in the file
const WATER=-28.         # where every lake and river stands
const SWIM=1.25          # your feet never hang deeper than this
const CHUNK=128.
const SIDE=44            # chunks along one edge
const SEE=3              # chunks with full trees around the eye
const PAVED=19
const MUD=18
const AREAS=["THE RIDGES","THE HIGH NORTH","TITAN WOOD","THE PEAKS","THE MEADOWS","HOME","THE RED HOLLOWS","HOGWALLOW SWAMP","THE BURN","THE GIANTS","PORTER CITY","LONG LAKE","CREEK CANYON","FORT GRUNT","OLD FAIRGROUND","THE QUARRY","DAM LAKE","DRY GULCH","FROSTBITE","KNOTHOLE","MUDWATER","CLOVER HILL","TUSKHEIM","THE SEA"]
static var store={}
var tall:PackedFloat32Array
var hue:PackedByteArray
var zone_of:PackedByteArray
var first:PackedInt32Array
var green:PackedByteArray
var cover:PackedByteArray
var info={}
var sites={}

func level(_id):
 super(_id)
 title="HOG COUNTRY"
 hub=false
 home=true
 edge=100000.
 hauling=true
 respawns=true
 pvp=ctx.party.active
 rescue=ctx.party.active
 own_ground=true
 herd=[]
 stroll=[]
 free_look=0.
 tip=""
 smooth=1.6
 open_file()

func open_file():
 if store.is_empty():
  var f=FileAccess.open(FILE,FileAccess.READ)
  f.get_buffer(4)
  var parts=[]
  for i in f.get_32():
   var full=f.get_32()
   var packed=f.get_32()
   parts.append(f.get_buffer(packed).decompress(full,FileAccess.COMPRESSION_DEFLATE))
  store={"tall":parts[0].to_float32_array(),"hue":parts[1],"area":parts[2],"first":parts[3].to_int32_array(),"green":parts[4],"info":JSON.parse_string(parts[5].get_string_from_utf8()),"far":parts[6],"cover":parts[7],"bytes":parts[0]}
 tall=store.tall
 hue=store.hue
 zone_of=store.area
 first=store.first
 green=store.green
 cover=store.cover
 info=store.info
 for k in info.sites: sites[k]=[Vector3(info.sites[k][0]-OFF.x,info.sites[k][3]-LEVEL,info.sites[k][1]-OFF.y),info.sites[k][2]]

# ---------------------------------------------------------------- the lie of the land

func soil(p):
 if frost!=null and frost.lake!=null:
  var y=frost.lid(p)
  if y>-INF: return y
 var fx=clampf((p.x+OFF.x+HALF)/CELL,0.,N-.001)
 var fz=clampf((p.z+OFF.y+HALF)/CELL,0.,N-.001)
 var x=int(fx)
 var z=int(fz)
 fx-=x
 fz-=z
 var i=z*(N+1)+x
 var a=tall[i]
 var b=tall[i+1]
 var c=tall[i+N+2]
 var d=tall[i+N+1]
 if (x+z)%2==0: return (a+(b-a)*fx+(c-b)*fz if fx>=fz else a+(c-d)*fx+(d-a)*fz)-LEVEL
 return (a+(b-a)*fx+(d-a)*fz if fx+fz<=1. else c+(d-c)*(1.-fx)+(b-c)*(1.-fz))-LEVEL

func height(p):
 if absf(p.x)<26. and absf(p.z)<12.:
  if indoors(p): return FLOOR
  if absf(p.x)<2.05 and p.z<=-9.25 and p.z>-10.5: return lerpf(FLOOR,soil(p),clampf((-p.z-9.25)/1.2,0.,1.))
  if absf(p.x+18.)<6.4 and absf(p.z+2.2)<5.: return .04
 if spans:
  var y=on_bridge(p)
  if y>-INF: return y
 return soil(p)

# The mountain lake behind the dam stands higher than all the rest.
var town
var knot
var frost
var shops
var swim
var tarn=[]
var tarn_cells={}         # eight metre squares the mountain lake covers
var pond_near={}          # 64 m square -> ponds in it, each at its own height
func water_level(p):
 if frost!=null and frost.lake!=null and frost.hole(p)>=0: return frost.ice_y-.25
 if tarn and absf(p.x-tarn[0].x)<tarn[2] and absf(p.z-tarn[0].z)<tarn[3] and tarn_cells.has(Vector2i(floori((p.x+OFF.x)/8.),floori((p.z+OFF.y)/8.))): return tarn[1]
 if pond_near:
  for q in pond_near.get(Vector2i(floori(p.x/64.),floori(p.z/64.)),[]):
   if Vector2(p.x-q[0].x,p.z-q[0].z).length()<q[1]*1.25: return q[2]
 return WATER

# Steep ground cannot be walked up, only around.
func no_climb(from,to,most=1.25):
 var d=Vector2(to.x-from.x,to.z-from.z)
 if d.length()<.0005: return to
 var a=height(from)
 if height(to)-a<=d.length()*most+.02 or height(to)-from.y<.25: return to
 var g=steepness(from)
 if g.length()>.1:
  g=g.normalized()
  d-=g*maxf(0.,d.dot(g))
  var q=Vector3(from.x+d.x,to.y,from.z+d.y)
  if height(q)-a<=d.length()*most+.02: return q
 return Vector3(from.x,to.y,from.z)

func bed(p): return soil(p)
func cover_at(p): return cover[clampi(int((p.z+OFF.y+HALF)/CELL),0,N-1)*N+clampi(int((p.x+OFF.x+HALF)/CELL),0,N-1)]
func paint_at(p):
 var x=clampi(int((p.x+OFF.x+HALF)/CELL),0,N-1)
 var z=clampi(int((p.z+OFF.y+HALF)/CELL),0,N-1)
 return hue[z*N+x]
func area_at(p):
 var x=clampi(int((p.x+OFF.x+HALF)/32.),0,N/8-1)
 var z=clampi(int((p.z+OFF.y+HALF)/32.),0,N/8-1)
 return zone_of[z*(N/8)+x]
func trail(p): return 0. if paint_at(p) in [MUD,PAVED] else 99.
func track_width(): return 1.5
func paved_at(p): return paint_at(p)==PAVED
func steepness(p): return Vector2(soil(p+Vector3(2,0,0))-soil(p-Vector3(2,0,0)),soil(p+Vector3(0,0,2))-soil(p-Vector3(0,0,2)))/4.

func wet(p):
 var w=water_level(p)
 return minf(w-p.y,1.25) if p.y<w-.12 and soil(p)<w else 0.

# Over deep water you float with your shoulders out.
func deck(p):
 var w=water_level(p)
 if swim!=null and swim.on and Vector2(p.x-ctx.origin.x,p.z-ctx.origin.z).length()<1.: return super(p)
 if p.y<w+1. and soil(p)<w-SWIM and on_bridge(p)==-INF: return maxf(w-SWIM,super(p))
 return super(p)

func hog_floor(p): return maxf(height(p),water_level(p)-.55)

func rim(p,gap):
 var q=Vector2(p.x,p.z)+OFF
 var most=HALF-70.-gap
 if absf(q.x)>most or absf(q.y)>most:
  var back=q.clamp(-Vector2(most,most),Vector2(most,most))
  var way=(q-back).normalized()
  back-=OFF
  return [Vector3(back.x,p.y,back.y),Vector3(way.x,0,way.y)]
 # Only trucks ask with exactly two metres: deep water and steep banks stop them.
 if gap==2.:
  if on_bridge(p)>-INF: return []
  var deep=water_level(p)-soil(p)
  var s=steepness(p)
  if deep>.95: return [p-Vector3(-s.x,0,-s.y).normalized()*.12,Vector3(-s.x,0,-s.y).normalized()]
 return []

func open_ground(p,gap):
 if Vector2(p.x-SELL.x,p.z-SELL.z).length()<9.: return false
 return super(p,gap) if Vector2(p.x,p.z).length()<80. else true

func places():
 var out=[["LODGE",Vector3.ZERO]]
 for k in [["town","PORTER CITY"],["gas","GAS"],["farm1","FARM"],["farm2","FARM"],["farm3","FARM"],["dock","PIER"],["mine","OLD MINE"],["clearing","STONE RING"],["tower3","OBSERVATORY"],["fort","FORT GRUNT"],["fair","FAIRGROUND"],["pit","QUARRY"],["mill","SAWMILL"],["bog","SWAMP"],["plane","CRASH SITE"],["ruin","RUINS"],["trailhead","SKI LODGE"],["park","TRAILERS"],["motel","MOTEL"],["west","DRY GULCH"],["frost","FROSTBITE"],["knot","KNOTHOLE"],["swamp","MUDWATER"],["vill","CLOVER HILL"],["hall","TUSKHEIM"]]: out.append([k[1],sites[k[0]][0]])
 out.append(["THE DAM",Vector3(info.dam[0]-OFF.x,info.dam[5]-LEVEL,info.dam[1]-OFF.y)])
 return out

# ---------------------------------------------------------------- drawing the ground

# One flat grid per ring around the eye, each twice as coarse as the one inside it.
# The graphics card lifts the corners to where the file says they are.
const GROUND="""shader_type spatial;
render_mode cull_disabled;
uniform highp sampler2D tall:filter_nearest,repeat_disable;
uniform usampler2D hue:filter_nearest,repeat_disable;
uniform sampler2D far:filter_linear_mipmap,repeat_disable;
uniform vec3 paint[32];
uniform vec2 snap; uniform float cell=4.; uniform float rim=64.; uniform vec2 eye;
uniform float cover=0.; uniform vec4 inner=vec4(0.);
const vec2 OFF=vec2(1552.,2168.);
varying vec3 at;varying float sunny;
uniform sampler2D shade_map:filter_linear,repeat_disable,hint_default_white;uniform float hills=0.;
float behind(vec3 p){return hills<.5?1.:textureLod(shade_map,(p.xz+vec2(1552.,2168.)+2816.)/5632.,0.).r;}
vec3 lin(vec3 c){return mix(pow((c+.055)/1.055,vec3(2.4)),c/12.92,lessThan(c,vec3(.04045)));}
float h(vec2 p){ivec2 i=clamp(ivec2(round((p+OFF+2816.)/4.)),ivec2(0),ivec2(1408));return texelFetch(tall,i,0).r-28.;}
void vertex(){
 vec2 g=VERTEX.xz;
 vec2 p=g*cell+snap;
 float y;
 // Along the outer edge every second corner lies on the line between its neighbours, so no gaps show.
 if(abs(g.x)>=rim-.1&&mod(abs(g.y)+.5,2.)>1.){y=(h(p+vec2(0.,cell))+h(p-vec2(0.,cell)))*.5;}
 else if(abs(g.y)>=rim-.1&&mod(abs(g.x)+.5,2.)>1.){y=(h(p+vec2(cell,0.))+h(p-vec2(cell,0.)))*.5;}
 else y=h(p);
 VERTEX=vec3(p.x,y,p.y);
 at=VERTEX;sunny=behind(at);
 float d=max(cell,4.);
 NORMAL=normalize(vec3(h(p-vec2(d,0.))-h(p+vec2(d,0.)),2.*d,h(p-vec2(0.,d))-h(p+vec2(0.,d))));
}
float cloud(vec2 p){
 p=p*.021+TIME*vec2(.012,.007);
 float a=sin(p.x*2.1+1.7*sin(p.y*1.3))+sin(p.y*2.7+1.9*sin(p.x*1.1+2.))+.6*sin((p.x+p.y)*3.9);
 return smoothstep(.15,.95,a);
}
float spot(vec2 p){ivec2 i=ivec2(floor(p));uvec2 u=uvec2(i+ivec2(65536));uint b=u.x*374761393u+u.y*668265263u;b=(b^(b>>13u))*1274126177u;return float((b^(b>>16u))&1023u)/1023.;}
float soft(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(spot(i),spot(i+vec2(1.,0.)),f.x),mix(spot(i+vec2(0.,1.)),spot(i+vec2(1.,1.)),f.x),f.y);}
void fragment(){
 if(abs(at.x-inner.x)<inner.z&&abs(at.z-inner.y)<inner.z)discard;
 vec2 q=(at.xz+OFF+2816.)/4.;
 if(q.x<0.||q.y<0.||q.x>=1408.||q.y>=1408.)q=clamp(q,vec2(0.),vec2(1407.9));
 ivec2 i=ivec2(floor(q));
 vec2 f=fract(q);
 float side=((i.x+i.y)%2==0)?step(f.y,f.x):step(f.x+f.y,1.);
 float away=length(at.xz-eye);
 // The edges between two kinds of ground wander, so no cell ever shows.
 vec2 w=vec2(soft(at.xz*.31),soft(at.xz*.31+71.))*1.7+vec2(soft(at.xz*1.3),soft(at.xz*1.3+37.))*.55-1.12;
 ivec2 iw=clamp(ivec2(floor(q+w*(1.-smoothstep(250.,420.,away)))),ivec2(0),ivec2(1407));
 int k=int(texelFetch(hue,iw,0).r);
 // Close by the roads are strips of their own, see pave().
 if((k==18||k==19)&&away<230.){
  k=20;
  for(int j=0;j<4;j++){int o=int(round(float(texelFetch(hue,clamp(iw+ivec2(j<2?3-6*j:0,j<2?0:3-6*(j-2)),ivec2(0),ivec2(1407)),0).r)*255.));if(o==9||(o>20&&o<24)){k=o;break;}}
 }
 vec3 c=paint[k];
 // Red rock lies in bands, the same height everywhere.
 if(k==21||k==23){float t=fract(at.y/11.+.06*sin(at.x*.02)+.05*sin(at.z*.027));c=mix(mix(paint[21],paint[23],step(.38,t)),vec3(.86,.62,.44),step(.82,t));}
 uint b=uint(i.x)*374761393u+uint(i.y)*668265263u+uint(side)*2246822519u;
 b=(b^(b>>13u))*1274126177u;
 float n=float((b^(b>>16u))&1023u)/1023.;
 c*=.985+.05*n;
 // Brush strokes: broad blots, then short dabs that lie along the slope, then specks.
 float close=1.-smoothstep(35.,170.,away);
 float blot=soft(at.xz*.055)*.6+soft(at.xz*.17+9.)*.4;
 bool rock=(k>6&&k<10)||(k>20&&k<25)||k==31;
 if(rock){
  float lay=soft(vec2(at.y*1.1+.5*soft(at.xz*.2),(at.x+at.z)*.045));
  float crack=smoothstep(.06,.0,abs(soft(vec2((at.x-at.z)*.35,at.y*.16))-.5))*.5;
  c*=(.88+.22*lay)*(.95+.1*blot)*(1.-crack*.22*close);
 }else{
  float dab=soft(vec2(dot(at.xz,vec2(.83,.55))*.75,dot(at.xz,vec2(-.55,.83))*2.6));
  float fine=soft(vec2(dot(at.xz,vec2(.4,.91))*2.4,dot(at.xz,vec2(-.91,.4))*7.));
  bool grass=k<8||k==17||k==20||k==27||k==29||k==30;
  c*=.90+.17*blot;
  if(grass)c=mix(c,c*vec3(1.10,1.02,.70),smoothstep(.55,.85,soft(at.xz*.09+40.))*.5);
  c*=1.+close*((dab-.5)*.17+(fine-.5)*.12);
  if(grass)c=mix(c,c*vec3(.74,.86,.72),close*smoothstep(.70,.86,dab)*.5);
 }
 vec3 d=texture(far,q/1408.).rgb;
 c=mix(c,d,smoothstep(260.,700.,away)*.9);
 ALBEDO=lin(c)*(1.-cover*cloud(at.xz-at.y*vec2(.9,.6)))*mix(vec3(.48,.53,.61),vec3(1.),sunny);

 // Rock and snow are cut in flat faces, meadows only a little.
 vec3 flat_n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
 if(dot(flat_n,VIEW)<0.)flat_n=-flat_n;
 NORMAL=normalize(mix(NORMAL,flat_n,(k>6&&k<10)||(k>20&&k<25)||k==31?1.:.3));
 ROUGHNESS=.95;SPECULAR=.12;
}"""
const PAINT=["8fae58","86a552","98b45f","68864a","5c7a40","7a764a","b4b060","7a8e5c","8a8884","ecf0f2","968060","d4c08a","78846a","466468","cfae5a","a97f52","d8bd6c","7ca04c","b08a58","6c6e74","9ea058","b8674a","d09a6a","a9583f","4c4845","65724a","6b5a42","cdb45c","9c9b95","9fac6a","6f8f45","5e5a58"]
const LAKE="""shader_type spatial;
render_mode cull_disabled,depth_draw_always;
uniform highp sampler2D tall:filter_linear,repeat_disable;uniform float level=-28.;
varying vec3 at;
vec3 lin(vec3 c){return mix(pow((c+.055)/1.055,vec3(2.4)),c/12.92,lessThan(c,vec3(.04045)));}
float w(vec2 p){return .05*sin(p.x*.9+TIME*1.1)+.045*sin(p.y*1.2-TIME*.9)+.04*sin((p.x+p.y)*.5+TIME*.7);}
void vertex(){at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 // Flat facets on the move: the same split squares as the ground, three metres wide.
 vec2 q=at.xz/3.;vec2 i=floor(q);vec2 f=fract(q);
 vec2 a=i,b=i+vec2(1.,0.),c=f.x>f.y?i+vec2(1.,1.):i+vec2(0.,1.);if(f.x<=f.y)b=i+vec2(1.,1.);
 vec3 A=vec3(a.x,w(a*3.),a.y),B=vec3(b.x,w(b*3.),b.y),C=vec3(c.x,w(c*3.),c.y);
 vec3 n=normalize(cross(C-A,B-A));if(n.y<0.)n=-n;
 float away=length(at-CAMERA_POSITION_WORLD);
 n=normalize(mix(n,vec3(0.,1.,0.),smoothstep(60.,700.,away)));
 NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
 vec2 on=(at.xz+vec2(1552.,2168.)+2816.)/5632.;float deep=level-(texture(tall,on).r-28.);vec2 off=abs(on-.5);deep=mix(deep,14.,smoothstep(.492,.499,max(off.x,off.y)));
 ALBEDO=lin(mix(vec3(.43,.66,.64),vec3(.17,.38,.47),smoothstep(.2,6.,deep))+.03*fract(sin(dot(i,vec2(12.98,78.2)))*43758.5));
 vec2 bog=(at.xz+vec2(1552.,2168.)-vec2(-2027.,366.))/vec2(620.,395.);ALBEDO=mix(ALBEDO,lin(vec3(.36,.42,.27)),.85*(1.-smoothstep(.75,1.15,length(bog))));
 ROUGHNESS=.14;METALLIC=.1;SPECULAR=.7;
 ALPHA=mix(mix(.55,.93,smoothstep(.0,3.5,deep)),.98,pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.));
}"""
var rings=[]
var lake
var ground_mat

func grid(inner):
 var v=PackedVector3Array()
 var t=PackedInt32Array()
 var h=64
 var row=h*2+1
 for z in row: for x in row: v.append(Vector3(x-h,0,z-h))
 for z in row-1:
  for x in row-1:
   if inner and absi(x*2+1-h*2)<h-4 and absi(z*2+1-h*2)<h-4: continue
   var a=z*row+x
   if (x+z)%2==0: t.append_array([a,a+1,a+row+1,a,a+row+1,a+row])
   else: t.append_array([a,a+1,a+row,a+1,a+row+1,a+row])
 var arr=[]
 arr.resize(Mesh.ARRAY_MAX)
 arr[Mesh.ARRAY_VERTEX]=v
 arr[Mesh.ARRAY_INDEX]=t
 var m=ArrayMesh.new()
 m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
 return m

# The same picture for the field map, with water and roads drawn in.
func field_map(from):
 var out=from.duplicate()
 out.resize(2048,2048,Image.INTERPOLATE_CUBIC)
 var ink=func(line,wide,color):
  for i in line.size()-1:
   var a=Vector2(line[i][0],line[i][1])
   var b=Vector2(line[i+1][0],line[i+1][1])
   var n=int(a.distance_to(b)/4.)+1
   for k in n:
    var q=(a.lerp(b,float(k)/n)+Vector2(HALF,HALF))*1024./HALF
    out.fill_rect(Rect2i(int(q.x)-wide/2,int(q.y)-wide/2,wide,wide),color)
 ink.call(info.river,7,Color("4f8794"))
 ink.call(info.creek,5,Color("4f8794"))
 for s in info.streams: ink.call(s,3,Color("5f97a3"))
 for q in info.ponds:
  var c=(Vector2(q[0],q[1])+Vector2(HALF,HALF))*1024./HALF
  var d=int(q[2]*1024./HALF)
  for y in range(-d,d+1): out.fill_rect(Rect2i(int(c.x-sqrt(d*d-y*y)),int(c.y)+y,int(2*sqrt(d*d-y*y))+1,1),Color("4f8794"))
 for k in info.roads: ink.call(info.roads[k],6 if info.wide[k][1]>0 and info.wide[k][1]<3 else (5 if info.wide[k][0]>1.5 else 3),Color("3e4046") if info.wide[k][1]>0 else Color("d9b98a"))
 return out

func draw_ground():
 if not store.has("tall_tex"):
  store.tall_tex=ImageTexture.create_from_image(Image.create_from_data(N+1,N+1,false,Image.FORMAT_RF,store.bytes))
  store.hue_tex=ImageTexture.create_from_image(Image.create_from_data(N,N,false,Image.FORMAT_R8,hue))
  var far=Image.create_from_data(N/4,N/4,false,Image.FORMAT_RGB8,store.far)
  store.chart=ImageTexture.create_from_image(field_map(far))
  far.generate_mipmaps()
  store.far_tex=ImageTexture.create_from_image(far)
  store.erase("bytes")
 var shader=Shader.new()
 # Byte pictures read back as fractions, so turn them into numbers again.
 shader.code=GROUND.replace("usampler2D hue","sampler2D hue").replace("int(texelFetch(hue,iw,0).r)","int(round(texelFetch(hue,iw,0).r*255.))")
 var colors=PackedVector3Array()
 for k in 32:
  var c=Color(PAINT[mini(k,PAINT.size()-1)])
  colors.append(Vector3(c.r,c.g,c.b))
 var full=grid(false)
 var hollow=grid(true)
 rings=[]
 for k in 7:
  var n=MeshInstance3D.new()
  n.mesh=full if k==0 else hollow
  var m=ShaderMaterial.new()
  m.shader=shader
  m.set_shader_parameter("tall",store.tall_tex)
  m.set_shader_parameter("hue",store.hue_tex)
  m.set_shader_parameter("far",store.far_tex)
  m.set_shader_parameter("paint",colors)
  m.set_shader_parameter("cell",CELL*pow(2.,k))
  n.material_override=m
  n.custom_aabb=AABB(Vector3(-20000,-60,-20000),Vector3(40000,800,40000))
  n.set_meta("id","skyline")
  ctx.world.add_child(land().off(n))
  rings.append(n)
 lake=MeshInstance3D.new()
 lake.mesh=PlaneMesh.new()
 lake.mesh.size=Vector2(24000,24000)
 var m=ShaderMaterial.new()
 m.shader=Shader.new()
 m.shader.code=LAKE
 m.set_shader_parameter("tall",store.tall_tex)
 lake.material_override=m
 lake.position=Vector3(-OFF.x,WATER,-OFF.y)
 lake.set_meta("id","skyline")
 ctx.world.add_child(land().off(lake))

func follow_eye():
 var e=ctx.cam.global_position
 var shade=land().skin.get_shader_parameter("cover")
 var inner=Vector4.ZERO
 for k in rings.size():
  # Each ring sits on corners the next one has as well, and leaves out what the finer one covers.
  var step=CELL*pow(2.,k)*2.
  var s=Vector2(snappedf(e.x+OFF.x,step),snappedf(e.z+OFF.y,step))-OFF
  var m=rings[k].material_override
  m.set_shader_parameter("snap",s)
  m.set_shader_parameter("inner",inner)
  m.set_shader_parameter("eye",Vector2(e.x,e.z))
  m.set_shader_parameter("cover",shade if shade!=null else 0.)
  inner=Vector4(s.x,s.y,step*32.,0.)

# ---------------------------------------------------------------- trees, stones and solid ground

const KINDS=["pine0","pine1","pine2","birch0","birch1","birch2","dead","rock0","rock1","rock2","bush","oak0","oak1","giant0","giant1","cypress","burnt0","burnt1","juniper","redrock0","redrock1","mossrock","fern","thicket","hedge","drywall","fence","wallow","rooted","tracks","snowpine0","snowpine1","palm0"]
const ROCKS=[7,8,9,19,20,21]
const SOFT=[10,22,23,24,27,28,29]
const LONG={25:Vector2(1.6,.28),26:Vector2(1.3,.1)}   # walls and fences, half their size
const WIDTH={13:.2,14:.2,15:.2}      # how thick a trunk is for its size, .13 for the rest
const LOOK=[0,0,0,1,1,1,-1,-1,-1,-1,-1,2,2,3,3,2,-1,-1,-1,-1,-1,-1,-1,-1,4,-1,-1,-1,-1,-1,5,5,-1]    # which plain tree stands in for it far away
const BLOCK=4            # chunks along one edge of a far block
const FAR=5              # blocks with plain trees around the eye
var leaves={}            # chunk -> node with its trees
var solid={}             # chunk -> [bodies, pads by 8 m cell]
var turf={}
var tarmac={}
var woods={}             # block -> node with plain trees
var jobs={}              # what is being made -> task
var made=[]
var gate=Mutex.new()
var eye_chunk=Vector2i(-99,-99)
var rock_tris=[]
var trunk_tris
var plain=[]
var plain_mat
var chunk_time=0.

func chunk_of(p): return Vector2i(clampi(int((p.x+OFF.x+HALF)/CHUNK),0,SIDE-1),clampi(int((p.z+OFF.y+HALF)/CHUNK),0,SIDE-1))
func apart(a,b): return maxi(absi(a.x-b.x),absi(a.y-b.y))

# One plant or stone: where, which kind, how big, which way it faces.
func thing(i):
 var b=i*8
 var p=Vector3(green.decode_u16(b)/8.-HALF-OFF.x,0,green.decode_u16(b+2)/8.-HALF-OFF.y)
 p.y=soil(p)-.05
 var raw=green.decode_u16(b+4)
 # Things that lie along a line carry their heading in the upper half.
 return [p,raw&255,green.decode_u16(b+6)/8192.,((raw>>8)-1)/254.9*TAU if raw>255 else fmod(i*2.399,TAU)]

func grow(key):
 var rows={}
 var c=key.y*SIDE+key.x
 for i in range(first[c],first[c+1]):
  var t=thing(i)
  if not rows.has(t[1]): rows[t[1]]=PackedFloat32Array()
  rows[t[1]].append_array(row12(t) if t[1]<27 or t[1]>29 else row_flat(t))
 return rows

# Mud and tracks lie on the slope.
func row_flat(t):
 var g=steepness(t[0])
 var n=Vector3(-g.x,1.,-g.y).normalized()
 var b=Basis(Quaternion(Vector3.UP,n))*Basis(Vector3.UP,t[3])
 b=b.scaled_local(Vector3.ONE*t[2])
 return PackedFloat32Array([b.x.x,b.y.x,b.z.x,t[0].x,b.x.y,b.y.y,b.z.y,t[0].y+.05,b.x.z,b.y.z,b.z.z,t[0].z])

func row12(t):
 var s=t[2]
 var c=cos(t[3])*s
 var n=sin(t[3])*s
 return PackedFloat32Array([c,0.,n,t[0].x,0.,s,0.,t[0].y,-n,0.,c,t[0].z])

# The ground of one chunk as something to fall on, with trunks and stones, and
# circles to walk around.
func harden(key):
 var low=Vector3(key.x*CHUNK-HALF-OFF.x,0,key.y*CHUNK-HALF-OFF.y)
 var faces=PackedVector3Array()
 faces.resize(32*32*6)
 var n=0
 var gx=key.x*32
 var gz=key.y*32
 for z in 32:
  for x in 32:
   var i=(gz+z)*(N+1)+gx+x
   var a=low+Vector3(x*CELL,tall[i]-LEVEL,z*CELL)
   var b=low+Vector3((x+1)*CELL,tall[i+1]-LEVEL,z*CELL)
   var c=low+Vector3((x+1)*CELL,tall[i+N+2]-LEVEL,(z+1)*CELL)
   var d=low+Vector3(x*CELL,tall[i+N+1]-LEVEL,(z+1)*CELL)
   var q=[a,b,c,a,c,d] if (gx+x+gz+z)%2==0 else [a,b,d,b,c,d]
   for k in 6: faces[n+k]=q[k]
   n+=6
 var wood=PackedVector3Array()
 var stone=PackedVector3Array()
 var mine=PackedVector3Array()
 var cells={}
 var rings={}
 var at=key.y*SIDE+key.x
 for i in range(first[at],first[at+1]):
  var t=thing(i)
  if t[1]==24:
   # A hedge gives to a bullet, not to you.
   mine.append_array(Transform3D(Basis(Vector3.UP,t[3]).scaled(Vector3.ONE*t[2]),t[0])*land().lib.get("hedge_far",land().lib.hedge)[0].tris)
  if t[1] in SOFT: continue
  if LONG.has(t[1]):
   var lay=Transform3D(Basis(Vector3.UP,t[3]).scaled(Vector3.ONE*t[2]),t[0])
   var part=lay*land().lib[KINDS[t[1]]][0].tris
   if t[1]==25: stone.append_array(part)
   else: wood.append_array(part)
   var h=LONG[t[1]]
   var lid_=lay.origin.y+peak(KINDS[t[1]])*t[2]
   into(cells,[Vector2(t[0].x,t[0].z),h.length()*t[2],lay.affine_inverse(),lay,Vector2.ZERO,h],h.length()*t[2]+1.6)
   for u in [-.66,0.,.66]:
    var at2=lay*Vector3(u*h.x,0,0)
    into(rings,[Vector2(at2.x,at2.z),.45 if t[1]==25 else .2,lid_],.5)
   continue
  var rock=t[1] in ROCKS
  var r=.43*t[2] if rock else maxf(.16,WIDTH.get(t[1],.13)*t[2])
  if rock and t[2]<.45: continue
  var xf=Transform3D(Basis(Vector3.UP,t[3]).scaled(Vector3.ONE*t[2]),t[0])
  if rock: stone.append_array(xf*rock_tris[t[1]])
  else: wood.append_array(xf*trunk_of.get(t[1],trunk_tris))
  var pad=[Vector2(t[0].x,t[0].z),r]
  var far=r+1.6
  into(cells,pad,far)
  into(rings,pad+[t[0].y+peak_of(rock_tris[t[1]],"rock%d"%t[1])*t[2]] if rock else pad,far)
 var metal=PackedVector3Array()
 var soft=PackedVector3Array()
 wood.append_array(baked.get(key,PackedVector3Array()))
 for q in boards.get(key,[]):
  for f in cube(q[1],Color.WHITE): wood.append_array(PackedVector3Array([q[0]*f[0],q[0]*f[1],q[0]*f[2]]))
 for q in around_here.get(key,[]): hard_trim(q,mine)
 for q in around_here.get(key,[]): build_in(q,{"wood":wood,"stone":stone,"metal":metal,"dirt":soft,"glass":stone},cells,rings)
 return [faces,wood,stone,metal,soft,cells,rings,mine]

# Railings, chairs and window bars stop you, though no bullet.
func hard_trim(q,mine):
 for part in land().lib[q[0]]:
  if part.name=="trim": mine.append_array(q[1]*part.tris)

func into(cells,pad,far):
 for cx in range(floori((pad[0].x-far)/8.),floori((pad[0].x+far)/8.)+1):
  for cz in range(floori((pad[0].y-far)/8.),floori((pad[0].y+far)/8.)+1):
   var k=Vector2i(cx,cz)
   if not cells.has(k): cells[k]=[]
   cells[k].append(pad)

# ---------------------------------------------------------------- what stands around by the hundreds

# Buildings, wrecks, rails and all the rest come from the file. They are drawn in
# batches and only get solid where somebody is.
const FREE=["fr_hole","fr_flag0","fr_flag1","kn_lantern","kn_net","wt_weed","chair"]
const THIN={"wt_lamp":.12,"ic_lamp":.35,"tr_lamp":.1,"sw_lamp":.12,"vi_lamp":.12,"hl_torch":.14,"cactus0":.35,"cactus1":.35,"mega0":3.,"mega1":3.,"streetlamp":.16,"mailbox":.2,"barrel":.32,"lantern":.1}
var around_here={}       # chunk -> [[model, transform, walls, what it is made of]]
# Everything out here knows where the sun is and which hills stand in front of it.
func sun_to_all():
 var L=land().lights
 var list=[land().skin,land().near_skin,land().living,grass_mat,plain_mat]
 list.append_array(land().coats.values())
 for n in rings: list.append(n.material_override)
 if not is_instance_valid(shade_view): hill_shade()
 if L.toward.distance_to(shaded)>.003:
  shaded=L.toward
  shade_rect.material.set_shader_parameter("toward",shaded)
  shade_view.render_target_update_mode=SubViewport.UPDATE_ONCE
 for m in list:
  if m==null or m.get_meta("shade",0)==shade_view.get_instance_id(): continue
  m.set_shader_parameter("hills",1.)
  m.set_shader_parameter("shade_map",shade_view.get_texture())
  m.set_meta("shade",shade_view.get_instance_id())

# Which ground the hills keep the sun from, as one small picture from above. It is
# drawn again only when the sun has moved a little.
var shade_view
var shade_rect
var shaded=Vector3.ZERO
func hill_shade():
 shade_view=SubViewport.new()
 shade_view.size=Vector2i(1024,1024)
 shade_view.disable_3d=true
 shade_rect=ColorRect.new()
 shade_rect.size=Vector2(1024,1024)
 var m=ShaderMaterial.new()
 m.shader=Shader.new()
 m.shader.code="""shader_type canvas_item;
render_mode unshaded;
uniform sampler2D tall:filter_linear,repeat_disable;uniform vec3 toward=vec3(0.,1.,0.);
void fragment(){
 vec3 p=vec3(UV.x*5632.,texture(tall,UV).r+1.5,UV.y*5632.);
 float s=1.,t=22.;
 if(toward.y<.75)for(int i=0;i<26;i++){
  vec3 q=p+toward*t;
  if(q.y>420.||q.x<0.||q.z<0.||q.x>5632.||q.z>5632.)break;
  s=min(s,.5+(q.y-textureLod(tall,q.xz/5632.,0.).r)/(t*.05+3.));
  t*=1.2;
 }
 s=clamp(s,0.,1.);
 COLOR=vec4(s,s,s,1.);
}"""
 m.set_shader_parameter("tall",store.tall_tex)
 shade_rect.material=m
 shade_view.add_child(shade_rect)
 ctx.world.add_child(shade_view)
 shaded=Vector3.ZERO
const RUST=["car0","car1","car2","car3","car4","tank","engine","boxcar0","boxcar1","container0","container1","container2","fuselage","tail","wing","watertower","pylon","radio","ferris","crane","digger","conveyor","tractor","liftpost","chair","barrel","hangar","trailer0","trailer1"]
func worn(id):
 if id in RUST: return land().coat(7)
 var k=id.substr(0,4)
 if k in ["shop","flat","chur","ruin","park","moti","tall"]: return land().coat(1)
 if k in ["hous","skil","sawm"]: return land().coat(2)
 if k in ["stil","shac","cabi","logp","logs","fenc","benc","crat","sawb","stal"]: return land().coat(3)
 if k in ["hood","arch"]: return land().coat(8)
 if k in ["mono","rubb","bush"]: return land().coat(4)
 k=id.substr(0,3)
 if k in ["wt_","kn_","fr_","tr_","sw_","vi_","hl_","meg"]: return land().coat(3) if not id.begins_with("mega") else land().coat(4)
 if id=="dam": return land().coat(1)
 return land().coat(0)

func set_scene():
 around_here={}
 var L=land()
 var batches={}
 var made_of={}
 for q in info.props:
  var id=info.ids[int(q[0])]
  if not L.lib.has(id): continue
  # The old shop fronts look the other way from everything else.
  var turn=PI if id.begins_with("shop") or id.begins_with("flat") else 0.
  var set=Basis(Vector3.UP,q[4]+turn).scaled(Vector3.ONE*q[5])
  if q.size()>6: set=Basis(Quaternion(Vector3.UP,Vector3(q[6],1.,q[7]).normalized()))*set
  var xf=Transform3D(set,Vector3(q[1]-OFF.x,q[2]-LEVEL,q[3]-OFF.y))
  var box=L.lib[id][0].box
  if L.lib[id][0].name!="body" or not L.lib[id].any(func(row): return row.name in ["trim","leaf"]):
   for row in L.lib[id].slice(1): box=box.merge(row.box)
  var tall_by=maxf(box.size.y,maxf(box.size.x,box.size.z))*q[5]
  var far=5000. if tall_by>20. else (2600. if tall_by>11. else (1100. if tall_by>3.6 else 380.))
  var side=1024. if far>2000. else (512. if far>1000. else 256.)
  var key=[id,far,Vector2i(floori(xf.origin.x/side),floori(xf.origin.z/side))]
  if not batches.has(key): batches[key]=[]
  batches[key].append(xf)
  if not made_of.has(id): made_of[id]=MADE.get(id,ctx.sound.stuff(id))
  if id in FREE:
   if id.begins_with("kn_") or id=="fire": extras(id,xf)
   continue
  var c=chunk_of(xf.origin)
  if not around_here.has(c): around_here[c]=[]
  var walls=[]
  if not THIN.has(id):
   if info.walls.has(id):
    for w in info.walls[id]: walls.append([Vector2(w[0],w[1]),Vector2(w[2],w[3])]+w.slice(4))
   else:
    var m=box.get_center()
    walls.append([Vector2(m.x,m.z),Vector2(box.size.x,box.size.z)*.47])
  around_here[c].append([id,xf,walls,made_of[id]])
  extras(id,xf)
 for key in batches:
  var list=batches[key]
  var middle=Vector3.ZERO
  for xf in list: middle+=xf.origin/list.size()
  for part in L.lib[key[0]]+L.lib.get(key[0]+"+",[]):
   if L.lib.has(key[0]+"_far"):
    fine_print(part,list,worn(key[0]),100.)
    fine_print(L.lib[key[0]+"_far"][0],list,worn(key[0]),1100.,100.)
    continue
   if part.name in ["trim","leaf"] and key[1]>400.:
    if key[0]=="dam" or key[0].begins_with("mega"):
     fine_print(part,list,L.coat(4) if part.name=="leaf" else worn(key[0]),900.)
     continue
    fine_print(part,list,L.coat(4) if part.name=="leaf" else worn(key[0]),185. if part.name=="trim" else 130.)
    continue
   var m=MultiMesh.new()
   m.transform_format=MultiMesh.TRANSFORM_3D
   m.mesh=part.mesh
   m.instance_count=list.size()
   for i in list.size(): m.set_instance_transform(i,Transform3D(list[i].basis,list[i].origin-middle))
   var n=MultiMeshInstance3D.new()
   n.multimesh=m
   n.material_override=L.coat(4) if part.name=="leaf" else worn(key[0])
   ctx.world.add_child(L.lights.fixed_part(n))
   n.position=middle
   if key[1]<3000.: n.visibility_range_end=key[1]+({2600.:600.,1100.:300.,380.:160.}[key[1]])

const MADE={"dam":"stone","fr_trade":"wood","fr_smoke":"wood","fr_sleds":"wood","fr_hut":"wood","fr_ship":"wood","fr_tow":"wood","fr_rope":"wood","fr_flag0":"wood","fr_flag1":"wood","fr_wall":"stone","fr_stair":"stone","fr_bast":"stone","fr_gate":"stone","fr_lakegate":"stone","fr_hall":"stone","fr_igloo0":"stone","fr_igloo1":"stone","fr_igloo2":"stone","fr_spike0":"stone","fr_spike1":"stone","fr_spike2":"stone","fr_serac0":"stone","fr_serac1":"stone","fr_serac2":"stone","fr_fall":"stone","fr_drift":"dirt","fr_jump":"dirt","mega_h":"wood","mega_s":"wood","kn_deck":"wood","kn_decks":"wood","kn_main":"wood","kn_spiral":"wood","kn_tavern":"wood","kn_rail":"wood","kn_home0":"wood","kn_home1":"wood","kn_home2":"wood","kn_shop":"wood","kn_work":"wood","kn_mush":"wood","kn_hoist":"wood","kn_lift":"wood","kn_br_l0":"wood","kn_br_l3":"wood","kn_br_s0":"wood","kn_br_s3":"wood","wt_saloon":"wood","wt_bank":"wood","wt_sheriff":"wood","wt_store":"wood","wt_hotel":"wood","wt_barber":"wood","wt_coffin":"wood","wt_house":"wood","wt_gun":"wood","wt_livery":"wood","wt_smith":"wood","wt_chapel":"wood","wt_tank":"wood","wt_gate":"wood","wt_gallows":"wood","wt_hitch":"wood","wt_wagon":"wood","wt_stage":"wood","wt_lamp":"wood","cactus0":"dirt","cactus1":"dirt","ic_igloo0":"dirt","ic_igloo1":"dirt","ic_hall":"dirt","ic_wall":"dirt","ic_man":"dirt","ic_gate":"stone","ic_tower":"stone","ic_hog":"stone","ic_sled":"wood","ic_rack":"wood","ic_shelter":"wood","mega0":"wood","mega1":"wood","tr_deck":"wood","tr_bridge":"wood","tr_hut0":"wood","tr_hut1":"wood","tr_hut2":"wood","tr_shop":"wood","tr_nest":"wood","tr_ladder16":"wood","tr_ladder10":"wood","tr_lamp":"wood","tr_sign":"wood","sw_walk":"wood","sw_plat":"wood","sw_hut0":"wood","sw_hut1":"wood","sw_bait":"wood","sw_bar":"wood","sw_boat":"wood","sw_traps":"wood","sw_net":"wood","sw_lamp":"wood","sw_gate":"wood","vi_cart":"wood","vi_sign":"wood","vi_hall":"wood","hl_mead":"wood","hl_long0":"wood","hl_long1":"wood","hl_wall":"wood","hl_gate":"wood","hl_tower":"wood","hl_ship":"wood","hl_torch":"wood","hl_rack":"wood","tank":"metal","hangar":"metal","engine":"metal","boxcar0":"metal","boxcar1":"metal","container0":"metal","container1":"metal","container2":"metal","pylon":"metal","radio":"metal","watertower":"metal","ferris":"metal","carousel":"wood","fuselage":"metal","wing":"metal","tail":"metal","digger":"metal","conveyor":"metal","liftpost":"metal","turbine":"metal","trailer0":"metal","trailer1":"metal","diner":"metal","stilt":"wood","sawmill":"wood","logstack":"wood","house0":"wood","house1":"wood","house2":"wood","house3":"wood","skilodge":"wood","boat":"wood","billboard0":"wood","billboard1":"wood","sandbags":"dirt","bushwall":"dirt","tentbig":"dirt"}

# The power never quite went out in town. One lamp in three still burns, some badly.
var flicker=[]
var bulb_mat
func street_lamp(xf):
 var luck=fposmod(xf.origin.x*5.37+xf.origin.z*2.91,1.)
 if luck>.34: return
 var box=land().lib.streetlamp[0].box
 var tris=land().lib.streetlamp[0].mesh.get_faces()
 # The lamp hangs at the far end of the arm.
 var tip=Vector3.ZERO
 for p in tris: if p.y>box.end.y*.72 and Vector2(p.x,p.z).length()>Vector2(tip.x,tip.z).length(): tip=p
 tip=Vector3(tip.x*.82,tip.y-.12,tip.z*.82)
 var at=xf*tip
 var color="ffc07a" if luck<.25 else "cfe4ff"
 var L=land().lights
 var n=L.cone(at,at+Vector3.DOWN,color,20.,64.,34.,false)
 n.light_volumetric_fog_energy=3.
 n.spot_attenuation=.9
 n.distance_fade_begin=230.
 n.distance_fade_length=60.
 if luck<.05: flicker.append([L.lamps.back(),34.,1.,xf.origin.x])
 if bulb_mat==null:
  bulb_mat=StandardMaterial3D.new()
  bulb_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  bulb_mat.albedo_color=Color(0,0,0)
 var b=MeshInstance3D.new()
 b.mesh=SphereMesh.new()
 b.mesh.radius=.13
 b.mesh.height=.2
 b.mesh.radial_segments=8
 b.mesh.rings=4
 b.material_override=bulb_mat
 ctx.world.add_child(land().off(b))
 b.position=at
 b.visibility_range_end=900.

func burn():
 var on=smoothstep(.35,.8,land().lights.turn)
 if bulb_mat: bulb_mat.albedo_color=Color(.25,.24,.2).lerp(Color(5.,3.6,2.),on)
 for k in flicker:
  var s=ctx.elapsed+k[3]
  # Fires breathe, bad lamps cut out.
  k[0][1]=k[1]*(1.+k[2]*.5*(sin(s*9.)*.5+sin(s*14.3)*.5)) if k[2]<.9 else k[1]*(0. if sin(s*.9)+sin(s*2.7)+.5*sin(s*31.)>1.25 else 1.)

# It always snows a little in the peaks: flakes that wrap around whoever looks.
var flakes
var snowing=0.
func snowfall(dt):
 var on=1. if paint_at(ctx.origin)==9 and area_at(ctx.origin) in [3,16,18] else 0.
 snowing=move_toward(snowing,on,dt*.35)
 if not is_instance_valid(flakes):
  if snowing<=0.: return
  var many_=MultiMesh.new()
  many_.transform_format=MultiMesh.TRANSFORM_3D
  many_.use_custom_data=true
  var quad=QuadMesh.new()
  quad.size=Vector2.ONE*.07
  many_.mesh=quad
  many_.instance_count=1400
  var r=RandomNumberGenerator.new()
  for i in 1400:
   many_.set_instance_transform(i,Transform3D.IDENTITY)
   many_.set_instance_custom_data(i,Color(r.randf(),r.randf(),r.randf(),r.randf()))
  flakes=MultiMeshInstance3D.new()
  flakes.multimesh=many_
  flakes.custom_aabb=AABB(Vector3(-9000,-500,-9000),Vector3(18000,1500,18000))
  var m=ShaderMaterial.new()
  m.shader=Shader.new()
  m.shader.code="""shader_type spatial;
render_mode unshaded,shadows_disabled,cull_disabled,depth_draw_never;
uniform float much=0.;uniform vec3 tint=vec3(1.);varying float a;
void vertex(){
 vec3 box=vec3(36.,18.,36.);vec3 p=INSTANCE_CUSTOM.xyz*box;float s=INSTANCE_CUSTOM.w;
 p+=vec3(TIME*(.9+.5*s)+.5*sin(TIME*.8+s*40.),-TIME*(1.1+.8*s),TIME*.35+.5*cos(TIME*.7+s*31.));
 vec3 c=CAMERA_POSITION_WORLD;p=mod(p-c+box*.5,box)-box*.5;
 a=step(s,much)*(1.-smoothstep(9.,17.,length(p)))*smoothstep(.5,1.5,length(p));
 vec3 v=(VIEW_MATRIX*vec4(c+p,1.)).xyz+vec3(VERTEX.xy*(.5+.7*s),0.);
 POSITION=PROJECTION_MATRIX*vec4(v,1.);
}
void fragment(){vec2 q=UV-.5;ALBEDO=tint;ALPHA=a*.85*smoothstep(.5,.25,length(q));}"""
  flakes.material_override=m
  ctx.world.add_child(land().off(flakes))
 flakes.visible=snowing>0. and (frost==null or frost.roof<.5)
 var day=clampf(1.-land().lights.turn,.0,1.)
 flakes.material_override.set_shader_parameter("much",snowing)
 flakes.material_override.set_shader_parameter("tint",Vector3(.07,.09,.13).lerp(Vector3(.95,.97,1.),day))

# Places to climb up to.
func lamp_at(at,color,far,power):
 var n=land().lights.omni(at,color,far,power)
 n.distance_fade_begin=150.
 n.distance_fade_length=50.

func knot_lamp(at,color,far,power):
 lamp_at(at,color,far,power)
 land().lights.lamps.back()[0].distance_fade_begin=75.
 land().lights.lamps.back()[0].light_volumetric_fog_energy=.5

func extras(id,xf):
 var yaw=xf.basis.get_euler().y
 var y=xf.origin.y
 for r in info.floors.get(id,[]):
  match r[0]:
   "deck": add_deck(xf*Vector3(r[1],0,r[2]),yaw+(r[6] if r.size()>6 else 0.),Vector2(r[3],r[4]),y+r[5])
   "ramp": add_ramp(xf*Vector3(r[1],0,r[2]),yaw+(r[7] if r.size()>7 else 0.),Vector2(r[3],r[4]),y+r[5],y+r[6])
   "lamp":
    lamp_at(xf*Vector3(r[1],r[2],r[3]),r[4],r[5],r[6])
    var lamp=land().lights.lamps.back()[0]
    lamp.distance_fade_begin=30.
    lamp.distance_fade_length=12.
    lamp.light_volumetric_fog_energy=0.
    land().lights.always.append(lamp)
   "ladder": ladders.append([xf*Vector3(r[1],r[2],r[3]),xf*Vector3(r[4],r[5],r[6])])
 match id:
  "tr_deck":
   # Twelve corners are three oblong floors laid over each other.
   for k in 6: add_deck(xf.origin,yaw+k*PI/6.,Vector2(9.15,2.6),y)
  "tr_bridge": add_deck(xf.origin,yaw,Vector2(1.05,8.3),y)
  "tr_nest": for k in 4: add_deck(xf.origin,yaw+k*PI/4.,Vector2(5.3,2.3),y)
  "sw_walk": add_deck(xf.origin,yaw,Vector2(1.2,5.1),y)
  "sw_plat": add_deck(xf.origin,yaw,Vector2(5.05,5.05),y)
  "sw_hut0","sw_hut1","sw_bait","sw_bar":
   var b={"sw_hut0":Vector2(3.3,3.5),"sw_hut1":Vector2(3.,3.3),"sw_bait":Vector2(3.6,3.6),"sw_bar":Vector2(4.8,4.3)}[id]
   add_deck(xf*Vector3(0,0,-.9),yaw,b,y)
   lamp_at(xf*Vector3(0,2.2,-b.y-.4),"ffc06a",9.,1.6)
  "tr_ladder16","tr_ladder10":
   var foot=xf*Vector3(0,0,-.55)
   foot.y=soil(foot) if id=="tr_ladder16" else y
   ladders.append([foot,xf*Vector3(0,16. if id=="tr_ladder16" else 10.,1.1)])
  "wt_lamp": lamp_at(xf*Vector3(.6,2.4,0),"ffb55a",13.,2.4)
  "ic_lamp": lamp_at(xf*Vector3(0,1.9,0),"ffc070",11.,1.8)
  "tr_lamp": knot_lamp(xf*Vector3(.45,1.8,0),"ffb860",15.,5.)
  "kn_lantern": knot_lamp(xf*Vector3(0,-1.2,0),"ffb050",26.,7.)
  "kn_caps0","kn_caps1","kn_caps2":
   knot_lamp(xf*Vector3(0,.95,0),{"kn_caps0":"4fe8c8","kn_caps1":"6fc8f8","kn_caps2":"b08cf8"}[id],11.,3.4)
   land().lights.lamps.back()[0].distance_fade_begin=55.
  "sw_lamp": lamp_at(xf*Vector3(.7,1.8,0),"b8ff8a",12.,1.9)
  "vi_lamp": lamp_at(xf*Vector3(0,3.1,0),"ffd08a",14.,2.2)
  "hl_torch":
   lamp_at(xf*Vector3(0,2.9,0),"ff8c3a",13.,2.4)
   flicker.append([land().lights.lamps.back(),2.4,.35,xf.origin.x])
  "ic_hall","hl_mead":
   lamp_at(xf*Vector3(0,2.2,0),"ff9a4a",17.,3.2)
   flicker.append([land().lights.lamps.back(),3.2,.3,xf.origin.x])
  "wt_smith": lamp_at(xf*Vector3(-1.9,1.9,1.),"ff7a2e",9.,2.2)
  "dam":
   for a in [-.75,-.25,.25,.75]: lamp_at(xf*Vector3(sin(a)*77.,5.,-cos(a)*77.),"ffdf9a",22.,3.)
  "streetlamp":
   street_lamp(xf)
  "fire":
   if fposmod(xf.origin.x*7.31+xf.origin.z*3.17,1.)<.55 or xf.origin.z<-4150. and absf(xf.origin.x+220.)<120.:
    var blaze=land().off(land().piece("flame",ctx.world))
    blaze.position=xf.origin+Vector3.UP*.1
    blaze.visibility_range_end=500.
    var n=land().lights.omni(xf.origin+Vector3.UP*.9,"ff8c3a",15.,2.6)
    n.distance_fade_begin=260.
    n.distance_fade_length=60.
    flicker.append([land().lights.lamps.back(),2.6,.35,xf.origin.x])
  "watertower":
   var top=xf.origin.y+17.05
   add_deck(xf.origin,yaw,Vector2(5.,5.),top)
   var foot=xf*Vector3(0,0,-6.3)
   foot.y=soil(foot)
   ladders.append([foot,xf*Vector3(0,17.05,-4.9)])
  "parking":
   for k in 3: add_deck(xf.origin,yaw,Vector2(17.,11.),xf.origin.y+3.3+k*3.2)
   for k in 3:
    var a=xf*Vector3(-17.7 if k==0 else -16.4,3.2*k+.1,3.4*k-3.)
    if k==0: a.y=soil(a)
    ladders.append([a,xf*Vector3(-16.4,3.3+k*3.2,3.4*k-3.)])
  "stilt":
   add_deck(xf.origin,yaw,Vector2(4.,3.75),xf.origin.y+2.13)
   var foot=xf*Vector3(-4.8,0,0)
   foot.y=maxf(soil(foot),water_level(foot)-SWIM)
   ladders.append([foot,xf*Vector3(-3.4,2.13,0)])

# Frames, ivy and such: a block at a time, only near you, and without shadows.
func fine_print(part,list,mat,far,near=0.):
 var blocks={}
 for xf in list:
  var k=Vector2i(floori(xf.origin.x/64.),floori(xf.origin.z/64.))
  if not blocks.has(k): blocks[k]=[]
  blocks[k].append(xf)
 for k in blocks:
  var middle=Vector3.ZERO
  for xf in blocks[k]: middle+=xf.origin/blocks[k].size()
  var m=MultiMesh.new()
  m.transform_format=MultiMesh.TRANSFORM_3D
  m.mesh=part.mesh
  m.instance_count=blocks[k].size()
  for i in blocks[k].size(): m.set_instance_transform(i,Transform3D(blocks[k][i].basis,blocks[k][i].origin-middle))
  var n=MultiMeshInstance3D.new()
  n.multimesh=m
  n.material_override=mat
  n.visibility_range_end=far
  n.visibility_range_end_margin=10.
  n.visibility_range_begin=near
  n.visibility_range_begin_margin=10. if near>0. else 0.
  ctx.world.add_child(land().off(n))
  n.position=middle

var peaks={}
func peak_of(tris,key):
 if not peaks.has(key):
  var y=0.
  for v in tris: y=maxf(y,v.y)
  peaks[key]=y
 return peaks[key]
func peak(id):
 if peaks.has(id): return peaks[id]
 var y=0.
 for part in land().lib[id]: if part.name!="leaf": y=maxf(y,part.box.end.y)
 peaks[id]=y
 return y

func build_in(q,sorts,cells,rings):
 var xf=q[1]
 for part in land().lib.get(q[0]+"_far",land().lib[q[0]]):
  if not part.name in ["trim","leaf"]: sorts[q[3]].append_array(xf*part.tris)
 var flat=Vector2(xf.origin.x,xf.origin.z)
 var size=xf.basis.x.length()
 if THIN.has(q[0]):
  var pad=[flat,THIN[q[0]]*size]
  if xf.origin.y-soil(xf.origin)>1.6:
   into(cells,[flat,pad[1],xf.origin.y],pad[1]+1.6)
   return
  into(cells,pad,pad[1]+1.6)
  into(rings,pad+[xf.origin.y+peak(q[0])*size],pad[1]+1.6)
  return
 # What hangs in the trees or stands on piles is only in the way of people up there.
 var up=xf.origin.y-soil(xf.origin)>1.6 and not q[0] in ["dam","watertower"]
 var back=xf.affine_inverse()
 for w in q[2]:
  # A piece of a round wall stands turned.
  var own=xf if w.size()<5 else xf*Transform3D(Basis(Vector3.UP,w[4]),Vector3(w[0].x,0,w[0].y))
  if w.size()>4: w=[Vector2.ZERO,w[1],w[2],w[3]]
  var flat_=Vector2(own.origin.x,own.origin.z)
  var far=(w[0].abs()+w[1]).length()*size
  # Some walls and furniture only stand on one floor.
  into(cells,[flat_,far,back if own==xf else own.affine_inverse(),own,w[0],w[1]]+([xf.origin.y+w[2]*size,xf.origin.y+w[3]*size] if w.size()>2 else ([xf.origin.y] if up else [])),far+1.6)
  if up or w.size()>2 and w[2]>1.: continue
  var step=.55/size
  var nx=maxi(1,ceili(w[1].x*2./step))
  var nz=maxi(1,ceili(w[1].y*2./step))
  for i in nx+1:
   for j in nz+1:
    if i>0 and i<nx and j>0 and j<nz: continue
    var p=own*Vector3(w[0].x-w[1].x+w[1].x*2.*i/nx,0,w[0].y-w[1].y+w[1].y*2.*j/nz)
    into(rings,[Vector2(p.x,p.z),.15,xf.origin.y+(minf(w[3],peak(q[0])) if w.size()>3 else peak(q[0]))*size],.2)

# ---------------------------------------------------------------- grass

# Tall grass, flowers and reeds in squares of 32 metres around the eye. They bend in
# the wind, lean away from whoever walks through and take the colour of the ground.
const TILE=32.
const TILES=3            # squares each way
var thick=1.             # how much of it, from the graphics setting
var grass_mat
func ready_grass():
 grass_mat=ShaderMaterial.new()
 grass_mat.shader=Shader.new()
 grass_mat.shader.code="""shader_type spatial;
render_mode cull_disabled,shadows_disabled;
uniform vec3 who;uniform float reach=100.;uniform float cover=0.;
varying vec3 tint;varying float up;varying float sunny;
uniform sampler2D shade_map:filter_linear,repeat_disable,hint_default_white;uniform float hills=0.;
float behind(vec3 p){return hills<.5?1.:textureLod(shade_map,(p.xz+vec2(1552.,2168.)+2816.)/5632.,0.).r;}
vec3 lin(vec3 c){return mix(pow((c+.055)/1.055,vec3(2.4)),c/12.92,lessThan(c,vec3(.04045)));}
float cloud(vec2 p){
 p=p*.021+TIME*vec2(.012,.007);
 float a=sin(p.x*2.1+1.7*sin(p.y*1.3))+sin(p.y*2.7+1.9*sin(p.x*1.1+2.))+.6*sin((p.x+p.y)*3.9);
 return smoothstep(.15,.95,a);
}
void vertex(){
 vec3 root=MODEL_MATRIX[3].xyz;
 float near=1.-smoothstep(reach*.72,reach,length(root.xz-CAMERA_POSITION_WORLD.xz));
 VERTEX*=max(near,.001);
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 up=clamp(p.y-root.y,0.,2.);
 float gust=sin(p.x*.11+TIME*1.3+sin(p.z*.07+TIME*.4)*2.);
 vec2 bend=vec2(.8,.45)*(.10+.14*gust)+vec2(sin(TIME*3.1+root.x*2.),cos(TIME*2.7+root.z*2.))*.035;
 vec2 off=root.xz-who.xz;float d=length(off);
 bend+=off/max(d,.05)*.9*(1.-smoothstep(.2,1.3,d))*step(abs(root.y-who.y),2.);
 p.xz+=bend*up*up*.9;p.y-=dot(bend,bend)*up*.35;
 VERTEX=(inverse(MODEL_MATRIX)*vec4(p,1.)).xyz;
 // Petals keep their own colour, blades take the one of the ground and get lighter at the tip.
 vec3 g=INSTANCE_CUSTOM.rgb*COLOR.rgb*(.78+.42*clamp(up*1.3,0.,1.));
 sunny=behind(root);tint=mix(COLOR.rgb,g,step(.5,COLOR.a))*mix(vec3(.54,.59,.66),vec3(1.),sunny)*(1.-cover*cloud(root.xz-root.y*vec2(.9,.6)));
 NORMAL=normalize((inverse(mat3(MODEL_MATRIX))*vec3(NORMAL.x*.25,1.,NORMAL.z*.25)));
}
void fragment(){ALBEDO=lin(tint);ROUGHNESS=.95;SPECULAR=.08;BACKLIGHT=lin(tint)*.95*sunny;if(!FRONT_FACING)NORMAL=-NORMAL;}"""

func tile_of(p): return Vector2i(floori((p.x+OFF.x+HALF)/TILE),floori((p.z+OFF.y+HALF)/TILE))

const DRY=Color("d9b866")
func mow(key):
 var r=RandomNumberGenerator.new()
 r.seed=key.x*977+key.y*31
 var low=Vector3(key.x*TILE-HALF-OFF.x,0,key.y*TILE-HALF-OFF.y)
 var out={}
 for i in int(1250*thick):
  var p=low+Vector3(r.randf()*TILE,0,r.randf()*TILE)
  var luck=r.randf()
  var size=r.randf_range(.75,1.3)
  var turn=r.randf()*TAU
  var shade=r.randf_range(.93,1.09)
  if p.z>-12. and p.z<9. and absf(p.x)<12. or absf(p.x+18.)<8. and absf(p.z+3.)<8.: continue
  # Look a step aside, so patches have ragged edges.
  var what=cover_at(p+Vector3(r.randf_range(-2.4,2.4),0,r.randf_range(-2.4,2.4)))
  if what==0: continue
  var id="lawn"
  var tone=null
  match what:
   1: if luck>.7: continue
   2:
    id="tallgrass"
    size*=.55+.75*(.5+.5*sin(p.x*.13+2.*sin(p.z*.09)))
   3,4,5,6:
    if luck<.45: id="bloom%d"%(what-3)
    else:
     id="tallgrass"
     size*=.55
   7:
    if luck>.16: continue
    id="reed"
   8:
    id="tallgrass"
    tone=DRY
    size*=.8
   9:
    if luck>.34: continue
    if luck<.10: id="fern"
   10:
    if luck>.6: continue
    if luck<.33: id="bloom0"
  var ground=paint_at(p)
  if ground in [18,19] or id!="reed" and soil(p)<water_level(p)+.15: continue
  if id!="reed" and not on_lane(p): continue
  p.y=soil(p)-.03
  var c=(tone if tone else Color(PAINT[ground]))*shade
  if not out.has(id): out[id]=PackedFloat32Array()
  out[id].append_array(row12([p,0,size,turn]))
  out[id].append_array(PackedFloat32Array([c.r,c.g,c.b,luck]))
 return out

# False on a road or path, so nothing grows through it.
func on_lane(p):
 for q in lane_cells.get(Vector2i(floori(p.x/8.),floori(p.z/8.)),[]):
  if Vector2(q.x-p.x,q.y-p.z).length()<q.z: return false
 return true
var lane_cells={}

func waving(mesh,rows):
 var m=MultiMesh.new()
 m.transform_format=MultiMesh.TRANSFORM_3D
 m.use_custom_data=true
 m.mesh=mesh
 m.instance_count=rows.size()/16
 m.buffer=rows
 var n=MultiMeshInstance3D.new()
 n.multimesh=m
 n.material_override=grass_mat if mesh!=land().lib.reed[0].mesh and mesh!=land().lib.fern[0].mesh else land().skin
 return n

# Roads and footpaths: strips that follow the ground, two metres at a time.
var lanes={}
func sort_roads():
 lane_cells={}
 lanes={}
 var towns=[]
 var near_lanes={}
 var lift=0.
 for k in info.roads:
  lift+=.0016
  var line=info.roads[k]
  var half=info.wide[k][0]
  var tar=int(info.wide[k][1])
  var p=PackedVector3Array()
  for q in line: p.append(Vector3(q[0]-OFF.x,0,q[1]-OFF.y))
  # Even steps along the line, with the direction at each of them.
  var c=Curve3D.new()
  c.bake_interval=1.
  for q in p: c.add_point(q)
  var n=int(c.get_baked_length()/2.)
  var spots=[]
  for i in n+1: spots.append(c.sample_baked(minf(i*2.,c.get_baked_length())))
  for i in n:
   var was=spots[maxi(0,i-2)]
   var next=spots[mini(n,i+3)]
   var a=(spots[mini(n,i+2)]-was).normalized().cross(Vector3.UP)
   var b=(next-spots[maxi(0,i-1)]).normalized().cross(Vector3.UP)
   var key=chunk_of(spots[i])
   if not lanes.has(key): lanes[key]=[]
   var q=[spots[i],spots[i+1],a,b,half,tar,i,lift,true,true,true]
   lanes[key].append(q)
   if tar==3 or tar==1:
    towns.append([k,q])
    var cell=Vector2i(floori(spots[i].x/8.),floori(spots[i].z/8.))
    if not near_lanes.has(cell): near_lanes[cell]=[]
    near_lanes[cell].append([k,spots[i],half])
 for s in info.streams:
  var c=Curve3D.new()
  c.bake_interval=1.
  for q in s: c.add_point(Vector3(q[0]-OFF.x,0,q[1]-OFF.y))
  var n=int(c.get_baked_length()/2.)
  for i in n:
   var a=c.sample_baked(i*2.)
   var b=c.sample_baked(i*2.+2.)
   var d=(c.sample_baked(minf(i*2.+4.,n*2.))-c.sample_baked(maxf(0.,i*2.-4.))).normalized().cross(Vector3.UP)
   var key=chunk_of(a)
   if not lanes.has(key): lanes[key]=[]
   lanes[key].append([a,b,d,d,1.35,4,i,0.])
 for key in lanes:
  for q in lanes[key]:
   var wide=q[4]+(1.9 if q[5]==3 else .5)
   for x in range(floori((q[0].x-wide)/8.),floori((q[0].x+wide)/8.)+1):
    for z in range(floori((q[0].z-wide)/8.),floori((q[0].z+wide)/8.)+1):
     var cell=Vector2i(x,z)
     if not lane_cells.has(cell): lane_cells[cell]=[]
     lane_cells[cell].append(Vector3(q[0].x,q[0].z,wide))
 crossings(towns,near_lanes)

# Where two streets meet neither pavement nor paint runs across.
func crossings(towns,near_lanes):
 for row in towns:
  var q=row[1]
  if q[5]!=3: continue
  for s in 3:
   var p=q[0]+q[2]*((s-1)*(q[4]+.9))
   var c=Vector2i(floori(p.x/8.),floori(p.z/8.))
   for x in range(-1,2):
    for z in range(-1,2):
     for o in near_lanes.get(c+Vector2i(x,z),[]):
      if o[0]!=row[0] and Vector2(o[1].x-p.x,o[1].z-p.z).length()<o[2]+.9: q[8+s]=false

func pave(key):
 var list=[]
 var brook=[]
 for q in lanes.get(key,[]):
  # 0 dirt, 1 tar, 2 rails, 3 a street in town
  var kind=q[5]
  if kind==2:
   rails(list,q)
   continue
  if kind==4:
   # Water between its banks. It ends where a road lies across.
   if paint_at(q[0]) in [18,19,20] and soil(q[0])>soil(q[0]+q[2]*4.)-.5: continue
   var z=[]
   for e in 2:
    var y=minf(soil(q[e]),minf(soil(q[e]+q[2]*1.),soil(q[e]-q[2]*1.)))+.42
    for u in [-1.,1.]:
     var p=q[e]+q[2+e]*u*q[4]*1.25
     p.y=y
     z.append(p)
   brook.append([z[0],z[1],z[3],Color.WHITE])
   brook.append([z[0],z[3],z[2],Color.WHITE])
   continue
  var tone=Color("6c6e74") if kind==1 else (Color("77787c") if kind==3 else (Color("b08a58") if q[4]>1.5 else Color("a98f62")))
  var rows=[]
  # Two lanes of tire tracks, and on country lanes grass down the middle.
  var cuts=[-1.,-.62,-.34,.34,.62,1.]
  for e in 2:
   var row=[]
   for u in cuts:
    var ragged=0. if kind else .22*sin((q[6]+e)*1.7+u*3.)
    var p=q[e]+q[2+e]*(u*(q[4]+ragged*absf(u)))
    p.y=soil(p)+(.07 if absf(u)<.5 else .035)+q[7]
    row.append(p)
   rows.append(row)
  for j in 5:
   var c=tone.lightened(.05*fposmod(sin(q[6]*12.9+j*7.1)*43.7,1.))
   if j in [1,3]: c=c.darkened(.15 if kind==0 else .07)
   if not kind and j==2: c=c.lightened(.04)
   if not kind and j==2 and q[4]<=2.2 and fposmod(sin(q[6]*3.7+q[0].x)*437.5,1.)<.6: c=c.lerp(Color("8a9a4e"),.55)
   # Years without repairs: patches and grass in the cracks.
   if kind==3:
    var luck=fposmod(sin(q[6]*78.2+j*31.7+q[0].x)*43758.5,1.)
    if luck<.10: c=Color("5c5e63")
    elif luck<.24: c=c.darkened(.16)
   list.append([rows[0][j],rows[0][j+1],rows[1][j+1],c])
   list.append([rows[0][j],rows[1][j+1],rows[1][j],c])
  if kind and q[9] and q[6]%5<2: strip(list,q,-.08,.08,.085+q[7],Color("d8b65a"))
  if kind==3:
   for s in [-1.,1.]: if q[9+int(s)]: strip(list,q,s*(q[4]+.1),s*(q[4]+1.7),.14,Color("a5a49d").darkened(.05*(q[6]%3)))
 return [list,brook]

func strip(list,q,a,b,up,color):
 var z=[]
 for e in 2:
  for u in [a,b]:
   var p=q[e]+q[2+e]*u
   p.y=soil(p)+up
   z.append(p)
 list.append([z[0],z[1],z[3],color])
 list.append([z[0],z[3],z[2],color])

func rails(list,q):
 strip(list,q,-1.9,1.9,.05,Color("8d8678").darkened(.05*(q[6]%2)))
 for k in 3:
  var c=q[0].lerp(q[1],(k+.5)/3.)
  c.y=soil(c)+.1
  var way=(q[1]-q[0]).normalized()*.13
  var side=q[2]*1.25
  list.append([c-side-way,c+side-way,c+side+way,Color("5c4433")])
  list.append([c-side-way,c+side+way,c-side+way,Color("5c4433")])
 for s in [-.72,.72]:
  strip(list,q,s-.05,s+.05,.2,Color("8f8a86"))
  for d in [-.05,.05]:
   var z=[]
   for e in 2:
    var p=q[e]+q[2+e]*(s+d)
    p.y=soil(p)
    z.append(p)
   list.append([z[0]+Vector3.UP*.05,z[1]+Vector3.UP*.05,z[1]+Vector3.UP*.2,Color("6b5a50")])
   list.append([z[0]+Vector3.UP*.05,z[1]+Vector3.UP*.2,z[0]+Vector3.UP*.2,Color("6b5a50")])

# Far away a tree is two cones, and a whole block of forest is one drawing.
func plant(key):
 var rows=[PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array()]
 for cz in BLOCK:
  for cx in BLOCK:
   var c=(key.y*BLOCK+cz)*SIDE+key.x*BLOCK+cx
   for i in range(first[c],first[c+1]):
    var kind=green.decode_u16(i*8+4)&255
    if LOOK[kind]>=0: rows[LOOK[kind]].append_array(row12(thing(i)))
 return rows

func start_job(what,key):
 var id=[what,key]
 if jobs.has(id): return
 jobs[id]=WorkerThreadPool.add_task(func():
  var out=call(what,key)
  gate.lock()
  made.append([id,out])
  gate.unlock())

var wild
func stop():
 mirror.stop()
 for m in [land().skin,land().near_skin,land().living]+land().coats.values():
  m.set_shader_parameter("hills",0.)
  m.remove_meta("shade")
 if wild: wild.stop()
 for id in jobs: WorkerThreadPool.wait_for_task_completion(jobs[id])
 jobs={}
 made=[]

func many(mesh,rows,mat):
 var m=MultiMesh.new()
 m.transform_format=MultiMesh.TRANSFORM_3D
 m.mesh=mesh
 m.instance_count=rows.size()/12
 m.buffer=rows
 var n=MultiMeshInstance3D.new()
 n.multimesh=m
 n.material_override=mat
 return n

func finish(id,out):
 var key=id[1]
 # Made on the spot after a jump while a helper was still at it.
 if {"grow":leaves,"harden":solid,"mow":turf,"pave":tarmac,"plant":woods}[id[0]].has(key): return
 match id[0]:
  "grow":
   var root=Node3D.new()
   for kind in out:
    var name=KINDS[kind]
    var n=many(land().lib[name][0].mesh,out[kind],land().coat_for(name) if kind<26 or kind>29 else land().skin)
    root.add_child(n)
    if land().lib.has(name+"_far"):
     # All its leaves up close, the plain shape from a distance.
     var reach=170. if kind<7 or kind in [11,12,13,14,15,30,31,32] else 130.
     n.visibility_range_end=reach
     n.visibility_range_end_margin=8.
     var far=many(land().lib[name+"_far"][0].mesh,out[kind],land().coat_for(name))
     far.visibility_range_begin=reach
     far.visibility_range_begin_margin=8.
     root.add_child(far)
   ctx.world.add_child(root)
   leaves[key]=root
   shade_leaves(key)
  "harden":
   var bodies=[]
   for k in 5:
    if out[k].is_empty(): continue
    var b=StaticBody3D.new()
    var c=CollisionShape3D.new()
    c.shape=ConcavePolygonShape3D.new()
    c.shape.backface_collision=true
    c.shape.set_faces(out[k])
    b.add_child(c)
    b.collision_layer=1|land().SHOT|land().step.SOLID
    b.collision_mask=0
    if k: b.set_meta("stuff",["","wood","stone","metal","dirt"][k])
    ctx.world.add_child(b)
    bodies.append(b)
   if not out[7].is_empty():
    var b=StaticBody3D.new()
    var c=CollisionShape3D.new()
    c.shape=ConcavePolygonShape3D.new()
    c.shape.backface_collision=true
    c.shape.set_faces(out[7])
    b.add_child(c)
    b.collision_layer=land().step.SOLID
    b.collision_mask=0
    ctx.world.add_child(b)
    bodies.append(b)
   solid[key]=[bodies,out[5],out[6]]
  "mow":
   var root=Node3D.new()
   for k in out: root.add_child(land().off(waving(land().lib[k][0].mesh,out[k])))
   ctx.world.add_child(root)
   turf[key]=root
  "pave":
   var n=Node3D.new()
   for k in 2:
    if out[k].is_empty(): continue
    var part=MeshInstance3D.new()
    part.mesh=land().faces(out[k])
    part.material_override=land().coat(5) if k==0 else brook_mat
    n.add_child(land().off(part))
   ctx.world.add_child(n)
   tarmac[key]=n
  "plant":
   var root=Node3D.new()
   for k in out.size():
    if not out[k].is_empty(): root.add_child(land().off(many(plain[k],out[k],plain_mat)))
   ctx.world.add_child(root)
   woods[key]=root

func shade_leaves(key):
 if not leaves.has(key): return
 var near=apart(key,eye_chunk)<=1
 for n in leaves[key].get_children(): n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func around(c,r,most=SIDE):
 var out=[]
 for z in range(maxi(0,c.y-r),mini(most-1,c.y+r)+1):
  for x in range(maxi(0,c.x-r),mini(most-1,c.x+r)+1): out.append(Vector2i(x,z))
 out.sort_custom(func(a,b): return (a-c).length_squared()<(b-c).length_squared())
 return out

func wanted():
 var out={}
 var here=chunk_of(ctx.origin)
 for k in around(here,2 if not land().trucks.me else 1): out[k]=true
 if not wire().boss(): return out
 for h in wire().hunters():
  for k in around(chunk_of(h.p),1): out[k]=true
 for t in land().trucks.trucks:
  if t.air: out[chunk_of(t.root.position)]=true
 return out

func stream(now=false):
 var e=chunk_of(ctx.cam.global_position if not now else ctx.origin)
 if now:
  if plain.is_empty(): prepare()
  eye_chunk=e
  for k in around(e,2): if not leaves.has(k): finish(["grow",k],grow(k))
  for k in around(e,1):
   if not solid.has(k): finish(["harden",k],harden(k))
   if not tarmac.has(k): finish(["pave",k],pave(k))
  for k in around(tile_of(ctx.origin),1,SIDE*4): if not turf.has(k): finish(["mow",k],mow(k))
 gate.lock()
 var ready=made.slice(0,3)
 made=made.slice(3)
 gate.unlock()
 for row in ready:
  WorkerThreadPool.wait_for_task_completion(jobs[row[0]])
  jobs.erase(row[0])
  finish(row[0],row[1])
 if jobs.size()>=6: return
 var want=wanted()
 for k in want: if not solid.has(k): start_job("harden",k)
 var t=tile_of(ctx.cam.global_position if not now else ctx.origin)
 for k in around(t,TILES,SIDE*4): if not turf.has(k) and jobs.size()<5: start_job("mow",k)
 for k in around(e,2): if not tarmac.has(k): start_job("pave",k)
 var full=true
 for k in around(e,SEE):
  if leaves.has(k): continue
  full=false
  if jobs.size()<6: start_job("grow",k)
 var b=e/BLOCK
 for k in around(b,FAR,SIDE/BLOCK):
  if not woods.has(k) and jobs.size()<6: start_job("plant",k)
 # The plain trees step aside only where the real ones stand.
 if full and eye_chunk!=e or now:
  eye_chunk=e
  plain_mat.set_shader_parameter("here",Vector2(e))
  plain_mat.set_shader_parameter("reach",float(SEE) if full else 2.)
  for k in leaves: shade_leaves(k)
 elif full: plain_mat.set_shader_parameter("reach",float(SEE))
 for k in solid.keys():
  if want.has(k) or apart(k,e)<=3 and apart(k,e)>=0: continue
  for n in solid[k][0]: n.queue_free()
  solid.erase(k)
 if full: toss_out(leaves,e,SEE+1)
 toss_out(turf,t,TILES+1)
 toss_out(tarmac,e,2)
 toss_out(woods,b,FAR+1)

func toss_out(list,c,r):
 for k in list.keys():
  if apart(k,c)>r:
   list[k].queue_free()
   list.erase(k)

# The stem of a tree as it is drawn: eight sides, as thick as the model is near the ground.
var trunk_of={}
func trunk(kind):
 var ring=[]
 for y in [.12,.34]:
  var far=[]
  for part in land().lib[KINDS[kind]]:
   if part.name in ["leaf","trim"]: continue
   var t=part.tris
   for i in range(0,t.size()-2,3):
    for k in 3:
     var a=t[i+k]
     var b=t[i+(k+1)%3]
     if (a.y-y)*(b.y-y)<0.:
      var q=a.lerp(b,(y-a.y)/(b.y-a.y))
      far.append(Vector2(q.x,q.z).length())
  far.sort()
  ring.append(far[far.size()/2] if far else .11)
 var out=PackedVector3Array()
 var r0=clampf(ring[0],.05,.5)
 var r1=clampf(ring[1],.05,r0)
 var hs=[[-.1,r0],[.34,r1],[3.1,r1*.75]]
 for j in 2:
  for i in 8:
   var d=Vector3(sin(i*TAU/8.),0,cos(i*TAU/8.))
   var e=Vector3(sin((i+1)*TAU/8.),0,cos((i+1)*TAU/8.))
   var a=d*hs[j][1]+Vector3.UP*hs[j][0]
   var b=e*hs[j][1]+Vector3.UP*hs[j][0]
   var c=e*hs[j+1][1]+Vector3.UP*hs[j+1][0]
   var f=d*hs[j+1][1]+Vector3.UP*hs[j+1][0]
   out.append_array([a,b,c,a,c,f])
 return out

# All that was put up piece by piece, the lodge, the bridges, the farms, goes into the
# ground of its chunk with the very shape it is drawn with.
var baked={}
const LOOSE=["skyline","flame","fire","visor","rug","puff","mirror","grass"]
func bake():
 baked={}
 for n in ctx.world.find_children("*","MeshInstance3D",true,false):
  bake_node(n)

func bake_node(n):
 if n.mesh==null or not n.mesh is ArrayMesh and not n.mesh is BoxMesh or not n.is_visible_in_tree(): return
 if str(n.get_meta("id","")) in LOOSE or n.has_meta("loose"): return
 var up=n.get_parent()
 while up!=null and up!=ctx.world:
  if str(up.get_meta("id","")) in LOOSE or up.has_meta("loose"): return
  up=up.get_parent()
 var xf=n.global_transform
 var v=n.mesh.get_faces()
 for i in range(0,v.size()-2,3):
  var a=xf*v[i]
  var key=chunk_of(a)
  if not baked.has(key): baked[key]=PackedVector3Array()
  baked[key].append_array([a,xf*v[i+1],xf*v[i+2]])

func prepare():
 rock_tris={}
 for i in ROCKS: rock_tris[i]=land().lib[KINDS[i]][0].tris
 trunk_of={}
 for i in KINDS.size(): if land().lib.has(KINDS[i]) and not i in ROCKS and not i in SOFT and not LONG.has(i): trunk_of[i]=trunk(i)
 trunk_tris=PackedVector3Array()
 for i in 4:
  var a=Vector3(.11,-.15,0).rotated(Vector3.UP,i*TAU/4.)
  var b=Vector3(.11,-.15,0).rotated(Vector3.UP,(i+1)*TAU/4.)
  var up=Vector3.UP*3.2
  trunk_tris.append_array([a,b,b+up,a,b+up,a+up])
 plain=[plain_tree(false),plain_tree(true),plain_crown(),plain_giant(),plain_hedge(),plain_tree(false,true)]
 ready_grass()
 plain_mat=ShaderMaterial.new()
 plain_mat.shader=Shader.new()
 plain_mat.shader.code="""shader_type spatial;
render_mode cull_back,shadows_disabled;
uniform vec2 here=vec2(-99.); uniform float reach=0.;
vec3 lin(vec3 c){return mix(pow((c+.055)/1.055,vec3(2.4)),c/12.92,lessThan(c,vec3(.04045)));}
varying float tone;varying float sunny;
uniform sampler2D shade_map:filter_linear,repeat_disable,hint_default_white;uniform float hills=0.;
float behind(vec3 p){return hills<.5?1.:textureLod(shade_map,(p.xz+vec2(1552.,2168.)+2816.)/5632.,0.).r;}
void vertex(){
 sunny=behind(MODEL_MATRIX[3].xyz+vec3(0.,5.,0.));
 vec2 c=floor((MODEL_MATRIX[3].xz+vec2(1552.,2168.)+2816.)/128.)-here;
 if(max(abs(c.x),abs(c.y))<=reach+.5)VERTEX=vec3(0.);
 tone=.9+.2*fract(MODEL_MATRIX[3].x*3.17+MODEL_MATRIX[3].z*1.73);
}
void fragment(){ALBEDO=lin(COLOR.rgb*tone)*mix(vec3(.48,.53,.61),vec3(1.),sunny);ROUGHNESS=.95;SPECULAR=.1;BACKLIGHT=ALBEDO*.35*sunny;}"""

func plain_tree(round,snow=false):
 var list=[]
 var cone=func(y0,y1,r,hue,n):
  for i in n:
   var a=Vector3(sin(i*TAU/n)*r,y0,cos(i*TAU/n)*r)
   var b=Vector3(sin((i+1)*TAU/n)*r,y0,cos((i+1)*TAU/n)*r)
   list.append([a,Vector3(0,y1,0),b,hue.lightened(.03*(i%2))])
 # Colours are the average of the full models.
 var tone=mean("birch0" if round else ("snowpine0" if snow else "pine0"))
 if round:
  cone.call(2.4,4.,.95,tone,5)
  cone.call(2.4,1.2,.95,tone.darkened(.15),5)
  for i in range(list.size()-5,list.size()): list[i]=[list[i][0],list[i][2],list[i][1],list[i][3]]
  cone.call(0.,2.2,.09,Color("cfc9b8"),3)
 else:
  cone.call(.7,2.9,1.05,tone,5)
  cone.call(2.,4.3,.75,tone.lightened(.05),5)
 # Faces were laid out to look outward.
 return land().faces(list.map(func(t): return [t[0],t[2],t[1],t[3]]))

func plain_hedge():
 var c=mean("hedge")
 var list=[]
 for t in cube(Vector3(3.2,1.9,1.1),c): list.append([t[0]+Vector3.UP*.9,t[1]+Vector3.UP*.9,t[2]+Vector3.UP*.9,c.lightened(.06) if (t[1]-t[0]).cross(t[2]-t[0]).normalized().abs().y>.5 else c])
 return land().faces(list)

func plain_crown():
 var list=[]
 var tone=mean("oak0")
 for i in 5:
  var a=Vector3(sin(i*TAU/5.)*1.45,2.6,cos(i*TAU/5.)*1.45)
  var b=Vector3(sin((i+1)*TAU/5.)*1.45,2.6,cos((i+1)*TAU/5.)*1.45)
  list.append([a,b,Vector3(0,3.9,0),tone.lightened(.03*(i%2))])
  list.append([b,a,Vector3(0,1.5,0),tone.darkened(.18)])
 for i in 3: list.append([Vector3(sin(i*TAU/3.)*.15,0,cos(i*TAU/3.)*.15),Vector3(sin((i+1)*TAU/3.)*.15,0,cos((i+1)*TAU/3.)*.15),Vector3(0,2.2,0),Color("6b4b33")])
 return land().faces(list.map(func(t): return [t[0],t[2],t[1],t[3]]))

func plain_giant():
 var list=[]
 var tone=mean("giant0")
 for k in [[0.,3.4,.2,Color("8a5136")],[1.7,3.4,.95,tone],[2.7,4.7,.66,tone.lightened(.05)]]:
  for i in 5: list.append([Vector3(sin(i*TAU/5.)*k[2],k[0],cos(i*TAU/5.)*k[2]),Vector3(0,k[1],0),Vector3(sin((i+1)*TAU/5.)*k[2],k[0],cos((i+1)*TAU/5.)*k[2]),k[3].lightened(.03*(i%2))])
 return land().faces(list)

func mean(id):
 var mesh=land().lib[id][0].mesh
 var hue=mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
 var sum=Vector3.ZERO
 var n=0
 for c in hue:
  if c.g<=c.r: continue
  sum+=Vector3(c.r,c.g,c.b)
  n+=1
 sum/=maxi(1,n)
 return Color(sum.x,sum.y,sum.z)

func rings_at(p): return pads_at(p,2)
func pads_at(p,which=1):
 var out=[]
 var k=Vector2i(floori(p.x/8.),floori(p.z/8.))
 var c=chunk_of(p)
 # A cell on the edge of a chunk can hold something from next door.
 var ex=(k.x+int(OFF.x+HALF)/8)%16
 var ez=(k.y+int(OFF.y+HALF)/8)%16
 for x in range(c.x-int(ex==0),c.x+int(ex==15)+1):
  for z in range(c.y-int(ez==0),c.y+int(ez==15)+1):
   var s=solid.get(Vector2i(x,z))
   if s: out.append_array(s[which].get(k,[]))
 return out

# Trees as circles for the trucks.
func trunks(p,far):
 var out=[]
 var seen={}
 for x in range(floori((p.x-far)/8.),floori((p.x+far)/8.)+1):
  for z in range(floori((p.y-far)/8.),floori((p.y+far)/8.)+1):
   for q in rings_at(Vector3(x*8.+4.,0,z*8.+4.)):
    if seen.has(q[0]) or q[0].distance_squared_to(p)>far*far: continue
    seen[q[0]]=true
    out.append([q[0],maxf(.18,q[1]*.8),null,q[2] if q.size()>2 else INF])
 return out

# ---------------------------------------------------------------- day and night

const DAY=840.
const DUSK=90.
const NIGHT=420.
var clock=75.
func sky():
 if clock<DAY: return 0.
 if clock<DAY+DUSK: return snappedf((clock-DAY)/DUSK,.01)
 if clock<DAY+DUSK+NIGHT: return 1.
 return snappedf(1.-(clock-DAY-DUSK-NIGHT)/DUSK,.01)
func clear_air(): return .34
# Hours since midnight: a whole day takes 24 minutes.
func day_hour(): return fposmod(6.+clock/60.,24.)
# The time on a wall clock: daylight from six to eight.
func hour():
 var h=day_hour()
 return "%d:%02d %s"%[posmod(int(h)-1,12)+1,int(fmod(h,1.)*6.)*10,"AM" if h<12. else "PM"]

func pass_time(dt):
 var was=clock
 clock+=dt
 var turned=(was<DAY+45. and clock>=DAY+45.) or (was<DAY+DUSK+NIGHT+45. and clock>=DAY+DUSK+NIGHT+45.)
 clock=fposmod(clock,DAY+DUSK*2.+NIGHT)
 if not turned: return
 ctx.say("NIGHT IS FALLING" if clock<DAY+DUSK else "THE SUN IS COMING UP",3.)
 if wire().boss(): refill()

# ---------------------------------------------------------------- hogs

const WAKE=290.
const SLEEP=400.
const QUIET=550.         # hogs only move back in where nobody has been around
var places_of=[]         # [spot, kind, how many live there, how many are left, awake hogs]
var look_in=0.
var sold=0

func settle_herds():
 places_of=[]
 for h in info.herds: places_of.append([Vector3(h[0]-OFF.x,0,h[1]-OFF.y),h[3],int(h[4]),int(h[4]),[]])

func refill():
 for s in places_of:
  if s[3]<s[2] and wire().nearest_flat(s[0])>QUIET:
   s[3]=s[2]

func tend():
 var all=wire().hunters().map(func(h): return Vector2(h.p.x,h.p.z))
 for s in places_of:
  var q=Vector2(s[0].x,s[0].z)
  var d=INF
  for h in all: d=minf(d,h.distance_squared_to(q))
  if s[4]:
   if d>SLEEP*SLEEP: doze(s)
  elif d<WAKE*WAKE and s[3]>0 and land().actors.size()<140: rouse(s)
 # Old carcasses nobody is near make room.
 var dead=land().actors.filter(func(e): return e.dead)
 for e in dead:
  var gap=wire().nearest_flat(e.p if not land().haul.carcass(e) else land().haul.middle(e))
  park(e,gap>100.)
  if gap>160. and (dead.size()>30 or e.age>1200.):
   dead.erase(e)
   wire().vanish([e])
   break

func rouse(s):
 for i in s[3]:
  var p=s[0]+Vector3.FORWARD.rotated(Vector3.UP,i*2.4)*(0. if s[2]==1 else 2.+i*1.1)
  if soil(p)<water_level(p)-.4: p=s[0]
  var e=land().add([s[1],p.x,p.z])
  e.site=s
  if town!=null and town.row!=null and is_same(s,town.row): town.marked(e)
  s[4].append(e)

func doze(s):
 # One that still chases somebody keeps the group up.
 for e in s[4]: if not e.dead and wire().nearest_flat(e.p)<300.: return
 var gone=s[4].filter(func(e): return not e.dead)
 s[4]=[]
 wire().vanish(gone)

# Far from everybody the ground under a carcass is not solid, so it must not fall.
func park(e,still):
 if e.get("parked",false)==still or e.has("up"): return
 e.parked=still
 for p in e.parts.values():
  if p.has("body") and is_instance_valid(p.body) and not p.lost:
   p.body.freeze=still
   p.body.sleeping=false

func killed(e):
 if e.has("site"): e.site[3]=maxi(0,e.site[3]-1)
func sheltered(p): return Vector2(p.x,p.z).length()<78. or town!=null and Vector2(p.x-town.center.x,p.z-town.center.z).length()<92. or knot!=null and not knot.hunt[0] and Vector2(p.x-knot.center.x,p.z-knot.center.z).length()<75. or frost!=null and frost.center!=null and Vector2(p.x-frost.center.x,p.z-frost.center.z).length()<84.
func left(): return land().actors.filter(func(e): return not e.dead and not e.person).size()

# Dead things drift to the top.
func float_up(dt):
 for e in land().actors:
  if not e.dead or not land().haul.carcass(e): continue
  var top=water_level(land().haul.middle(e))
  if soil(land().haul.middle(e))>top-.5: continue
  for p in e.parts.values():
   if p.has("body") and is_instance_valid(p.body) and not p.body.freeze and p.body.global_position.y<top-.1:
    p.body.linear_velocity=p.body.linear_velocity*exp(-dt*2.)+Vector3.UP*dt*(13.+5.*minf(1.,top-p.body.global_position.y))

func died(): return false

func lost_all():
 if not wire().boss(): return
 knot.lost()
 frost.lost()
 wire().wiped=0.
 wire().tell("EVERYBODY DOWN   /   BACK AT THE LODGE",3.)
 wire().spread("again",[])
 wire().on_again(1)

# ---------------------------------------------------------------- selling

const SELL=Vector3(-31,0,-38)
const WIDE=3.2
const PRICE={"forager":55,"pack":105,"titan":275}

func inside(p): return absf(p.x-SELL.x)<WIDE and absf(p.z-SELL.z)<WIDE

func sell(e):
 sold+=1
 if e.has("bounty"): town.over()
 if e.has("nid"): wire().spread("sold",[e.nid])
 vanish(e)
 wire().pay(PRICE[e.kind],"%s SOLD   /   +$%d"%[land().haul.NAMES[e.kind],PRICE[e.kind]])

func gone_for(nid):
 var e=wire().by_id.get(nid)
 if e: vanish(e)

func vanish(e):
 var at=land().haul.middle(e) if land().haul.carcass(e) else e.p
 for i in 9: land().trucks.puff(at+land().random_unit()*.4,land().random_unit()*1.6+Vector3.UP*.8,Color("f3ead2"),.15,.8,.6,.6)
 ctx.sound.own("cash")
 clean(e)

func clean(e):
 if e.has("nid"): wire().by_id.erase(e.nid)
 land().haul.lost(e)
 land().bury(e)

func zone():
 var L=land()
 var z=Vector3(SELL.x,soil(SELL),SELL.z)
 var list=[]
 var flat=func(x0,z0,x1,z1,color,h):
  var q=[Vector3(x0,h,z0),Vector3(x1,h,z0),Vector3(x1,h,z1),Vector3(x0,h,z1)]
  list.append([q[0],q[2],q[1],color])
  list.append([q[0],q[3],q[2],color])
 var H=WIDE
 flat.call(-H,-H,H,H,Color("8a8f86"),.05)
 for i in 16:
  var a=-H+H*2.*i/16.
  var b=-H+H*2.*(i+1)/16.
  var color=Color("f0b43c") if i%2==0 else Color("2b2c30")
  flat.call(a,-H,b,-H+.32,color,.065)
  flat.call(a,H-.32,b,H,color,.065)
  flat.call(-H,a,-H+.32,b,color,.07)
  flat.call(H-.32,a,H,b,color,.07)
 var n=MeshInstance3D.new()
 n.mesh=L.faces(list)
 n.material_override=L.skin
 n.set_meta("id","skyline")
 ctx.world.add_child(L.off(n))
 n.position=z
 words("SELL",z+Vector3(0,.09,-.1),Vector3(-PI*.5,PI,0),.02,Color("f0b43c"))
 var at=z+Vector3(0,0,-H-1.3)
 for d in [-1.7,1.7]:
  plank(at+Vector3(d,1.2,-.08),Vector3(.16,2.4,.16),Color("7a5234"))
  L.pads.append([Vector2(at.x+d,at.z),.2])
 plank(at+Vector3(0,2.05,0),Vector3(4.2,2.1,.14),Color("2f4a3c"))
 plank(at+Vector3(0,3.16,0),Vector3(4.4,.14,.24),Color("d9cfba"))
 L.block(at+Vector3.UP*1.5,Vector3(4.2,3.,.3))
 words("WE BUY HOGS\nFORAGER   $%d\nPACK HOG   $%d\nTITAN   $%d"%[PRICE.forager,PRICE.pack,PRICE.titan],at+Vector3(0,2.05,.09),Vector3.ZERO,.0052,Color("f4efdf"))

func words(text,at,turn,size,color):
 var l=Label3D.new()
 l.text=text
 l.font_size=72
 l.outline_size=0
 l.pixel_size=size
 l.modulate=color
 l.shaded=true
 l.position=at
 l.rotation=turn
 l.visibility_range_end=120.
 ctx.world.add_child(l)

func cube(size,color):
 var h=size*.5
 var list=[]
 for d in [Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.FORWARD,Vector3.BACK]:
  var u=Vector3(d.y,d.z,d.x)
  var v=d.cross(u)
  var q=[(d-u-v)*h,(d+u-v)*h,(d+u+v)*h,(d-u+v)*h]
  list.append([q[0],q[1],q[2],color])
  list.append([q[0],q[2],q[3],color])
 return list

func plank(at,size,color,turn=Basis.IDENTITY):
 var n=MeshInstance3D.new()
 n.mesh=land().faces(cube(size,color))
 n.material_override=land().skin
 ctx.world.add_child(n)
 n.transform=Transform3D(turn,at)
 return n

# ---------------------------------------------------------------- what people left here

# Nothing may stand on a road: what does is moved off to the nearer side.
var ways=[]              # [a, b, half width]
func off_road(p,wide):
 if ways.is_empty():
  for k in info.roads:
   var line=info.roads[k]
   for i in line.size()-1: ways.append([Vector2(line[i][0]-OFF.x,line[i][1]-OFF.y),Vector2(line[i+1][0]-OFF.x,line[i+1][1]-OFF.y),info.wide[k][0]])
 var q=Vector2(p.x,p.z)
 for turn in 6:
  var fine=true
  for w in ways:
   if absf(w[0].x-q.x)>90. or absf(w[0].y-q.y)>90.: continue
   var c=Geometry2D.get_closest_point_to_segment(q,w[0],w[1])
   var need=w[2]+wide+1.4
   var gap=q-c
   if gap.length()>=need: continue
   if gap.length()<.1: gap=(w[1]-w[0]).orthogonal()
   q=c+gap.normalized()*(need+.1)
   fine=false
  if fine: return Vector3(q.x,0,q.y)
 return null

# Something that stands at a place: model, offset, heading, half size to walk around, height.
func put(id,at,yaw,half_size=null,tall_by=1.,size=1.,see=900.):
 var p=Vector3(at.x,0,at.z)
 var n=land().lights.fixed_part(land().piece(id,ctx.world))
 if half_size!=null and p.length()>90.:
  var q=off_road(p,maxf(half_size.x,half_size.y)*size*(1.12 if id!="lookout" else 1.))
  if q==null or id in ["wfence","streetlamp"] and q.distance_to(p)>.1:
   n.queue_free()
   n.hide()
   return n
  p=q
 var low=soil(p)
 if half_size!=null and half_size.length()>3.:
  for q in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
   var o=Vector3(q.x*half_size.x,0,q.y*half_size.y).rotated(Vector3.UP,yaw)*size
   low=minf(low,soil(p+o))
 n.position=Vector3(p.x,low-.03,p.z)
 n.rotation.y=yaw
 n.scale=Vector3.ONE*size
 n.visibility_range_end=see
 if half_size!=null:
  land().wall(n,Vector2.ZERO,half_size)
  land().block(n.position+Vector3.UP*tall_by*.5*size,Vector3(half_size.x*2.,tall_by,half_size.y*2.)*size,yaw)
 return n

func jointed(id,at,yaw,half_size,tall_by):
 var e=land().assemble(id,ctx.world)
 e.root.position=Vector3(at.x,soil(at)-.03,at.z)
 e.root.rotation.y=yaw
 land().wall(e.root,Vector2.ZERO,half_size)
 land().block(e.root.position+Vector3.UP*tall_by*.5,Vector3(half_size.x*2.,tall_by,half_size.y*2.),yaw)
 for p in e.parts.values(): p.mesh.visibility_range_end=900.
 return e

func towers():
 for k in ["tower1","tower2","tower3"]:
  var at=sites[k][0]
  var n=put("lookout",at,.18)
  n.visibility_range_end=2200.
  var top=n.position.y+9.2
  for q in [[Vector3(0,0,1.9),Vector2(2.2,.33)],[Vector3(0,0,-1.9),Vector2(2.2,.33)],[Vector3(1.9,0,0),Vector2(.33,2.2)],[Vector3(-1.9,0,0),Vector2(.33,2.2)]]: add_deck(n.transform*q[0],.18,q[1],top)
  for x in [-1.5,1.5]:
   for z in [-1.5,1.5]: land().pads.append([Vector2(n.transform.origin.x,n.transform.origin.z)+Vector2(x,z).rotated(-.18),.18])
  var foot=n.transform*Vector3(0,0,2.85)
  foot.y=soil(foot)
  ladders.append([foot,n.transform*Vector3(0,9.2,1.95)])
  put("crate",at+Vector3(5,0,3),.4,Vector2(.38,.38),.7,1.2,200.)
  put("logpile",at+Vector3(-6,0,2),1.1,Vector2(1.2,1.6),1.3,1.,300.)

func cabins():
 for k in ["cabin1","cabin2","cabin3","cabin4","cabin5","cabin6"]:
  var c=sites[k][0]
  var yaw=k.hash()%628*.01
  var go=func(x,z): return c+Vector3(x,0,z).rotated(Vector3.UP,yaw)
  put("cabin",go.call(0,0),yaw,Vector2(2.2,1.7),3.,1.35,1400.)
  put("logpile",go.call(5,1.5),yaw+.2,Vector2(1.2,1.6),1.3,1.,300.)
  put("bench",go.call(.4,-6.4),yaw,Vector2(.75,.17),.45,1.1,160.)
  put("sawbuck",go.call(-4.8,-2.5),yaw+.6,Vector2(.5,.4),.8,1.1,160.)
  put("barrel",go.call(3.7,-2.3),0.,Vector2(.3,.3),.85,1.1,160.)
  put("crate",go.call(-3.9,1.4),yaw+.3,Vector2(.38,.38),.7,1.2,160.)
  put("fire",go.call(.3,-8.6),0.,null,0.,1.,160.)
  var s=put("stand",go.call(13,9),yaw+1.,null,0.,1.,700.)
  add_deck(s.position,yaw+1.,Vector2(.82,.84),s.position.y+3.48)
  var foot=s.transform*Vector3(0,0,-1.75)
  foot.y=soil(foot)
  ladders.append([foot,s.transform*Vector3(0,3.48,-.45)])
  for x in [-1.,1.]:
   for z in [-1.,1.]:
    var w=s.transform*Vector3(x,0,z)
    land().pads.append([Vector2(w.x,w.z),.14])

func farms():
 for k in ["farm1","farm2","farm3"]:
  var c=sites[k][0]
  var yaw={"farm1":0.,"farm2":1.2,"farm3":-.6}[k]
  var go=func(x,z): return c+Vector3(x,0,z).rotated(Vector3.UP,yaw)
  put("barn",go.call(-22,-14),yaw,Vector2(7.4,11.2),12.,1.,2400.)
  for i in 2: put("silo",go.call(-36,-20+i*6.),0.,Vector2(1.7,1.7),12.,1.,2200.)
  put("farmhouse",go.call(18,-20),yaw+.3,Vector2(4.9,3.7),8.,1.15,1800.)
  jointed("windmill",go.call(34,8),yaw,Vector2(1.3,1.3),9.)
  put("tractor",go.call(-9,2),yaw+2.2,Vector2(.95,1.6),1.8,1.15,500.)
  put("trough",go.call(-10,-8),yaw,Vector2(1.2,.35),.5,1.1,200.)
  put("greenhouse",go.call(6,24),yaw+1.3,Vector2(2.7,4.6),2.6,1.,700.)
  put("scarecrow",go.call(30,28),yaw,null,0.,1.1,300.)
  for q in [[-12,10,.2],[-9.8,12,.4],[-7,16,1.2],[6,4,.7],[24,14,1.5],[-30,6,.2],[-27,9,.9]]: put("hay",go.call(q[0],q[1]),q[2],Vector2(.75,.72),1.45,1.3,500.)
  for i in 16:
   if i in [7,8]: continue
   put("wfence",go.call(-21+i*2.75,38),yaw,Vector2(1.37,.08),1.,1.,350.)
  for i in 12: put("wfence",go.call(-22.4,-1.+i*2.75+5.),yaw+PI*.5,Vector2(1.37,.08),1.,1.,350.)

# The dam: a curved wall across the head of the canyon, with the lake behind it.
var falls_mat
var brook_mat
func dam():
 var t=info.tarn
 tarn=[Vector3(t[0]-OFF.x,0,t[1]-OFF.y),t[4]-LEVEL]
 tarn.append_array([t[2],t[3]])
 tarn_cells={}
 var n=MeshInstance3D.new()
 var v=PackedVector3Array()
 for q in info.lakerows:
  var z=q[0]*CELL-HALF-OFF.y
  var a=q[1]*CELL-HALF-OFF.x
  var b=q[2]*CELL-HALF-OFF.x
  v.append_array([Vector3(a,0,z),Vector3(b,0,z),Vector3(b,0,z+CELL),Vector3(a,0,z),Vector3(b,0,z+CELL),Vector3(a,0,z+CELL)])
  for x in range(floori((a+OFF.x)/8.),floori((b+OFF.x-.1)/8.)+1): tarn_cells[Vector2i(x,floori((z+OFF.y+.1)/8.))]=true
 var arr=[]
 arr.resize(Mesh.ARRAY_MAX)
 arr[Mesh.ARRAY_VERTEX]=v
 n.mesh=ArrayMesh.new()
 n.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
 n.material_override=lake.material_override.duplicate()
 n.material_override.set_shader_parameter("level",tarn[1])
 n.set_meta("id","skyline")
 ctx.world.add_child(land().off(n))
 n.position=Vector3.UP*tarn[1]
 pond_near={}
 for q in info.ponds:
  var c=Vector3(q[0]-OFF.x,0,q[1]-OFF.y)
  var row=[c,q[2],q[3]-LEVEL]
  for x in range(floori((c.x-q[2]*1.3)/64.),floori((c.x+q[2]*1.3)/64.)+1):
   for z in range(floori((c.z-q[2]*1.3)/64.),floori((c.z+q[2]*1.3)/64.)+1):
    var key=Vector2i(x,z)
    if not pond_near.has(key): pond_near[key]=[]
    pond_near[key].append(row)
  var d=MeshInstance3D.new()
  var tris=[]
  for i in 24: tris.append([Vector3.ZERO,Vector3(sin(i*TAU/24.),0,cos(i*TAU/24.))*q[2]*1.3,Vector3(sin((i+1)*TAU/24.),0,cos((i+1)*TAU/24.))*q[2]*1.3,Color.WHITE])
  d.mesh=land().faces(tris)
  d.material_override=lake.material_override.duplicate()
  d.material_override.set_shader_parameter("level",row[2])
  d.visibility_range_end=1600.
  ctx.world.add_child(land().off(d))
  d.position=c+Vector3.UP*row[2]
 falls_mat=ShaderMaterial.new()
 falls_mat.shader=Shader.new()
 falls_mat.shader.code="""shader_type spatial;
render_mode cull_disabled,shadows_disabled;
varying vec3 at;
void vertex(){at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 float side=UV.x;float run=at.y*.16+TIME*1.9;
 float a=fract(sin(floor(side*9.)*17.3)*437.5);
 float b=step(.45,fract(run*(.7+.5*a)+a*7.));
 ALBEDO=mix(vec3(.45,.66,.72),vec3(.92,.97,1.),b*.8+.1);ROUGHNESS=.3;EMISSION=ALBEDO*.06;
 ALPHA=.9*smoothstep(0.,.08,side)*smoothstep(1.,.92,side);
}"""
 brook_mat=ShaderMaterial.new()
 brook_mat.shader=Shader.new()
 brook_mat.shader.code="""shader_type spatial;
render_mode cull_disabled,shadows_disabled;
varying vec3 at;
float spot(vec2 p){return fract(sin(dot(floor(p),vec2(12.9898,78.233)))*43758.5453);}
void vertex(){at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 float a=spot(at.xz*1.6+vec2(TIME*.9,TIME*.5));float b=spot(at.xz*.8-vec2(TIME*.4,-TIME*.7));
 ALBEDO=mix(vec3(.09,.25,.30),vec3(.35,.60,.62),b*.5+.2)+step(.93,a)*.35;ROUGHNESS=.2;SPECULAR=.6;ALPHA=.82;
}"""
 # Down the canyon from the lake until the ground drops away.
 # The wall is one big model bent on a circle; on top of it runs a road.
 var creek=info.creek
 var D=info.dam
 var mid=Vector3(D[2]-OFF.x,0,D[3]-OFF.y)
 var ax=(mid-Vector3(D[0]-OFF.x,0,D[1]-OFF.y)).normalized()
 var aside=ax.cross(Vector3.UP)
 var crest=D[5]-LEVEL+.05
 var onit=func(a,r): return mid-ax*r*cos(a)+aside*r*sin(a)
 var n_=18
 for i in n_:
  var a=onit.call(lerpf(-1.12,1.12,float(i)/n_),D[4]-1.5)
  var b=onit.call(lerpf(-1.12,1.12,float(i+1)/n_),D[4]-1.5)
  var m=(a+b)*.5
  spans.append([Transform3D(Basis(Vector3.UP,atan2(b.x-a.x,b.z-a.z)),m).affine_inverse(),3.35,a.distance_to(b)*.5+.35,crest,crest])
 # It spills through the three gates in the middle.
 for a in [-.14,0.,.14]:
  var way=(mid-onit.call(a,D[4])).normalized()
  waterfall(onit.call(a,D[4]-31.),way,7.5,crest-13.2,25.)
 # Two more pour over the canyon rim further down.
 var poured=0
 for i in range(8,creek.size()-4):
  if poured>=3: break
  var p=Vector3(creek[i][0]-OFF.x,0,creek[i][1]-OFF.y)
  var d=Vector3(creek[i+1][0]-creek[i-1][0],0,creek[i+1][1]-creek[i-1][1]).normalized().cross(Vector3.UP)
  for s in [-1.,1.]:
   var foot=null
   for k in range(2,22):
    var q=p+d*s*k*4.
    if soil(q)>WATER+3. and foot==null: foot=q
    if foot!=null and soil(q)>soil(foot)+34. and q.distance_to(foot)<26.:
     waterfall(foot-d*s*2.,-d*s,5.,soil(q)+.5,q.distance_to(foot)+5.,true)
     poured+=1
     foot=null
     break
   if poured and i%1==0 and foot==null: break
  if poured: poured=poured

# A sheet of water from a lip down to the pool under it.
func waterfall(foot,out,wide,top,lean,hug=false):
 var a=out.cross(Vector3.UP)*wide
 var low=minf(soil(foot+out*6.),soil(foot))-1.
 var v=PackedVector3Array()
 var uv=PackedVector2Array()
 var t=PackedInt32Array()
 var n_=18 if hug else 7
 for k in n_:
  var u=k/float(n_-1)
  var c=foot-out*lean*(1.-sqrt(u))+out*1.5
  c.y=maxf(lerpf(top,low,u*u*.35+u*.65),soil(c)+.3)
  if hug:
   c=foot-out*lean*(1.-u)
   c.y=maxf(maxf(soil(c+a*.5),soil(c-a*.5)),soil(c))+.35
  for s in [-1.,1.]:
   v.append(c+a*s*.5)
   uv.append(Vector2(s*.5+.5,u))
  if k: t.append_array([k*2-2,k*2-1,k*2+1,k*2-2,k*2+1,k*2])
 var arr=[]
 arr.resize(Mesh.ARRAY_MAX)
 arr[Mesh.ARRAY_VERTEX]=v
 arr[Mesh.ARRAY_TEX_UV]=uv
 arr[Mesh.ARRAY_INDEX]=t
 var n=MeshInstance3D.new()
 n.mesh=ArrayMesh.new()
 n.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
 n.material_override=falls_mat
 n.set_meta("id","skyline")
 ctx.world.add_child(land().off(n))
 water.append([Vector3(foot.x,low,foot.z),.1,low])

# Power lines and the dead chair lift: thin wires that hang a little.
var rotors=[]
func wires():
 var list=[]
 var rope=func(a,b,sag,wide):
  for k in 6:
   var p=a.lerp(b,k/6.)+Vector3.DOWN*sag*4.*(k/6.)*(1.-k/6.)
   var q=a.lerp(b,(k+1)/6.)+Vector3.DOWN*sag*4.*((k+1)/6.)*(1.-(k+1)/6.)
   var s=Vector3.UP*wide
   list.append([p-s,q-s,q+s,Color("2b2f33")])
   list.append([p-s,q+s,p+s,Color("2b2f33")])
   s=(q-p).normalized().cross(Vector3.UP)*wide
   list.append([p-s,q-s,q+s,Color("2b2f33")])
   list.append([p-s,q+s,p+s,Color("2b2f33")])
 for row in info.lines:
  for i in row.size()-1:
   var a=row[i]
   var b=row[i+1]
   for arm in [-.9,.9]: rope.call(Vector3(a[0]-OFF.x,a[1]-LEVEL,a[2]-OFF.y)+Vector3(cos(a[3]),0,-sin(a[3]))*arm,Vector3(b[0]-OFF.x,b[1]-LEVEL,b[2]-OFF.y)+Vector3(cos(b[3]),0,-sin(b[3]))*arm,.9,.011)
 var was=null
 for w in info.wires:
  if int(w[4]): was=null
  if was!=null:
   for arm in [[7.,17.7],[-7.,17.7],[5.,22.2],[-5.,22.2]]:
    var ends=[]
    for q in [was,w]: ends.append(Vector3(q[0]-OFF.x,q[1]-LEVEL+arm[1],q[2]-OFF.y)+Vector3(cos(q[3]),0,-sin(q[3]))*arm[0])
    rope.call(ends[0],ends[1],5.,.05)
  was=w
 for i in info.lift.size()-1:
  var a=info.lift[i]
  var b=info.lift[i+1]
  var p=Vector3(a[0]-OFF.x,a[1]-LEVEL,a[2]-OFF.y)
  var q=Vector3(b[0]-OFF.x,b[1]-LEVEL,b[2]-OFF.y)
  var s=((q-p)*Vector3(1,0,1)).normalized().cross(Vector3.UP)*2.8
  for d in [-1.,1.]: rope.call(p+s*d,q+s*d,.7,.04)
 var n=MeshInstance3D.new()
 n.mesh=land().faces(list)
 n.material_override=land().skin
 n.set_meta("id","skyline")
 ctx.world.add_child(land().off(n))
 rotors=[]
 for q in info.rotors:
  var b=MeshInstance3D.new()
  b.mesh=land().lib.rotor[0].mesh
  b.material_override=land().skin
  ctx.world.add_child(b)
  b.position=Vector3(q[0]-OFF.x,q[1]-LEVEL,q[2]-OFF.y)
  rotors.append(b)

# Painted boards: one sheet of paintings, cut up over a few big meshes, and the wood that holds them.
func signs():
 var L=land()
 var img=Image.new()
 img.load_webp_from_buffer(FileAccess.get_file_as_bytes("res://models/signs.bin"))
 img.generate_mipmaps()
 var mat=StandardMaterial3D.new()
 mat.albedo_texture=ImageTexture.create_from_image(img)
 mat.roughness=.9
 mat.specular_mode=BaseMaterial3D.SPECULAR_DISABLED
 mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
 var cells={}
 for q in info.paints:
  var c=Vector2i(floori(q[1]/256.),floori(q[3]/256.))
  if not cells.has(c): cells[c]=[[],[]]
  cells[c][0].append(q)
 for q in info.posts:
  var c=Vector2i(floori(q[0]/256.),floori(q[2]/256.))
  if not cells.has(c): cells[c]=[[],[]]
  cells[c][1].append(q)
 for c in cells:
  var mid=Vector3(c.x*256.+128.-OFF.x,0,c.y*256.+128.-OFF.y)
  var V=PackedVector3Array()
  var U=PackedVector2Array()
  var M=PackedVector3Array()
  for q in cells[c][0]:
   var t=Basis(Vector3.UP,q[4])
   var o=Vector3(q[1]-OFF.x,q[2]-LEVEL,q[3]-OFF.y)-mid
   var a=t*Vector3(q[5]*.5,0,0)
   var b=Vector3(0,q[6]*.5,0)
   var r=info.tiles[int(q[0])]
   # You look at the side that faces -z: its left is +x.
   var p=[o+a+b,o-a+b,o-a-b,o+a-b]
   var w=[Vector2(r[0],r[1]),Vector2(r[2],r[1]),Vector2(r[2],r[3]),Vector2(r[0],r[3])]
   for i in [0,1,2,0,2,3]:
    V.append(p[i])
    U.append(w[i])
    M.append(t*Vector3.FORWARD)
  if V.size():
   var arr=[]
   arr.resize(Mesh.ARRAY_MAX)
   arr[Mesh.ARRAY_VERTEX]=V
   arr[Mesh.ARRAY_TEX_UV]=U
   arr[Mesh.ARRAY_NORMAL]=M
   var n=MeshInstance3D.new()
   n.mesh=ArrayMesh.new()
   n.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
   n.material_override=mat
   n.visibility_range_end=900.
   n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   n.set_meta("loose",true)
   ctx.world.add_child(n)
   n.position=mid
  var list=[]
  for q in cells[c][1]:
   var t=Basis(Vector3.UP,q[3])
   var o=Vector3(q[0]-OFF.x,q[1]-LEVEL,q[2]-OFF.y)
   for f in cube(Vector3(q[4],q[5],q[6]),Color(q[7])): list.append([o-mid+t*f[0],o-mid+t*f[1],o-mid+t*f[2],f[3]])
   var x=Transform3D(t,o)
   var k=chunk_of(o)
   if not boards.has(k): boards[k]=[]
   boards[k].append([x,Vector3(q[4],q[5],q[6])])
   if q[1]-q[5]*.5-LEVEL<soil(o)+.9: L.pads.append([Vector2(o.x,o.z),maxf(q[4],q[6])*.5] if q[4]<1. else [Vector2(o.x,o.z),q[4]*.5,Transform3D(t,Vector3(o.x,0,o.z)).affine_inverse(),Transform3D(t,Vector3(o.x,0,o.z)),Vector2.ZERO,Vector2(q[4]*.5,q[6]*.5)])
  if list:
   var n=MeshInstance3D.new()
   n.mesh=L.faces(list)
   n.material_override=L.skin
   n.visibility_range_end=900.
   n.set_meta("loose",true)
   ctx.world.add_child(n)
   n.position=mid
# Something a town put up itself gets solid in the shape of a box.
func firm(id,xf,tight=.8):
 var box=null
 for row in land().lib[id]: box=row.box if box==null else box.merge(row.box)
 var x=xf*Transform3D(Basis.IDENTITY,box.get_center())
 var k=chunk_of(x.origin)
 if not boards.has(k): boards[k]=[]
 boards[k].append([x,Vector3(box.size.x*tight,box.size.y,box.size.z*tight)])
var boards={}            # chunk -> [[where, size]] the wood of every sign

# A fuel stop: a flat roof on posts, two pumps, a small shop.
func gas():
 var c=sites.gas[0]
 var road=near_road(c)
 var way=road[1]
 var yaw=atan2(way.x,way.z)
 var out=(c-road[0])*Vector3(1,0,1)
 out=out.normalized() if out.length()>1. else way.cross(Vector3.UP)
 var mid=road[0]+out*17.
 mid.y=soil(mid)
 var turn=Basis(Vector3.UP,yaw)
 var red=Color("b9432f")
 var white=Color("e6e1d3")
 for z in [-4.6,4.6]:
  var p=mid+turn*Vector3(0,0,z)
  plank(p+Vector3.UP*2.3,Vector3(.35,4.6,.35),white,turn)
  land().pads.append([Vector2(p.x,p.z),.3])
  land().block(p+Vector3.UP*2.3,Vector3(.35,4.6,.35),yaw)
 plank(mid+Vector3.UP*4.75,Vector3(7.6,.5,13.),white,turn)
 plank(mid+Vector3.UP*4.75,Vector3(7.75,.22,13.15),red,turn)
 for z in [-2.,2.]:
  var p=mid+turn*Vector3(0,0,z)
  plank(p+Vector3.UP*.1,Vector3(1.2,.2,2.2),Color("a9a79e"),turn)
  plank(p+Vector3.UP*.95,Vector3(.6,1.5,.9),red,turn)
  plank(p+Vector3.UP*1.45,Vector3(.64,.3,.6),Color("23292c"),turn)
  land().pads.append([Vector2(p.x,p.z),.75])
  land().block(p+Vector3.UP*.9,Vector3(.6,1.7,.9),yaw)
 put("shop2",mid+out*15.,atan2(-out.x,-out.z),Vector2(4.4,4.8),9.,1.,2200.)
 var at=road[0]+out*8.+way*13.
 at.y=soil(at)
 plank(at+Vector3.UP*3.,Vector3(.25,6.,.25),white,turn)
 plank(at+Vector3.UP*6.2,Vector3(.3,1.7,3.),red,turn)
 for d in [-1.,1.]: words("GAS",at+Vector3.UP*6.2+turn*Vector3(.17*d,0,0),Vector3(0,yaw+PI*.5*d,0),.016,Color("f6ecd2"))
 land().pads.append([Vector2(at.x,at.z),.2])
 for q in [[20,-7,1.],[21,8,.2]]: put("car%d"%int(q[0]-19),road[0]+out*q[0]+way*q[1],yaw+q[2],Vector2(1.,2.1),1.4,1.,500.)
 for q in [[11.5,-10.],[11.5,-9.]]: put("barrel",road[0]+out*q[0]+way*q[1],0.,Vector2(.3,.3),.85,1.1,200.)

func near_road(p):
 var best=INF
 var out=[p,Vector3.FORWARD]
 for k in info.roads:
  var line=info.roads[k]
  for i in line.size()-1:
   var a=Vector3(line[i][0]-OFF.x,0,line[i][1]-OFF.y)
   var b=Vector3(line[i+1][0]-OFF.x,0,line[i+1][1]-OFF.y)
   var d=Vector2(a.x-p.x,a.z-p.z).length()
   if d<best and a.distance_to(b)>.5:
    best=d
    out=[a,(b-a).normalized()]
 return out

# The old mine: a timber mouth in the hill with rails, closed for now.
func mine():
 var c=sites.mine[0]
 var best=-INF
 var up=Vector3.FORWARD
 for i in 24:
  var w=Vector3(sin(i*TAU/24.),0,cos(i*TAU/24.))
  var h=soil(c+w*85.)
  if h>best:
   best=h
   up=w
 var at=c+up*44.
 at.y=soil(at)
 var yaw=atan2(up.x,up.z)
 var t=Basis(Vector3.UP,yaw)
 var wood=Color("6d4a30")
 for k in 4:
  var q=at+up*(k*1.6)
  for d in [-1.9,1.9]: plank(q+t*Vector3(d,1.7,0),Vector3(.4,3.8,.4),wood.darkened(.05*k),t)
  plank(q+Vector3.UP*3.65,Vector3(4.9,.45,.45),wood.darkened(.05*k),t)
 for d in [-3.6,3.6]:
  put("crag0",at+t*Vector3(d*1.85,0,4.2),yaw+d,Vector2(1.,1.3),2.2,3.2,1500.)
 for d in [-2.4,0.,2.4]: put("crag1",at+t*Vector3(d*1.3,3.4,7.6),yaw+d,null,0.,3.,1500.).position.y=at.y+2.4
 plank(at+t*Vector3(0,1.7,5.2),Vector3(4.4,3.8,.3),Color("0c0d0f"),t)
 for i in 5: plank(at+t*Vector3(0,.5+i*.62,4.7),Vector3(3.8,.3,.1),wood.lightened(.08*(i%2)),t*Basis(Vector3.BACK,.06*sin(i*2.)))
 words("KEEP OUT",at+t*Vector3(0,1.8,4.6),Vector3(0,yaw+PI,0),.008,Color("d9cfba"))
 land().block(at+t*Vector3(0,2,5),Vector3(5,4,.5),yaw)
 for i in 30:
  var q=at-up*(i*1.1-4.)
  q.y=soil(q)
  plank(q+Vector3.UP*.04,Vector3(1.9,.1,.28),wood,t)
 for d in [-.6,.6]:
  for i in 15:
   var a=at-up*(i*2.2-4.)+t*Vector3(d,0,0)
   var b=a-up*2.2
   a.y=soil(a)+.14
   b.y=soil(b)+.14
   plank((a+b)*.5,Vector3(.09,.11,a.distance_to(b)),Color("73706c"),Basis.looking_at(b-a))
 put("shack",c+t*Vector3(-16,0,8),yaw+1.,Vector2(1.9,1.6),2.8,1.3,900.)
 put("logpile",c+t*Vector3(-12,0,-4),yaw,Vector2(1.2,1.6),1.3,1.2,300.)
 for q in [[8,20],[9.2,20.6],[8.4,22]]: put("barrel",c+t*Vector3(q[0],0,q[1]),0.,Vector2(.3,.3),.85,1.15,200.)

func lakeside():
 # The pier starts where the shore meets the water, whichever way that is.
 var c=sites.dock[0]
 var best=INF
 var out=Vector3.FORWARD
 for i in 32:
  var w=Vector3(sin(i*TAU/32.),0,cos(i*TAU/32.))
  for d in range(4,420,3):
   if soil(c+w*d)<WATER:
    if d<best:
     best=d
     out=w
    break
 if best==INF: return
 var yaw=atan2(out.x,out.z)
 var t=Basis(Vector3.UP,yaw)
 var shore=c+out*(best-4.)
 var top=WATER+.75
 for i in 11:
  var q=shore+out*(i*2.)
  plank(Vector3(q.x,top-.06,q.z),Vector3(2.4,.12,1.9),Color("8a6844").lightened(.04*(i%3)),t)
  if i%3==2:
   for d in [-1.1,1.1]:
    var w=q+t*Vector3(d,0,0)
    plank(Vector3(w.x,top-1.2,w.z),Vector3(.2,3.2,.2),Color("5f452d"),t)
 var mid=shore+out*10.
 add_deck(mid,yaw,Vector2(1.2,11.),top)
 var boat=put("canoe",shore+out*16.+t*Vector3(2.4,0,0),yaw+.2,null,0.,1.3,400.)
 boat.position.y=WATER-.12
 c=shore-out*9.
 put("cabin",c-out*6.+t*Vector3(14,0,0),yaw+PI,Vector2(2.2,1.7),3.,1.35,1400.)
 for d in [-3.,3.]: put("bench",c+t*Vector3(d,0,2),yaw,Vector2(.75,.17),.45,1.1,160.)

var spans=[]             # [inverse, half width, half length, height at each end]
func bridges():
 for b in info.bridges:
  var a=Vector3(b[1]-OFF.x,0,b[2]-OFF.y)
  var c=Vector3(b[3]-OFF.x,0,b[4]-OFF.y)
  var way=(c-a).normalized()
  a-=way*3.
  c+=way*3.
  a.y=soil(a)
  c.y=soil(c)
  var half=b[5]+1.3
  var long=Vector2(a.x-c.x,a.z-c.z).length()
  var t=Basis(Vector3.UP,atan2(way.x,way.z))
  spans.append([Transform3D(t,Vector3((a.x+c.x)*.5,0,(a.z+c.z)*.5)).affine_inverse(),half,long*.5,a.y+.03,c.y+.03])
  var n=int(long/.9)
  for i in n:
   var p=a.lerp(c,(i+.5)/n)+Vector3.DOWN*.05
   plank(p,Vector3(half*2.,.16,.84),Color("8a6844").lightened(.05*fmod(i*.37,1.)),t)
  for d in [-1.,1.]:
   var side=t*Vector3(d*(half-.12),0,0)
   for i in int(long/3.)+1:
    var p=a.lerp(c,i*3./long)+side
    var deep=clampf(p.y-soil(p)+1.,3.,95.)
    var thick=.24 if deep<9. else .6
    # High up, only every fourth pair goes all the way down.
    if deep>9. and i%4: deep=1.6
    plank(p+Vector3.UP*(1.1-deep*.5),Vector3(thick,deep,thick),Color("5f452d"),t)
    if deep>9. and d>0.:
     for h in range(1,int(deep/7.)): plank(p-side+Vector3.DOWN*h*7.,Vector3(half*2.,.3,.3),Color("5f452d"),t)
   plank((a+c)*.5+side+Vector3.UP*1.05,Vector3(.14,.16,a.distance_to(c)),Color("75543a"),Basis.looking_at(c-a))
   var w=(a+c)*.5+side
   var xf=Transform3D(t,Vector3(w.x,0,w.z))
   land().pads.append([Vector2(w.x,w.z),long*.5,xf.affine_inverse(),xf,Vector2.ZERO,Vector2(.1,long*.5)])

func on_bridge(p):
 for s in spans:
  var l=s[0]*Vector3(p.x,0,p.z)
  if absf(l.x)<s[1] and absf(l.z)<s[2]: return lerpf(s[3],s[4],l.z/s[2]*.5+.5)
 return -INF

func build():
 draw_ground()
 settle_herds()
 sort_roads()
 home_build()
 night_button()
 zone()
 dam()
 set_scene()
 wires()
 signs()
 bridges()
 towers()
 cabins()
 farms()
 gas()
 mine()
 lakeside()
 for q in [[-38,-46,2.2],[-24.5,-42,1.],[-25.6,-42.6,.3]]: put("crate",Vector3(q[0],0,q[1]),q[2],Vector2(.38,.38),.7,1.2,200.)
 put("sign",Vector3(-25.3,0,-8.6),PI,null,0.,1.1,200.)
 for n in rotors: n.set_meta("loose",true)
 bake()

func begin():
 super()
 wild=preload("res://systems/lowwild.gd").new(ctx)
 town=preload("res://systems/lowtown.gd").new(ctx)
 town.start()
 knot=preload("res://systems/lowknot.gd").new(ctx)
 knot.start()
 frost=preload("res://systems/lowfrost.gd").new(ctx)
 frost.start()
 shops=preload("res://systems/lowshops.gd").new(ctx)
 shops.start()
 swim=preload("res://systems/lowswim.gd").new(ctx)
 wild.start()
 thick=[.4,.7,1.,1.35][land().lights.step]
 ctx.earned=0
 follow_eye()
 stream(true)

# ---------------------------------------------------------------- every frame

func stations(): return STATIONS.slice(0,4)+[["TRUCKS",Vector3(-25.9,0,-9.),1.9],["SKIP TO NIGHT" if sky()<.5 else "SKIP TO MORNING",Vector3(-2.6,.5,-5.5),2.1]]

# For testing, until he has no more use for it: a button next to the front door that
# jumps to full night, or from the night to seven in the morning.
func skip_time():
 clock=60. if sky()>=.5 else DAY+DUSK+60.
 ctx.say("NIGHT" if clock>DAY else "MORNING",2.)

func night_button():
 var at=Vector3(-2.6,FLOOR+1.35,-5.74)
 plank(at,Vector3(.46,.6,.06),Color("2b2f36"))
 plank(at+Vector3(0,-.08,.05),Vector3(.2,.2,.07),Color("c8402f"))
 words("NIGHT\nDAY",at+Vector3(0,.17,.035),Vector3.ZERO,.0011,Color("f4efdf"))

func hands_full():
 var T=land().trucks
 return bool(T.me or T.carried or land().haul.hold or land().limbs.carry or land().puppet or land().down>0. or wire().helping>0. or Vector2(ctx.origin.x,ctx.origin.z).length()>40. and not (shops!=null and shops.inside()))

func station():
 if hands_full(): return ""
 var s=shops.station() if shops!=null else ""
 return s if s!="" else super()

func wall_pick():
 var r=super() if ctx.origin.length()<40. else -1
 return shops.pick() if r<0 and shops!=null else r
func hang_guns():
 super()
 if shops!=null and shops.wall!=null: shops.hang(shops.wall)

func tick(dt):
 super(dt)
 pvp=ctx.party.active
 rescue=pvp
 follow_eye()
 map_cursor()
 chunk_time-=dt
 if chunk_time<=0.:
  chunk_time=.05
  stream()
 wild.tick(dt)
 town.tick(dt)
 knot.tick(dt)
 frost.tick(dt)
 shops.tick(dt)
 swim.tick(dt)
 ctx.get_viewport().use_occlusion_culling=town.walled or knot.walled or frost.walled
 sun_to_all()
 burn()
 grass_mat.set_shader_parameter("who",ctx.origin)
 snowfall(dt)
 grass_mat.set_shader_parameter("cover",land().skin.get_shader_parameter("cover") if land().skin.get_shader_parameter("cover")!=null else 0.)
 var more=[.4,.7,1.,1.35][land().lights.step]
 if more!=thick:
  thick=more
  toss_out(turf,Vector2i(-999,-999),0)
 pass_time(dt)
 for i in rotors.size(): rotors[i].rotation.z=ctx.elapsed*(.5+.06*(i%3))+i
 float_up(dt)
 if indoors(ctx.origin):
  ctx.rockets=maxi(ctx.rockets,2)
  ctx.grenades=maxi(ctx.grenades,3)
  ctx.mines=maxi(ctx.mines,2)
 if not wire().boss(): return
 for e in land().actors.duplicate():
  if land().haul.carcass(e) and inside(land().haul.middle(e)): sell(e)
 look_in-=dt
 if look_in<=0.:
  look_in=.6
  tend()

func carry(dt):
 if climbing>0.:
  climb(dt)
  return true
 if land().step.climb(dt): return true
 if knot!=null and knot.glide(dt): return true
 if frost!=null and frost.glide(dt): return true
 if land().looks.open: return true
 return ctx.porch.camera(dt)

func press(k): return swim.press(k) or town.press(k) or knot.press(k) or frost.press(k) or shops.press(k) or press_ladder(k)
func mind(e,dt): return knot!=null and (knot.mind(e,dt) or frost!=null and frost.mind(e,dt))
func white(): return frost.white() if frost!=null and frost.lake!=null else 0.
func snapshot(): return [clock,town.state(),knot.state(),frost.state()]
func receive(s):
 if absf(s[0]-clock)>1.: clock=s[0]
 if s.size()>1: town.receive(s[1])
 if s.size()>2: knot.receive(s[2])
 if s.size()>3: frost.receive(s[3])

# Guests ask for the trucks as well.
func asked(_from,what,a):
 if what=="trucks": bring_trucks()
 else:
  town.asked(what)
  knot.asked(what)
  frost.asked(what,a)
func ping(body,at,s): return (not s.has("ghost") and town.ping(body)) or super(body,at,s)
func bring_trucks():
 var T=land().trucks
 for i in T.trucks.size():
  var t=T.trucks[i]
  if T.me==t or wire().taken(t,-1) or wire().taken(t,1): continue
  T.recall(t,parked[i][0],parked[i][1])

func point_at(p,name,color=null):
 if color==null: color=ctx.GOLD
 var l=ctx.cam.global_transform.affine_inverse()*p
 var q=Vector2(640,360)
 if l.z<-.3: q=ctx.cam.unproject_position(p)*Vector2(1280./ctx.ui.size.x,720./ctx.ui.size.y)
 else: q+=Vector2(l.x,maxf(-l.y,.2)).normalized()*900.
 q=q.clamp(Vector2(50,110),Vector2(1230,600))
 ctx.ui.draw_colored_polygon(PackedVector2Array([q+Vector2(0,9),q+Vector2(-7,-3),q+Vector2(0,-9),q+Vector2(7,-3)]),color)
 if name!="": ctx.txt(q.x-80,q.y-16,"%s   %d m"%[name,int(ctx.origin.distance_to(p))],13,color,160,HORIZONTAL_ALIGNMENT_CENTER)

func hud():
 var where=AREAS[area_at(ctx.origin)]
 ctx.rect(20,20,274,67,ctx.INK)
 ctx.txt(35,46,where,19,ctx.MINT)
 ctx.txt(35,73,"$%d"%ctx.data.cash,16,ctx.GOLD)
 ctx.txt(190,73,hour(),15,ctx.WHITE,92,HORIZONTAL_ALIGNMENT_RIGHT)
 if land().haul.hold: point_at(Vector3(SELL.x,soil(SELL)+.8,SELL.z),"SELL")
 hint_ladder()
 town.hud()
 knot.hud()
 frost.hud()
 shops.hud()
 swim.hud()
 ctx.porch.home_hud()

# A click on the field map puts you there, with the truck if you are at its wheel.
var map_was=false
func map_cursor():
 var on=land().kit.map_open
 if on==map_was: return
 map_was=on
 # Zoomed in it opens where you are.
 if on and map_zoom>1.:
  look_at_map=spot_on(ctx.origin)
  frame_map()
 if ctx.porch.sheet=="" and not land().looks.open: Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED

func travel(at):
 var q=(at-Vector2(425,105))/430.
 if q.x<0. or q.y<0. or q.x>1. or q.y>1.: return
 q=look_at_map+(q-Vector2(.5,.5))/map_zoom
 var T=land().trucks
 if land().down>0. or land().puppet or climbing>0. or wire().helping>0.: return
 if T.me and T.seat!=1 or T.bed or T.carried:
  ctx.say("GET OUT FIRST   /   OR TAKE THE WHEEL",1.6)
  return
 var p=Vector3(q.x*HALF*2.-HALF-OFF.x,0,q.y*HALF*2.-HALF-OFF.y)
 var back=rim(p,0.)
 if back: p=back[0]
 if T.me:
  if T.me.air or T.me.over: return
  if soil(p)<water_level(p)-.6 and on_bridge(p)==-INF or steepness(p).length()>.5:
   ctx.say("THE TRUCK CAN'T STAND THERE",1.6)
   return
 if land().haul.hold: land().haul.let_go()
 ctx.origin=Vector3(p.x,height(p),p.z)
 ctx.speed=Vector3.ZERO
 ctx.vertical=0.
 stream(true)
 p=land().slide(p,1.9 if T.me else .5)
 p.y=maxf(height(p),water_level(p)-SWIM)
 ctx.origin=p
 if T.me:
  var t=T.me
  t.speed=0.
  t.slip=0.
  t.spin=0.
  t.core.reset()
  t.root.transform=Transform3D(Basis(Vector3.UP,t.heading),p+Vector3.UP*.05)
  T.follow_pad(t)
 land().kit.map_open=false
 ctx.sound.own("page")

# The field map: the whole country from above.
func chart(): return store.chart
func spot_on(p): return Vector2(p.x+OFF.x+HALF,p.z+OFF.y+HALF)/(HALF*2.)
func on_chart(p): return (spot_on(p)-look_at_map)*map_zoom+Vector2(.5,.5)

# The wheel zooms on whatever is under the cursor, holding the right button drags.
const CLOSEST=12.
var map_zoom=1.
var look_at_map=Vector2(.5,.5)
func frame_map():
 var h=.5/map_zoom
 look_at_map=look_at_map.clamp(Vector2(h,h),Vector2(1.-h,1.-h))
func view_of_map(): return Rect2(look_at_map-Vector2(.5,.5)/map_zoom,Vector2.ONE/map_zoom)

func zoom_map(at,by):
 var q=((at-Vector2(425,105))/430.).clamp(Vector2.ZERO,Vector2.ONE)-Vector2(.5,.5)
 var under=look_at_map+q/map_zoom
 map_zoom=clampf(map_zoom*by,1.,CLOSEST)
 look_at_map=under-q/map_zoom
 frame_map()

func drag_map(by):
 look_at_map-=by/430./map_zoom
 frame_map()
