extends "res://maps/hunt.gd"

# Streets cut out of solid blocks. Walkable ground is a list of rectangles, and
# everything else is buildings, water or walls worked out from them.
var area=Rect2i(-70,-118,184,212)
var streets=[]           # Rect2 of walkable ground
var roads=[]             # Rect2 of asphalt laid on it, the rest is pavement
var canal=null
var cells=PackedByteArray()   # 0 solid, 1 pavement, 2 road, 3 water
const CURB=.11

func kind(p):
 var x=floori(p.x)-area.position.x
 var z=floori(p.z)-area.position.y
 if x<0 or z<0 or x>=area.size.x or z>=area.size.y: return 0
 return cells[z*area.size.x+x]

func height(p):
 match kind(p):
  1: return CURB
  3: return -2.
 return 0.

func bed(p):
 if canal and p.z>canal.position.y+.5 and p.z<canal.end.y-.5 and p.x>canal.position.x-40.: return -2.2
 return -.12

func trail(_p): return 99.
func open_ground(p,_gap): return kind(p)==1 or kind(p)==2
func tint(_m,_c): return Color("a59d8e")

func plan():
 smooth=.3
 cells.resize(area.size.x*area.size.y)
 cells.fill(0)
 var mark=func(r,v):
  for z in range(int(r.position.y),int(r.end.y)):
   for x in range(int(r.position.x),int(r.end.x)):
    var i=(z-area.position.y)*area.size.x+x-area.position.x
    if x>=area.position.x and z>=area.position.y and x<area.end.x and z<area.end.y: cells[i]=v
 if canal: mark.call(canal,3)
 for r in streets: mark.call(r,1)
 for r in roads: mark.call(r,2)

# One mesh for all paving, one flat quad per run of equal cells, curbs included.
func pave(road,walk,edge_color):
 var list=[]
 var r=RandomNumberGenerator.new()
 r.seed=3
 var quad=func(a,b,c,d,hue):
  list.append([a,b,c,hue])
  list.append([a,c,d,hue])
 for z in range(area.position.y,area.end.y,2):
  for x in range(area.position.x,area.end.x,2):
   for dz in 2:
    for dx in 2:
     var p=Vector3(x+dx+.5,0,z+dz+.5)
     var k=kind(p)
     if k!=1 and k!=2: continue
     var y=CURB if k==1 else 0.
     # Two metre slabs on the pavement, broad patches on the road.
     var tone=.03*sin(floorf((x)*.5)*12.9+floorf(z*.5)*78.2) if k==1 else .025*sin(floorf(x/6.)*7.7+floorf(z/6.)*3.1)
     var hue=(walk if k==1 else road).lightened(maxf(0.,tone)).darkened(maxf(0.,-tone))
     var a=Vector3(x+dx,y+.005,z+dz)
     quad.call(a,a+Vector3(1,0,0),a+Vector3(1,0,1),a+Vector3(0,0,1),hue)
     if k==1:
      for d in [Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD,Vector3.BACK]:
       if kind(p+d)!=2: continue
       var m=p+d*.5
       var s=d.cross(Vector3.UP)*.5
       quad.call(Vector3(m.x,-.02,m.z)-s,Vector3(m.x,CURB+.006,m.z)-s,Vector3(m.x,CURB+.006,m.z)+s,Vector3(m.x,-.02,m.z)+s,edge_color)
       # Pale curb stones on the lip.
       var i=-d*.22
       quad.call(Vector3(m.x,CURB+.012,m.z)-s,Vector3(m.x,CURB+.012,m.z)+s,Vector3(m.x,CURB+.012,m.z)+s+i,Vector3(m.x,CURB+.012,m.z)-s+i,edge_color)
 lay(list)

func lay(list):
 var n=MeshInstance3D.new()
 n.mesh=land().faces(list.map(func(t):
  # Everything laid flat faces up, whichever way it was listed.
  var up=(t[1]-t[0]).cross(t[2]-t[0])
  return [t[0],t[2],t[1],t[3]] if up.y<-.0001 else t))
 n.material_override=land().skin
 ctx.world.add_child(land().off(n))
 land().lights.fixed_part(n)
 return n

# Painted lines: [x0,z0,x1,z1] rectangles just above the road.
func stripes(rows,color,y=.012):
 var list=[]
 for r in rows:
  var a=Vector3(r[0],y,r[1])
  var c=Vector3(r[2],y,r[3])
  list.append([a,Vector3(c.x,y,a.z),c,color])
  list.append([a,c,Vector3(a.x,y,c.z),color])
 lay(list)

