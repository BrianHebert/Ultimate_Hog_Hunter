extends "res://systems/system.gd"

# Landscape generation, surface heights, obstacles and spawning.

var ground_planes:=PackedVector3Array()

func ground(x,z):
 if ctx.practice: return 0.
 if ctx.level_id==ctx.farm.LEVEL: return ctx.farm.surface(Vector3(x,0,z))
 return 3.3*sin(x*.069)*cos(z*.058)+2.7*sin(z*.08)+1.3*cos(x*.129+z*.051)+.58*sin(x*.17-z*.14)

func floor_at(p):
 if ctx.box_map(): return ctx.box_map().height(p)
 return ground(p.x,p.z)

func tri(st,a,b,c,col):
 var pigment=Color(col)
 var base=Color(pigment.r*.49,pigment.g*.52,pigment.b*.47)
 st.set_normal((c-a).cross(b-a).normalized())
 st.set_color(base)
 st.add_vertex(a)
 st.add_vertex(b)
 if c.y-maxf(a.y,b.y)>.15 and a.distance_squared_to(b)<1.8:
  st.set_color(base.lerp(Color(.56,.51,.35),.19))
 st.add_vertex(c)

func cone(st,p,r,h,col,ratio=0.0):
 for j in 7:
  var a=Vector3(sin(j*TAU/7),0,cos(j*TAU/7))*r
  var b=Vector3(sin((j+1)*TAU/7),0,cos((j+1)*TAU/7))*r
  var top=p+Vector3.UP*h
  tri(st,p+b,p+a,top+a*ratio,col)
  if ratio: tri(st,p+b,top+a*ratio,top+b*ratio,col)

# Use position-derived variation so tree placement and spawn RNG stay identical.
func pine_crown(st,p,h):
 var phase=p.x*.71+p.z*1.31
 var width=h*(.201+.034*sin(phase))
 var tint=.96+.12*cos(phase*2.)
 for tier in 3:
  var center=p+Vector3.UP*h*(.18+.217*tier)
  var tip=center+Vector3.UP*h*(.48 if tier<2 else .40)
  var radius=width*(1.-tier*.21)
  var color=Color(["315448","45755e","719a77"][tier])*tint
  var ring=[]
  for k in 8:
   var angle=TAU*k/8.+phase+tier*.82
   var reach=radius*(1.+.12*sin(phase+k*2.6+tier))
   ring.append(center+Vector3(sin(angle)*reach,h*.029*cos(k*2.7+phase+tier),cos(angle)*reach))
  for k in 8:
   var a=ring[k]
   var b=ring[(k+1)%8]
   # Fold each skirt inward and offset the tuft tip, baked per landscape tile.
   var peak=tip+Vector3(cos(phase),0,sin(phase))*radius*.123
   var u=a.lerp(peak,.43)+(a-center)*.195
   var v=b.lerp(peak,.43)+(b-center)*.195
   var tone=color.darkened(.046*(1.+sin(phase+k*4.)))
   tri(st,b,a,u,tone)
   tri(st,b,u,v,tone)
   tri(st,v,u,peak,tone.lightened(.043))
   if tier==0: tri(st,a,b,center+Vector3.UP*h*.043,color.darkened(.27))

func landscape_tile(tiles,p):
 var cell=Vector2i(floori(p.x/32.),floori(p.z/32.))
 if not tiles.has(cell):
  var tile=SurfaceTool.new()
  tile.begin(Mesh.PRIMITIVE_TRIANGLES)
  tiles[cell]=tile
 return tiles[cell]

