extends "res://systems/system.gd"

const LEVEL=3
const LIMIT=320.
const WIDTH=288.
const EDGE=352
const SIDE=320
const STEP=2
var roads=preload("res://systems/farm_route.gd").new()

var buildings: Array[Rect2]=[]
# Decorative geometry that should stay passable but never contain a spawn.
var spawn_exclusions:Array[Rect2]=[]

func exclude_spawn(p,width,depth):
 var size=Vector2(width,depth)
 spawn_exclusions.append(Rect2(Vector2(p.x,p.z)-size*.5,size))

func spawn_blocked(p,r):
 if obstruct(p,r): return true
 var point=Vector2(p.x,p.z)
 for box in spawn_exclusions:
  if box.grow(r).has_point(point): return true
 return false

var blocks_by_cell={}
var contacts={}
var chart
var rotor
const ORCHARD=Vector2(-154,-194)
const MILL=Vector2(189,167)
const SHEDS=[Vector2(-112,219),Vector2(232,-72),Vector2(-179,-12)]

func outside(p,margin=0.):
 return absf(p.x)>WIDTH-margin or absf(p.z)>LIMIT-margin

# The dirt road bends past the racks and straightens before each canal.
func route_markers():
 var mat=StandardMaterial3D.new()
 mat.albedo_color=Color("ffcd68")
 mat.emission_enabled=true
 mat.emission=Color("ffc16a")
 for j in range(7,roads.route.size()-1,14):
  var knot=roads.route[j]
  if knot.distance_to(Vector2(-48,-300))<23. or absf(absf(knot.y)-CREST)<20. or knot.length()<32.: continue
  var right=(roads.route[j+1]-roads.route[j-1]).normalized().orthogonal()
  for side in [-1,1]:
   var q=knot+right*side*8.5
   if is_road(q): continue
   var p=anchor(q.x,q.y)
   if obstruct(p,1.) or absf(p.y-surface(Vector3(knot.x,0,knot.y)))>2.: continue
   ctx.shape(ctx.world,p+Vector3.UP*.68,Vector3(.17,1.55,.17),"68442c")
   ctx.shape(ctx.world,p+Vector3.UP*1.36,Vector3(.22,.28,.22),"ffcd68").material_override=mat
 for z in range(-320,321,8):
  for side in [-1,1]:
   var p=anchor(side*WIDTH,z)
   ctx.shape(ctx.world,p+Vector3.UP*.66,Vector3(.23,1.65,.23),"765238")
   if z<320: ctx.rod(ctx.world,p+Vector3.UP*.95,anchor(side*WIDTH,z+8)+Vector3.UP*.95,.14,"a9764c")

func hill(p:Vector2,center:Vector2,radius:float):
 var rise=maxf(0.,1.-p.distance_squared_to(center)/(radius*radius))
 return rise*rise

func creek(z:float)->float:
 return 87.+18.*sin(z*.026)+8.*sin(z*.051)

func crossing_distance(z:float)->float:
 return minf(absf(z),absf(absf(z)-163.))

const CREST=84.
const SPLASH=68.

const BRIDGE=30.
const LIP=8.
const APPROACH_HINT=20.

func canal(p:Vector2):
 return absf(absf(p.y)-CREST)<7. and p.x>-52. and p.x<56. and absf(p.x-BRIDGE)>6.

func jump_zone(p:Vector2):
 return absf(p.x)<6. and absf(absf(p.y)-CREST)<19.

func hay_lane(z):
 var t=clampf((z-44.)/98.,0.,1.)
 return lerpf(-86.,-49.,t)-11.*sin(TAU*t)

# Small work yards are graded locally. Fields stay connected around them.
func height(x,z):
 var p=Vector2(x,z)
 var land=2.8*sin(x*.023+z*.016)+2.4*cos(z*.031-x*.009)
 land+=13.*hill(p,Vector2(-219.,144.),116.)+9.*hill(p,Vector2(-75.,75.),82.)
 land+=17.*hill(p,Vector2(246.,30.),90.)+7.*hill(p,Vector2(26.,225.),82.)
 land+=12.*hill(p,Vector2(184.,-147.),117.)+9.*hill(p,Vector2(-230.,-205.),84.)
 land*=smoothstep(41.,69.,p.length())
 # One wandering river, crossed by the county loop and the covered bridge.
 var bank=absf(x-creek(z))
 var ford=-3.1*smoothstep(9.,13.,crossing_distance(z))
 var base_y=lerpf(ford,land,smoothstep(8.,39.,bank))
 var d=absf(absf(z)-CREST)
 base_y*=smoothstep(0.,21.,maxf(d-20.,absf(x)-48.))
 if d<20. and x>-58. and x<60.:
  var cut=smoothstep(-58.,-46.,x)*(1.-smoothstep(50.,60.,x))*smoothstep(6.,10.,absf(x-BRIDGE))
  base_y=lerpf(base_y,-4.4,cut*(1.-smoothstep(2.,8.,d)))
  # Rounded approach, then a straight incline all the way to the edge.
  var run=clampf(20.-d,0.,12.)
  var ramp_rise=.31*(run*run/8. if run<4. else run-2.)
  base_y+=ramp_rise*smoothstep(4.,LIP,d)*(1.-smoothstep(4.,8.,absf(x)))
 var summit=35.*(1.-smoothstep(18.,148.,p.distance_to(Vector2(-48,-300))))
 var west=1.-smoothstep(43.,81.,p.distance_to(Vector2(-179,-20)))
 base_y=lerpf(base_y,0.,west)
 base_y*=smoothstep(21.,50.,p.distance_to(Vector2(-111,221)))
 base_y*=smoothstep(17.,46.,p.distance_to(Vector2(229,-72)))
 base_y*=smoothstep(21.,37.,p.distance_to(MILL))
 var plateau=smoothstep(18.,60.,p.distance_to(Vector2(-48,-300)))
 return base_y*plateau+summit

func meadow(p:Vector2):
 if p.y< -245. or absf(p.x)>272.: return true
 if p.x>195. and p.y< -90.: return true
 if p.distance_to(Vector2(-114,194))<34. or p.distance_to(Vector2(223,-89))<36.: return true
 if absf(absf(p.y)-CREST)<11. and p.x>-58. and p.x<60.: return true
 if p.distance_squared_to(Vector2(-179,-20))<51.*51.: return true
 if p.length_squared()<48.*48. or absf(p.x-creek(p.y))<14.: return true
 if p.distance_squared_to(ORCHARD)<63.*63. or p.distance_squared_to(MILL)<25.*25.: return true
 for site in ctx.stations.SITES:
  if p.distance_squared_to(Vector2(site[1],site[2]))<18.*18.: return true
 for site in ctx.crossings.SITES:
  for spec in site:
   if absf(p.y-spec[2])<4. and absf(p.x-spec[1])<4.: return true
 return absf(sin((p.x+.33*p.y)*.022)+.62*cos(p.y*.037))<.17

func is_road(p:Vector2):
 return roads.road(p)>0