func box(at,size,color,yaw=0.,solid=true):
 var n=MeshInstance3D.new()
 var h=size*.5
 var list=[]
 for d in [Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.FORWARD,Vector3.BACK]:
  var u=Vector3(d.y,d.z,d.x)
  var v=d.cross(u)
  var hue=color.lightened(.04) if d.y>.5 else color.darkened(.05*absf(d.x))
  var q=[(d-u-v)*h,(d+u-v)*h,(d+u+v)*h,(d-u+v)*h]
  list.append([q[0],q[1],q[2],hue])
  list.append([q[0],q[2],q[3],hue])
 n.mesh=land().faces(list)
 n.material_override=land().skin
 ctx.world.add_child(n)
 land().lights.fixed_part(n)
 n.position=at
 n.rotation.y=yaw
 if solid: land().block(at,size,yaw)
 return n

# A rectangle nobody walks into, without a model.
func keep_out(x0,z0,x1,z1,yaw=0.):
 var c=Vector3((x0+x1)*.5,0,(z0+z1)*.5)
 var half_size=Vector2(x1-x0,z1-z0)*.5
 var xf=Transform3D(Basis(Vector3.UP,yaw),c)
 land().pads.append([Vector2(c.x,c.z),half_size.length(),xf.affine_inverse(),xf,Vector2.ZERO,half_size])

# Solid ground as a few big rectangles, for feet and for bullets.
func fence_off(tall):
 var done=PackedByteArray()
 done.resize(cells.size())
 var w=area.size.x
 var walk=func(i): return cells[i]==1 or cells[i]==2
 # Only what lies close to a street matters.
 var near_street=PackedByteArray()
 near_street.resize(cells.size())
 for i in cells.size():
  if not walk.call(i): continue
  for dz in range(-3,4):
   for dx in range(-3,4):
    var j=i+dz*w+dx
    if j>=0 and j<cells.size() and not walk.call(j): near_street[j]=1
 for i in cells.size():
  if not near_street[i] or done[i]: continue
  var x=i%w
  var z=i/w
  var water=cells[i]==3
  var ok=func(j): return near_street[j]==1 and not done[j] and (cells[j]==3)==water
  var x1=x
  while x1+1<w and ok.call(z*w+x1+1): x1+=1
  var z1=z
  while z1+1<area.size.y:
   var row=true
   for q in range(x,x1+1):
    if not ok.call((z1+1)*w+q):
     row=false
     break
   if not row: break
   z1+=1
  for b in range(z,z1+1):
   for a in range(x,x1+1): done[b*w+a]=1
  var p=Vector3(x+area.position.x,0,z+area.position.y)
  var q=Vector3(x1+1+area.position.x,0,z1+1+area.position.y)
  keep_out(p.x,p.z,q.x,q.z)
  if not water: land().block(Vector3((p.x+q.x)*.5,tall*.5-1.,(p.z+q.z)*.5),Vector3(q.x-p.x,tall+2.,q.z-p.z))

# Rows of houses along every edge where a street meets a solid block.
var houses=[]
func front_houses(ids,deep,min_run=6.5,also_water=true):
 var rng=land().rng
 var taken={}
 var open=func(x,z):
  var k=kind(Vector3(x+.5,0,z+.5))
  return k==1 or k==2 or (also_water and k==3)
 var free=func(x,z): return not open.call(x,z) and not taken.has(Vector2i(x,z))
 var last=-1
 for side in [[Vector2i(0,1),0],[Vector2i(0,-1),1],[Vector2i(1,0),2],[Vector2i(-1,0),3]]:
  var out=side[0]
  var flat_run=out.x==0
  var outer=range(area.position.y,area.end.y) if flat_run else range(area.position.x,area.end.x)
  var inner=range(area.position.x,area.end.x) if flat_run else range(area.position.y,area.end.y)
  for a in outer:
   var from=null
   for b in inner+[inner[-1]+1]:
    var x=b if flat_run else a
    var z=a if flat_run else b
    var good=b<=inner[-1] and open.call(x+out.x,z+out.y)
    if good:
     for d in deep:
      if not free.call(x-out.x*d,z-out.y*d):
       good=false
       break
    if good and from==null: from=b
    if not good and from!=null:
     var length=b-from
     if length>=min_run:
      var n=maxi(1,roundi(length/9.6))
      for i in n:
       var wide=float(length)/n
       var mid=from+wide*(i+.5)
       var pick=rng.randi()%ids.size()
       if pick==last: pick=(pick+1)%ids.size()
       last=pick
       var edge_at=a+(1 if (out.x+out.y)>0 else 0)
       var c=Vector3(mid,0,edge_at-(out.x+out.y)*4.5) if flat_run else Vector3(edge_at-(out.x+out.y)*4.5,0,mid)
       var h=land().lights.fixed_part(land().piece(ids[pick][0],ctx.world))
       h.position=c+Vector3.UP*(CURB-.05)
       h.rotation.y=atan2(out.x,out.y)
       h.scale=Vector3((wide-.03)/ids[pick][1],1.+rng.randf_range(-.04,.06),1.)
       houses.append([c,out,wide])
      for q in range(from,b):
       for d in deep: taken[Vector2i((q if flat_run else a)-out.x*d,(a if flat_run else q)-out.y*d)]=true
     from=null
 # What is too narrow for a house is a plain wall.
 for z in range(area.position.y,area.end.y):
  for x in range(area.position.x,area.end.x):
   if open.call(x,z) or taken.has(Vector2i(x,z)): continue
   var edge_cell=false
   for d in [[1,0],[-1,0],[0,1],[0,-1],[1,1],[-1,1],[1,-1],[-1,-1]]: edge_cell=edge_cell or (open.call(x+d[0],z+d[1]) and kind(Vector3(x+d[0]+.5,0,z+d[1]+.5))!=3)
   if edge_cell: loose.append(Vector2i(x,z))
