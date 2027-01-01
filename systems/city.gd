extends "res://systems/system.gd"

# City Run. A street route from A to B, split into sectors by roadblocks that
# open once the gunmen behind them are cleared. Gunmen live in gunmen.gd.
# Runs in practice mode like the PvP Arena, so there is no truck or wildlife.
const LEVEL=5
const SECTORS=5
const STEP=.42
const HUNTER=.42
const CELL=8.
const START=Vector3(0,0,73)
# Heights are filled in from the ground, so only x and z matter in these tables.
const GOAL_AT=Vector3(122,0,-208.5)
const GOAL_RADIUS=5.
const BONUS=500
# Last stand. Killing every wave brings the chopper at once. Otherwise it lands
# when the clock runs out, which only runs while a living hunter is in the plaza.
const PLAZA_EDGE=-189.
const HOLD_TIME=110.
const PULSE_GAP=28.
const LIFT_DELAY=2.5
# Walkable ground as x0, z0, x1, z1. Everything else inside BOUNDS is buildings.
# Six main pieces along the route, then the alleys.
const MAIN=6
const STREETS=[[-8,-8,8,78],[-8,-8,64,8],[48,-106,64,8],[48,-106,130,-90],[114,-192,130,-90],[104,-218,140,-190],
 [8,34,30,39],[25,8,30,39],[36,-25,48,-20],[36,-62,41,-20],[36,-62,48,-57],
 [84,-92,89,-74],[84,-79,106,-74],[101,-92,106,-74],[128,-140,144,-135],[139,-170,144,-135],[128,-170,144,-165],
 # Dead-end lanes off the last street, where waves gather.
 [128,-118,144,-113],[98,-152,116,-147],[98,-178,116,-173]]
const BOUNDS=[-30,-240,166,100]
# Raised walkways: x0, z0, x1, z1, rise above the street.
const TERRACES=[[-8.,40.,-4.6,54.,1.4],[60.6,-76.,64.,-56.,1.4],[50.,-106.,70.,-102.6,1.4],[114.,-122.,117.4,-108.,1.5],[113.,-214.,131.,-203.,1.4]]
# Ramps: x0, z0, x1, z1, runs along z, high end is the smaller coordinate, terrace index
const RAMPS=[[-8.,54.,-4.6,59.,true,true,0],[60.6,-56.,64.,-50.,true,true,1],[70.,-106.,75.5,-102.6,false,true,2],[114.,-128.,117.4,-122.,true,false,3],
 [113.,-203.,117.,-198.,true,true,4],[127.,-203.,131.,-198.,true,true,4]]
# Waist-high walls: x, z, width, depth. They stand on whatever is beneath them.
const RAILS=[[-4.7,43.5,.2,3.],[-4.7,49.5,.2,3.],[60.7,-59.5,.2,3.],[60.7,-65.5,.2,3.],[60.7,-71.5,.2,3.],[53.5,-102.7,3.,.2],[59.5,-102.7,3.,.2],[65.5,-102.7,3.,.2],
 [117.3,-111.5,.2,3.],[117.3,-117.5,.2,3.],[119.,-203.1,3.,.2],[125.,-203.1,3.,.2],[113.1,-208.5,.2,4.],[130.9,-208.5,.2,4.]]
# Roadblocks: x, z, width, depth. Gate N opens when sector N is clear.
const GATES=[[40.,0.,.8,16.],[56.,-82.,16.,.8],[110.,-98.,.8,16.],[122.,-182.,16.,.8]]
# x, z, quarter turns, paint
const CARS=[[-3.7,62,0,"b8473a"],[3.9,52,0,"3f6c8c"],[1.3,40,1,"d8a83c"],[-3.8,30,0,"e4e0d4"],[3.8,18,0,"53705a"],[-2.2,9.5,1,"3b4048"],
 [16,3.7,1,"3f6c8c"],[24,-3.8,1,"b8473a"],[33,.8,0,"d8a83c"],[47.5,3.8,1,"e4e0d4"],
 [52.2,-12,0,"53705a"],[59.8,-24,0,"b8473a"],[56,-36,1,"d8a83c"],[52.2,-48,0,"3b4048"],[56.5,-62,1,"3f6c8c"],[52.4,-74,0,"e4e0d4"],
 [67.5,-94.8,1,"b8473a"],[78.5,-100.8,1,"3f6c8c"],[91,-97.5,0,"d8a83c"],[98.5,-101.2,1,"53705a"],[106,-94.6,1,"3b4048"],
 [125.6,-112,0,"e4e0d4"],[119.6,-134,0,"b8473a"],[123,-146,1,"d8a83c"],[125.7,-158,0,"3f6c8c"],[118.6,-171,0,"53705a"]]
# Concrete barriers: x, z, quarter turns
const BARRIERS=[[-1.5,66,0],[4.6,46,0],[-1,50,0],[0,24,0],[5.4,28,0],[-4.6,14,0],[8.5,0,1],[20,-1.2,1],[36,-4.6,1],[36,4.6,1],[44,-2,1],
 [56,-4,0],[60.4,-16,0],[53.2,-28,0],[59.6,-44,0],[55,-54,0],[50.4,-66,0],[57,-72,0],[56,-88,0],
 [60,-97,1],[73,-98,1],[84,-100,1],[95,-94.5,1],[103,-99,1],[122,-100,0],[121,-118,0],[126,-126,0],[118.6,-142,0],[126.4,-150,0],[120.5,-160,0],[124.5,-167,0],[121,-177,0],
 [109.5,-196,0],[134.5,-196,0],[119,-195.5,0],[125,-195.5,0],[107.5,-205,1],[136.5,-205,1]]
# Dumpsters and crates: x, z, width, depth, height, paint
const BLOCKS=[[13,38.2,2.2,1.2,1.35,"44685a"],[29.2,24,1.2,2.2,1.35,"44685a"],[37,-33,1.3,2.2,1.35,"44685a"],[40,-48,1.3,1.3,1.2,"b08a57"],
 [39.8,-49.3,1.2,1.2,1.2,"8f6a43"],[20,34.9,1.4,1.4,1.2,"b08a57"],[26,14,1.4,1.4,1.2,"b08a57"],[42,-24.2,1.3,1.3,1.2,"8f6a43"],[7,-6.9,1.6,1.6,1.2,"b08a57"],[62.9,6.4,1.8,1.8,1.35,"5a5f6a"],
 [94,-75,2.2,1.2,1.35,"44685a"],[98,-78.2,1.3,1.3,1.2,"b08a57"],[105.2,-83,1.2,2.2,1.35,"5a5f6a"],[85,-86,1.3,1.3,1.2,"8f6a43"],
 [134,-139.2,2.2,1.2,1.35,"44685a"],[143.2,-148,1.2,2.2,1.35,"5a5f6a"],[134,-114.2,2.2,1.2,1.35,"44685a"],[108,-148.2,2.2,1.2,1.35,"5a5f6a"],[107,-176.8,2.2,1.2,1.35,"44685a"],[139.9,-157,1.3,1.3,1.2,"b08a57"],[135,-165.8,1.4,1.4,1.2,"8f6a43"]]