func soil(p:Vector2):
 if p.y< -288. and p.distance_to(Vector2(-48,-300))<15.: return "64655d"
 if p.y< -245. and not is_road(p): return "71825b" if sin(p.x*.12)+sin(p.y*.08)>.3 else "647655"
 if canal(p): return "387e83" if absf(absf(p.y)-CREST)<3. else "95724b"
 if absf(p.x-BRIDGE)<6. and absf(absf(p.y)-CREST)<8.: return "805133" if posmod(int(p.y),4)==1 else "af8056"
 var bank=absf(p.x-creek(p.y))
 if is_road(p):
  if jump_zone(p): return "ad663e" if absf(p.x)<4. else "d88b45"
  if p.y>56. and p.y<116. and absf(p.x)<7.: return "565758"
  if roads.road(p)==1: return "a97043" if bank<11. else "c9965a"
  if bank<13. and crossing_distance(p.y)<8.: return "865336" if posmod(int(p.x),4)==1 else "ba8452"
  return "c49a62" if posmod(floori(p.x+p.y),6)==0 else "dbb980"
 if bank<9.: return "5c887d" if bank<7. and crossing_distance(p.y)>24. else "b8a373"
 if meadow(p):
  if p.length()<27.: return "b59164"
  return "819b51" if sin(p.x*.16)+cos(p.y*.21)>.65 else "98ab60"
 var kind=posmod(floori(p.x/96.)+2*floori(p.y/120.),3)
 var row=posmod(floori((p.x if kind!=1 else p.y)/STEP),2)
 return [["788f49","94a35a"],["bfa257","d3b86c"],["929445","a79f56"]][kind][row]

const GRID=int(2*EDGE/STEP)
const COLUMNS=int(2*SIDE/STEP)
var cells=PackedVector4Array()

func ground_mesh():
 cells.clear()
 var tiles={}
 var faces=PackedVector3Array()
 var heights=PackedFloat32Array()
 for x in range(-SIDE,SIDE+STEP,STEP):
  for z in range(-EDGE,EDGE+STEP,STEP):
   heights.append(height(x,z))
 var index=0
 for x in range(-SIDE,SIDE,STEP):
  for z in range(-EDGE,EDGE,STEP):
   var a=Vector3(x,heights[index],z)
   var b=Vector3(x+STEP,heights[index+GRID+1],z)
   var c=Vector3(x,heights[index+1],z+STEP)
   var d=Vector3(x+STEP,heights[index+GRID+2],z+STEP)
   index+=1
   var tile=ctx.terrain.landscape_tile(tiles,a)
   cells.append(Vector4(a.y,b.y,c.y,d.y))
   var pigment=soil(Vector2(x+STEP*.5,z+STEP*.5))
   var grade=maxf(maxf(absf(a.y-c.y),absf(b.y-d.y)),maxf(absf(a.y-b.y),absf(c.y-d.y)))
   if grade>.9 and grade<=1.55 and not jump_zone(Vector2(x,z)): pigment="899754"
   if grade>1.55: pigment="867a62"
   ctx.terrain.tri(tile,a,b,c,pigment)
   ctx.terrain.tri(tile,b,d,c,pigment)
   faces.append_array(PackedVector3Array([a,b,c,b,d,c]))
  index+=1
 # Continue the landscape beyond the playable boundary to hide the terrain edge.
 for x in range(-480,480,16):
  for z in range(-480,480,16):
   if x>=-SIDE and x<SIDE and z>=-EDGE and z<EDGE: continue
   var a=Vector3(x,height(x,z),z)
   var b=Vector3(x+16,height(x+16,z),z)
   var c=Vector3(x,height(x,z+16),z+16)
   var d=Vector3(x+16,height(x+16,z+16),z+16)
   var tile=ctx.terrain.landscape_tile(tiles,a)
   ctx.terrain.tri(tile,a,b,c,"84955f")
   ctx.terrain.tri(tile,b,d,c,"84955f")
 var mat=StandardMaterial3D.new()
 mat.vertex_color_use_as_albedo=true
 mat.vertex_color_is_srgb=true
 mat.roughness=.96
 for tile in tiles.values():
  var mesh=MeshInstance3D.new()
  mesh.mesh=tile.commit()
  mesh.material_override=mat
  ctx.world.add_child(mesh)
 var ground=StaticBody3D.new()
 var collider=CollisionShape3D.new()
 var shape=ConcavePolygonShape3D.new()
 shape.backface_collision=true
 shape.set_faces(faces)
 collider.shape=shape
 ground.add_child(collider)
 ctx.world.add_child(ground)

func surface(p:Vector3):
 if absf(p.x)>=SIDE or absf(p.z)>=EDGE: return height(p.x,p.z)
 var x=floorf(p.x/STEP)*STEP
 var z=floorf(p.z/STEP)*STEP
 var u=(p.x-x)/STEP
 var v=(p.z-z)/STEP
 if not cells.is_empty():
  var tile=cells[int((x+SIDE)/STEP)*GRID+int((z+EDGE)/STEP)]
  if u+v<=1.: return tile.x*(1.-u-v)+tile.y*u+tile.z*v
  return tile.w*(u+v-1.)+tile.y*(1.-v)+tile.z*(1.-u)
 var b=height(x+STEP,z) 
 var c=height(x,z+STEP)
 if u+v<=1.: return height(x,z)*(1.-u-v)+b*u+c*v
 return height(x+STEP,z+STEP)*(u+v-1.)+b*(1.-v)+c*(1.-u)

func block(p:Vector3,size:Vector3,trunk=null):
 var body=StaticBody3D.new()
 var collider=CollisionShape3D.new()
 var shape=BoxShape3D.new()
 shape.size=size
 body.collision_layer=1|(1<<18)
 if trunk:
  var faces=trunk.mesh.get_faces()
  for i in faces.size(): faces[i]=trunk.basis*faces[i]
  shape=ConcavePolygonShape3D.new()
  shape.backface_collision=true
  shape.set_faces(faces)
 collider.shape=shape
 body.position=p
 body.add_child(collider)
 ctx.world.add_child(body)
 index_footprint(p,size)
 return body

func index_footprint(p,size,remove=false):
 var box=Rect2(Vector2(p.x,p.z)-Vector2(size.x,size.z)*.5,Vector2(size.x,size.z))
 if remove: buildings.erase(box)
 else: buildings.append(box)
 var bounds=box.grow(4.)
 for x in range(floori(bounds.position.x/12.),floori(bounds.end.x/12.)+1):
  for z in range(floori(bounds.position.y/12.),floori(bounds.end.y/12.)+1):
   var key=Vector2i(x,z)
   if not blocks_by_cell.has(key): blocks_by_cell[key]=[]
   if remove: blocks_by_cell[key].erase(box)
   else: blocks_by_cell[key].append(box)
 # The truck solver uses contact points along solid edges.
 var steps=Vector2i(ceili(size.x),ceili(size.z))
 for i in range(steps.x+1):
  for j in range(steps.y+1):
   if i>0 and i<steps.x and j>0 and j<steps.y: continue
   var point=box.position+box.size*Vector2(float(i)/steps.x,float(j)/steps.y)
   var contact=anchor(point.x,point.y)
   for x in range(floori((point.x-7.)/16.),floori((point.x+7.)/16.)+1):
    for z in range(floori((point.y-7.)/16.),floori((point.y+7.)/16.)+1):
     var cell=Vector2i(x,z)
     if not contacts.has(cell): contacts[cell]=[]
     if remove: contacts[cell].erase(contact)
     else: contacts[cell].append(contact)

