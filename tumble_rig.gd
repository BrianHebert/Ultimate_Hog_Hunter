extends RefCounted
const Craft=preload("res://craft.gd")

# Bake the editable clothing scene into joint-local meshes once per palette.
# The same surfaces feed the preview, kinematic poses, damage system and ragdoll.
const SOURCE=preload("res://Tumble.tscn")
const LABELS=["Shirt","Hips","Face","Eyes","Hair","Whiskers","LeftThigh","LeftBoot","LeftSleeve","LeftForearm","LeftHand","PocketL","SeamL","RightThigh","RightBoot","RightSleeve","RightForearm","RightHand","PocketR","SeamR","Shin0","Shin1"]
var palette=[]
var meshes=[]
var frames=[]
var buckets=[]
var source

func prepare(swatches):
 if palette!=swatches:
  palette=swatches.duplicate()
  bake()
 
func hand_mesh(index):
 return meshes[10+7*index]

func dress(parent,swatches):
 prepare(swatches)
 for i in meshes.size():
  var node=MeshInstance3D.new()
  node.name=LABELS[i]
  if i in [6,13,20,21]: node.set_meta("leg_axis",true)
  node.mesh=meshes[i]
  node.transform=frames[i]
  parent.add_child(node)

func add(index,path,ids,paint=-1,shade=1.):
 var group=source.get_node(path)
 for id in ids:
  var m=group.get_child(id)
  var local=m.transform
  var p=group
  while p!=source:
   local=p.transform*local
   p=p.get_parent()
  # The boot cuff ends below the shin midpoint. Extend the trouser hem
  # into the boot to keep it closed while flexing the ankle.
  if path=="Boots":
   local.origin.y=local.origin.y*.83-.008
   local.origin.z-=.011
   local.basis=Basis.from_scale(Vector3(1.,.83,1.))*local.basis
  if index in [6,13]:
   local.origin.y=.74+(local.origin.y-.74)*1.14
   local.basis=Basis.from_scale(Vector3(1.,1.14,1.))*local.basis
  if index in [20,21]:
   local.origin.y=.45+(local.origin.y-.45)*1.42
   local.basis=Basis.from_scale(Vector3(1.,1.42,1.))*local.basis
  local.origin.y-=.855
  var color=m.get_active_material(0).albedo_color if paint<0 else Color(palette[paint])
  color=color.darkened(1.-shade)
  buckets[index].append([Craft.block() if m.mesh is BoxMesh and path.begins_with("Head/") else m.mesh,local,color])

# Clip the sculpt to the head centerline before mirroring so no faces overlap.
func symmetric_hair(st,arr,ids,xf,norm):
 for base in range(0,ids.size(),3):
  var poly=[]
  for j in 3:
   var a=ids[base+j]
   var b=ids[base+(j+1)%3]
   var p=xf*arr[Mesh.ARRAY_VERTEX][a]
   var q=xf*arr[Mesh.ARRAY_VERTEX][b]
   var n=norm*arr[Mesh.ARRAY_NORMAL][a]
   if p.x>=0.: poly.append([p,n])
   if p.x*q.x<0.:
    var t=p.x/(p.x-q.x)
    var edge=p.lerp(q,t)
    edge.x=0.
    poly.append([edge,n.lerp(norm*arr[Mesh.ARRAY_NORMAL][b],t)])
  for j in range(2,poly.size()):
   for side in [1,-1]:
    var sign_x=Vector3(side,1,1)
    for k in ([0,j-1,j] if side==1 else [0,j,j-1]):
     st.set_normal(poly[k][1].normalized()*sign_x)
     st.add_vertex(poly[k][0]*sign_x)

func segment(index,a,b,width):
 var q=Quaternion(Vector3.UP,(b-a).normalized())
 if index in [6,13,20,21]: q=Quaternion(Vector3.DOWN,(b-a).normalized())*Quaternion(Vector3.RIGHT,PI)
 frames[index]=Transform3D(Basis(q)*Basis.from_scale(Vector3(width,a.distance_to(b)+.015,width)),(a+b)*.5)

func detail(index,pos,size,tint,tilt=0.):
 var xf=Transform3D(Basis(Vector3.BACK,tilt)*Basis.from_scale(size),frames[2].origin+pos)
 buckets[index].append([Craft.block(),xf,tint])

