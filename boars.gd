extends RefCounted
const Craft=preload("res://craft.gd")

# Cross sections run from nose to tail. All geometry is shared across a herd.
var meshes={}
var mats={}
var kind=0
var anchors={}
var animal
var hide_color=""
var hair=""
const COAT=["cf8355","995348","555367"]
const MANE=["372524","2a1f23","635b5b"]

func material(c):
 if not mats.has(c):
  var m=StandardMaterial3D.new()
  m.albedo_color=Color(c)
  m.roughness=.96
  m.metallic_specular=.24
  m.vertex_color_use_as_albedo=true
  m.vertex_color_is_srgb=true
  m.cull_mode=BaseMaterial3D.CULL_DISABLED
  if c=="ffad28" or c=="ff591e": m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  mats[c]=m
 return mats[c]

func place(parent,key,at,c,st=null):
 var id=str(kind)+key
 if not meshes.has(id):
  # Keep hull inputs CPU-side so an explosion never reads back a new GPU mesh.
  var arrays=st.commit_to_arrays()
  Craft.soften(arrays,.46)
  var mesh=ArrayMesh.new()
  mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
  mesh.set_meta("hull_points",arrays[Mesh.ARRAY_VERTEX])
  mesh.surface_set_material(0,material(c))
  meshes[id]=mesh
 var n=MeshInstance3D.new()
 n.mesh=meshes[id]
 parent.add_child(n)
 n.position=at
 return n

func face(st,a,b,c,center):
 var norm=(c-a).cross(b-a)
 if norm.length_squared()<.000000000001: return
 if norm.dot((a+b+c)/3.-center)<0:
  var old=b
  b=c
  c=old
  norm=-norm
 st.set_normal(norm.normalized())
 for p in [a,b,c]:
  var t=smoothstep(-.31,.23,p.y)
  st.set_color(Color(.79+.21*t,.74+.26*t,.73+.27*t))
  st.add_vertex(p)

func shell(parent,key,at,c,rings):
 if meshes.has(str(kind)+key): return place(parent,key,at,c)
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 var prev
 var pc
 for i in rings.size():
  var ring=rings[i]
  var center=Vector3.ZERO
  for p in ring: center+=p
  center/=ring.size()
  if i>0:
   var inside=(pc+center)*.5-at
   for k in ring.size():
    var j=(k+1)%ring.size()
    var a=prev[k]-at
    var b=prev[j]-at
    var v=ring[k]-at
    var w=ring[j]-at
    if (i+k)%2:
     face(st,a,b,v,inside)
     face(st,b,w,v,inside)
    else:
     face(st,a,b,w,inside)
     face(st,a,w,v,inside)
    if i==1: face(st,pc-at,a,b,inside)
    if i==rings.size()-1: face(st,center-at,v,w,inside)
  prev=ring
  pc=center
 return place(parent,key,at,c,st)

# Cut at existing edge loops. Keep the living mesh's local coordinates
# so pre-existing wound shader positions remain valid after separation.
func section(parent,t,source,index,origin):
 kind=t
 var rings=source.mesh.get_meta("rings")
 var bounds=[0,2,4,7]
 var first=bounds[index]
 var last=bounds[index+1]
 var key="section"+str(index)
 var skin=shell(parent,key,source.position,COAT[t],rings.slice(first,last+1))
 skin.position-=origin
 skin.material_override=source.material_override
 if skin.material_override and skin.material_override.next_pass:
  skin.material_override=skin.material_override.duplicate()
  skin.material_override.next_pass=source.material_override.next_pass.duplicate()
  skin.material_override.next_pass.set_shader_parameter("pivot",skin.get_aabb().get_center())
 for end in [first,last]:
  if end in [0,7]: continue
  var sign_z=-1. if end==first else 1.
  var center=(rings[end][0]+rings[end][6])*.5
  var cut=[]
  for layer in 3:
   var edge=[]
   for i in rings[end].size():
    var point=center.lerp(rings[end][i],[.978,.84,.47][layer])
    point.z+=sign_z*(.004+layer*.019+(.008*(i%3) if layer else 0.))
    edge.append(point)
   cut.append(edge)
  var cap=shell(parent,key+"cut"+str(end),center,"852633",cut)
  cap.position-=origin
  var spine=center.lerp(rings[end][0],.46)
  var bone=[]
  for layer in 2:
   var edge=[]
   for i in 7:
    var a=TAU*i/7.
    edge.append(spine+Vector3(.063*cos(a),.046*sin(a),sign_z*(.018+layer*(.067+.013*cos(3*a)))))
   bone.append(edge)
  var tip=shell(parent,key+"bone"+str(end),spine,"e0c39c",bone)
  tip.position-=origin


var fur:Color
var dark:Color
var mane:Color
var tip:Color
var ink=Color("241c24")
var bone=Color("dfbf8e")
var rng=RandomNumberGenerator.new()
var head_mode=false
var serial=0
var parent_leg
const UNIT=.445