# Balconies over the street: x, z on the wall, then the way they face.
# Gunmen use them through PERCHES in gunmen.gd, by index.
const BALCONIES=[[8,50,-1,0],[-8,22,1,0],[24,-8,0,1],
 [64,-20,-1,0],[48,-36,1,0],[64,-44,-1,0],
 [72,-90,0,-1],[94,-90,0,-1],[90,-106,0,1],
 [130,-126,-1,0],[114,-140,1,0],[130,-156,-1,0],
 [104,-205,1,0],[140,-205,-1,0],
 [114,-185,1,0],[130,-179,-1,0],[114,-164,1,0]]
const BALCONY_WIDE=3.8
const BALCONY_DEEP=1.6
const BALCONY_UP=3.62
const MEDKITS=[Vector3(-6.6,0,36),Vector3(28.4,0,17),Vector3(-6.6,0,3),Vector3(44.5,0,6.4),Vector3(37.6,0,-41),Vector3(62.4,0,-68),Vector3(49.6,0,-79),
 Vector3(86.5,0,-76.5),Vector3(76,0,-91.6),Vector3(115.6,0,-115),Vector3(141.5,0,-152),Vector3(128.4,0,-174),Vector3(106.4,0,-201),Vector3(137.6,0,-201),Vector3(122,0,-212.4)]
const SIGNS=["DINER","HOTEL","LAUNDRY","BOOKS","NOODLES","PAWN","BAKERY","GARAGE","TAILOR","ARCADE","PHARMACY","RECORDS"]
var solids=[]
var cells={}
var gates=[]
var kits=[]
var sector=0
var done=false
var hold=false
var clock=0.
var pulse=0
var pulse_wait=0.
var grid:AStarGrid2D
var beacon
var GOAL=GOAL_AT
var strips={}
# Ledges as [standing point, facing]. covers as [standing point, way from prop].
var ledges=[]
var covers=[]
var plots=[]
var lifting=-1.

func active():
 return ctx.level_id==LEVEL

func build():
 solids.clear()
 cells.clear()
 gates.clear()
 kits.clear()
 sector=0
 done=false
 hold=false
 clock=0.
 pulse=0
 lifting=-1.
 ledges.clear()
 covers.clear()
 plots.clear()
 ctx.truck=null
 ctx.cruising=0.
 var random=RandomNumberGenerator.new()
 random.seed=5150
 var sky=Sky.new()
 sky.sky_material=ProceduralSkyMaterial.new()
 sky.sky_material.sky_top_color=Color("5a86a8")
 sky.sky_material.sky_horizon_color=Color("ffd7a6")
 sky.sky_material.ground_horizon_color=Color("ffd7a6")
 ctx.env.sky=sky
 ctx.env.background_mode=Environment.BG_SKY
 ctx.env.fog_enabled=false
 GOAL=at(GOAL_AT.x,GOAL_AT.z)
 strips.clear()
 pavement()
 raised()
 buildings(random)
 for c in CARS: car(c)
 for b in BARRIERS: barrier(b)
 for b in BLOCKS: block(b)
 street_furniture()
 for i in GATES.size(): gate(i)
 for i in MEDKITS.size(): medkit(i)
 goal_marker()
 chart()
 find_covers()
 ctx.gunmen.populate()

# Elevation

# Street height before walkways. The route climbs out of the first corner, tops
# out at the high street, dips into the low road and climbs again to the plaza.
func slope(x,z):
 if z>-9.: return 3.5*clampf((x-14.)/20.,0.,1.)
 if x<72.: return 3.5+5.5*clampf((-12.-z)/40.,0.,1.)
 if z>-106.5: return 9.-6.*clampf((x-80.)/28.,0.,1.)
 return 3.+3.5*clampf((-124.-z)/40.,0.,1.)

func terrace_top(i):
 var t=TERRACES[i]
 return slope((t[0]+t[2])*.5,(t[1]+t[3])*.5)+t[4]

func ground(x,z):
 for r in RAMPS:
  if x<r[0] or x>r[2] or z<r[1] or z>r[3]: continue
  var u=(z-r[1])/(r[3]-r[1]) if r[4] else (x-r[0])/(r[2]-r[0])
  if not r[5]: u=1.-u
  # u runs from the terrace down to the street.
  var foot=slope(x,(r[3] if r[5] else r[1])) if r[4] else slope(r[2] if r[5] else r[0],z)
  return lerpf(terrace_top(r[6]),foot,u)
 return slope(x,z)

# Where someone placed at x, z would stand.
func at(x,z):
 for i in TERRACES.size():
  var t=TERRACES[i]
  if x>=t[0] and x<=t[2] and z>=t[1] and z<=t[3]: return Vector3(x,terrace_top(i),z)
 return Vector3(x,ground(x,z),z)

# Collision

func add_solid(x,z,w,d,h):
 var row=[Rect2(x-w*.5,z-d*.5,w,d),h]
 solids.append(row)
 var a=Vector2i(((row[0].position-Vector2.ONE)/CELL).floor())
 var b=Vector2i(((row[0].end+Vector2.ONE)/CELL).floor())
 for i in range(a.x,b.x+1):
  for j in range(a.y,b.y+1):
   var key=Vector2i(i,j)
   if not cells.has(key): cells[key]=[]
   cells[key].append(row)
 return row

func remove_solid(row):
 solids.erase(row)
 for list in cells.values(): list.erase(row)

func near(p):
 return cells.get(Vector2i(floori(p.x/CELL),floori(p.z/CELL)),[])

func height(p):
 var top=ground(p.x,p.z)
 var q=Vector2(p.x,p.z)
 for b in near(p):
  if b[1]>top and p.y>=b[1]-STEP and b[0].has_point(q): top=b[1]
 return top

func obstruct(p,r):
 var q=Vector2(p.x,p.z)
 for b in near(p):
  if p.y<b[1]-STEP and q.distance_squared_to(q.clamp(b[0].position,b[0].end))<maxf(r*r,.0001): return true
 return false