# The eight scalp facets taper from a squared hairline into a short fade.
func crew_cut(tint):
 var cap=profile_mesh([[.128,.281,.252],[.159,.296,.27],[.201,.288,.26],[.244,.252,.229],[.273,.186,.171],[.28,.104,.096]],20)
 cap.set_meta("locks",true)
 buckets[4].append([cap,Transform3D(Basis.IDENTITY,frames[2].origin+Vector3(0,0,-.041)),tint])
# All details are baked into their owner's surface, keeping the rig layout.
var pebble
func sculpt(index,at,size,tint,roll=0.):
 if pebble==null:
  pebble=SphereMesh.new()
  pebble.radial_segments=10
  pebble.rings=5
  pebble.height=1.
 var basis=Basis(Vector3.BACK,roll)*Basis.from_scale(size)
 buckets[index].append([pebble,Transform3D(basis,frames[2].origin+at),tint])

# Closed profiles use local Y and two radii. Normals keep some of each facet.
func profile_mesh(rows,count):
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 st.set_smooth_group(-1)
 var last=[]
 for row in rows:
  var ring=[]
  for j in count:
   var a=TAU*j/count
   ring.append(Vector3(sin(a)*row[1],row[0],cos(a)*row[2]))
  for j in count:
   var k=(j+1)%count
   if last.is_empty():
    for v in [Vector3.UP*row[0],ring[k],ring[j]]: st.add_vertex(v)
   else:
    for v in [last[j],ring[k],last[k],last[j],ring[j],ring[k]]: st.add_vertex(v)
   if row==rows.back():
    for v in [Vector3.UP*row[0],ring[j],ring[k]]: st.add_vertex(v)
  last=ring
 st.generate_normals()
 var arr=st.commit_to_arrays()
 Craft.soften(arr,.82)
 var mesh=ArrayMesh.new()
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
 return mesh

func portrait():
 var skin=Color(palette[2])
 var face=profile_mesh([[-.272,.068,.082],[-.255,.136,.144],[-.215,.212,.202],[-.163,.267,.239],[-.11,.297,.265],[-.068,.314,.278],[-.025,.322,.284],[.035,.323,.286],[.108,.315,.282],[.176,.305,.271],[.215,.282,.246],[.25,.227,.201],[.263,.129,.122]],20)
 # Leave room for the close fade and narrow harness on uncovered heads.
 var face_arr=face.surface_get_arrays(0)
 var coords=face_arr[Mesh.ARRAY_VERTEX]
 for i in coords.size():
  var v=coords[i]
  var tight=palette[5] in [1,3,4,5,6,7,8,11,12,13]
  var t=smoothstep(.03,.11,v.y)
  if tight:
   v.x*=1.-.067*t
   v.z=v.z*(1.-.111*t)-.012*t
  coords[i]=v
 face_arr[Mesh.ARRAY_VERTEX]=coords
 face=ArrayMesh.new()
 face.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,face_arr)
 face.set_meta("blush",true)
 buckets[2].append([face,Transform3D(Basis.IDENTITY,frames[2].origin+Vector3(0,0,-.026)),skin])
 for d in [-1,1]:
  var eye=Transform3D(Basis(Vector3.UP,-.34*d),frames[2].origin+Vector3(.113*d,-.046,-.29))
  for layer in [
   [Vector3.ZERO,Vector3(.078,.068,.021),"d9b298"],
   [Vector3(-.004*d,.002,-.007),Vector3(.059,.072,.019),"76412a"],
   [Vector3(-.004*d,.007,-.012),Vector3(.044,.058,.016),"321f24"],
   [Vector3(-.014,.018,-.019),Vector3(.015,.016,.006),"fff6df"],
   [Vector3(.004*d,.031,-.007),Vector3(.076,.015,.014),"442723"],
   [Vector3(.003*d,.065,.006),Vector3(.074,.014,.018),"654034"]]:
   sculpt(3,layer[0],layer[1],Color(layer[2]),-.09*d)
   buckets[3].back()[1]=eye*Transform3D(buckets[3].back()[1].basis,layer[0])
 sculpt(2,Vector3(0,-.092,-.299),Vector3(.024,.023,.014),skin.lerp(Color("9b4932"),.46))
 var cloth=Color(palette[0])

 var knit=profile_mesh([[-.082,.235,.176],[-.056,.254,.193],[.028,.266,.202],[.1,.258,.19],[.23,.234,.178],[.339,.256,.189],[.389,.236,.168],[.43,.137,.107]],12)
 buckets[0].append([knit,Transform3D.IDENTITY,cloth])