func truck_contacts(p):
 var base=contacts.get(Vector2i(floori(p.x/16.),floori(p.z/16.)),[])
 return base

func obstruct(p:Vector3,r:float):
 var nearby=buildings if r>4. else blocks_by_cell.get(Vector2i(floori(p.x/12.),floori(p.z/12.)))
 if nearby==null: return false
 for footprint in nearby:
  if footprint.grow(r).has_point(Vector2(p.x,p.z)): return true
 return false

func landmarks():
 var post=anchor(0,-14)
 for side in [-1,1]:
  var wall=post+Vector3(side*8.2,3.25,0)
  ctx.shape(ctx.world,wall,Vector3(.6,7.5,12),"a45844")
  block(wall,Vector3(.6,7.5,12))
  for end in [-1,1]:
   var jamb=post+Vector3(side*6.9,3.25,end*6.)
   ctx.shape(ctx.world,jamb,Vector3(3.2,7.5,.46),"a45844")
   block(jamb,Vector3(3.2,7.5,.46))
   ctx.shape(ctx.world,jamb-Vector3.RIGHT*side*1.62,Vector3(.24,7.5,.62),"efd399")
   ctx.shape(ctx.world,post+Vector3(0,6.62,end*6.),Vector3(10.8,.8,.51),"af4434")
  if side<0: continue
  for z in [-5.,0.,5.]:
   ctx.shape(ctx.world,post+Vector3(0,6.44,z),Vector3(16.,.46,.38),"643e2c")
   ctx.shape(ctx.world,post+Vector3(0,6.12,z),Vector3(2.,.15,.28),"ffcf66")
 for side in [-1,1]:
  var roof=ctx.shape(ctx.world,post+Vector3(side*4.28,8.62,0),Vector3(9.85,.3,13.5),"67534d")
  roof.rotation.z=-side*.368
 var gables={}
 for side in [-1,1]:
  var face=post+Vector3(0,7.,6.*side)
  var tile=ctx.terrain.landscape_tile(gables,face)
  var a=face+Vector3.LEFT*8.5
  var b=face+Vector3.RIGHT*8.5
  var ridge=face+Vector3.UP*3.26
  if side==1: ctx.terrain.tri(tile,a,b,ridge,"a45844")
  else: ctx.terrain.tri(tile,b,a,ridge,"a45844")
 var gable_mat=StandardMaterial3D.new()
 gable_mat.vertex_color_use_as_albedo=true
 gable_mat.vertex_color_is_srgb=true
 gable_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 for tile in gables.values():
  var mesh=MeshInstance3D.new()
  mesh.mesh=tile.commit()
  mesh.material_override=gable_mat
  ctx.world.add_child(mesh)
 for i in 2:
  var x=-180.-i*9.
  var p=anchor(x,-22)
  ctx.rod(ctx.world,p-Vector3.UP,p+Vector3.UP*11.,6.8,"9a9a83")
  ctx.rod(ctx.world,p+Vector3.UP*11.,p+Vector3.UP*13.3,7.1,"bbb5a3",3)
  for y in [1.,4.,7.,10.]:
   ctx.rod(ctx.world,p+Vector3.UP*y,p+Vector3.UP*(y+.12),6.94,"777b72")
  block(p+Vector3.UP*5.,Vector3(6.8,12.,6.8))

func anchor(x,z):
 var p=Vector3(x,0,z)
 p.y=surface(p)
 return p

func highlands():
 var rng=RandomNumberGenerator.new()
 rng.seed=7789
 # Keep broad gaps between rows for the truck and two clear downhill exits.
 for row in range(-6,6):
  for col in range(-4,5):
   var p=anchor(ORCHARD.x+row*10.,ORCHARD.y+col*9.+sin(row*.9)*1.5)
   var flat=Vector2(p.x,p.z)
   if is_road(flat) or flat.distance_to(Vector2(-142,-180))<14. or flat.distance_to(Vector2(-147,-190))<7.: continue
   if flat.distance_to(Vector2(-105,-211))<23. or obstruct(p,2.5): continue
   var top=p+Vector3.UP*rng.randf_range(4.4,5.7)
   var trunk=ctx.rod(ctx.world,p-Vector3.UP*.45,top,.77,"68462f")
   ctx.trees.append(p)
   block(trunk.position,Vector3(.76,4.4,.76),trunk)
   for side in [-1,1]:
    var branch=Vector3(side*1.65,-.3,rng.randf_range(-1.,1.))
    ctx.rod(ctx.world,top-Vector3.UP*2.,top+branch,.32,"795437")
    ctx.shape(ctx.world,top+branch,Vector3(4.6,3.8,5.),"7c963e" if side>0 else "617e39",1)
    for k in [-1,1]:
     var fruit=branch+Vector3(side*.68,-.99,k*1.39)
     ctx.shape(ctx.world,top+fruit,Vector3.ONE*.43,"ce5736",1)
   ctx.shape(ctx.world,top+Vector3.UP*1.34,Vector3(5.3,4.3,5.2),"9da747",1)
 windmill()
 water_tower()
 for pos in [Vector2(79,74),Vector2(120,112),Vector2(-144,35),Vector2(-76,136),Vector2(91,-51),Vector2(124,-104)]:
  for i in 3:
   var p=anchor(pos.x+i*2.6,pos.y)
   if is_road(Vector2(p.x,p.z)) or absf(p.x-creek(p.z))<18.: continue
   block(p+Vector3.UP*.84,Vector3(2.1,2.,2.2))
   var center=p+Vector3.UP*.92
   ctx.rod(ctx.world,center-Vector3.BACK*1.13,center+Vector3.BACK*1.13,2.16,"d8a448")
   for side in [-1,1]:
    var band=center+Vector3.BACK*.66*side
    ctx.rod(ctx.world,band,band+Vector3.BACK*.1,2.21,"946230")
 # Layered foothills beyond the playable fence line.
 for i in 48:
  var pos=Vector3(395.+rng.randf_range(-20.,25.),-17.,0).rotated(Vector3.UP,i*TAU/48.)
  pos.z*=1.11
  var hilltop=ctx.shape(ctx.world,pos,Vector3(135.,rng.randf_range(64.,138.),120.),["647d6b","79907a","597365"][i%3],1)
  hilltop.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func river_crossings():
 # Streams below the road decks. Follow the bed elevation so the visible
 # ends disappear into each bank instead of projecting over the fields.
 var strip=SurfaceTool.new()
 strip.begin(Mesh.PRIMITIVE_TRIANGLES)
 for z in range(-352,352,4):
  var a=Vector3(creek(z),-2.76,z)
  var b=Vector3(creek(z+4),-2.76,z+4)
  var bank_width=Vector3.RIGHT*7.8
  var shade="61b5b4" if z%8==2 else "59afad"
  ctx.terrain.tri(strip,a-bank_width,a+bank_width,b-bank_width,shade)
  ctx.terrain.tri(strip,a+bank_width,b+bank_width,b-bank_width,shade)
  if z%24==0 and crossing_distance(z)>25. and not is_road(Vector2(a.x,z)):
   var bank=anchor(a.x+(-9. if z%8==2 else 9.),z)
   if absf(absf(z)-SPLASH)<12. or is_road(Vector2(bank.x,bank.z)): continue
   ctx.shape(ctx.world,bank,Vector3(2.7,1.7,2.2),"848573",1)
   block(bank,Vector3(2.25,1.35,1.85))
 var water=MeshInstance3D.new()
 water.mesh=strip.commit()
 var finish=StandardMaterial3D.new()
 finish.vertex_color_use_as_albedo=true
 finish.roughness=.44
 water.material_override=finish
 water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 ctx.world.add_child(water)
 for z in [-163,0,163]:
  var x=creek(z)
  for side in [-1,1]:
   var edge=z+side*9.
   exclude_spawn(Vector3(x,0,edge),21.,.6)
   for i in [-10,0,10]:
    var foot=anchor(x+i,edge)
    var height_m=5.6 if z==0 else 1.45
    ctx.shape(ctx.world,foot+Vector3.UP*(height_m*.5-.2),Vector3(.5,height_m+.5,.5),"67432f")
    block(foot+Vector3.UP*height_m*.5,Vector3(.5,height_m,.5))
   for y in [.6,1.3]:
    ctx.shape(ctx.world,Vector3(x,y,edge),Vector3(20.5,.22,.24),"986337")
   if z==0:
    var roof=ctx.shape(ctx.world,Vector3(x,6.9,side*4.9),Vector3(23.,.38,10.4),"943d2c")
    roof.rotation.x=side*.29
    ctx.shape(ctx.world,Vector3(x,5.43,edge),Vector3(21.,.42,.5),"744331")
    for end in [-1,1]:
     var corner=Vector3(x+end*10.,5.45,edge)
     ctx.rod(ctx.world,corner-Vector3.UP*2.,corner-Vector3.RIGHT*end*2.,.32,"71402b")
     ctx.shape(ctx.world,corner-Vector3.UP*.6,Vector3(.64,.74,.64),"ffcf66")