# Same push-out rule as the arena, over the boxes near the walker.
func slide(from,p,dt):
 for pass_id in 2:
  for b in near(p):
   if from.y>=b[1]-STEP: continue
   var q=Vector2(p.x,p.z)
   var edge=q.clamp(b[0].position,b[0].end)
   var gap=q-edge
   if gap.length_squared()>=HUNTER*HUNTER: continue
   var out
   if gap.length_squared()>.000001: out=gap.normalized()*(HUNTER-gap.length())
   else:
    var c=q-b[0].get_center()
    var depth=b[0].size*.5-c.abs()
    out=Vector2((1. if c.x>=0. else -1.)*(depth.x+HUNTER),0.) if depth.x<depth.y else Vector2(0.,(1. if c.y>=0. else -1.)*(depth.y+HUNTER))
   out=out.limit_length(dt*18.)
   p.x+=out.x
   p.z+=out.y
 return p

func on_street(x,z):
 for r in STREETS:
  if x>r[0] and x<r[2] and z>r[1] and z<r[3]: return true
 return false

func chart():
 grid=AStarGrid2D.new()
 grid.region=Rect2i(-9,-219,154,298)
 grid.cell_size=Vector2.ONE
 grid.offset=Vector2(.5,.5)
 grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
 grid.update()
 grid.fill_solid_region(grid.region,true)
 for r in STREETS:
  for x in range(r[0],r[2]):
   for z in range(r[1],r[3]): grid.set_point_solid(Vector2i(x,z),not walkable(x,z))

# The margin closes the cells under a walkway edge, leaving ramps as the only way up.
func walkable(x,z):
 return not obstruct(at(x+.5,z+.5),.55)

# Standing room beside every prop that hides a crouched gunman.
func find_covers():
 for b in solids:
  var area=b[0]
  var mid=area.get_center()
  if area.size.x>6. or area.size.y>6. or area.get_area()<.35 or not on_street(mid.x,mid.y): continue
  var rise=b[1]-ground(mid.x,mid.y)
  if rise<.75 or rise>4.: continue
  for side in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
   var along=Vector2(-side.y,side.x)
   var length=absf(area.size.dot(along))
   var count=maxi(1,int(length/1.5))
   for k in count:
    var q=mid+side*(absf(area.size.dot(side))*.5+.62)+along*length*((k+.5)/count-.5)
    if not on_street(q.x,q.y): continue
    var p=at(q.x,q.y)
    var c=Vector2i(floori(q.x),floori(q.y))
    if b[1]-p.y<.75 or obstruct(p,.45) or not grid.is_in_boundsv(c): continue
    if covers.any(func(row): return row[0].distance_squared_to(p)<.5 and row[1].dot(Vector3(side.x,0,side.y))>.9): continue
    covers.append([p,Vector3(side.x,0,side.y)])

func open_cell(p):
 var c=Vector2i(floori(p.x),floori(p.z))
 if grid.is_in_boundsv(c) and not grid.is_point_solid(c): return c
 for ring in range(1,4):
  for x in range(-ring,ring+1):
   for z in range(-ring,ring+1):
    var q=c+Vector2i(x,z)
    if grid.is_in_boundsv(q) and not grid.is_point_solid(q): return q
 return null

func route(a,b):
 var from=open_cell(a)
 var to=open_cell(b)
 var path=[]
 if from==null or to==null: return path
 for q in grid.get_point_path(from,to,true): path.append(at(q.x,q.y))
 if path.size()>1: path.pop_front()
 return path

# Scenery

# Flat color laid over the street surface, cut every two metres to follow slopes.
func slab(x0,z0,x1,z1,y,color):
 if not strips.has(color):
  strips[color]=SurfaceTool.new()
  strips[color].begin(Mesh.PRIMITIVE_TRIANGLES)
 for tri in drape(x0,z0,x1,z1,y):
  strips[color].set_normal(tri[3])
  for k in 3: strips[color].add_vertex(tri[k])

func cuts(a,b):
 var list=[float(a)]
 var v=(floorf(a*.5)+1.)*2.
 while v<b-.001:
  list.append(v)
  v+=2.
 list.append(float(b))
 return list

func drape(x0,z0,x1,z1,y):
 var out=[]
 var xs=cuts(x0,x1)
 var zs=cuts(z0,z1)
 for i in xs.size()-1:
  for j in zs.size()-1:
   # Sample just inside the cell so region seams do not tear.
   var p=[]
   for c in [[xs[i],zs[j]],[xs[i+1],zs[j]],[xs[i],zs[j+1]],[xs[i+1],zs[j+1]]]: p.append(Vector3(c[0],slope(c[0],c[1])+y,c[1]))
   for t in [[p[0],p[1],p[2]],[p[1],p[3],p[2]]]: out.append(t+[(t[2]-t[0]).cross(t[1]-t[0]).normalized()])
 return out

# Square-edged block. The painted ones round off visibly at this size.
func plain(p,size,color):
 var n=MeshInstance3D.new()
 n.mesh=BoxMesh.new()
 n.mesh.size=size
 n.material_override=ctx.primitive_mesh(color,0).material
 ctx.world.add_child(n)
 n.position=p

func mesh_body(faces):
 var body=StaticBody3D.new()
 # Hills also block bullets and sight.
 body.collision_layer=1|(1<<18)
 var shape=CollisionShape3D.new()
 shape.shape=ConcavePolygonShape3D.new()
 shape.shape.backface_collision=true
 shape.shape.set_faces(faces)
 body.add_child(shape)
 ctx.world.add_child(body)