func hog_space(p):
 if head_mode: p=p.rotated(Vector3.BACK,[-.18,.334,.166][kind])+Vector3(-.95,1.47,0)
 return Vector3(p.z,p.y,p.x)*UNIT

func make_part(raw,c):
 var rings=[]
 var mid=Vector3.ZERO
 for row in raw:
  var ring=[]
  for point in row:
   var v=hog_space(point)
   if parent_leg!=null: v=(v-parent_leg.position)/parent_leg.scale
   mid+=v
   ring.append(v)
  rings.append(ring)
 mid/=rings.size()*rings[0].size()
 var main=serial==0 or (head_mode and not animal.has_meta("skull_ready"))
 if main and head_mode: animal.set_meta("skull_ready",true)
 var node=shell(parent_leg if parent_leg!=null else animal,"wild"+str(serial),mid,c.to_html(false),rings)
 serial+=1
 if main: node.mesh.set_meta("rings",rings)
 elif parent_leg==null:
  var root=(rings[0][0]+rings[0][rings[0].size()/2])*.5
  anchors[node]=mid if raw.size()==6 else root
  if head_mode: node.set_meta("cranial",true)
 return node

func leg_mesh(pos,hip,knee,ankle,width):
 var centers=PackedVector3Array([hip-pos,hip.lerp(knee,.52)-pos,knee-pos,ankle-pos,ankle-pos-Vector3.UP*.056])
 var rings=[]
 var size=Vector3(.21,.54,.24)
 for j in 5:
  var ring=[]
  for k in 8:
   var theta=TAU*k/8.
   var radius=[width,width*.81,.229,.145,.13][j]*UNIT
   ring.append((centers[j]+Vector3(cos(theta)*radius,0,sin(theta)*radius))/size)
  rings.append(ring)
 var part=shell(animal,"leg"+str(serial),Vector3.ZERO,dark.to_html(false),rings)
 serial+=1
 part.position=pos
 part.scale=size
 part.set_meta("centers",centers)
 part.set_meta("hip",hip)
 return part

func tube(ps,rs,c,n=7,flat=1.0):
 var rings=[]
 var d=(ps[-1]-ps[0]).normalized()
 var u=d.cross(Vector3.BACK if abs(d.z)<.88 else Vector3.UP).normalized()
 var v=d.cross(u)
 for j in ps.size():
  var r=[]
  for i in n:
   var t=TAU*i/n
   r.append(ps[j]+rs[j]*(u*cos(t)+v*sin(t)*flat))
  rings.append(r)
 return make_part(rings,c)
func loft(data,c,n=10):
 var rings=[]
 for q in data:
  var r=[]
  for i in n:
   var t=TAU*i/n
   r.append(Vector3(q[0],q[1]+q[2]*cos(t),q[3]*sin(t)))
  rings.append(r)
 return make_part(rings,c)
func oval(p,s,c,n=8):
 var rings=[]
 for j in 6:
  var r=[]
  var t=PI*j/5
  for i in n:
   var a=TAU*i/n
   r.append(p+s*Vector3(-cos(t),sin(t)*cos(a),sin(t)*sin(a)))
  rings.append(r)
 return make_part(rings,c)