func smile():
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 var prev=[]
 for i in 13:
  var t=(i-6)/6.
  var y=-.181+.014*t*t
  var z=-.258-.004*t*t
  var p=Vector3(t*.048,y,z)
  var w=.0058-.0035*pow(absf(t),4)
  var edge=[p-Vector3.UP*w,p+Vector3.UP*w]
  if i:
   for v in [prev[0],edge[0],edge[1],prev[0],edge[1],prev[1]]:
    st.set_normal(Vector3.FORWARD)
    st.add_vertex(v)
  prev=edge
 buckets[5].append([st.commit(),frames[2],Color("582e29")])

# Continuous crown, fringe, temples and nape. Follow the scalp around the ears.
func swept_hair(cut,tint,strapped):
 var long_hair=cut!=0
 var edge=[.071,.052,.045,.066,.104,.062,.018,-.047,-.029,.035,.06,.034,-.028,-.096,-.128,-.137,-.146,-.15,-.151]
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 st.set_smooth_group(-1)
 var last=[]
 for j in 19:
  var a=j*PI/18.
  var front=maxf(0.,cos(a))
  var back=smoothstep(9.,14.,j)
  var wave=sin(3.*a)*.009+cos(9.*a)*.009
  var hem=edge[j]-(.151+.022*cos(a*8.))*back if long_hair else edge[j]
  var lock=sin(a*14.)*.019+cos(a*7.)*.009
  hem+=lock*(1. if long_hair else .72)
  var line=[]
  for row in [[hem+.027,.895],[hem,1.],[lerpf(hem,.22,.32),1.046],[.158,1.04],[.231,.96],[.288,.75],[.323,.43],[.335,0.]]:
   var y=row[0]
   var r=row[1]
   var spread=1.-smoothstep(.0,.22,y)
   var volume=wave*spread+.009*cos(12.*a+.6*spread)*sin(a)*spread
   var radius=.345+volume+(.026*spread*back if long_hair else 0.)
   var depth=.331+volume+.027*front
   if strapped:
    radius=minf(radius,.329)
    depth=minf(depth,.318)
    y-=.034*smoothstep(.21,.34,y)

   var ang=a+sin(2.*a)*(.15*front*spread-.17*smoothstep(.07,.29,y))
   var ridge=cos(12.*a)*.013+sin(7.*a)*.009
   if not strapped or y<.095:
    radius+=ridge
    depth+=ridge
    y+=ridge*r*smoothstep(.11,.30,y)
   line.append(Vector3(sin(ang)*radius*r,y,-cos(ang)*depth*r-.012))
  if j:
   for p in [last[0],line[0],Vector3(0,.077,0)]: st.add_vertex(p)
   for k in range(1,line.size()):
    for p in ([last[k-1],line[k-1],line[k]] if k==line.size()-1 else [last[k-1],line[k-1],line[k],last[k-1],line[k],last[k]]):
     st.add_vertex(p)
  last=line
 st.generate_normals()
 var arr=st.commit_to_arrays()
 Craft.soften(arr,.46)
 var mesh=ArrayMesh.new()
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
 var both=SurfaceTool.new()
 both.begin(Mesh.PRIMITIVE_TRIANGLES)
 symmetric_hair(both,arr,range(arr[Mesh.ARRAY_VERTEX].size()),Transform3D.IDENTITY,Basis.IDENTITY)
 mesh=both.commit()
 mesh.set_meta("locks",true)
 buckets[4].append([mesh,frames[2],tint])

# A swept forelock shares a single surface with the crown. Only the back
# and sides use the cropped fade. The part follows the comb direction.
func curl_lining(tint):
 # Follow the skull below the coils. Drop behind the ear toward the nape.
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 st.set_smooth_group(-1)
 var prev=[]
 for k in 5:
  var ring=[]
  for j in 32:
   var a=TAU*j/32.
   var back=cos(a)
   var edge=.081-.034*smoothstep(-.8,-.15,back)-.179*smoothstep(.09,.72,back)
   var h=lerpf(edge,.205,k*.25)
   var r=1.-.15*smoothstep(.038,.17,-h)-.075*smoothstep(.1,.22,h)
   ring.append(Vector3(.338*r*sin(a),h,.303*r*back-.026))
  if k:
   for j in 32:
    var n=(j+1)%32
    for v in [prev[j],ring[n],prev[n],prev[j],ring[j],ring[n]]: st.add_vertex(v)
  prev=ring
 st.generate_normals()
 var lining=st.commit()
 lining.set_meta("locks",true)
 buckets[4].append([lining,frames[2],tint.darkened(.115)])