func pavement():
 var faces=PackedVector3Array()
 for r in STREETS:
  for tri in drape(r[0],r[1],r[2],r[3],0.): faces.append_array(PackedVector3Array(tri.slice(0,3)))
 mesh_body(faces)
 for r in STREETS.slice(0,MAIN-1): slab(r[0],r[1],r[2],r[3],0.,"8f8c84")
 # Carriageways, then the alleys and plaza.
 for r in [[-5,-5,5,78],[5,-5,61,5],[51,-103,61,-5],[61,-103,127,-93],[117,-190,127,-103]]: slab(r[0],r[1],r[2],r[3],.012,"4a4d52")
 for r in STREETS.slice(MAIN): slab(r[0],r[1],r[2],r[3],.008,"6d6a66")
 slab(104,-218,140,-190,.014,"b3a893")
 slab(110,-216,134,-193,.02,"9d917d")
 for z in range(12,76,5): slab(-.09,z,.09,z+2.4,.02,"e8d9a0")
 for x in range(11,48,5): slab(x,-.09,x+2.4,.09,.02,"e8d9a0")
 for z in range(-88,-10,5): slab(55.91,z,56.09,z+2.4,.02,"e8d9a0")
 for x in range(66,114,5): slab(x,-98.09,x+2.4,-97.91,.02,"e8d9a0")
 for z in range(-188,-106,5): slab(121.91,z,122.09,z+2.4,.02,"e8d9a0")
 # Crosswalks around the corners.
 for i in 8:
  slab(-4.6+i*1.2,6.2,-3.9+i*1.2,8.6,.021,"dedbd0")
  slab(6.2,-4.6+i*1.2,8.6,-3.9+i*1.2,.021,"dedbd0")
  slab(47.,-4.6+i*1.2,49.4,-3.9+i*1.2,.021,"dedbd0")
  slab(51.4+i*1.2,-8.6,52.1+i*1.2,-6.2,.021,"dedbd0")
  slab(51.4+i*1.2,-91.6,52.1+i*1.2,-89.2,.021,"dedbd0")
  slab(62.4,-102.6+i*1.2,64.8,-101.9+i*1.2,.021,"dedbd0")
  slab(112.4,-102.6+i*1.2,114.8,-101.9+i*1.2,.021,"dedbd0")
  slab(117.4+i*1.2,-108.8,118.1+i*1.2,-106.4,.021,"dedbd0")
 for r in [[-5.15,8,-5,78],[5,8,5.15,78],[8,5,48,5.15],[8,-5.15,48,-5],[50.85,-90,51,-8],[61,-90,61.15,-8],[64,-93.15,114,-93],[64,-103,114,-102.85],[116.85,-190,117,-106],[127,-190,127.15,-106]]: slab(r[0],r[1],r[2],r[3],.03,"c9c5ba")
 for color in strips:
  var n=MeshInstance3D.new()
  n.mesh=strips[color].commit()
  var mat=ctx.primitive_mesh(color,0).material.duplicate()
  mat.cull_mode=BaseMaterial3D.CULL_DISABLED
  n.material_override=mat
  n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  ctx.world.add_child(n)

# Walkways, their ramps and the walls that line them.
func raised():
 for i in TERRACES.size():
  var t=TERRACES[i]
  var top=terrace_top(i)
  var size=Vector3(t[2]-t[0],5.,t[3]-t[1])
  var mid=Vector3((t[0]+t[2])*.5,top-2.5,(t[1]+t[3])*.5)
  add_solid(mid.x,mid.z,size.x,size.z,top)
  ctx.arena.solid(mid,size,1|(1<<18))
  plain(mid,size,"8d8a82")
  ctx.shape(ctx.world,Vector3(mid.x,top-.07,mid.z),Vector3(size.x+.08,.16,size.z+.08),"b9b4a6")
 for r in RAMPS:
  var faces=PackedVector3Array()
  var a=Vector3(r[0],ground(r[0],r[1]),r[1])
  var b=Vector3(r[2],ground(r[2],r[1]),r[1])
  var c=Vector3(r[0],ground(r[0],r[3]),r[3])
  var d=Vector3(r[2],ground(r[2],r[3]),r[3])
  faces.append_array(PackedVector3Array([a,b,c,b,d,c]))
  mesh_body(faces)
  # Drawn as steps over a smooth walking surface.
  var steps=10
  for k in steps:
   var u=(k+.5)/steps
   var x=(r[0]+r[2])*.5 if r[4] else lerpf(r[0],r[2],u)
   var z=lerpf(r[1],r[3],u) if r[4] else (r[1]+r[3])*.5
   var y=ground(x,z)
   var size=Vector3(r[2]-r[0],3.,(r[3]-r[1])/steps) if r[4] else Vector3((r[2]-r[0])/steps,3.,r[3]-r[1])
   plain(Vector3(x,y-1.5,z),size,"a5a093" if k%2 else "98948a")
  # Side walls stop anyone stepping onto a ramp halfway up.
  var top=terrace_top(r[6])
  for side in 2:
   var x=(r[0]+.1 if side==0 else r[2]-.1) if r[4] else (r[0]+r[2])*.5
   var z=(r[1]+r[3])*.5 if r[4] else (r[1]+.1 if side==0 else r[3]-.1)
   # Skip the side that already backs onto a building.
   var probe=Vector3(x+(side*2-1)*.6,0,z) if r[4] else Vector3(x,0,z+(side*2-1)*.6)
   if not on_street(probe.x,probe.z): continue
   var w=.2 if r[4] else r[2]-r[0]
   var deep=r[3]-r[1] if r[4] else .2
   add_solid(x,z,w,deep,top+.5)
   ctx.arena.solid(Vector3(x,top-1.75,z),Vector3(w,4.5,deep),1|(1<<18))
   plain(Vector3(x,top-1.75,z),Vector3(w,4.5,deep),"8d8a82")
 for r in RAILS:
  var y=at(r[0],r[1]).y
  add_solid(r[0],r[1],r[2],r[3],y+.95)
  ctx.arena.solid(Vector3(r[0],y+.475,r[1]),Vector3(r[2],.95,r[3]),1|(1<<18))
  ctx.shape(ctx.world,Vector3(r[0],y+.45,r[1]),Vector3(r[2],.9,r[3]),"bab7ac")
  ctx.shape(ctx.world,Vector3(r[0],y+.92,r[1]),Vector3(r[2]+.08,.09,r[3]+.08),"6d5f52")

var facade:Shader
func paint(tint,trim):
 if facade==null:
  facade=Shader.new()
  # Windows, storefronts and floor bands are placed from world position.
  facade.code="""
shader_type spatial;
uniform vec3 wall : source_color;
uniform vec3 trim : source_color;
varying vec3 at;
varying vec3 face;
varying float up;
float hash(vec2 p){ return fract(sin(dot(p,vec2(41.3,289.1)))*4375.5); }
void vertex(){
 at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 // Boxes are unit meshes sunk 4 m, so floors count from their own street.
 up=(VERTEX.y+.5)*length(MODEL_MATRIX[1].xyz)-4.;
 face=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);
}
void fragment(){
 vec3 c=wall;
 float rough=.92;
 float u=abs(face.x)>.5?at.z:at.x;
 float v=up;
 if(abs(face.y)>.5) c=wall*.55;
 else if(v<3.5){
  vec2 q=vec2(fract(u/3.2)*3.2,v);
  c=trim*.62;
  if(v>3.05) c=trim;
  else if(q.x>.22&&q.x<2.98&&v>.6&&v<2.8){
   c=mix(vec3(.05,.085,.1),vec3(.18,.27,.3),smoothstep(.6,2.8,v+.35*sin(u*1.7)));
   if(abs(q.x-1.6)<.05) c=trim*.4;
   rough=.25;
  }
 } else {
  float level=floor((v-3.5)/3.1);
  vec2 q=vec2(fract(u/2.4)*2.4,fract((v-3.5)/3.1)*3.1);
  vec2 id=vec2(floor(u/2.4),level+floor(face.x+.5)*7.+floor(face.z+.5)*13.);
  c=wall*(.96+.05*hash(id));
  if(q.y<.16) c=trim*.9;
  if(q.x>.5&&q.x<1.9&&q.y>.7&&q.y<2.6){
   c=trim;
   if(q.x>.6&&q.x<1.8&&q.y>.84&&q.y<2.5){
    float h=hash(id+3.);
    c=mix(vec3(.09,.14,.18),vec3(.32,.44,.5),smoothstep(.8,2.5,q.y+.3*h));
    if(h>.72&&q.y>1.5) c=vec3(.66,.6,.48)*(.8+.3*h);
    if(abs(q.y-1.66)<.035||abs(q.x-1.2)<.03) c=trim*.75;
    rough=.3;
   }
  }
 }
 ALBEDO=c;
 ROUGHNESS=rough;
 SPECULAR=.3;
}
"""
 var mat=ShaderMaterial.new()
 mat.shader=facade
 mat.set_shader_parameter("wall",Color(tint))
 mat.set_shader_parameter("trim",Color(trim))
 return mat