func cottages():
 # Farmhouses face the working yards and share the surrounding crop lanes.
 for site in [Vector2(-125,190),Vector2(-83,206),Vector2(186,122),Vector2(234,-103),Vector2(239,-85),Vector2(-202,-178),Vector2(115,-231),Vector2(-53,31)]:
  var p=anchor(site.x,site.y)
  var home=ctx.group(ctx.world,p)
  var paint="cfa979" if site.x<0 else "b05b40"
  ctx.shape(home,Vector3.UP*1.4,Vector3(13,6.6,9),paint)
  block(p+Vector3.UP*1.4,Vector3(13,6.6,9))
  ctx.shape(home,Vector3.UP*4.7,Vector3(13.5,.33,9.5),"f2d399")
  ctx.shape(home,Vector3.UP*5.25,Vector3(12.9,1.1,6.5),paint)
  for side in [-1,1]:
   var roof=ctx.shape(home,Vector3(0,5.82,side*2.54),Vector3(14.5,.43,5.83),"454648")
   roof.rotation.x=side*.43
   for dx in [-4.,4.]:
    ctx.shape(home,Vector3(dx,2.6,side*4.54),Vector3(2.35,2.1,.22),"f4d59c")
    ctx.shape(home,Vector3(dx,2.6,side*4.67),Vector3(2.,1.78,.1),"32464c")
    ctx.shape(home,Vector3(dx,2.6,side*4.76),Vector3(.12,1.84,.11),"cda875")
   ctx.shape(home,Vector3(0,1.45,side*4.58),Vector3(2.05,3.45,.22),"554138")
  ctx.shape(home,Vector3(-4,6.36,-1.6),Vector3(1.2,3.6,1.2),"925542")
  ctx.shape(home,Vector3(-4,8.2,-1.6),Vector3(1.42,.24,1.42),"474344")

func farmyards():
 cottages()
 # Open-sided implement sheds frame the racks with exits on both ends.
 for site in SHEDS:
  var center=anchor(site.x,site.y)
  for side in [-1,1]:
   for end in [-1,1]:
    var p=anchor(site.x+side*7.,site.y+end*4.)
    var top=Vector3(p.x,center.y+4.5,p.z)
    ctx.rod(ctx.world,p-Vector3.UP*.35,top,.38,"70462e")
    block(p+Vector3.UP*2.,Vector3(.36,4.6,.36))
   var roof=ctx.shape(ctx.world,center+Vector3(0,5.,side*2.42),Vector3(16.,.29,5.1),"477575")
   roof.rotation.x=side*.22
   ctx.shape(ctx.world,center+Vector3(0,4.34,side*4.),Vector3(15.,.35,.4),"72472d")
 for side in [-1,1]:
  var post=anchor(side*8.,-7.8)
  ctx.shape(ctx.world,post+Vector3.UP*3.5,Vector3(.45,7.2,.44),"ebd4a1")
  for y in [1.8,4.8]:
   var offset=Vector3(6.92*side,y,-7.7)
   ctx.shape(ctx.world,offset,Vector3(2.1,1.8,.23),"e5ce9c")
   ctx.shape(ctx.world,offset+Vector3.BACK*.13,Vector3(1.8,1.5,.1),"304655")
   ctx.shape(ctx.world,offset+Vector3.BACK*.2,Vector3(.13,1.6,.11),"dfc99a")
   ctx.shape(ctx.world,offset+Vector3.BACK*.2,Vector3(1.9,.13,.11),"dfc99a")
 ctx.shape(ctx.world,Vector3(0,6.84,-7.82),Vector3(17.5,.38,.42),"edd3a7")
 # Short paddock corners mark the yard exits without closing the circle.
 for side in [-1,1]:
  for end in [-1,1]:
   if side<0 and end>0: continue
   var start=Vector3(side*16.,0,end*17.)
   var step=Vector3(side*2.8,0,-end*2.8)
   for i in 4:
    var p=start+step*i
    ctx.shape(ctx.world,p+Vector3.UP*.72,Vector3(.32,1.55,.32),"764c33")
    if i==3: continue
    for y in [.55,1.22]:
     var rail=ctx.shape(ctx.world,p+step*.5+Vector3.UP*y,Vector3(.16,.21,step.length()),"d8b77d")
     rail.look_at(p+Vector3.UP*y)
    for j in 3: block(p+step*j/3.+Vector3.UP*.64,Vector3(1.05,1.34,1.05))
   block(start+step*3.+Vector3.UP*.64,Vector3(.4,1.5,.4))
   var stack=start+Vector3(-side*2.,0,-end*3.)
   for i in 2:
    var bale=stack+Vector3.UP*(.54+i*1.06)
    ctx.shape(ctx.world,bale,Vector3(2.35,1.06,1.32),"d29a43")
    for band in [-.72,.72]:
     ctx.shape(ctx.world,bale+Vector3.RIGHT*band,Vector3(.1,1.09,1.36),"89643c")
   block(stack+Vector3.UP,Vector3(2.35,2.16,1.32))