func styled_cut(cut,tint,strapped):
 var loose=cut==9
 if loose:
  curl_lining(tint)
  sculpt(4,Vector3(0,.115,-.018),Vector3(.662,.382,.626),tint.darkened(.14))
  sculpt(4,Vector3(0,.043,.12),Vector3(.536,.303,.291),tint.darkened(.14))
 if cut==6:
  var crown=profile_mesh([[.112,.297,.225],[.146,.322,.261],[.215,.297,.253],[.272,.234,.201],[.307,.147,.134],[.32,.065,.062]],16)
  crown.set_meta("locks",true)
  buckets[4].append([crown,Transform3D(Basis.IDENTITY,frames[2].origin+Vector3(0,0,-.032)),tint])
  parted_cut(tint,strapped)
  return
 if cut>=8:
  curls(loose,tint,strapped)
  return
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 st.set_smooth_group(-1)
 var last=[]
 for k in 7:
  var line=[]
  for j in 32:
   var a=TAU*j/32.
   var f=maxf(cos(a),0.)
   var side=sin(a)
   var u=k/6.
   var comb=a+.095*sin(a*2.)*u
   var grooves=.008*cos(12.*a+u*2.)
   var r=[.83,.984,1.,.953,.79,.48,0.][k]
   var h=[.145,.126,.195,.244,.284,.309,.32][k]
   var drape=1.-smoothstep(.16,.285,h)
   if cut==5:
    h-=drape*f*(.057+.011*cos(13.*a))
    h-=.024*u
   else:
    h+=f*(-.023*drape+.12*sin(PI*u)*u)+.044*u
    r+=.065*f*sin(PI*u)
   if k==6: h=[.296,.35,.36][cut-5]
   var z=-cos(comb)*(.285+.055*f+grooves)*r-.038
   var x=sin(comb)*(.319+grooves)*r
   if strapped:
    x*=.955
    z=maxf(z,-.299)
    if h>.18: z=maxf(z,-.299+.9*(h-.18))
    h=minf(h,.287 if cut==5 else .332)
   line.append(Vector3(x,h+grooves*r,z))
  if k:
   for j in 32:
    var n=(j+1)%32
    for v in [last[j],line[n],last[n]]: st.add_vertex(v)
    if k!=6:
     for v in [last[j],line[j],line[n]]: st.add_vertex(v)
  last=line
 st.generate_normals()
 var arr=st.commit_to_arrays()
 Craft.soften(arr,.54)
 var mesh=ArrayMesh.new()
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
 mesh.set_meta("locks",true)
 buckets[4].append([mesh,frames[2],tint])

# Overlapping curved locks taper toward the temple, splitting at the part.
func parted_cut(tint,strapped):
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 st.set_smooth_group(-1)
 for d in [-1,1]:
  for row in 6:
   var prev=[]
   for i in 11:
    var u=i/10.
    var a=u*PI*.5
    var z=-.307+.088*row
    var width=sqrt(1.-pow((z+.042)/.362,2.))
    var x=(.092*(1.-sin(a))+d*.304*sin(a))*width
    var y=.137+(.165-.003*row)*width*cos(a)+(.045 if d<0 else .012)*sin(PI*u)
    # Bury the ends of the sweep progressively inside the rounded crown.
    var blend=smoothstep(1.5,5.,float(row))
    y-=.096*blend*cos(a)
    x*=1.-.25*blend
    if row==0: y-=.038*sin(PI*u)
    z+=.075*u*u*(1.-row*.33)-.049*blend
    var radius=(.044+.038*sin(PI*u))*(1.-.37*u)
    var ring=[]
    for j in 8:
     var b=TAU*j/8.
     var p=Vector3(x+d*sin(a)*radius*cos(b),y+cos(a)*radius*cos(b),z+.076*sin(b))
     if strapped:
      p.x*=.95
      p.z=maxf(p.z,-.299+.8*maxf(0.,p.y-.18))
      p.y*=.94
     ring.append(p)
    if i==0 or i==10:
     for j in range(1,7):
      var cap=[ring[0],ring[j],ring[j+1]]
      if (i==0)==(d<0): cap.reverse()
      for v in cap:
       st.set_color(tint)
       st.add_vertex(v)
    if i:
     for j in 8:
      var n=(j+1)%8
      var face=[prev[j],ring[j],ring[n],prev[j],ring[n],prev[n]]
      if d<0: face.reverse()
      for v in face:
       st.set_color(tint.darkened(.027*(row%3)))
       st.add_vertex(v)
    prev=ring
 st.generate_normals()
 var arr=st.commit_to_arrays()
 Craft.soften(arr,.68)
 var mesh=ArrayMesh.new()
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
 mesh.set_meta("locks",true)
 buckets[4].append([mesh,frames[2],tint])