func tower(x0,z0,x1,z1,base,h,mat):
 var n=MeshInstance3D.new()
 n.mesh=BoxMesh.new()
 n.material_override=mat
 ctx.world.add_child(n)
 n.scale=Vector3(x1-x0,h+4.,z1-z0)
 n.position=Vector3((x0+x1)*.5,base+h*.5-2.,(z0+z1)*.5)

# Highest street touching a lot, so storefronts never sink into a hill.
func curb(x0,z0,x1,z1):
 var top=-INF
 for i in 5:
  var u=i/4.
  for p in [Vector2(lerpf(x0,x1,u),z0-.3),Vector2(lerpf(x0,x1,u),z1+.3),Vector2(x0-.3,lerpf(z0,z1,u)),Vector2(x1+.3,lerpf(z0,z1,u))]:
   if on_street(p.x,p.y): top=maxf(top,slope(p.x,p.y))
 return top if top>-INF else 3.5

# Cut the block plan at every street edge and fill the cells that are not street.
func buildings(random):
 var xs=[BOUNDS[0],BOUNDS[2]]
 var zs=[BOUNDS[1],BOUNDS[3]]
 for r in STREETS:
  for v in [r[0],r[2]]: if not v in xs: xs.append(v)
  for v in [r[1],r[3]]: if not v in zs: zs.append(v)
 xs.sort()
 zs.sort()
 var skins=[]
 for row in [["b5654a","e2cfae"],["c9a77b","7a5038"],["8b9a9e","dfe3dc"],["a7836a","efe0c4"],["7d5a50","d8b98c"],["bfb7a4","5d6a6c"],["94705c","c7d0c4"]]: skins.append(paint(row[0],row[1]))
 var pick=0
 for i in xs.size()-1:
  var j=0
  while j<zs.size()-1:
   if on_street((xs[i]+xs[i+1])*.5,(zs[j]+zs[j+1])*.5):
    j+=1
    continue
   var first=j
   while j<zs.size()-1 and not on_street((xs[i]+xs[i+1])*.5,(zs[j]+zs[j+1])*.5): j+=1
   var x0=float(xs[i])
   var x1=float(xs[i+1])
   var z0=float(zs[first])
   var z1=float(zs[j])
   add_solid((x0+x1)*.5,(z0+z1)*.5,x1-x0,z1-z0,100.)
   ctx.arena.solid(Vector3((x0+x1)*.5,20.,(z0+z1)*.5),Vector3(x1-x0,56.,z1-z0),1|(1<<18))
   var lots=maxi(1,roundi((z1-z0)/13.))
   for k in lots:
    var a=z0+(z1-z0)*k/lots
    var b=z0+(z1-z0)*(k+1)/lots
    var h=3.5+3.1*random.randi_range(2,6)
    var base=curb(x0,a,x1,b)
    tower(x0,a,x1,b,base,h,skins[pick%skins.size()])
    plots.append([x0,a,x1,b,base])
    pick+=random.randi_range(1,3)
    # Cornice and rooftop clutter.
    ctx.shape(ctx.world,Vector3((x0+x1)*.5,base+h+.12,(a+b)*.5),Vector3(x1-x0+.24,.34,b-a+.1),"6d5f52")
    if x1-x0>5.: ctx.shape(ctx.world,Vector3(lerpf(x0,x1,random.randf_range(.3,.7)),base+h+1.,lerpf(a,b,.5)),Vector3(2.4,1.8,2.2),"7c8488")
 for b in BALCONIES: balcony(b)
 # Storefront awnings and signs along the main streets.
 var walls=[]
 for z in range(14,76,9): walls.append_array([[-8,z,1,0],[8,z,-1,0]])
 for x in range(13,46,9): walls.append_array([[x,-8,0,1],[x,8,0,-1]])
 for z in range(-86,-10,9): walls.append_array([[48,z,1,0],[64,z,-1,0]])
 for x in range(70,110,9): walls.append_array([[x,-106,0,1],[x,-90,0,-1]])
 for z in range(-186,-110,9): walls.append_array([[114,z,1,0],[130,z,-1,0]])
 for z in [-212,-203]: walls.append_array([[104,z,1,0],[140,z,-1,0]])
 var shop=0
 for w in walls:
  var clear=true
  for k in [-2.,0.,2.]:
   var side=Vector2(-w[3],w[2])*k
   # No awning over an alley mouth, a walkway or a ramp.
   if on_street(w[0]-w[2]+side.x,w[1]-w[3]+side.y): clear=false
   var q=Vector2(w[0]+w[2]+side.x,w[1]+w[3]+side.y)
   if absf(at(q.x,q.y).y-slope(q.x,q.y))>.05: clear=false
  for b in BALCONIES: if Vector2(b[0]-w[0],b[1]-w[1]).length()<4.2: clear=false
  if not clear: continue
  front(Vector3(w[0],slope(w[0]+w[2],w[1]+w[3]),w[1]),Vector3(w[2],0,w[3]),shop)
  shop+=1