func build(n,index):
 kind=index
 animal=n
 animal.remove_meta("skull_ready")
 serial=0
 anchors={}
 head_mode=false
 parent_leg=null
 var legs=[]
 rng.seed=120+kind
 fur=Color(["cf8355","995348","555367"][kind])
 dark=Color(["884e40","61393c","353043"][kind])
 mane=Color(["934f37","4c3036","363040"][kind])
 tip=Color(["ffdaa1","db8055","c1b8ac"][kind])
 var k=kind
 var h=.12*k
 var torso=loft([[-1.34,1.42,0,0],[-1.13,1.46,.62,.55],[-.65,1.51,.83+h,.72+h],[-.12,1.46,.8+h,.73+h*.6],[.58,1.43,.69,.64],[1.04,1.39,.69,.65],[1.37,1.42,.48,.46],[1.51,1.48,0,0]],fur,12)
 for s in [-1,1]:
  for front in [true,false]:
   var x=-.79 if front else .94
   var z=s*(.45+(h if front else 0.0))
   var sign1=1 if front else -1
   var step=(.49 if k==1 else .16)*s*sign1
   var foot=x-step+(.12 if !front else -.04)
   var a=Vector3(x,1.36,z)
   var b=Vector3(x+.16*sign1-step*.46,.68,z)
   var f=Vector3(foot,.22,z)
   var hip=hog_space(a)
   var pos=hip-Vector3.UP*.27
   var leg=leg_mesh(pos,hip,hog_space(b),hog_space(f),.42+h*.38)
   legs.append(leg)
   parent_leg=leg
   for toe in [-1,1]:
    var p=Vector3(foot-.056,.013,z+toe*.081)
    tube([p-Vector3.UP*.009,p,p+Vector3(.06,.165,0)],[0,.122,.083],ink,6,.78)
   parent_leg=null
  if k==0:
   for j in 2:
    var y=1.62+j*.24
    var stripe=tube([Vector3(-.48,y,.69*s),Vector3(.11,y+.04,(.73-.1*j)*s),Vector3(.61,y-.02,(.63-.12*j)*s),Vector3(1.2,y-.11,(.56-.08*j)*s)],[0,.081,.065,0],tip,6,.65)
    stripe.set_meta("stripe",true)
  else:
   for j in 3:
    var p=Vector3(-.98+j*.29,1.73+h,(.64+h)*s)
    tube([p+Vector3(-.17,.27,-.14*s),p,p+Vector3(.28,-.59,.08*s)],[0,.249,0],mane,6,.68)
 for i in (6 if k==0 else 12):
  var x=-1.16+i*.19
  var y=2.18+h-.24*abs(x+.52)
  var tall=(.21+.19*k)*rng.randf_range(.72,1.12)*(1.0-.44*abs(x+.55))
  var p=Vector3(x,y,0)
  var crest=tube([p+Vector3(0,-.3,0),p,p+Vector3(.132,tall*.72,0),p+Vector3(.24+.09*k,tall,0)],[.29,.25,.126,.018],mane,6,1.5)
  if k==2:
   var tuft_tip=tube([p+Vector3(.14,.12,0),p+Vector3(.43,tall+.08,0)],[.15,0],tip,5,1.32)
   tuft_tip.set_meta("base",crest)
 var tail=Vector3(1.31,1.7,0)
 var tail_part=tube([tail,tail+Vector3(.34,.12,0),tail+Vector3(.48,-.12,.07),tail+Vector3(.43,-.44,.12)],[.11,.074,.058,.035],dark)
 var tuft=oval(tail+Vector3(.43,-.45,.12),Vector3(.098,.155,.08),mane)
 tuft.set_meta("base",tail_part)
 head_mode=true
 
 var skull=loft([[-1.58,-.22,0,0],[-1.4,-.22,.3,.35],[-1.0,-.13,.37,.39],[-.63,.035,.593,.56],[-.26,.1,.68,.64],[.24,0,.53,.54],[.44,0,0,0]],fur)
 var nose=loft([[-1.545,-.21,0,0],[-1.54,-.21,.263,.346],[-1.43,-.21,.284,.366],[-1.32,-.21,.244,.34]],Color("a05e51") if k==0 else dark.lightened(.08))
 oval(Vector3(-.98,-.414,0),Vector3(.502,.16,.36),dark)
 for s in [-1,1]:
  var nostril=oval(Vector3(-1.546,-.174,.15*s),Vector3(.022,.092,.065),ink)
  nostril.set_meta("base",nose)
  var p=Vector3(-.771,.156,.502*s)
  var eye=oval(p,Vector3(.146,.162,.089),ink)
  eye.set_meta("orbit",s)
  var iris=oval(p+Vector3(-.046,.043,.077*s),Vector3(.045,.047,.028) if k==0 else Vector3(.074,.054,.04),Color("fff4cf") if k==0 else Color("ff9729"))
  iris.set_meta("base",eye)
  if k>0:
   tube([p+Vector3(-.247,.0,-.105*s),p+Vector3(.021,.127,0),p+Vector3(.41,.3,.09*s)],[.065,.154,0],dark,5)
  var ear=Vector3(-.34,.53,.405*s)
  var top=ear+Vector3(.18+.153*k,.66-.166*k,.38*s)
  var outer= tube([ear-Vector3.UP*.14,ear,ear.lerp(top,.69),top],[.14,.273,.128,.035],dark,5,.63)
  var inner= tube([ear+Vector3(-.139,-.016,.068*s),ear.lerp(top,.82)+Vector3(-.06,0,.03*s)],[.138,0],Color("cf7860"),5,.63)
  inner.set_meta("base",outer)
  var t=Vector3(-1.13,-.41,.248*s)
  var l=[.49,.86,1.41][k]
  tube([t,t+l*Vector3(-.106,-.02,.28*s),t+l*Vector3(-.26,.113,.434*s),t+l*Vector3(-.31,.32,.477*s),t+l*Vector3(-.246,.57,.48*s)],[.144*l,.149*l,.118*l,.068*l,0],bone)
  if k==2:
   tube([t+Vector3(.31,.08,0),t+Vector3(.25,.04,.42*s),t+Vector3(.15,.31,.65*s)],[.17,.134,0],bone)

 return {"n":n,"legs":legs,"hide":[torso,skull],"anchors":anchors,"snout":nose,"tail":tail_part}

