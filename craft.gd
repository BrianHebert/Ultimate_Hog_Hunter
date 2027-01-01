extends RefCounted

# A single chamfer per edge. Reuse topology for every color and scale.
static var blank:ArrayMesh
static var finishes={}
static func facet(st,a,b,c):
 var n=(c-a).cross(b-a).normalized()
 if n.dot(a)<0.:
  n=-n
  var swap=b
  b=c
  c=swap
 for p in [a,b,c]:
  st.set_normal(n.lerp(p.normalized(),.12).normalized())
  st.add_vertex(p)

static func quad(st,a,b,c,d):
 facet(st,a,b,c)
 facet(st,c,d,a)

static func block():
 if blank: return blank
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 var axis=[Vector3.RIGHT,Vector3.UP,Vector3.BACK]
 for i in 3:
  var u=axis[(i+1)%3]
  var v=axis[(i+2)%3]
  for d in [-1,1]:
   var n=axis[i]*d
   var p=n*.5
   quad(st,p-(u+v)*.41,p+(u-v)*.41,p+(u+v)*.41,p+(v-u)*.41)
   for e in [-1,1]:
    var a=p+u*.41*e
    var b=n*.41+u*.5*e
    quad(st,a-v*.41,a+v*.41,b+v*.41,b-v*.41)
    if i==0:
     for f in [-1,1]:
      facet(st,a+v*.41*f,b+v*.41*f,(n+u*e)*.41+v*.5*f)
 blank=st.commit()
 return blank

static func painted_block(color,mat):
 if not finishes.has(color):
  var mesh=block().duplicate()
  mesh.surface_set_material(0,mat)
  finishes[color]=mesh
 return finishes[color]

# Inset chamfers in physical units on long panels. Keep the exact original
# faces in the deformation and contact solver, including all ray bounds.
static func panel_mesh(span,finish):
 var arr=block().surface_get_arrays(0)
 var verts=arr[Mesh.ARRAY_VERTEX]
 var normals=arr[Mesh.ARRAY_NORMAL]
 var radius=minf(.032,span[span.min_axis_index()]*.21)
 var pigment=PackedColorArray()
 for i in verts.size():
  var v=verts[i]
  for j in 3:
   if absf(v[j])<.46: v[j]=signf(v[j])*(.5-radius/span[j])
  verts[i]=v
  var n=normals[i]
  for axis in 3:
   if absf(n[axis])<.15: n[axis]=0.
  normals[i]=(n*span).normalized()
  var hue=.92+.08*(v.y+.5)
  pigment.append(Color(hue,hue,hue))
 arr[Mesh.ARRAY_COLOR]=pigment
 arr[Mesh.ARRAY_VERTEX]=verts
 arr[Mesh.ARRAY_NORMAL]=normals
 var mesh=ArrayMesh.new()
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
 finish.vertex_color_use_as_albedo=true
 finish.vertex_color_is_srgb=true
 finish.roughness=.86
 finish.metallic_specular=.26
 mesh.surface_set_material(0,finish)
 return mesh

# Blend face normals with adjacent facets without changing collision vertices.
static func soften(arrays,weight):
 var points=arrays[Mesh.ARRAY_VERTEX]
 var normals=arrays[Mesh.ARRAY_NORMAL]
 var adjacent={}
 for i in points.size():
  var p=points[i]
  adjacent[p]=adjacent.get(p,Vector3.ZERO)+normals[i]
 for i in points.size():
  var average=adjacent[points[i]].normalized()
  if average.dot(normals[i])>0.:
   normals[i]=normals[i].lerp(average,weight).normalized()
 arrays[Mesh.ARRAY_NORMAL]=normals