# A slab with a solid parapet and a door behind. It blocks bullets and sight, but
# stays out of the walking map, since hunters pass underneath.
func balcony(b):
 var out=Vector3(b[2],0,b[3])
 var along=Vector3(-b[3],0,b[2])
 var base=slope(b[0]+out.x,b[1]+out.z)
 for lot in plots:
  if Rect2(lot[0],lot[1],lot[2]-lot[0],lot[3]-lot[1]).has_point(Vector2(b[0]-out.x*.5,b[1]-out.z*.5)): base=minf(lot[4],base+1.)
 var top=base+BALCONY_UP
 var foot=Vector3(b[0],top,b[1])
 for row in [[.5,-.1,BALCONY_DEEP,.2,BALCONY_WIDE,0.,"b9b4a6"],[1.,.46,.12,.92,BALCONY_WIDE,0.,"8d8a82"],
   [.5,.46,BALCONY_DEEP,.92,.12,-.5,"8d8a82"],[.5,.46,BALCONY_DEEP,.92,.12,.5,"8d8a82"]]:
  var size=out.abs()*row[2]+Vector3.UP*row[3]+along.abs()*row[4]
  var p=foot+out*BALCONY_DEEP*row[0]+Vector3.UP*row[1]+along*BALCONY_WIDE*row[5]
  ctx.arena.solid(p,size,1|(1<<18))
  plain(p,size,row[6])
 plain(foot+out*BALCONY_DEEP+Vector3.UP*.95,out.abs()*.2+Vector3.UP*.08+along.abs()*(BALCONY_WIDE+.16),"6d5f52")
 plain(foot+out*.03+Vector3.UP*1.1,out.abs()*.08+Vector3.UP*2.2+along.abs()*1.3,"efe0c4")
 plain(foot+out*.05+Vector3.UP*1.05,out.abs()*.08+Vector3.UP*2.1+along.abs()*1.06,"26333c")
 for k in [-1,1]: plain(foot+out*.55+Vector3.DOWN*.38+along*k*1.4,out.abs()*1.+Vector3.UP*.36+along.abs()*.16,"6d5f52")
 ledges.append([foot+out*.85,out])

func front(p,out,index):
 var tint=["a8443a","3f6f66","c08a35","46597c"][index%4]
 var side=ctx.group(ctx.world,p)
 side.basis=Basis.looking_at(-out)
 ctx.shape(side,Vector3(0,2.95,.5),Vector3(3.6,.12,1.1),tint).rotation.x=.3
 for k in 4: ctx.shape(side,Vector3(-1.35+.9*k,2.955,.5),Vector3(.42,.13,1.11),"efe4cd").rotation.x=.3
 if index%2==0:
  ctx.shape(side,Vector3(0,3.75,.1),Vector3(3.4,.72,.16),"26343a")
  var label=Label3D.new()
  label.text=SIGNS[(index/2)%SIGNS.size()]
  label.font_size=84
  label.pixel_size=.0058
  label.outline_size=0
  label.modulate=Color("ffe3ad")
  side.add_child(label)
  label.position=Vector3(0,3.75,.2)

func pose_solid(x,z,w,d,h,layer=1|(1<<18)):
 var y=at(x,z).y
 add_solid(x,z,w,d,y+h)
 # Reach below the surface so nothing floats on a slope.
 ctx.arena.solid(Vector3(x,y+h*.5-.4,z),Vector3(w,h+.8,d),layer)

# Stand a prop on the street, tilted to match the hill.
func seat(n,x,z,turns):
 n.position=at(x,z)
 var up=Vector3(slope(x-1.,z)-slope(x+1.,z),2.,slope(x,z-1.)-slope(x,z+1.)).normalized()
 n.basis=Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,turns*PI*.5)

func car(c):
 var turned=c[2]%2==1
 pose_solid(c[0],c[1],4.3 if turned else 1.9,1.9 if turned else 4.3,.98)
 var cab=ctx.group(ctx.world)
 seat(cab,c[0],c[1],c[2])
 var shift=Vector3(0,0,.2).rotated(Vector3.UP,c[2]*PI*.5)
 pose_solid(c[0]+shift.x,c[1]+shift.z,2.2 if turned else 1.6,1.6 if turned else 2.2,1.5)
 ctx.shape(cab,Vector3(0,.62,0),Vector3(1.86,.5,4.24),c[3])
 ctx.shape(cab,Vector3(0,.9,-1.45),Vector3(1.7,.12,1.2),Color(c[3]).lightened(.08).to_html(false))
 ctx.shape(cab,Vector3(0,.9,1.62),Vector3(1.7,.12,.9),Color(c[3]).lightened(.08).to_html(false))
 ctx.shape(cab,Vector3(0,1.15,.2),Vector3(1.56,.52,2.16),"26333c")
 ctx.shape(cab,Vector3(0,1.45,.2),Vector3(1.6,.1,1.8),c[3])
 for x in [-1,1]:
  for z in [-1.35,1.35]:
   ctx.rod(cab,Vector3(x*.72,.34,z),Vector3(x*.95,.34,z),.68,"20252a")
   ctx.rod(cab,Vector3(x*.94,.34,z),Vector3(x*.965,.34,z),.36,"a9b0b2")
  ctx.shape(cab,Vector3(x*.62,.68,-2.12),Vector3(.34,.16,.06),"ffe9b2")
  ctx.shape(cab,Vector3(x*.66,.68,2.12),Vector3(.3,.14,.06),"b8302a")
 for z in [-2.14,2.14]: ctx.shape(cab,Vector3(0,.42,z),Vector3(1.8,.18,.12),"8d9599")

func barrier(b):
 var turned=b[2]%2==1
 pose_solid(b[0],b[1],.6 if turned else 2.4,2.4 if turned else .6,1.)
 var n=ctx.group(ctx.world)
 seat(n,b[0],b[1],b[2])
 ctx.shape(n,Vector3(0,.16,0),Vector3(2.4,.32,.6),"a9a69c")
 ctx.shape(n,Vector3(0,.62,0),Vector3(2.4,.76,.34),"bab7ac")
 for i in 3: ctx.shape(n,Vector3(-.8+.8*i,.72,0),Vector3(.34,.3,.355),"d9782f")

func block(b):
 pose_solid(b[0],b[1],b[2],b[3],b[4])
 var y=at(b[0],b[1]).y
 var dark=Color(b[5]).darkened(.3).to_html(false)
 ctx.shape(ctx.world,Vector3(b[0],y+b[4]*.5-.2,b[1]),Vector3(b[2]-.06,b[4]+.4,b[3]-.06),b[5])
 ctx.shape(ctx.world,Vector3(b[0],y+b[4]-.06,b[1]),Vector3(b[2],.12,b[3]),dark)
 ctx.shape(ctx.world,Vector3(b[0],y+.08,b[1]),Vector3(b[2],.16,b[3]),dark)