var curl_mesh
func curls(loose,tint,strapped):
 if curl_mesh==null:
  curl_mesh=SphereMesh.new()
  curl_mesh.height=1.
  curl_mesh.radial_segments=7
  curl_mesh.rings=3
  curl_mesh.set_meta("locks",true)
 # Interleave three rows of coils, with deterministic variation on every peer.
 for row in (5 if loose else 3):
  var count=([15,11,5,16,14] if loose else [18,12,5])[row]
  for j in count:
   var a=TAU*(j+.39*row)/count
   var f=cos(a)
   var variation=sin(j*13.23+row*7.4)
   var r=[.29,.222,.081,.288,.261][row] if loose else [.257,.185,.067][row]
   var size=(.186 if loose else .127)*(1.+.13*variation)
   var h=[.136,.235,.309,.021,-.066][row] if loose else [.193,.254,.304][row]
   h+=.013*variation
   if row==0: h-=maxf(0.,f)*(.027 if loose else .016)
   if loose and row>=3:
    if f>(-.04 if row==3 else -.44): continue
    h+=.049*(1.+f)
    size*=.96 if row==3 else .83
   if row==0 and loose: h-=.015*maxf(0.,-f)
   if strapped and not loose:
    r*=.905
    h-=.018*row
    size*=.84
   var p=Vector3(sin(a)*r,h,-f*r-.025)
   var basis=Basis.from_euler(Vector3(.22*variation,a,.38*variation))*Basis.from_scale(Vector3(size,size*1.13,size*.97))
   buckets[4].append([curl_mesh,Transform3D(basis,frames[2].origin+p),tint.darkened(.055*variation)])

# Vary coil spacing and radius without randomizing between peers.
func textured_cut(cut,tint,strapped):
 var full=cut==10
 var flat=cut==12
 if full: curl_lining(tint)
 var rows=[[.017,.302,.271],[.104,.37,.336],[.217,.378,.344],[.323,.324,.293],[.404,.216,.19],[.437,.094,.082]]
 if flat: rows=[[.131,.277,.253],[.22,.294,.268],[.34,.283,.254],[.374,.259,.235],[.381,.155,.143],[.384,.058,.056]]
 elif not full: rows=[[.136,.277,.249],[.207,.309,.276],[.286,.283,.255],[.344,.224,.205],[.38,.146,.132],[.389,.059,.056]]
 if full and strapped:
  rows[0]=[.017,.302,.249]
  rows[1]=[.104,.37,.292]
 var core=profile_mesh(rows,16)
 core.set_meta("locks",true)
 buckets[4].append([core,Transform3D(Basis.IDENTITY,frames[2].origin+Vector3(0,0,-.02)),tint.darkened(.07)])
 var coil=SphereMesh.new()
 coil.height=1.
 coil.radial_segments=6
 coil.rings=3
 coil.set_meta("locks",true)
 for k in rows.size():
  var row=rows[k]
  var count=[19,21,19,16,11,5][k]
  for j in count:
   var a=TAU*(j+.43*k)/count
   var wave=sin(17.*j+4.7*k)
   var p=Vector3(row[1]*sin(a),row[0]+wave*.012,-row[2]*cos(a)-.02)
   if full and k==0: p.y+=.094*cos(a)
   if full and strapped and k<=1: p.z=maxf(p.z,-.272)
   var size=(.15 if full else (.091 if flat else .116))*(1.+.14*wave)
   var b=Basis(Vector3.UP,a)*Basis.from_scale(Vector3(size,size*1.08,size*.86))
   buckets[4].append([coil,Transform3D(b,frames[2].origin+p),tint.darkened(.055*wave)])