func windmill():
 var p=anchor(MILL.x,MILL.y)
 var mill=ctx.group(ctx.world,p)
 exclude_spawn(p+Vector3.FORWARD,8.5,10.5)
 block(p+Vector3.UP*5.,Vector3(7.,11.,7.))
 ctx.rod(mill,Vector3.DOWN,Vector3.UP*11.,7.7,"efe0b7")
 for y in [1.,8.5,10.8]:
  ctx.rod(mill,Vector3.UP*y,Vector3.UP*(y+.38),8.,"784337")
 ctx.rod(mill,Vector3.UP*11.,Vector3.UP*16.,9.2,"b45237",3)
 for i in 8:
  var face=ctx.group(mill)
  face.rotation.y=i*PI/4.
  ctx.shape(face,Vector3(0,6.6,3.84),Vector3(1.12,1.8,.18),"375058")
  ctx.shape(face,Vector3(0,5.7,3.9),Vector3(1.45,.18,.34),"a5633d")
 rotor=ctx.group(mill,Vector3(0,10.,-4.65))
 ctx.rod(rotor,Vector3.FORWARD*.8,Vector3.BACK*1.8,1.36,"674738")
 for i in 4:
  var sail=ctx.group(rotor)
  sail.rotation.z=i*PI*.5
  ctx.shape(sail,Vector3(0,4.5,0),Vector3(.32,9.,.35),"654431")
  ctx.shape(sail,Vector3(.98,5.85,0),Vector3(1.7,6.1,.18),"f3dbab")
  for y in [3.,5.,7.,8.8]:
   ctx.shape(sail,Vector3(.96,y,0),Vector3(2.,.14,.27),"aa613e")

func water_tower():
 var p=anchor(145,-231)
 var tower=ctx.group(ctx.world,p)
 exclude_spawn(p,6.,6.)
 for i in 4:
  var frame=ctx.group(tower)
  frame.rotation.y=i*PI*.5
  var leg=Vector3(2.6,-1.,2.6)
  var top=Vector3(2.,13.,2.)
  ctx.rod(frame,leg,top,.52,"573e36")
  ctx.rod(frame,leg,Vector3(-2.,12.,2.),.25,"885239")
  block(p+frame.basis*leg+Vector3.UP*7.,Vector3(.72,14.,.72))
 # Recess the tank into the end bands so only the rim owns the bottom cap.
 ctx.rod(tower,Vector3.UP*12.16,Vector3.UP*18.96,7.6,"457c80")
 for y in [12.,13.,17.8,18.8]:
  ctx.rod(tower,Vector3.UP*y,Vector3.UP*(y+.32),7.84,"f1d7a2")
 ctx.rod(tower,Vector3.UP*19.,Vector3.UP*21.6,8.6,"b05338",3)

func processing_yard():
 # Loading bays and overhead conveyors leave a clear driving lane beneath.
 for site in [Vector2(-205,-15),Vector2(-142,-4),Vector2(-157,-24)]:
  var p=anchor(site.x,site.y)
  var h=12. if site.x< -200. else 8.
  var hall=ctx.group(ctx.world,p)
  ctx.shape(hall,Vector3.UP*(h*.5-.6),Vector3(12,h+1.2,10),"a45b37" if h>10. else "526f70")
  block(p+Vector3.UP*h*.5,Vector3(12,h,10))
  ctx.shape(hall,Vector3.UP*h,Vector3(13,.55,11),"394853")
  for side in [-1,1]:
   ctx.shape(hall,Vector3(0,2.35,side*5.06),Vector3(6,5,.16),"383d39")
   for j in 5:
    ctx.shape(hall,Vector3(j*2.28-4.56,h-1.44,side*5.07),Vector3(1.88,1.17,.16),"e9ae52")
   for j in 4:
    ctx.shape(hall,Vector3(side*6.05,h*.5,j*3.-4.5),Vector3(.21,h,.26),"d4bd90")
  var a=p+Vector3.UP*(h-.55)
  var b=anchor(-184,-22)+Vector3.UP*10.
  ctx.rod(ctx.world,a,b,1.62,"404f52")
  for k in range(1,10):
   var joint=a.lerp(b,k*.1)
   ctx.rod(ctx.world,joint,joint+Vector3.UP*1.27,.2,"d48435")
  ctx.rod(ctx.world,a+Vector3.UP*1.27,b+Vector3.UP*1.27,.15,"ffc264")
 for dx in [-3.,3.]:
  var base=anchor(-205+dx,-15)
  ctx.rod(ctx.world,base+Vector3.UP*12.,base+Vector3.UP*21.,2.4,"c5ab7d")
  for dy in [16.,19.]: ctx.rod(ctx.world,base+Vector3.UP*dy,base+Vector3.UP*(dy+1.35),2.44,"b84c32")

func ridge_detail():
 var rng=RandomNumberGenerator.new()
 rng.seed=718
 # Windbreaks along the plateau and western farm trail, with gaps for sightlines.
 for i in 260:
  var x=rng.randf_range(-275.,275.)
  var z=rng.randf_range(-317.,-248.)
  if i>128:
   var grove=[Vector2(-241,88),Vector2(-80,64),Vector2(246,43),Vector2(19,-207),Vector2(184,-151),Vector2(-226,-227)][i%6]
   x=grove.x+rng.randf_range(-39.,39.)
   z=grove.y+rng.randf_range(-34.,34.)
  var q=Vector2(x,z)
  var p=anchor(x,z)
  if q.distance_to(Vector2(-48,-300))<23. or q.distance_to(Vector2(135,-254))<24. or q.distance_to(Vector2(148,-220))<19.: continue
  if absf(q.x-creek(z))<18.: continue
  if is_road(q) or obstruct(p,2.) or absf(surface(p+Vector3.RIGHT*2.)-p.y)>1.: continue
  var h=rng.randf_range(5.,10.)
  var trunk=ctx.rod(ctx.world,p-Vector3.UP*.55,p+Vector3.UP*h*.59,.55,"5b4334")
  block(trunk.position,Vector3(.55,h*.62,.55),trunk)
  ctx.trees.append(p)
  ctx.rod(ctx.world,p+Vector3.UP*h*.27,p+Vector3.UP*h*.92,h*.62,"345047",3)
  ctx.rod(ctx.world,p+Vector3.UP*h*.51,p+Vector3.UP*h*1.15,h*.49,"54735a",3)
 var lz=anchor(-48,-300)
 for i in 16:
  var a=TAU*i/16.
  var offset=Vector3(cos(a),0,sin(a))*13.
  var at=anchor(lz.x+offset.x,lz.z+offset.z)
  ctx.shape(ctx.world,at+Vector3.UP*.075,Vector3(.63,.09,4.),"ede0ac").rotation.y=-a
 for x in [-2.5,2.5]:
  ctx.shape(ctx.world,lz+Vector3(x,.075,0),Vector3(.86,.1,8.),"ede0ac")
 ctx.shape(ctx.world,lz+Vector3.UP*.075,Vector3(5.,.1,.84),"ede0ac")
 for z in range(62,108,5):
  if abs(z-84)<10: continue
  var at=anchor(0,z)
  var dash=ctx.shape(ctx.world,at+Vector3.UP*.09,Vector3(.27,.08,2.6),"ffdf85")
  dash.rotation.x=-atan((surface(at+Vector3.BACK)-surface(at+Vector3.FORWARD))*.5)