func street_furniture():
 for row in [[-5.7,70,0],[5.7,60,2],[-5.7,34,0],[5.7,24,2],[-5.7,18,0],[14,5.7,1],[30,-5.7,3],[44,5.7,1],[50.3,-18,0],[61.7,-30,2],[50.3,-42,0],[50.3,-60,0],
  [80,-92.3,1],[96,-103.7,3],[127.7,-106,2],[127.7,-130,2],[116.3,-150,0],[127.7,-178,2]]:
  pose_solid(row[0],row[1],.24,.24,5.)
  var post=ctx.group(ctx.world,at(row[0],row[1]))
  post.rotation.y=row[2]*PI*.5
  ctx.rod(post,Vector3.DOWN*.2,Vector3.UP*5.,.15,"39464a")
  ctx.rod(post,Vector3.DOWN*.2,Vector3.UP*.5,.3,"39464a")
  ctx.rod(post,Vector3.UP*4.95,Vector3(1.6,5.1,0),.1,"39464a")
  ctx.shape(post,Vector3(1.6,5.02,0),Vector3(.62,.14,.28),"ffe9b2")
 for row in [[-7.2,64],[7.2,56],[-7.2,22],[12,7.2],[38,-7.2],[63.2,-38],[48.8,-52],[90,-104.8],[129.2,-122],[115,-158],[129.2,-146]]:
  pose_solid(row[0],row[1],.7,.7,1.05)
  var p=at(row[0],row[1])
  ctx.rod(ctx.world,p+Vector3.DOWN*.2,p+Vector3.UP*1.,.66,"4d6a5d")
  ctx.rod(ctx.world,p+Vector3.UP*1.,p+Vector3.UP*1.08,.72,"33463e")
 for row in [[106.4,-212],[137.6,-212],[106.4,-193.4],[137.6,-193.4]]:
  pose_solid(row[0],row[1],1.8,1.8,.8)
  var p=at(row[0],row[1])
  ctx.shape(ctx.world,p+Vector3.UP*.4,Vector3(1.8,.8,1.8),"8d7c66")
  ctx.rod(ctx.world,p+Vector3.UP*.7,p+Vector3.UP*2.6,.22,"6d5238")
  for k in 3: ctx.shape(ctx.world,p+Vector3(.3*sin(k*2.1),3.+.5*k,.3*cos(k*2.1)),Vector3.ONE*(2.4-.5*k),["4f7a4e","5f8d58","75a267"][k],1)

func gate(i):
 var b=GATES[i]
 var base=slope(b[0],b[1])
 var body=ctx.arena.solid(Vector3(b[0],base+1.6,b[1]),Vector3(b[2],3.2,b[3]),1|(1<<18))
 var wall=ctx.group(ctx.world,Vector3(b[0],base,b[1]))
 if b[3]>b[2]: wall.rotation.y=PI*.5
 for k in 8:
  ctx.shape(wall,Vector3(-7.+2.*k,1.55,0),Vector3(1.94,3.,.3),"5d6a70" if k%2 else "68767c")
  ctx.shape(wall,Vector3(-7.+2.*k,2.5,0),Vector3(1.94,.3,.34),"e0a53a" if k%2 else "2b3135")
 for y in [.25,3.1]: ctx.shape(wall,Vector3(0,y,0),Vector3(15.9,.2,.42),"39464a")
 for d in [-1,1]:
  var label=Label3D.new()
  label.text="ROADBLOCK"
  label.font_size=90
  label.pixel_size=.0075
  label.modulate=Color("ffe3ad")
  wall.add_child(label)
  label.position=Vector3(0,1.5,.2*d)
  if d<0: label.rotation.y=PI
 gates.append({"row":add_solid(b[0],b[1],b[2],b[3],100.),"body":body,"wall":wall})