var loose=[]

func plug(color,cap,tall):
 # Join single cells into runs so a wall is one clean piece.
 var left=loose.duplicate()
 while left:
  var c=left.pop_back()
  var a=c
  var b=c
  for way in [Vector2i(1,0),Vector2i(0,1)]:
   if a!=b: break
   while left.has(b+way):
    b+=way
    left.erase(b)
   while left.has(a-way):
    a-=way
    left.erase(a)
  var size=Vector3(b.x-a.x+1,tall,b.y-a.y+1)
  var mid=Vector3((a.x+b.x+1)*.5,tall*.5-.1,(a.y+b.y+1)*.5)
  box(mid,size,color,0.,false)
  box(mid+Vector3.UP*(tall*.5+.08),Vector3(size.x+.16,.18,size.z+.16),cap,0.,false)

# Low stone wall along the water.
func quay(color):
 var r=canal
 var walls=[]
 for side in [r.position.y,r.end.y]:
  var from=null
  for x in range(int(r.position.x),int(r.end.x)+1):
   var out=Vector3(x+.5,0,side+.5) if side==r.end.y else Vector3(x+.5,0,side-.5)
   var inside=Vector3(out.x,0,side-.5 if side==r.end.y else side+.5)
   var on=x<r.end.x and kind(out) in [1,2] and kind(inside)==3
   if on and from==null: from=x
   if not on and from!=null:
    walls.append([from,x,side])
    from=null
  # The bank itself, all the way along.
  box(Vector3((r.position.x+r.end.x)*.5,-1.1,side+(.15 if side==r.end.y else -.15)),Vector3(r.size.x,2.4,.3),color.darkened(.12),0.,false)
 for w in walls:
  var y=.5
  var at=Vector3((w[0]+w[1])*.5,y,w[2]+(.2 if w[2]==r.end.y else -.2))
  box(at,Vector3(w[1]-w[0],.95,.36),color)
  box(at+Vector3.UP*.52,Vector3(w[1]-w[0]+.1,.12,.5),color.lightened(.12),0.,false)
  keep_out(w[0],at.z-.2,w[1],at.z+.2)

func water_strip(y):
 var r=canal
 var list=[]
 var nx=int(r.size.x/3.)
 var nz=int(r.size.y/3.)
 for i in nx:
  for j in nz:
   var a=Vector3(r.position.x+r.size.x*i/nx,0,r.position.y+r.size.y*j/nz)
   var c=Vector3(r.position.x+r.size.x*(i+1)/nx,0,r.position.y+r.size.y*(j+1)/nz)
   var hue=Color("4f8f9a",.62).lightened(.05+.05*sin(i*2.3+j*4.1))
   list.append([a,Vector3(c.x,0,a.z),c,hue])
   list.append([a,c,Vector3(a.x,0,c.z),hue.lightened(.03)])
 wave(list,Vector3(0,y,0))

# Something you can hide behind, standing on the street at its true height.
func street_prop(id,x,z,yaw,half_size,tall,scale=1.):
 var n=land().place(id,Vector3(x,0,z),yaw,scale)
 n.position.y=height(Vector3(x,0,z))-.01
 if half_size!=null:
  # Round things are round to walk around as well.
  if id in ["fountain","planter","hydrant","cafe","tyres","barrel"]: land().pads.append([Vector2(x,z),half_size.x*scale])
  else: land().wall(n,Vector2.ZERO,half_size)
  land().block(n.position+Vector3.UP*tall*.5*scale,Vector3(half_size.x*2.,tall,half_size.y*2.)*scale,yaw)
 return n