func brush_back(tint):
 var base=profile_mesh([[.111,.267,.266],[.158,.306,.306],[.226,.278,.262],[.287,.175,.173],[.306,.065,.079]],16)
 base.set_meta("locks",true)
 buckets[4].append([base,Transform3D(Basis.IDENTITY,frames[2].origin+Vector3(0,0,-.052)),tint.darkened(.045)])
 for j in range(-4,5):
  var u=j/4.
  var length=sqrt(1.-.68*u*u)
  var lock=profile_mesh([[-.279,.023,.024],[-.233,.066,.088],[-.115,.06,.098],[.06,.061,.09],[.19,.051,.062],[.235,.019,.018]],8)
  var arr=lock.surface_get_arrays(0)
  var pts=arr[Mesh.ARRAY_VERTEX]
  for n in pts.size():
   var v=pts[n]
   pts[n]=Vector3(u*.254+v.x,.143+length*(.131+v.z-1.53*pow(v.y+.058,2.)),v.y*length-.031+.055*(1.-smoothstep(-.28,-.232,v.y)))
  arr[Mesh.ARRAY_VERTEX]=pts
  var st=SurfaceTool.new()
  st.begin(Mesh.PRIMITIVE_TRIANGLES)
  pts.reverse()
  for v in pts: st.add_vertex(v)
  st.generate_normals()
  var mesh=st.commit()
  mesh.set_meta("locks",true)
  buckets[4].append([mesh,frames[2],tint.darkened(.027*(j%2))])

# Compress only the worn version. The rest of the hair keeps its volume.
func strap_fit(p,cut,path):
 var thick=cut in [0,2,9,10]
 var w=.342 if thick else .309
 var rear=.332 if thick else .229
 var front=-.35 if thick else -.321
 var mid=(rear+front)*.5
 var depth=(rear-front)*.5
 var band=1.-smoothstep(.045,.123,absf(p.y-.896))
 var a=absf(p.x)/w
 var b=absf(p.z-mid)/depth
 var r=maxf(maxf(a,b),(a+b)/1.408)
 if r>1.:
  var factor=lerpf(1.,1./r,band)
  p.x*=factor
  p.z=mid+(p.z-mid)*factor
 if p.y>.91:
  p.z=maxf(p.z,-.324+.42*(p.y-.91))
  if absf(p.x)<.151:
   var pressure=1.-smoothstep(.07,.151,absf(p.x))
   for j in range(1,path.size()):
    var edge=path[j]-path[j-1]
    var outward=Vector3(0,edge.z,-edge.y).normalized()
    p-=outward*maxf(0.,outward.dot(p-path[j])+.009)*pressure
 return p

func groom():
 var cut=palette[5]
 var beard=palette[6]
 var tint=Color(palette[3])
 if cut==13: brush_back(tint)
 elif cut>=10: textured_cut(cut,tint,palette[7])
 elif cut>=5:
  styled_cut(cut,tint,palette[7])
 elif cut==1:
  crew_cut(tint)
 elif cut in [0,2]:
  var strapped=palette[7]
  swept_hair(cut,tint,strapped)
  if not strapped:
   ribbon([[.025,.283,-.219,.023,.012],[.058,.243,-.273,.047,.026],[.092,.185,-.32,.066,.04],[.136,.123,-.338,.056,.035],[.179,.083,-.302,.038,.027],[.215,.035,-.278,.004,.005]],tint.lightened(.025),4)
   ribbon([[.125,.277,-.167,.008,.01],[.18,.233,-.229,.044,.038],[.227,.175,-.252,.058,.037],[.26,.118,-.234,.056,.036],[.281,.074,-.203,.038,.028],[.298,.007,-.161,.003,.004]],tint.darkened(.038),4)
  ribbon([[.29,.092,-.147,.006,.007],[.311,.056,-.115,.031,.023],[.332,.017,-.097,.036,.019],[.316,-.058,-.079,.003,.003]],tint.darkened(.14),4)

 elif cut==3:
  var crest=profile_mesh([[-.27,.019,.036],[-.226,.064,.075],[-.156,.082,.102],[-.054,.09,.116],[.074,.083,.116],[.187,.071,.098],[.265,.055,.082],[.32,.032,.056],[.367,.013,.026]],10)
  var parts=crest.surface_get_arrays(0)
  var points=parts[Mesh.ARRAY_VERTEX]
  for j in points.size():
   var v=points[j]
   var bend=v.y*4.17
   var radius=v.z+.303-.079*smoothstep(.15,.367,v.y)
   points[j]=Vector3(v.x,cos(bend)*radius,sin(bend)*radius-.034)
  parts[Mesh.ARRAY_VERTEX]=points
  var tuft=SurfaceTool.new()
  tuft.begin(Mesh.PRIMITIVE_TRIANGLES)
  tuft.set_smooth_group(-1)
  for v in points: tuft.add_vertex(v)
  tuft.generate_normals()
  buckets[4].append([tuft.commit(),frames[2],tint])
 smile()
 if beard!=1: facial_hair(beard,Color(palette[8]))