func open_gate(i):
 var g=gates[i]
 if g.row==null: return
 remove_solid(g.row)
 g.row=null
 g.body.queue_free()
 var tw=g.wall.create_tween()
 tw.tween_property(g.wall,"position:y",g.wall.position.y-3.6,1.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
 tw.tween_callback(g.wall.hide)
 var r=GATES[i]
 for x in range(floori(r[0]-r[2]*.5-1.),ceili(r[0]+r[2]*.5+1.)):
  for z in range(floori(r[1]-r[3]*.5-1.),ceili(r[1]+r[3]*.5+1.)):
   if on_street(x+.5,z+.5) and walkable(x,z): grid.set_point_solid(Vector2i(x,z),false)
 ctx.sound.location_sound("mechanism",Vector3(r[0],slope(r[0],r[1])+1.,r[1]),.6,-4.,90.,12.)

func medkit(i):
 var n=ctx.group(ctx.world,at(MEDKITS[i].x,MEDKITS[i].z))
 ctx.shape(n,Vector3(0,.34,0),Vector3(.62,.42,.3),"f1ede2")
 ctx.shape(n,Vector3(0,.34,.16),Vector3(.3,.09,.02),"c8392e")
 ctx.shape(n,Vector3(0,.34,.16),Vector3(.09,.3,.02),"c8392e")
 ctx.shape(n,Vector3(0,.34,-.16),Vector3(.3,.09,.02),"c8392e")
 ctx.shape(n,Vector3(0,.34,-.16),Vector3(.09,.3,.02),"c8392e")
 ctx.shape(n,Vector3(0,.59,0),Vector3(.24,.06,.08),"8d9599")
 # A thin glow keeps kits readable from across the street.
 var mat=StandardMaterial3D.new()
 mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
 mat.albedo_color=Color(.51,.87,.75,.3)
 var ray=ctx.rod(n,Vector3.UP*.6,Vector3.UP*2.6,.07,"ffcf66")
 ray.material_override=mat
 ray.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 kits.append(n)

func goal_marker():
 beacon=ctx.group(ctx.world,GOAL)
 var mat=StandardMaterial3D.new()
 mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
 mat.albedo_color=Color(.51,.87,.75,.34)
 for i in 24:
  var a=Vector3.RIGHT.rotated(Vector3.UP,TAU*i/24.)*GOAL_RADIUS
  var b=Vector3.RIGHT.rotated(Vector3.UP,TAU*(i+.6)/24.)*GOAL_RADIUS
  ctx.rod(beacon,a+Vector3.UP*.06,b+Vector3.UP*.06,.12,"82dfbe")
 var ray=ctx.rod(beacon,Vector3.ZERO,Vector3.UP*38.,.8,"ffcf66")
 ray.material_override=mat
 ray.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Rules. The host advances them and relays each change.

func tick(dt):
 if done: return
 for i in kits.size():
  if not kits[i].visible: continue
  for id in ctx.gunmen.hunters():
   var s=ctx.pvp.state(id)
   if s.hp<=0 or (s.hp>=100 and s.lost==0) or s.origin.distance_squared_to(kits[i].position)>1.7: continue
   s.hp=100
   s.lost=0
   s.wear=[0.,0.,0.,0.,0.]
   take_kit(i,id)
   ctx.party.relay("city_kit",[i,id])
   break
 if hold:
  defend(dt)
  return
 if ctx.gunmen.left(sector)==0:
  if sector<GATES.size():
   ctx.party.relay("city_gate",[sector])
   clear_sector(sector)
  else:
   ctx.party.relay("city_hold",[])
   begin_hold()
   # Everyone digs in with full pockets.
   for id in ctx.gunmen.hunters():
    var s=ctx.pvp.state(id)
    s.grenades=3
    s.rockets=2
    s.mines=2

func on_beacon():
 for id in ctx.gunmen.hunters():
  var s=ctx.pvp.state(id)
  if s!=null and s.hp>0 and Vector2(s.origin.x-GOAL.x,s.origin.z-GOAL.z).length()<GOAL_RADIUS and absf(s.origin.y-GOAL.y)<2.: return true
 return false

func begin_hold():
 hold=true
 sector=SECTORS
 clock=HOLD_TIME
 pulse=0
 pulse_wait=9.
 ctx.say("STREETS CLEAR    /    HOLD THE PLAZA",4.)
 ctx.sound.location_sound("horn",Vector3(122,6,-165),.7,-6.,120.,14.)

func defend(dt):
 if lifting>=0.:
  lifting-=dt
  if lifting<0.: finish()
  return
 for id in ctx.gunmen.hunters():
  var s=ctx.pvp.state(id)
  if s!=null and s.hp>0 and s.origin.z<PLAZA_EDGE:
   clock=maxf(0.,clock-dt)
   break
 pulse_wait-=dt
 # The next wave comes on time, or early once the last one is nearly gone.
 if pulse<ctx.gunmen.PULSES and (pulse_wait<=0. or (pulse>0 and pulse_wait<PULSE_GAP-8. and ctx.gunmen.awake()<=2)):
  ctx.gunmen.release(pulse)
  pulse+=1
  pulse_wait=PULSE_GAP
  ctx.party.relay("city_wave",[pulse])
  wave_notice(pulse)
 if swept():
  ctx.party.relay("city_lift",[])
  begin_lift()
 elif clock<=0. and on_beacon(): finish()

func begin_lift():
 lifting=LIFT_DELAY
 clock=0.
 ctx.say("ALL GUNMEN DOWN    /    EXTRACTION INBOUND",3.)
 ctx.sound.location_sound("horn",GOAL+Vector3.UP*6.,.9,-6.,120.,14.)

func swept():
 return hold and pulse>=ctx.gunmen.PULSES and ctx.gunmen.left(ctx.gunmen.WAVE)==0

func wave_notice(n):
 pulse=n
 ctx.say("FINAL WAVE    /    HERE THEY COME" if n==ctx.gunmen.PULSES else "WAVE %d OF %d    /    FROM THE STREET"%[n,ctx.gunmen.PULSES],2.6)

func take_kit(i,id):
 kits[i].hide()
 if id==ctx.party.local_id:
  ctx.say("PATCHED UP    /    100 HP",1.6)
  ctx.sound.play("metal",1.35,-6)

func clear_sector(i):
 open_gate(i)
 sector=i+1
 ctx.say("SECTOR CLEAR    /    ROADBLOCK OPEN",3.)

func finish():
 done=true
 ctx.earned+=BONUS
 ctx.data.cash+=BONUS
 ctx.profile.save()
 # Rope pickup, then extraction.flight returns everyone to the menu.
 ctx.extraction.extract()

func result():
 return "CITY CLEARED    /    $%d BANKED"%ctx.earned

func objective():
 if sector<GATES.size(): return Vector3(GATES[sector][0],slope(GATES[sector][0],GATES[sector][1])+1.6,GATES[sector][1])
 return GOAL+Vector3.UP*1.6

func hud():
 warn_frags()
 if hold:
  hold_hud()
  return
 var left=ctx.gunmen.left(sector)
 ctx.txt(41,44,"CITY RUN    /    SECTOR %d OF %d"%[mini(sector+1,SECTORS),SECTORS],15,ctx.MINT)
 ctx.txt(41,65,"%d GUNMEN LEFT"%left,15,ctx.GOLD)
 pin(objective(),"%d m"%roundi(ctx.origin.distance_to(objective())),ctx.MINT)
 # Point out stragglers so nobody hunts through empty alleys.
 if left<=3:
  for e in ctx.gunmen.list:
   if e.hp>0 and e.sector==sector: pin(e.origin+Vector3.UP*2.1,"GUNMAN",ctx.RED)

func hold_hud():
 var left=ctx.gunmen.awake()
 ctx.txt(41,44,"HOLD THE PLAZA    /    WAVE %d OF %d"%[maxi(1,pulse),ctx.gunmen.PULSES],15,ctx.MINT)
 var away=ctx.origin.z>=PLAZA_EDGE
 var line="CHOPPER  %d:%02d    /    %d GUNMEN"%[ceili(clock)/60,ceili(clock)%60,left]
 if lifting>=0.: line="EXTRACTION INBOUND"
 elif clock<=0.: line="CHOPPER HERE    /    BEACON, OR %d GUNMEN LEFT"%left
 elif away: line="GET BACK TO THE PLAZA"
 ctx.txt(41,65,line,15,ctx.RED if away and clock>0. and lifting<0. else ctx.GOLD)
 if clock<=0. or away: pin(GOAL+Vector3.UP*1.6,"BEACON",ctx.MINT)
 if left<=3:
  for e in ctx.gunmen.list:
   if ctx.gunmen.live(e): pin(e.origin+Vector3.UP*2.1,"GUNMAN",ctx.RED)

# Nearby live grenades, thrown by either side.
func warn_frags():
 var spots=[]
 for bomb in ctx.ordnance:
  if bomb.kind=="frag" and bomb.get("shooter",1)<0: spots.append(bomb.n.position)
 for n in ctx.party.supplies:
  if n.get_meta("kind")=="frag": spots.append(n.position)
 for p in spots:
  if p.distance_to(ctx.origin)<10.: pin(p+Vector3.UP*.3,"GRENADE",ctx.RED)

func pin(p,text,color):
 if ctx.cam.is_position_behind(p): return
 var at=ctx.cam.unproject_position(p)
 at.x=clampf(at.x,60.,1220.)
 at.y=clampf(at.y,100.,600.)
 ctx.ui.draw_circle(at,4.,color)
 ctx.txt(at.x-60,at.y-10,text,14,color,120,HORIZONTAL_ALIGNMENT_CENTER)

func event(kind,args):
 match kind:
  "city_kit": take_kit(args[0],args[1])
  "city_gate": clear_sector(args[0])
  "city_hold": begin_hold()
  "city_lift": begin_lift()
  "city_wave": wave_notice(args[0])
  "city_down": ctx.gunmen.collapse(args[0],args[1])
