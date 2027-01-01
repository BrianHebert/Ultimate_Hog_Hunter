extends RefCounted

# Deform in chassis coordinates so trim, light housings and sheet metal
# share the same folds. Keep the rest mesh immutable across deployments.
var panels=[]
var front_loss=0.
var drag=0.
var broken=0
var wear=0.
var glass
var glass_lost=false
var batching=false
var dirty={}
const BLOCK=48

func flush():
 batching=false
 for panel in dirty.values(): rebuild(panel)
 dirty.clear()

func setup(body,gate):
 glass=body.get_node("Windows")
 for parent in [body,gate]:
  for part in parent.get_children():
   if not part is MeshInstance3D: continue
   var frame=Transform3D(Basis.from_scale(Vector3(1,1,1.28)),Vector3.ZERO)
   if parent==gate: frame.origin=gate.position
   frame=frame*part.transform
   var p=frame.origin
   var tag=""
   if p.x< -2.85 and p.y<.93: tag="bumper"
   elif p.x< -2.85 and absf(p.z)>.87: tag="lamp"+str(signi(int(p.z*10)))
   elif p.x>3.5 and p.y<1.: tag="step"
   elif absf(p.z)>1.33 and p.y>1.4: tag="mirror"+str(signi(int(p.z*10)))
   panels.append({"node":part,"frame":frame,"box":frame*part.get_aabb(),"tag":tag,"strain":0.})
   prepare(panels.back())

func prepare(panel):
 var mesh=panel.node.mesh
 if mesh is BoxMesh:
  mesh=mesh.duplicate()
  var span=panel.node.scale.abs()*Vector3(1,1,1.28)
  mesh.subdivide_width=mini(26,int(span.x/.225))
  mesh.subdivide_height=mini(8,int(span.y/.24))
  mesh.subdivide_depth=mini(14,int(span.z/.225))
 var points=mesh.get_faces()
 var out=PackedVector3Array()
 var split=2 if panel.node.name=="Windows2" else (1 if panel.node==glass else 0)
 for i in range(0,points.size(),3):
  divide(out,panel.frame*points[i],panel.frame*points[i+1],panel.frame*points[i+2],split)
 # Shared corners deform once, even when six triangles meet there.
 var ids={}
 var rest=PackedVector3Array()
 var indices=PackedInt32Array()
 var uv=PackedVector2Array()
 var uv2=PackedVector2Array()
 var folds=PackedVector3Array()
 for v:Vector3 in out:
  if not ids.has(v):
   ids[v]=rest.size()
   rest.append(v)
   uv.append(Vector2(v.x,v.y))
   uv2.append(Vector2(v.z,0))
   var buckle=sin(v.x*13.+v.z*3.7)*.14+sin(v.z*11.-v.x*4.)*.075
   var rise=smoothstep(1.03,1.45,v.y)*smoothstep(-3.05,-2.42,v.x)*.61
   folds.append(Vector3(.078*sin(12.*v.x),buckle+rise-.042,.077*cos(11.*v.z)))
  indices.append(ids[v])
 panel.rest=rest
 panel.now=rest.duplicate()
 panel.indices=indices
 # Adjacent triangles in each strip share a conservative ray-test bound.
 var blocks:Array[AABB]=[]
 for start in range(0,out.size(),BLOCK):
  var bounds:=AABB(out[start],Vector3.ZERO)
  for j in range(start+1,mini(start+BLOCK,out.size())): bounds=bounds.expand(out[j])
  blocks.append(bounds)
 panel.blocks=blocks
 panel.shift=.001
 panel.folds=folds
 panel.uv=uv
 panel.uv2=uv2
 panel.material=mesh.surface_get_material(0).duplicate()
 panel.material.cull_mode=BaseMaterial3D.CULL_DISABLED
 if mesh is BoxMesh and panel.node!=glass and mesh.size.is_equal_approx(Vector3.ONE):
  var size=panel.node.scale.abs()*Vector3(1,1,1.28)
  if size[size.min_axis_index()]>.058 and size[size.max_axis_index()]>.26:
   panel.node.mesh=preload("res://craft.gd").panel_mesh(size,panel.material)