# Sweep tapered contours along the lip and jaw. Each row is a center,
# a vertical half-width and a depth, in head-local coordinates.
func ribbon(rows,tint,layer=5):
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 st.set_smooth_group(-1)
 for d in [-1,1]:
  var prev=[]
  for i in rows.size():
   var row=rows[i]
   var p=Vector3(d*row[0],row[1],row[2])
   var ring=[]
   for j in 8:
    var a=j*TAU/8.
    var side=clampf(row[0]*3.1,0.,.84)
    var outward=Vector3(d*side,0.,-sqrt(1.-side*side))
    ring.append(p+Vector3.UP*cos(a)*row[3]+outward*sin(a)*row[4])
   if i:
    for j in 8:
     var k=(j+1)%8
     var tri=[prev[j],ring[j],ring[k],prev[j],ring[k],prev[k]]
     if d<0: tri.reverse()
     for v in tri: st.add_vertex(v)
   prev=ring
 st.generate_normals()
 var arr=st.commit_to_arrays()
 Craft.soften(arr,.62)
 var m=ArrayMesh.new()
 m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
 m.set_meta("locks",true)
 buckets[layer].append([m,frames[2],tint])

func facial_hair(beard,tint):
 var lip=[[0.,-.133,-.286,.012,.014],[.037,-.132,-.286,.025,.022],[.076,-.139,-.277,.024,.021],[.111,-.148,-.26,.018,.018]]
 if beard==0:
  lip.append_array([[.127,-.166,-.247,.024,.02],[.137,-.197,-.219,.029,.018],[.126,-.228,-.201,.005,.005]])
 else:
  lip.append_array([[.144,-.151,-.239,.012,.012],[.166,-.145,-.225,.002,.002]])
 ribbon(lip,tint.darkened(.06))
 if beard in [3,4]:
  var jaw=[[0.,-.248,-.217,.053,.052],[.047,-.242,-.211,.053,.046],[.078,-.234,-.20,.05,.046]]
  if beard==4:
   jaw.append_array([[.134,-.211,-.201,.076,.047],[.185,-.183,-.181,.082,.052],[.226,-.155,-.147,.078,.043],[.265,-.119,-.119,.081,.032],[.293,-.073,-.087,.063,.023],[.309,-.012,-.062,.008,.008]])
  else:
   jaw.append_array([[.092,-.204,-.217,.025,.019],[.107,-.167,-.243,.006,.006]])
  ribbon(jaw,tint.darkened(.13))