func terrain():
 ctx.rng.seed=901
 var sky=Sky.new()
 var sm=ProceduralSkyMaterial.new()
 sm.sky_top_color=Color("4685ad")
 sm.sky_horizon_color=Color("ffdfab")
 sm.ground_horizon_color=sm.sky_horizon_color
 sky.sky_material=ctx.lights.moon_sky() if ctx.level_id==2 else sm
 ctx.env.sky=sky
 ctx.env.background_mode=Environment.BG_SKY
 ctx.env.fog_enabled=true
 ctx.env.fog_density=.004 if ctx.level_id==2 else .0023
 ctx.env.fog_height=1.2
 ctx.env.fog_height_density=.026 if ctx.level_id==2 else .009
 ctx.env.fog_light_energy=.055 if ctx.level_id==2 else 1.
 ctx.env.fog_sun_scatter=.035
 ctx.env.fog_light_color=Color("203455") if ctx.level_id==2 else Color("b9cfc9")
 ctx.env.fog_sky_affect=0. if ctx.level_id==2 else .28
 var tiles={}
 var st
 var solid=PackedVector3Array()
 ground_planes.resize(128*128*2)
 for x in range(-128,128,2):
  for z in range(-128,128,2):
   var a=Vector3(x,ground(x,z),z)
   st=landscape_tile(tiles,a)
   var b=Vector3(x+2,ground(x+2,z),z)
   var c=Vector3(x,ground(x,z+2),z+2)
   var d=Vector3(x+2,ground(x+2,z+2),z+2)
   # Each triangle stores its x/z slopes and height at the cell origin.
   var idx=(x+128)*128+z+128
   ground_planes[idx]=Vector3((b.y-a.y)*.5,a.y,(c.y-a.y)*.5)
   ground_planes[idx+1]=Vector3((d.y-c.y)*.5,b.y+c.y-d.y,(d.y-b.y)*.5)
   var k=sin(x*.135+z*.043)+cos(z*.12)+ctx.rng.randf_range(-.32,.32)
   var col=["697f59","84955d","99a968","b4b370","c6b57e"][clampi(int(2.5+k),0,4)]
   tri(st,a,b,c,col)
   tri(st,b,d,c,col)
   solid.append_array(PackedVector3Array([a,b,c,b,d,c]))
 var trunks=PackedVector3Array()
 for i in 520:
  var p=Vector3(ctx.rng.randf_range(-114,114),0,ctx.rng.randf_range(-114,114))
  if abs(p.x)<5 and abs(p.z)<29 or (abs(p.x-4)<4 and abs(p.z+3)<6): continue
  p.y=floor_at(p)-.23
  ctx.trees.append(p)
  for cx in range(floori((p.x-1.)/6.),floori((p.x+1.)/6.)+1):
   for cz in range(floori((p.z-1.)/6.),floori((p.z+1.)/6.)+1):
    var cell=Vector2i(cx,cz)
    if not ctx.tree_cells.has(cell): ctx.tree_cells[cell]=[]
    ctx.tree_cells[cell].append(p)
  var h=ctx.rng.randf_range(4.2,10)
  st=landscape_tile(tiles,p)
  cone(st,p,.36,h*.69,"785342",.54)
  for j in 7:
   var a=Vector3(sin(j*TAU/7),0,cos(j*TAU/7))*.36
   var b=Vector3(sin((j+1)*TAU/7),0,cos((j+1)*TAU/7))*.36
   var top=p+Vector3.UP*h*.69
   trunks.append_array(PackedVector3Array([p+b,p+a,top+a*.54,p+b,top+a*.54,top+b*.54]))
  pine_crown(st,p,h)
 var woods=StaticBody3D.new()
 woods.collision_layer=1|(1<<18)
 var bark=CollisionShape3D.new()
 bark.shape=ConcavePolygonShape3D.new()
 bark.shape.backface_collision=true
 bark.shape.set_faces(trunks)
 woods.add_child(bark)
 ctx.world.add_child(woods)
 var surface=StaticBody3D.new()
 ctx.world.add_child(surface)
 var ground_collision=CollisionShape3D.new()
 var faces=ConcavePolygonShape3D.new()
 faces.backface_collision=true
 faces.set_faces(solid)
 ground_collision.shape=faces
 surface.add_child(ground_collision)
 # Keep grass lit but avoid subpixel shadow casters in moving night beams.
 var grass_tiles={} if ctx.level_id==2 else tiles
 for i in 8500:
  var p=Vector3(ctx.rng.randf_range(-100,100),0,ctx.rng.randf_range(-100,100))
  p.y=floor_at(p)-.05
  st=landscape_tile(grass_tiles,p)
  for j in 3:
   var a=p+Vector3.RIGHT*.115*j
   var height_tip=ctx.rng.randf_range(.18,.51)
   var tip=a+Vector3(.045+(j-1)*.124,height_tip,.06)
   tri(st,a,a+Vector3.RIGHT*.105,tip,["677e48","dabb77","93a559"][j])
   if i%19==0 and j!=1:
    var bud=Color("f4b25e" if i%3 else "f0debd")
    var axis=Vector3(.053,.01,.018)
    tri(st,tip-axis,tip+axis,tip+Vector3.UP*.078,bud)
    tri(st,tip-axis,tip-Vector3.UP*.047,tip+axis,bud.darkened(.12))
 for i in 56:
  var p=Vector3(sin(i*TAU/56),0,cos(i*TAU/56))*155
  st=landscape_tile(tiles,p)
  var mountain_h=ctx.rng.randf_range(31,77)
  var base=p-Vector3.UP*15
  cone(st,base,47,mountain_h*.73,"647888",.33)
  cone(st,base+Vector3.UP*mountain_h*.73,15.51,mountain_h*.21,"84939a",.24)
  cone(st,base+Vector3.UP*mountain_h*.94,3.73,mountain_h*.06,"a4aaa4")
 var m=StandardMaterial3D.new()
 m.vertex_color_use_as_albedo=true
 m.vertex_color_is_srgb=true
 m.roughness=.96
 m.metallic_specular=.22
 m.cull_mode=BaseMaterial3D.CULL_DISABLED
 for batch in ([tiles,grass_tiles] if ctx.level_id==2 else [tiles]):
  for tile in batch.values():
   var n=MeshInstance3D.new()
   n.mesh=tile.commit()
   n.material_override=m
   if not is_same(batch,tiles): n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   ctx.world.add_child(n)