func treeline():
 var rng=RandomNumberGenerator.new()
 rng.seed=802
 for i in 39:
  var x=rng.randf_range(-247.,247.)
  var z=-324.-rng.randf_range(0.,25.)
  if i%3==0:
   z=rng.randf_range(-171.,197.)
   x=(-1. if i%2==0 else 1.)*rng.randf_range(325.,348.)
  var p=Vector3(x,height(x,z),z)
  var h=rng.randf_range(3.,7.)
  exclude_spawn(p,3.,3.)
  ctx.rod(ctx.world,p,p+Vector3.UP*h,.5,"715742")
  var crown=ctx.shape(ctx.world,p+Vector3.UP*h,Vector3(h*.94,h*.88,h*.91),["657b46","71834e","798953"][i%3],1)
  crown.rotation.y=rng.randf_range(0.,TAU)

const ROW_SPACING=2.4
const PLANT_SPACING=1.25
const PATCH_SIZE=24.
var crop_cells: Dictionary={}
var previous_truck_pose: Transform3D
var tracking_truck=false

# Reflective course markers remain legible as the waves get dark.
func course_markers():
 var glow=StandardMaterial3D.new()
 glow.albedo_color=Color("ffdc85")
 glow.emission_enabled=true
 glow.emission=Color("ffbc56")
 glow.emission_energy_multiplier=1.8
 for side in [-1,1]:
  var center_z=side*CREST
  exclude_spawn(Vector3(0,0,center_z),110.,16.)
  for span in [[-46.,20.],[40.,50.]]:
   var length=span[1]-span[0]
   var mid=Vector3(span[0]+length*.5,-4.14,center_z)
   ctx.shape(ctx.world,mid,Vector3(length,.08,4.6),"408993")
   for j in range(1,int(length),4):
    ctx.shape(ctx.world,Vector3(span[0]+j,-4.09,center_z+sin(j)*1.5),Vector3(1.4,.03,.12),"93c8b5")
  for edge in [-1,1]:
   var x_edge=BRIDGE+edge*5.9
   for j in range(-8,9,4):
    var base=anchor(x_edge,center_z+j)
    ctx.shape(ctx.world,base+Vector3.UP*.47,Vector3(.36,1.34,.36),"68462f")
    ctx.shape(ctx.world,base+Vector3.UP*1.18,Vector3(.4,.18,.4),"ffd66a").material_override=glow
    if j<8: ctx.rod(ctx.world,base+Vector3.UP*.82,anchor(x_edge,center_z+j+4)+Vector3.UP*.82,.19,"946642")
  for lip in [-1,1]:
   canal_gate(center_z+lip*LIP,glow)
  for bank in [-1,1]:
   for edge in [-1,1]:
    var shore=side*SPLASH+edge*7.
    var foot=anchor(creek(shore)+bank*10.,shore)
    ctx.rod(ctx.world,foot-Vector3.UP*.5,foot+Vector3.UP*2.7,.34,"824531")
    block(foot+Vector3.UP,Vector3(.34,3.4,.34))
    ctx.shape(ctx.world,foot+Vector3.UP*2.45,Vector3(.41,.32,.41),"ffcf66").material_override=glow
    ctx.shape(ctx.world,foot+Vector3.UP*1.88,Vector3(.4,.68,.4),"cf4b30")
 # A slalom through staggered stacks with a wide passing lane down the middle.
 for z in [62.,78.,96.,114.,128.]:
  var side=1 if z in [62.,96.,128.] else -1
  var p=anchor(hay_lane(z)+side*12.,z)
  if is_road(Vector2(p.x,p.z)): continue
  for i in 3:
   var c=p+Vector3(0,1.04 if i<2 else 2.92,[-1.14,1.14,0.][i])
   ctx.rod(ctx.world,c-Vector3.RIGHT*1.25,c+Vector3.RIGHT*1.25,2.25,"e4ad52")
   for band in [-.76,.76]:
    var b=c+Vector3.RIGHT*band
    ctx.rod(ctx.world,b,b+Vector3.RIGHT*.11,2.3,"986238")
  block(p+Vector3.UP*1.8,Vector3(2.5,4.2,4.5))

func canal_gate(z,glow):
  var peak=anchor(0,z)
  for x in [-5.,5.]:
   var foot=anchor(x,z)
   var tip=peak+Vector3(x,5.8,0)
   ctx.rod(ctx.world,foot-Vector3.UP*.35,tip,.26,"69422b")
   block((tip+foot)*.5,Vector3(.27,tip.y-foot.y,.27))
   for i in 5:
    ctx.rod(ctx.world,foot+Vector3.UP*(.6+i),foot+Vector3.UP*(1.+i),.29,"ef7643" if i%2 else "f7db99")
   ctx.shape(ctx.world,tip,Vector3.ONE*.46,"ffcf66",1).material_override=glow
  # Keep the flight path open above the cab and bed.

var loft_roof=[]
var loft_walls=[]
var broken=0

func build_loft():
 broken=0
 loft_walls.clear()
 loft_roof.clear()
 var loft=ctx.group(ctx.world,Vector3(0,0,-CREST))
 for side in [-1,1]:
  var roof=ctx.shape(loft,Vector3(side*3.6,10.2,0),Vector3(8.3,.3,10.),"465257")
  roof.rotation.z=-side*.45
  loft_roof.append(roof)
  ctx.shape(loft,Vector3(side*6.9,5.1,0),Vector3(.32,7.5,8.),"99432e")
  for z in [-4,4]:
   var post=Vector3(side*6.9,2.25,z)
   ctx.shape(loft,post,Vector3(.55,13.4,.55),"68442c")
   block(loft.position+post,Vector3(.55,13.4,.55))
  var face=ctx.group(loft,Vector3(0,0,side*4.))
  var boards=ctx.group(face)
  loft_walls.append(boards)
  for i in range(-7,8):
   var x=i*.89
   var top=11.8-absf(x)*.48
   ctx.shape(face,Vector3(x,(top+8.)*.5,0),Vector3(.9,top-8.,.23),"a74832" if i%2 else "bb5036")
   ctx.shape(boards,Vector3(x,4.8,0),Vector3(.71,6.35,.15),"b97c48" if i%2 else "d49955")
  for y in [1.38,8.03]:
   ctx.shape(face,Vector3(0,y,0),Vector3(14.,.34,.36),"f2d39b")
  for hand in [-1,1]:
   var mark=ctx.shape(boards,Vector3(hand*1.35,5.,side*.14),Vector3(3.4,.42,.16),"ffebaf")
   mark.rotation.z=-hand*.51