func divide(out,a,b,c,depth):
 if depth==0:
  out.append(a)
  out.append(b)
  out.append(c)
  return
 var x=(a+b)*.5
 var y=(a+c)*.5
 var z=(b+c)*.5
 divide(out,a,x,y,depth-1)
 divide(out,x,b,z,depth-1)
 divide(out,y,z,c,depth-1)
 divide(out,x,z,y,depth-1)

func reshape(panel,point:Vector3,normal:Vector3,power:float,radius:float):
 if not panel.has("rest"): prepare(panel)
 var max_weight=0.
 var coords:PackedVector3Array=panel.now
 var rest:PackedVector3Array=panel.rest
 var folds:PackedVector3Array=panel.folds
 var factors=Vector3(normal.z,1.,normal.x)
 var shift:float=panel.shift
 for i in coords.size():
  var v:=rest[i]
  var gap:Vector3=(v-point)*Vector3(1.,1.06,1.)
  if normal.y< -.55 and point.y>1.95 and v.y>1.55:
   gap*=Vector3(.76,1.,.8)
  if gap.length_squared()>=radius*radius: continue
  var falloff=1.-smoothstep(.08,radius,gap.length())
  if falloff<=0.: continue
  var depth=power*falloff
  var fold=folds[i]*factors
  var delta=coords[i]-v+(normal+fold)*depth
  var limit=.94 if v.x< -1.58 else (.39 if v.x>0 else .255)
  if normal.y< -.45 and v.y>1.55:
   limit=lerpf(limit,.68,smoothstep(1.55,2.2,v.y))
   delta.y-=depth*.45*smoothstep(1.55,2.2,v.y)
  coords[i]=v+delta.limit_length(limit)
  shift=maxf(shift,coords[i].distance_to(v)+.001)
  max_weight=maxf(max_weight,falloff)
 panel.shift=shift
 if max_weight<.007: return
 panel.strain+=max_weight*power
 if batching: dirty[panel.node]=panel
 else: rebuild(panel)

func rebuild(panel):
 var coords:PackedVector3Array=panel.frame.affine_inverse()*panel.now
 var indices:PackedInt32Array=panel.indices
 var normals=PackedVector3Array()
 normals.resize(coords.size())
 for i in range(0,indices.size(),3):
  var a:=indices[i]
  var b:=indices[i+1]
  var c:=indices[i+2]
  var n:Vector3=(coords[c]-coords[a]).cross(coords[b]-coords[a]).normalized()
  normals[a]+=n
  normals[b]+=n
  normals[c]+=n
 for i in normals.size(): normals[i]=normals[i].normalized()
 var arrays=[]
 arrays.resize(Mesh.ARRAY_MAX)
 arrays[Mesh.ARRAY_VERTEX]=coords
 arrays[Mesh.ARRAY_NORMAL]=normals
 arrays[Mesh.ARRAY_TEX_UV]=panel.uv
 arrays[Mesh.ARRAY_TEX_UV2]=panel.uv2
 arrays[Mesh.ARRAY_INDEX]=indices
 var mesh=ArrayMesh.new()
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
 if not panel.has("paint"): panel.paint=panel.material.albedo_color
 panel.material.albedo_color=panel.paint.darkened(minf(.53,panel.strain*.49))
 mesh.surface_set_material(0,panel.material)
 panel.node.mesh=mesh
 if panel.has("finish"): panel.finish.set_shader_parameter("paint",panel.material.albedo_color)