func spawn(x,z,t):
 var n=ctx.group(ctx.world,Vector3(x,ground(x,z),z))
 var s=[1.,1.19,1.83][t]
 n.scale=Vector3.ONE*s
 var h=ctx.boar_factory.build(n,t)
 n.rotation.y=randf()*TAU
 h.idle_phase=randf()*TAU
 h.idle_speed=0.
 h.idle_pose=0.
 h.idle_action="graze"
 h.foot_phase=h.idle_phase
 h.merge({"t":t,"life":[70,210,ctx.TITAN_HP][t],"wounds":[],"leg_damage":0.,"alert":0.,"turn":randf()*4,"bite":0.,"s":s,"dir":n.rotation.y})
 if t==2: h.merge({"leg_wear":[0.,0.,0.,0.],"windup":0.,"stun":0.,"puff":0.})
 if t:
  h.merge({"think":0.,"rush":0.,"recover":0.,"pace":.63,"lane":0,"pack":-1,
   "stride":0.,"tracking":false,"avoid":0.,"bypass":1.,"lead":Vector3.ZERO})
 ctx.hogs.append(h)

# Reserve trees are randomized. Search deterministically so peers keep spawn order.
func reserve_clear(p,r):
 if ctx.vehicles.truck_blocked(p,r): return false
 var point=Vector2(p.x,p.z)
 for tree in ctx.trees:
  if point.distance_squared_to(Vector2(tree.x,tree.z))<pow(r+.4,2): return false
 for hog in ctx.hogs:
  var other=hog.n.position
  if point.distance_squared_to(Vector2(other.x,other.z))<pow(r+hog.s*1.2,2): return false
 return true

func reserve_hog(x,z,t):
 var radius=[1.4,1.65,2.55][t]
 for ring in 32:
  var samples=maxi(1,ring*6)
  for i in samples:
   var p=Vector3(x,0,z)+Vector3.RIGHT.rotated(Vector3.UP,TAU*i/samples)*ring
   if maxf(absf(p.x),absf(p.z))>84.: continue
   p.y=floor_at(p)
   if reserve_clear(p,radius):
    spawn(p.x,p.z,t)
    return
 push_error("No clear reserve spawn near "+str(Vector2(x,z)))

func reserve_spawn():
 terrain()
 ctx.vehicles.create_classic()
 for p in [[0,-16],[-4,-21],[8,-25],[31,15],[37,22],[-61,-48],[-48,-51],[49,-38],[17,62],[-32,29]]: reserve_hog(p[0],p[1],0)
 for p in [[-24,-27],[52,38],[-50,55]]:
  var pack_id=ctx.hogs.size()
  var lanes=[-1,0,1]
  lanes.shuffle()
  for i in 3:
   reserve_hog(p[0]+i*3,p[1]+randf_range(-4,4),1)
   ctx.hogs.back().lane=lanes[i]
   ctx.hogs.back().pack=pack_id
 reserve_hog(60,-63,2)
 reserve_hog(-69,13,2)

func obstruct(p,r):
 if ctx.box_map(): return ctx.box_map().obstruct(p,r)
 if ctx.practice: return absf(p.x)>10.-r or p.z< -19.+r or p.z>13.-r
 if ctx.level_id==ctx.farm.LEVEL: return ctx.farm.obstruct(p,r)
 var cell=Vector2i(floori(p.x/6.),floori(p.z/6.))
 if not ctx.tree_cells.has(cell): return false
 for tree in ctx.tree_cells[cell]:
  var x=p.x-tree.x
  var z=p.z-tree.z
  if abs(x)<r and abs(z)<r and x*x+z*z<r*r and p.y<tree.y+4.1: return true
 return false

# Sample the two actual triangles of each terrain square, not just the height function.
func surface_height(p:Vector3)->float:
 if ctx.box_map(): return ctx.box_map().height(p)+.007
 if ctx.practice: return .007
 if ctx.level_id==ctx.farm.LEVEL: return ctx.farm.surface(p)+.007
 var x:=floori(p.x*.5)
 var z:=floori(p.z*.5)
 if x>=-64 and x<64 and z>=-64 and z<64 and not ground_planes.is_empty():
  var dx:=p.x-x*2.
  var dz:=p.z-z*2.
  var plane:Vector3=ground_planes[(x+64)*256+(z+64)*2+int(dx+dz>=2.)]
  return plane.y+dx*plane.x+dz*plane.z+.007
 return uncached_surface(p).y

func on_surface(p:Vector3)->Vector3:
 p.y=surface_height(p)
 return p

func uncached_surface(p):
 var x=floorf(p.x*.5)*2.
 var z=floorf(p.z*.5)*2.
 var a=(p.x-x)*.5
 var b=(p.z-z)*.5
 var u=ground(x+2,z)
 var v=ground(x,z+2)
 if a+b<1.:
  p.y=(1-a-b)*ground(x,z)+a*u+b*v
 else:
  p.y=(a+b-1)*ground(x+2,z+2)+(1-b)*u+(1-a)*v
 p.y+=.007
 return p