func hit_loft(p,reach,direction):
 if broken==3 or absf(p.z+CREST)>10. or absf(p.x)>6. or p.y<.8: return
 for i in 2:
  if broken&(1<<i) or absf(p.z+CREST-(i*8.-4.))>reach: continue
  broken|=1<<i
  var panel=loft_walls[i]
  ctx.sound.impact_sound(panel.global_position+Vector3.UP*4.,1.,-1.)
  for plank in panel.get_children():
   var tween=plank.create_tween().set_parallel()
   var side=-1. if plank.position.x<0. else 1.
   tween.tween_property(plank,"position",plank.position+Vector3(side*6.,-7.,direction*6.),.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
   tween.tween_property(plank,"rotation",Vector3(direction*2.,side,side*1.2),.48)
   tween.chain().tween_callback(plank.queue_free)
 if broken==3:
  for sheet in loft_roof:
   var side=signf(sheet.position.x)
   var fall=sheet.create_tween().set_parallel()
   fall.tween_property(sheet,"position",Vector3(side*10.4,-5.,0),1.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
   fall.tween_property(sheet,"rotation:z",side*2.92,1.35)
   fall.chain().tween_callback(sheet.queue_free)

# One shared mesh per field type, still one crushable instance per planting.
func wheat_mesh():
 var mesh=SurfaceTool.new()
 mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
 for i in 8:
  var ray=Vector3.RIGHT.rotated(Vector3.UP,i*2.4)
  var blade=ray.cross(Vector3.UP)
  var foot=ray*(.19+.077*i)
  var tip=foot+Vector3.UP*(1.05+.12*(i%3))+ray*.17
  ctx.terrain.tri(mesh,foot-blade*.105,foot+blade*.105,tip,"a88536")
  ctx.terrain.tri(mesh,foot+ray*.15,foot-ray*.15,tip+blade*.21,"c59e48")
  ctx.terrain.tri(mesh,tip-Vector3.UP*.18-blade*.084,tip-Vector3.UP*.18+blade*.084,tip+Vector3.UP*.22,"ffe094")
 return mesh.commit()

func sunflower_mesh():
 var mesh=SurfaceTool.new()
 mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
 var center=Vector3.UP*1.32
 for i in 3:
  var ray=Vector3.RIGHT.rotated(Vector3.UP,i*2.4)
  var cross=ray.cross(Vector3.UP)
  ctx.terrain.tri(mesh,ray*.062,-ray*.062,center,"526c33")
  var p=Vector3.UP*(.29+.24*i)
  var fold=p+ray*.43+Vector3.UP*.21
  for side in [-1,1]:
   var edge=fold+cross*.23*side
   ctx.terrain.tri(mesh,p,fold,edge,"7b9d41")
   ctx.terrain.tri(mesh,fold,edge,p+ray*.79,"618338")
 for j in 8:
  var a=Vector3.RIGHT.rotated(Vector3.BACK,TAU*j/8.)
  var b=a.rotated(Vector3.BACK,TAU/8.)
  ctx.terrain.tri(mesh,center+Vector3.BACK*.047,center+a*.152,center+b*.152,"703d22")
  ctx.terrain.tri(mesh,center+a*.152,center+b*.152,center+(a+b)*.192+Vector3.FORWARD*.045,"ffb41b" if j%2 else "ffda38")
  var foot=a.rotated(Vector3.RIGHT,PI*.5)
  ctx.terrain.tri(mesh,Vector3.ZERO,foot*.43+Vector3.UP*.08,foot.rotated(Vector3.UP,.35)*.78+Vector3.UP*.32,"849238")
 return mesh.commit()

func crop_mesh():
 var mesh=SurfaceTool.new()
 mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
 for i in 5:
  var yaw=i*2.4
  var outward=Vector3.RIGHT.rotated(Vector3.UP,yaw)
  var across=outward.cross(Vector3.UP)
  var base=Vector3.UP*(.23+i*.23)
  var fold=base+outward*.32+Vector3.UP*.39
  var tip=base+outward*(.89-i*.067)+Vector3.UP*.33
  var left=fold-across*.24
  var right=fold+across*.24
  ctx.terrain.tri(mesh,base,left,fold,Color("84934b"))
  ctx.terrain.tri(mesh,base,fold,right,Color("657a39"))
  ctx.terrain.tri(mesh,fold,left,tip,Color("93a35a"))
  ctx.terrain.tri(mesh,fold,tip,right,Color("718644"))
 for i in 3:
  var side=Vector3.RIGHT.rotated(Vector3.UP,i*TAU/3.)*.052
  ctx.terrain.tri(mesh,-side,side,Vector3.UP*1.67,Color("62713b"))
  ctx.terrain.tri(mesh,Vector3.UP*1.43-side,Vector3.UP*1.43+side,Vector3.UP*1.89,Color("c4ac62"))
 return mesh.commit()

func crops():
 crop_cells.clear()
 tracking_truck=false
 var rng=RandomNumberGenerator.new()
 rng.seed=324
 var patches={}
 for row in range(-114,115):
  for plant in range(-247,248):
   var p=Vector2(row*ROW_SPACING,plant*PLANT_SPACING)
   p.x+=sin(p.y*.026)*2.+rng.randf_range(-.15,.15)
   p.y+=rng.randf_range(-.27,.27)
   if is_road(p) or meadow(p) or obstruct(Vector3(p.x,0,p.y),2.) or p.length()<15.: continue
   var root=Vector3(p.x,surface(Vector3(p.x,0,p.y))-.032,p.y)
   var size=Vector3(rng.randf_range(1.,1.32),rng.randf_range(.68,1.05),rng.randf_range(1.,1.32))
   var yaw=rng.randf_range(0.,TAU)
   if p.x<0. and p.y>0.: yaw=yaw*.28-.88
   var pose=Transform3D(Basis(Vector3.UP,yaw).scaled_local(size),root)
   var patch=Vector2i(floori(p.x/PATCH_SIZE),floori(p.y/PATCH_SIZE))
   if not patches.has(patch): patches[patch]=[]
   patches[patch].append([pose,Vector2i(row,plant),rng.randf_range(.86,1.12)])
 var species=[crop_mesh(),wheat_mesh(),sunflower_mesh()]
 var mat=StandardMaterial3D.new()
 mat.vertex_color_use_as_albedo=true
 mat.vertex_color_is_srgb=true
 mat.roughness=1.
 mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 for patch in patches:
  var entries=patches[patch]
  var kind=posmod(floori(patch.x/4.)+2*floori(patch.y/5.),3)
  var batch=MultiMesh.new()
  batch.transform_format=MultiMesh.TRANSFORM_3D
  batch.use_colors=true
  batch.mesh=species[kind]
  batch.instance_count=entries.size()
  for i in entries.size():
   var entry=entries[i]
   var pose=entry[0]
   batch.set_instance_transform(i,pose)
   batch.set_instance_color(i,Color(entry[2],entry[2],entry[2]))
   crop_cells[entry[1]]=[batch,i,pose]
  var node=MultiMeshInstance3D.new()
  node.multimesh=batch
  node.visibility_range_end=245.
  node.visibility_range_end_margin=18.
  node.material_override=mat
  node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  ctx.world.add_child(node)

func crush_crops():
 if ctx.level_id!=LEVEL or ctx.mode!="hunt" or not is_instance_valid(ctx.truck): return
 if ctx.crossings.earned(1) or (ctx.crossings.claimed==1 and ctx.crossings.phase>0): rotor.rotation.z=ctx.elapsed*.41
 var current=ctx.truck.global_transform
 var before=previous_truck_pose
 previous_truck_pose=current
 if not tracking_truck:
  tracking_truck=true
  return
 var distance=before.origin.distance_to(current.origin)
 if distance>18.: return
 if distance<.075 and before.basis.x.dot(current.basis.x)>.9999:
  previous_truck_pose=before
  return
 var steps=maxi(1,ceili(distance/.9))
 for step in range(1,steps+1):
  var pose=before.interpolate_with(current,float(step)/steps)
  if pose.origin.y-surface(pose.origin)>1.6: continue
  crush_footprint(pose)

func crush_footprint(pose:Transform3D):
 var center=pose.origin
 var row=roundi((center.x-sin(center.z*.026)*2.)/ROW_SPACING)
 var plant=roundi(center.z/PLANT_SPACING)
 var inverse=pose.affine_inverse()
 for x in range(row-3,row+4):
  for z in range(plant-4,plant+5):
   var key=Vector2i(x,z)
   var entry=crop_cells.get(key)
   if entry==null: continue
   var local=inverse*entry[2].origin
   if absf(local.x)>3.35 or absf(local.z)>1.56: continue
   var flat=entry[2]
   flat.origin.y+=.11
   var direction=Basis(Vector3.UP,atan2(-pose.basis.x.z,pose.basis.x.x))
   flat.basis=(direction*Basis(Vector3.BACK,1.54)).scaled_local(Vector3(.24,.89,.58))
   entry[0].set_instance_transform(entry[1],flat)
   entry[0].set_instance_color(entry[1],Color(.79,.74,.54))
   crop_cells.erase(key)

func chart_texture():
 if chart==null:
  var image=Image.create(COLUMNS,GRID,false,Image.FORMAT_RGBA8)
  for x in COLUMNS:
   for z in GRID:
    var p=Vector2(x*STEP-SIDE,z*STEP-EDGE)
    var tint=Color("577a51") if meadow(p) else Color("405b46")
    if crossing_distance(p.y)>15. and absf(p.x-creek(p.y))<8.: tint=Color("4b9ba8")
    if canal(p): tint=Color("4b9ba8")
    elif is_road(p): tint=Color("b6a377")
    elif obstruct(Vector3(p.x,0,p.y),.5): tint=Color("20362f")
    else: tint=tint.lightened(.012*maxf(0.,cells[x*GRID+z].x))
    image.set_pixel(x,z,Color(tint,.83))
  chart=ImageTexture.create_from_image(image)
 return chart

func draw_chart(mid,scale):
 chart_texture()
 var span=Vector2(WIDTH,LIMIT)*scale
 ctx.ui.draw_texture_rect_region(chart,Rect2(mid-span,span*2.),Rect2(Vector2(SIDE-WIDTH,EDGE-LIMIT)/STEP,Vector2(WIDTH,LIMIT)*2./STEP))
 roads.chart(ctx.ui,mid,scale)
 for side in [-1,1]:
  var y=mid.y+side*CREST*scale
  ctx.txt(mid.x-35,y-7,"JUMP / BRIDGE",10,ctx.WHITE)
  ctx.ui.draw_circle(Vector2(mid.x,y),3.,ctx.GOLD)
  ctx.ui.draw_circle(Vector2(mid.x+BRIDGE*scale,y),3.,ctx.WHITE)
 var jobs=ctx.crossings
 if jobs.needed() and jobs.grouped():
  for i in jobs.rows[jobs.site].targets.size():
   if jobs.progress[i]<1.:
    var pt=jobs.rows[jobs.site].targets[i]
    ctx.ui.draw_circle(mid+Vector2(pt.x,pt.z)*scale,3.,ctx.GOLD)
 var lz=ctx.horde.NORTH_LZ
 ctx.txt(mid.x+lz.x*scale-24,mid.y+lz.z*scale,"HELI LZ",13,ctx.MINT)


func landmarks_detail():
 # The silo gantry and striped fruit stand are visible over the crops.
 var silos=anchor(-184.5,-22)
 ctx.shape(ctx.world,silos+Vector3.UP*11.6,Vector3(11,.36,1.45),"465559")
 for side in [-1,1]:
  for i in 6:
   var foot=silos+Vector3(-5.+i*2,11.7,side*.65)
   ctx.rod(ctx.world,foot,foot+Vector3.UP*1.1,.095,"b56537")
  ctx.shape(ctx.world,silos+Vector3(0,12.8,side*.65),Vector3(10.2,.14,.14),"f3b35b")
 var stand=anchor(-147,-190)
 block(stand+Vector3.UP*.9,Vector3(6.,2.4,2.))
 ctx.shape(ctx.world,stand+Vector3.UP*.4,Vector3(6.,1.35,2.),"966039")
 for side in [-1,1]:
  var foot=stand+Vector3(side*2.76,0,0)
  ctx.rod(ctx.world,foot,foot+Vector3.UP*3.8,.19,"633727")
 for j in 9:
  var tint="efcc8e" if j%2 else "b73c2e"
  ctx.shape(ctx.world,stand+Vector3((j-4)*.74,3.57,0),Vector3(.74,.2,3.2),tint).rotation.x=.17
  ctx.shape(ctx.world,stand+Vector3((j-4)*.74,3.15,1.53),Vector3(.74,.38,.14),tint)
  for k in 3:
   ctx.shape(ctx.world,stand+Vector3((j-4)*.58,1.24,(k-1)*.54),Vector3.ONE*.52,"bc452c" if j%3 else "9fa841",1)
 # Make the three equipment sheds distinct without obstructing their lanes.
 for i in 3:
  var p=anchor(SHEDS[i].x,SHEDS[i].y)
  var color=["d56c32","338894","c9a344"][i]
  for side in [-1,1]:
   ctx.shape(ctx.world,p+Vector3(0,4.29,side*4.03),Vector3(15.6,.69,.49),color)
   for j in 3:
    var stripe=ctx.shape(ctx.world,p+Vector3((j-1)*.61,4.29,side*4.3),Vector3(.28,.62,.05),"fce2aa")
    stripe.rotation.z=-.39

func build():
 ctx.crossings.reset()
 roads.bake()
 chart=null
 buildings.clear()
 spawn_exclusions.clear()
 blocks_by_cell.clear()
 contacts.clear()
 var sky=Sky.new()
 sky.sky_material=ctx.lights.moon_sky()
 sky.process_mode=Sky.PROCESS_MODE_REALTIME
 ctx.env.sky=sky
 ctx.env.background_mode=Environment.BG_SKY
 ctx.env.fog_enabled=false
 ctx.env.volumetric_fog_enabled=false
 ground_mesh()
 landmarks()
 highlands()
 ctx.horde.reset()
 river_crossings()
 farmyards()
 landmarks_detail()
 processing_yard()
 ridge_detail()
 treeline()
 course_markers()
 route_markers()
 build_loft()
 ctx.crossings.build()
 crops()
 ctx.vehicles.create_classic()
 ctx.lights.last_dusk=-1.
 ctx.lights.farm_light(0.)
 ctx.truck.transform=ctx.vehicles.truck_pose(ctx.horde.START+Vector3(4,0,-3),ctx.heading)