func hit(game,point,normal,energy):
 if energy<.035: return
 game.party.relay("dent",[point,normal,energy])
 var power=clampf(energy,.045,.85)
 wear+=power
 var radius=.92+power*1.48
 drag=minf(.34,drag+power*.155)
 if point.x< -2.57: front_loss=minf(.52,front_loss+power*.43)
 var release={}
 for panel in panels:
  if not panel.box.grow(radius).has_point(point): continue
  reshape(panel,point,normal,power,radius)
  if panel.tag!="" and panel.strain>(.68 if panel.tag in ["step","bumper"] else .395):
   release[panel.tag]=true
 if not glass_lost and point.x<0 and (power>.71 or front_loss>.39):
  glass_lost=true
  glass.hide()
  game.burst(game.truck.to_global(Vector3(-1.37,1.84,0)),"93d7e9")
 for name in release:
  var parts=[]
  for panel in panels.duplicate():
   if panel.tag==name:
    parts.append(panel.node)
    panels.erase(panel)
  if parts.is_empty(): continue
  var center=parts[0].to_global(parts[0].get_aabb().get_center())
  var rb=game.physics_body(center,Vector3.ONE*.19,3.4)
  rb.basis=game.truck.basis
  for part in parts:
   part.reparent(rb,true)
  game.fit_fragment(rb)
  var away=game.truck.basis*(-normal+Vector3.BACK*signf(point.z)*.58)
  game.fling(rb,away,2.+power*5.)
  rb.linear_velocity-=game.truck.basis.x*game.cruising*.47
  broken+=1
 if normal.y< -.55 and point.y>1.95:
  # The roof rail transmits the impact to the hinge on that side.
  game.stress_doors(Vector3(point.x,1.2,signf(point.z)*1.28),power*1.2)
 elif absf(normal.z)>.75 and absf(point.z)>1.16 and point.x> -2.2 and point.x<.2:
  game.stress_doors(Vector3(clampf(point.x,-1.35,-.25),maxf(1.1,point.y),signf(point.z)*1.28),power)
 else: game.stress_doors(point,power)
 game.burst(game.truck.to_global(point),"ffa941")

 if front_loss>0.:
  var cab=game.truck.get_node("TruckCollision/Cab")
  if not cab.has_meta("baseline"): cab.set_meta("baseline",cab.shape.size.x)
  cab.shape.size.x=cab.get_meta("baseline")-front_loss
  cab.position.x=-1.425+front_loss*.5

var paint_shader
func stamp(panel,at,r,history):
 if not panel.has("rest"): prepare(panel)
 if not panel.has("finish"):
  if paint_shader==null:
   paint_shader=Shader.new()
   paint_shader.code="""
shader_type spatial;
render_mode cull_disabled;
uniform vec4 paint : source_color;
uniform vec4 holes[96];
uniform int count;
void fragment(){
 vec3 p=vec3(UV,UV2.x);
 float d=2.0;
 for(int i=0;i<count;i++){
  vec3 v=(p-holes[i].xyz)/holes[i].w;
  d=min(d,dot(v,v));
 }
 float aa=clamp(fwidth(d),0.015,0.28);
 vec3 chip=mix(vec3(.007,.006,.005),vec3(.24,.19,.14),smoothstep(.51-aa,.51+aa,d));
 ALBEDO=mix(chip,paint.rgb,smoothstep(.95-aa,.95+aa,d));
 ROUGHNESS=.78;
}
"""
  panel.finish=ShaderMaterial.new()
  panel.finish.shader=paint_shader
  panel.holes=PackedVector4Array()
  if batching: dirty[panel.node]=panel
  else: rebuild(panel)
  panel.node.material_override=panel.finish
 if history.size()>=96:
  var old=history.pop_front()
  old.holes.remove_at(0)
  if old!=panel: upload_marks(old)
 history.append(panel)
 panel.holes.append(Vector4(at.x,at.y,at.z,r))
 upload_marks(panel)

func upload_marks(panel):
 var padded=panel.holes.duplicate()
 padded.resize(96)
 panel.finish.set_shader_parameter("holes",padded)
 panel.finish.set_shader_parameter("count",panel.holes.size())