func bake():
 frames.clear()
 meshes.clear()
 buckets.clear()
 source=SOURCE.instantiate()
 for i in 22:
  frames.append(Transform3D.IDENTITY)
  buckets.append([])
 add(0,"Shirt",[2],0,.76)
 add(0,"Body",[0],2)
 add(1,"Jeans",[0],1)
 frames[2]=Transform3D(Basis.IDENTITY,Vector3(0,.733,-.021))
 add(2,"Head",[3,10],2)
 add(2,"Head",[4,11],2,.87)
 portrait()
 groom()
 for j in 2:
  var d=j*2-1
  var base=6+7*j
  var k=5*j
  var u=8*j
  add(base,"Jeans",[2+k],1)
  add(20+j,"Jeans",[1+k],1)
  add(20+j,"Jeans",[3+k],1,.84)
  add(base+5,"Jeans",[4+k],1,.91)
  add(base+6,"Jeans",[5+k])
  add(base+1,"Boots",range(j*7,j*7+7))
  var wool=Color(palette[0]).lerp(Color("d4b4a1"),.24)
  add(base+4,"Body",[6+u,7+u,8+u],4 if palette.size()>4 else 2)
  var knee=Vector3(.154*d,-.416,-.012)
  segment(base,Vector3(.112*d,-.104,0),knee,.21)
  segment(20+j,knee,Vector3(.175*d,-.677,0),.177)
  frames[base+1]=Transform3D(Basis.from_scale(Vector3(.222,.17,.32)),Vector3(.175*d,-.77,-.045))
  var elbow=Vector3(.372*d,.083,.004)
  segment(base+2,Vector3(.274*d,.35,0),elbow,.162)
  segment(base+3,elbow,Vector3(.386*d,-.197,-.068),.129)
  var upper=profile_mesh([[-.625,.37,.37],[-.43,.635,.635],[-.26,.602,.602],[.23,.514,.514],[.54,.48,.48]],10)
  var lower=profile_mesh([[-.58,.57,.57],[-.27,.625,.625],[.145,.69,.69],[.283,.595,.595],[.337,.43,.43]],10)
  var cuff=profile_mesh([[.325,.45,.45],[.37,.476,.476],[.516,.441,.441]],10)
  buckets[base+2].append([upper,frames[base+2],wool])
  buckets[base+3].append([lower,frames[base+3],wool])
  buckets[base+3].append([cuff,frames[base+3],wool.darkened(.17)])
  frames[base+4]=Transform3D(Basis.IDENTITY,Vector3(.386*d,-.247,-.08))
 var bevel=Craft.block()
 var mat=StandardMaterial3D.new()
 mat.vertex_color_use_as_albedo=true
 mat.vertex_color_is_srgb=true
 mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 mat.roughness=.96
 mat.metallic_specular=.23
 for i in 22:
  var st=SurfaceTool.new()
  st.begin(Mesh.PRIMITIVE_TRIANGLES)
  for piece in buckets[i]:
   var xf=frames[i].affine_inverse()*piece[1]
   var norm=xf.basis.inverse().transposed()
   var arr=piece[0].surface_get_arrays(0)
   var ids=arr[Mesh.ARRAY_INDEX]
   if ids==null or ids.is_empty(): ids=range(arr[Mesh.ARRAY_VERTEX].size())
   if i==4 and not piece[0].has_meta("locks"):
    st.set_color(piece[2])
    symmetric_hair(st,arr,ids,xf,norm)
    continue
   for id in ids:
    var pos=xf*arr[Mesh.ARRAY_VERTEX][id]
    var normal=(norm*arr[Mesh.ARRAY_NORMAL][id]).normalized()
    var tone=piece[2]
    if i==4:
     var p=pos-frames[2].origin
     var angle=atan2(absf(p.x),.012-p.z)
     var stripe=cos(angle*12.+p.y*4.)*.056+sin(angle*21.+p.y*3.)*.027
     tone=tone.darkened(.12*(1.-smoothstep(-.18,.23,p.y))+stripe)
    if piece[0] is ArrayMesh and piece[0]!=bevel and i in [0,1,2,6,8,13,15,20,21]:
     var radial=pos-(frames[2].origin if i==2 else Vector3.ZERO)
     if i!=2: radial.y*=.16
     normal=normal.lerp(radial.normalized(),.58 if i==2 else .31).normalized()
     tone=tone.darkened(.105*(1.-smoothstep(-.24,.22,radial.y if i==2 else pos.y)))
    if piece[0].has_meta("blush"):
     # Shade the actual scalp for short coils so the fade has no separate skin band.
     if palette[5] in [1,5,6,7,8,11,12,13]:
      var fade=smoothstep(.067,.159,pos.y+.017*smoothstep(-.21,.17,pos.z))
      tone=tone.lerp(Color(palette[3]).darkened(.14),fade)
     var cheek=Vector2((absf(pos.x)-.178)*.84,pos.y+.093)
     var blush=exp(-cheek.length_squared()*229.)*smoothstep(.13,.24,-pos.z)
     tone=tone.lightened(.06).lerp(Color("e77b59"),.50*blush)
    st.set_color(tone)
    st.set_normal(normal)
    st.add_vertex(pos)
  st.set_material(mat)
  var baked=st.commit()
  if i==4 and palette[7] and palette[5]!=4:
   var arrays=baked.surface_get_arrays(0)
   var points=arrays[Mesh.ARRAY_VERTEX]
   var path=preload("res://strap_profile.gd").path(palette[5]) if palette[5]>=5 else []
   for n in points.size(): points[n]=strap_fit(points[n],palette[5],path)
   arrays[Mesh.ARRAY_VERTEX]=points
   baked=ArrayMesh.new()
   baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
   baked.surface_set_material(0,mat)
  meshes.append(baked)
 buckets.clear()
 source.free()

