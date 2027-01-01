extends "res://maps/paved.gd"

# Getaway. One long drive: over the fields, down the country road, along the
# highway and off at the exit into town, with cars on your tail the whole way.
# The road runs toward -z. s is the way along it, u the way across, 0 in the middle.
const Cars=preload("res://systems/lowcars.gd")
const STEP=5.
const BACK=-120.
const FIELD=900.
const RAMP=1500.
const ROAD=1750.
const EXIT=5100.
const TOWN=5560.
const GOAL=6066.
const END=6240.
const TUNNEL=[3700.,3950.]
const STUB=5235.         # where the highway ends behind barricades
const U=[-170.,-130.,-100.,-78.,-62.,-48.,-36.,-30.,-25.,-20.5,-16.,-13.,-10.7,-8.,-5.5,-3.5,-1.2,1.2,3.5,5.5,8.,10.7,13.,16.,20.5,27.,36.,48.,62.,78.,100.,130.,170.]
const BENDS=[[120.,420.,45.],[420.,760.,-60.],[900.,1150.,50.],[1150.,1400.,-40.],[1900.,2300.,-90.],[2500.,3000.,120.],[3150.,3500.,-70.],[4000.,4500.,-130.],[4600.,4950.,60.],[EXIT,5430.,75.]]
const RISES=[[950.,1050.,2.],[1100.,1190.,-2.5],[RAMP,1740.,5.],[2100.,2400.,6.],[2700.,3000.,-7.],[3300.,3650.,5.],[3990.,4400.,-6.],[4700.,5000.,3.],[5130.,5500.,-6.]]
# How far across you may drive: [s, left, right].
const BOUNDS=[[BACK,-74.,74.],[900.,-74.,74.],[960.,-46.,46.],[1440.,-46.,46.],[1530.,-10.9,10.9],[5150.,-10.9,10.9],[5230.,-6.6,6.6],[5540.,-6.6,6.6],[5570.,-10.5,10.5],[6040.,-10.5,10.5],[6056.,-5.6,5.6],[END,-5.6,5.6]]
const STOPS=[[60.,"THE FIELDS"],[540.,"THE FIELDS"],[930.,"COUNTRY ROAD"],[1280.,"COUNTRY ROAD"],[1620.,"HIGHWAY 9"],[2060.,"HIGHWAY 9"],[2570.,"HIGHWAY 9"],[3090.,"HIGHWAY 9"],[3560.,"HIGHWAY 9"],[4080.,"HIGHWAY 9"],[4640.,"HIGHWAY 9"],[EXIT,"EXIT 12"],[TOWN,"TOWN"]]
# How many cars may be after you at once in each of them, and seconds between two.
const HEAT=[[2,9.],[2,9.],[3,8.],[3,8.],[3,7.],[3,7.],[4,7.],[4,6.],[4,6.],[4,6.],[4,6.],[3,9.],[2,14.]]
const POOL=9
const OTHERS=5           # people who only want to get home
const PRIZE=40
const HUES={"sedan":["b23b34","3f6f8f"],"coupe":["d98a2b","6a4f7d"],"ute":["5d7a45","3b4148"],"van":["a8653a","d9cba6"]}
const CALM={"sedan":["d9cba6","7fa3a8"],"ute":["c9785a"],"van":["e8e0cc"]}
var mid=PackedFloat32Array()     # road centre for every row
var rise=PackedFloat32Array()    # road height for every row
var hill=PackedFloat32Array()    # ground at every corner
var look_up=PackedInt32Array()
var rows=0
var cols=0
var smash={}
var flying=[]
var coming=[]            # traffic on the far side
var first=0              # where the pool starts in the list of trucks
var part_no=0
var best=0.
var clear_for=0.
var next_car=4.
var next_calm=3.
var tries=0
var done=0.
var wait=0.
var shut=0.
var gate_node
var lanes={}
var told_exit=false
var downed=0

func level(_id):
 title="GETAWAY"
 edge=100000.
 moving=true
 respawns=false
 dark=false
 smooth=1.2
 camp=Vector3(0,0,9000)
 camp_size=1.
 herd=[]
 free_look=9.
 tip="GET IN THE TRUCK   /   DRIVE TO TOWN"
 grass=[Color("93b25c"),Color("8aaa55"),Color("9cb862")]
 shape()
 part_no=0
 set_out()

# Where you and the truck stand for the stretch you are on.
func set_out():
 var s=STOPS[part_no][0]
 var h=heading(s)
 var p=at(s,0.)
 parked=[[p,h,ctx.armored]]
 start=at(s+3.,-4.) if part_no==0 else at(s,-3.)
 start_yaw=h

func sky(): return lerpf(0.,.13,smoothstep(1500.,6000.,best))
func track_width(): return 3.5
func trail(p): return absf(across(p)) if along_road(p)<FIELD+20. else 99.
func open_ground(_p,_gap): return true
func kind(p):
 return 2 if absf(across(p))<half_road(along_road(p)) else 1
func gun_at_wheel(): return true
func mending(): return 2.5
func wet(_p): return 0.

# ---------------------------------------------------------------- the lie of the land

func bend(s):
 var x=0.
 for b in BENDS: x+=b[2]*smoothstep(b[0],b[1],s)
 return x

func climb_at(s):
 var y=0.
 for b in RISES: y+=b[2]*smoothstep(b[0],b[1],s)
 return y

func swell(s,u):
 return 1.25*sin(u*.047+1.3)*cos(s*.041)+.75*sin(s*.083+u*.031)+.5*sin(u*.11-s*.05)

# Half the width of tarmac, or of the dirt track.
func half_road(s):
 if s<FIELD: return 3.5
 if s<ROAD-90.: return 5.5
 if s<EXIT+95.: return 10.7
 return 5.5

func soil(s,u):
 var h=climb_at(s)
 var wide=absf(u)
 var far=smoothstep(82.,170.,wide)*(20.+8.*sin(s*.013+signf(u))+5.*sin(s*.037))
 var wild=swell(s,u)
 if s<FIELD+40.:
  var y=wild*lerpf(.55,1.,smoothstep(3.,9.,wide))
  return h+lerpf(y,0.,smoothstep(FIELD-40.,FIELD+30.,s)*(1.-smoothstep(6.,16.,wide)))+far
 if s<ROAD:
  var up=smoothstep(RAMP,ROAD,s)
  var y=wild*smoothstep(6.,20.,wide)*(1.-up*.6)
  y-=4.*up*smoothstep(10.7,20.5,u)
  if u<0.: y-=4.*up*smoothstep(-36.,-48.,u)
  return h+lerpf(y,0.,float(wide<=10.7)*smoothstep(1440.,1530.,s))+far
 if s>TUNNEL[0]+1. and s<TUNNEL[1]-1. and wide>12.: return h+9.+3.*smoothstep(12.,60.,wide)+wild+far
 if s<EXIT-30.:
  if u>10.7: return h-4.*smoothstep(10.7,20.5,u)+wild*smoothstep(20.,40.,u)+far
  if u<-36.: return h-4.*smoothstep(-36.,-48.,u)+wild*smoothstep(-48.,-70.,u)+far
  return h-.35*float(u<-10.7 and u>-16.)
 if s<STUB+3.:
  # The old highway carries straight on while the exit drops away to the right.
  var line=bend(EXIT)-bend(s)
  var main=climb_at(EXIT)
  var y=lerpf(main,h,smoothstep(line+11.,line+15.,u)) if u>-60. else main
  if wide<=5.6 or (u>0. and u<=10.7): y=h
  if u>10.7: y=h-3.*smoothstep(10.7,20.5,u)+wild*smoothstep(20.,40.,u)
  return y+far
 if s<TOWN:
  if u<-8.: return h+lerpf(16.,0.,smoothstep(STUB+60.,TOWN-20.,s))*smoothstep(-8.,-30.,u)+2.*smoothstep(-8.,-16.,u)*(1.-smoothstep(TOWN-60.,TOWN-10.,s))+far
  if u>8.: return h-1.5*smoothstep(8.,20.,u)*(1.-smoothstep(TOWN-60.,TOWN-10.,s))+wild*smoothstep(16.,40.,u)*(1.-smoothstep(TOWN-60.,TOWN-10.,s))+far
 return h+far*.5

# A heap of dirt at the roadworks, just right to fly off.
func heap(s,u):
 return 1.8*smoothstep(2478.,2505.,s)*float(s<=2505.1) if u>-8.1 and u<-3.4 and s>2478. else 0.

func shape():
 rows=int((END-BACK)/STEP)+1
 cols=U.size()
 mid.resize(rows)
 rise.resize(rows)
 hill.resize(rows*cols)
 for i in rows:
  var s=BACK+i*STEP
  mid[i]=bend(s)
  rise[i]=climb_at(s)
  for j in cols: hill[i*cols+j]=soil(s,U[j])+heap(s,U[j])
 look_up.resize(341)
 var c=0
 for k in 341:
  while c<cols-2 and U[c+1]<=k-170.: c+=1
  look_up[k]=c

func cx(s):
 var f=clampf((s-BACK)/STEP,0.,rows-1.001)
 var i=int(f)
 return lerpf(mid[i],mid[i+1],f-i)

func paved_at(p): return -p.z>FIELD and absf(across(p))<half_road(-p.z)
func along_road(p): return -p.z
func across(p): return p.x-cx(-p.z)
func heading(s): return atan2(-(cx(s+4.)-cx(s-4.)),8.)
func at(s,u):
 var p=Vector3(cx(s)+u,0,-s)
 p.y=height(p)
 return p

func height(p):
 var f=(-p.z-BACK)/STEP
 if f<0.: f=0.
 elif f>rows-1.001: f=rows-1.001
 var i=int(f)
 f-=i
 var u=p.x-(mid[i]+(mid[i+1]-mid[i])*f)
 if u<-169.9: u=-169.9
 elif u>169.9: u=169.9
 var j=look_up[int(u+170.)]
 if j<cols-2 and u>=U[j+1]: j+=1
 var g=(u-U[j])/(U[j+1]-U[j])
 var k=i*cols+j
 var a=hill[k]
 var b=hill[k+1]
 var d=hill[k+cols]
 var c=hill[k+cols+1]
 if (i+j)%2==0: return a+(b-a)*g+(c-b)*f if g>=f else a+(c-d)*g+(d-a)*f
 return a+(b-a)*g+(d-a)*f if g+f<=1. else c+(d-c)*(1.-g)+(b-c)*(1.-f)

func bed(p): return height(p)

func bounds(s):
 for i in BOUNDS.size()-1:
  if s<BOUNDS[i+1][0]:
   var t=clampf((s-BOUNDS[i][0])/(BOUNDS[i+1][0]-BOUNDS[i][0]),0.,1.)
   return [lerpf(BOUNDS[i][1],BOUNDS[i+1][1],t),lerpf(BOUNDS[i][2],BOUNDS[i+1][2],t)]
 return [-5.6,5.6]

func rim(p,gap):
 var s=-p.z
 var pad=gap
 if gap==2.: pad=1.35
 var last=GOAL+11. if pad>-1. else END
 if s<BACK+50.+pad: return [Vector3(p.x,p.y,-(BACK+50.+pad)),Vector3(0,0,1)]
 if s>last-pad: return [Vector3(p.x,p.y,-(last-pad)),Vector3(0,0,-1)]
 var b=bounds(s)
 var c=cx(s)
 var u=p.x-c
 if u>=b[0]+pad and u<=b[1]-pad: return []
 var right=u>0.
 var x=c+(b[1]-pad if right else b[0]+pad)
 var turn=(cx(s+3.)-cx(s-3.))/6.
 var n=Vector3(1.,0.,turn).normalized()*(1. if right else -1.)
 return [Vector3(x,p.y,p.z),n]

func places():
 return [["START",start],["HIGHWAY",at(ROAD,0)],["EXIT 12",at(EXIT,0)],["SAFE HOUSE",at(GOAL,0)]]

# ---------------------------------------------------------------- ground and paint

func skin_of(s,u):
 var wide=absf(u)
 if s<FIELD:
  if wide<3.5: return dirt
  if wide>78.: return Color("7f9d5c")
  var strip=posmod(int(floorf((u+78.)/26.))*3+int(floorf(s/120.))*5,7)
  return [Color("93b25c"),Color("cfae5a"),Color("a97f52"),Color("88a850"),Color("d8bd6c"),Color("9cb862"),Color("b08a58")][strip]
 if u>-8.1 and u<-3.4 and s>2478. and s<2506.: return Color("9a7048")
 if s<ROAD-90.:
  if wide<5.5: return Color("77757a")
 elif s<EXIT+95.:
  if wide<10.7: return Color("6b6e76")
  if wide<13. and s>TUNNEL[0] and s<TUNNEL[1]: return Color("8f8a80")
  if u<-16. and u>-36. and s<EXIT: return Color("70737a")
 elif s<TOWN:
  if wide<5.5: return Color("6b6e76")
 else:
  if wide<5.5: return Color("7d7f84")
  if wide<20.: return Color("b9ad98")
 if s>ROAD-180. and s<ROAD-90. and u<-16. and u>-36.: return Color("70737a")
 var patch=.5+.5*sin(u*.09+2.*sin(s*.05))*cos(s*.06)
 return grass[1].lerp(grass[2],patch)

func land_strip(i0,i1):
 var points=PackedVector3Array()
 var normals=PackedVector3Array()
 var colors=PackedColorArray()
 var r=RandomNumberGenerator.new()
 r.seed=i0+5
 var corner=func(i,j): return Vector3(mid[i]+U[j],hill[i*cols+j],-(BACK+i*STEP))
 var lean=func(i,j):
  var i2=clampi(i,1,rows-2)
  var j2=clampi(j,1,cols-2)
  var a=(hill[i2*cols+j2+1]-hill[i2*cols+j2-1])/(U[j2+1]-U[j2-1])
  var b=(hill[(i2+1)*cols+j2]-hill[(i2-1)*cols+j2])/(2.*STEP)
  return Vector3(-a,1.,b).normalized()
 for i in range(i0,i1):
  for j in cols-1:
   var c=[corner.call(i,j),corner.call(i,j+1),corner.call(i+1,j+1),corner.call(i+1,j)]
   var e=[lean.call(i,j),lean.call(i,j+1),lean.call(i+1,j+1),lean.call(i+1,j)]
   var tint=skin_of(BACK+(i+.5)*STEP,(U[j]+U[j+1])*.5).lightened(r.randf()*.03)
   tint.a=1.
   for t in ([[0,1,2],[0,2,3]] if (i+j)%2==0 else [[0,1,3],[1,2,3]]):
    # Wide tiles of soil turn a little at a time, so each one stays a clean facet.
    for k in t:
     points.append(c[k])
     normals.append(e[k])
     colors.append(tint)
 var node=MeshInstance3D.new()
 node.mesh=land().build(points,normals,colors)
 node.material_override=land().skin
 node.set_meta("id","skyline")
 ctx.world.add_child(land().off(node))
 land().lights.fixed_part(node)
 var body=StaticBody3D.new()
 var col=CollisionShape3D.new()
 col.shape=ConcavePolygonShape3D.new()
 col.shape.backface_collision=true
 col.shape.set_faces(points)
 body.add_child(col)
 body.collision_layer=1|land().SHOT
 ctx.world.add_child(body)

func land():
 return ctx.lowland

# Called by the engine in place of its own square field.
func ground_work():
 var i=0
 while i<rows-1:
  land_strip(i,mini(i+40,rows-1))
  i+=40
 # Hills on both sides of the valley, far off.
 var r=RandomNumberGenerator.new()
 r.seed=9
 var list=[]
 for side in [-1.,1.]:
  for ring in [[150.,300.,26.,Color("6f8f86")],[270.,430.,52.,Color("8aa3ad")]]:
   var last=null
   var s=-560.
   while s<END+640.:
    var line=clampf(s,BACK,END)
    var foot=Vector3(bend(line)+side*ring[0],climb_at(line)-6.,-s)
    var top=Vector3(bend(line)+side*(ring[0]+ring[1])*.5,climb_at(line)+ring[2]*r.randf_range(.5,1.25),-s-r.randf_range(-25.,25.))
    if last:
     list.append([last[0],foot,top,ring[3]] if side<0 else [last[0],top,foot,ring[3]])
     list.append([last[0],top,last[1],ring[3].darkened(.07)] if side<0 else [last[0],last[1],top,ring[3].darkened(.07)])
    last=[foot,top]
    s+=r.randf_range(50.,85.)
 # And across the valley behind you.
 for k in 14:
  var x=-460.+k*70.
  var y=[r.randf_range(24.,52.),r.randf_range(24.,52.)]
  list.append([Vector3(x,-8.,240.),Vector3(x+80.,-8.,240.),Vector3(x+40.,y[0],330.),Color("7f9a8e")])
 pin(list)

func pin(list,shadow=false,solid=false):
 if list.is_empty(): return null
 var n=MeshInstance3D.new()
 n.mesh=land().faces(list)
 n.material_override=land().skin
 n.set_meta("id","skyline" if not solid else "concrete")
 ctx.world.add_child(n if shadow else land().off(n))
 land().lights.fixed_part(n)
 return n

# A painted strip on the road, between two rows so it lies flat.
func paint_line(list,s0,s1,u0,u1,color,y=.03):
 var q=[]
 for c in [[s0,u0],[s0,u1],[s1,u1],[s1,u0]]: q.append(at(c[0],c[1])+Vector3.UP*y)
 list.append([q[0],q[2],q[1],color])
 list.append([q[0],q[3],q[2],color])

func quad(list,a,b,c,d,color):
 list.append([a,b,c,color])
 list.append([a,c,d,color])

func stripes_all():
 var pale=Color("ece6d2")
 var gold=Color("e5b04a")
 var i=0
 while i<rows-1:
  var list=[]
  for k in range(i,mini(i+40,rows-1)):
   var s=BACK+k*STEP
   if s>=FIELD+10. and s<ROAD-90.:
    if k%2==0: paint_line(list,s+.5,s+4.5,-.12,.12,gold)
    for d in [-1.,1.]: paint_line(list,s,s+STEP,d*5.05-.08,d*5.05+.08,pale)
   elif s>=ROAD-90. and s<EXIT+95.:
    if k%3==0:
     for u in [-4.2,0.,4.2]: paint_line(list,s+.4,s+4.6,u-.1,u+.1,pale)
    paint_line(list,s,s+STEP,-8.6,-8.4,gold)
    if s<EXIT: paint_line(list,s,s+STEP,8.4,8.6,pale)
    if s<EXIT-40.:
     if k%3==0:
      for u in [-29.5,-25.7,-22.]: paint_line(list,s+.4,s+4.6,u-.1,u+.1,pale,.05)
   elif s>=EXIT+95. and s<TOWN:
    for d in [-1.,1.]: paint_line(list,s,s+STEP,d*5.-.08,d*5.+.08,pale)
   elif s>=TOWN and s<GOAL-20.:
    if k%2==0: paint_line(list,s+.5,s+3.5,-.1,.1,pale)
    # A curb you can roll up on.
    for d in [-1.,1.]: paint_line(list,s,s+STEP,minf(d*5.5,d*5.75),maxf(d*5.5,d*5.75),Color("d9cfba"),.05)
  pin(list)
  i+=40
 # The ramp melts into the highway, and the highway runs on past the exit.
 var list=[]
 var tar=Color("6b6e76")
 for k in 18:
  var s=ROAD-180.+k*STEP
  var w0=lerpf(5.5,10.7,k/18.)
  var w1=lerpf(5.5,10.7,(k+1)/18.)
  for d in [-1.,1.]:
   var q=[at(s,d*5.4),at(s,d*w0),at(s+STEP,d*w1),at(s+STEP,d*5.4)]
   for m in 4: q[m].y+=.015
   if d>0: quad(list,q[0],q[3],q[2],q[1],tar)
   else: quad(list,q[0],q[1],q[2],q[3],tar)
 var main=climb_at(EXIT)+.03
 var x=bend(EXIT)
 for k in 28:
  var s=EXIT+k*STEP
  if s>STUB-1.: break
  for lane in [[-10.7,10.7],[-36.,-16.]]:
   # Only where the way down has already left it.
   var right=minf(x+lane[1],cx(s)-5.6) if s>EXIT+95. else x+lane[1]
   if s<EXIT+95. and lane[0]>-12.: continue
   quad(list,Vector3(x+lane[0],main,-s),Vector3(x+lane[0],main,-s-STEP),Vector3(right,main,-s-STEP),Vector3(right,main,-s),tar)
 pin(list)

# ---------------------------------------------------------------- rails, bridges, tunnels

func rail(list,solid,s0,s1,u,step=5.):
 var steel=Color("b9c0c4",.55)
 var s=s0
 var side=signf(u)
 while s<s1-.1:
  var e=minf(s+step,s1)
  var u0=u if u is float else 0.
  var a=at(s,u0-side*.4)
  var b=at(e,u0-side*.4)
  a.x+=side*.4
  b.x+=side*.4
  var up=Vector3.UP
  quad(list,a+up*.42,b+up*.42,b+up*.6-Vector3(side*.07,0,0),a+up*.6-Vector3(side*.07,0,0),steel)
  quad(list,a+up*.6-Vector3(side*.07,0,0),b+up*.6-Vector3(side*.07,0,0),b+up*.8,a+up*.8,steel.darkened(.08))
  # A post at every joint.
  var o=Vector3(side*.1,0,0)
  for f in [[Vector3(-.05,0,.05),Vector3(.05,0,.05)],[Vector3(.05,0,.05),Vector3(.05,0,-.05)],[Vector3(-.05,0,-.05),Vector3(-.05,0,.05)]]: quad(list,a+o+f[0]-up*.2,a+o+f[1]-up*.2,a+o+f[1]+up*.72,a+o+f[0]+up*.72,Color("7f868a"))
  for t in [[a-up*.5,b-up*.5,b+up*1.1],[a-up*.5,b+up*1.1,a+up*1.1]]: solid.append_array(t)
  s=e

func rails():
 var s=1530.
 while s<STUB+320.:
  var list=[]
  var solid=PackedVector3Array()
  var e=minf(s+200.,5555.)
  var q=s
  while q<e-.1:
   var f=minf(q+STEP,e)
   var b=bounds(q)
   if q<TUNNEL[0]-1. or q>=TUNNEL[1]:
    rail(list,solid,q,f,b[1])
    if q<EXIT+45. or q>STUB: rail(list,solid,q,f,b[0])
    if q>1560. and q<EXIT-5.:
     rail(list,solid,q,f,-15.4)
     rail(list,solid,q,f,-36.4)
   q=f
  pin(list)
  var body=StaticBody3D.new()
  var col=CollisionShape3D.new()
  col.shape=ConcavePolygonShape3D.new()
  col.shape.backface_collision=true
  col.shape.set_faces(solid)
  body.add_child(col)
  body.collision_layer=1
  ctx.world.add_child(body)
  s=e
  if s>=5555.: break

# A concrete face with two mouths. open says whether you can drive in.
func portal(s,x,y,open,back=false):
 var stone=Color("b3a893")
 var dark=Color("17181b",.99)
 var list=[]
 var z=-s
 var n=1. if not back else -1.
 var wall=func(x0,x1,y0,y1,hue,dz=0.): quad(list,Vector3(x+x0,y+y0,z+dz),Vector3(x+x1,y+y0,z+dz),Vector3(x+x1,y+y1,z+dz),Vector3(x+x0,y+y1,z+dz),hue)
 wall.call(-44.,-36.4,-6.,10.5,stone)
 wall.call(-15.6,-10.95,-6.,10.5,stone)
 wall.call(10.95,19.,-6.,10.5,stone)
 wall.call(-36.4,-15.6,6.4,10.5,stone)
 wall.call(-10.95,10.95,6.4,10.5,stone)
 wall.call(-36.4,-15.6,-.2,6.4,dark,-n*.3)
 if not open: wall.call(-10.95,10.95,-.2,6.4,dark,-n*.3)
 # Rounded shoulders over both mouths and a coping on top.
 for m in [[-36.4,-15.6],[-10.95,10.95]]:
  for d in [[m[0],1.],[m[1],-1.]]:
   list.append([Vector3(x+d[0],y+4.6,z+n*.02),Vector3(x+d[0]+d[1]*2.6,y+6.4,z+n*.02),Vector3(x+d[0],y+6.4,z+n*.02),stone])
 pin(list,true,true)
 box(Vector3(x-12.5,y+10.7,z+n*.2),Vector3(63.6,.6,1.),Color("d9cfba"),0.,false)
 for m in [-26.,0.]: box(Vector3(x+m,y+7.1,z+n*.12),Vector3(22.,.5,.3),Color("d9cfba"),0.,false)

func tunnel():
 var tile=Color("cdbf9f")
 var low=Color("8f8a80")
 var i0=int((TUNNEL[0]-BACK)/STEP)
 var i1=int((TUNNEL[1]-BACK)/STEP)
 var k=i0
 while k<i1:
  var list=[]
  var lid=[]
  var solid=PackedVector3Array()
  for i in range(k,mini(k+20,i1)):
   var ring=[]
   for q in [i,i+1]:
    var o=Vector3(mid[q],rise[q],-(BACK+q*STEP))
    ring.append([[-10.95,-.3],[-10.95,1.3],[-10.95,4.6],[-8.2,6.4],[8.2,6.4],[10.95,4.6],[10.95,1.3],[10.95,-.3]].map(func(c): return o+Vector3(c[0],c[1],0)))
   for m in 7:
    quad(list,ring[0][m],ring[1][m],ring[1][m+1],ring[0][m+1],low if m in [0,6] else (tile if m!=3 else Color("a79c86")))
    for t in [ring[0][m],ring[1][m],ring[1][m+1],ring[0][m],ring[1][m+1],ring[0][m+1]]: solid.append(t)
   # A row of lamps along the ceiling.
   if i%2==0:
    for u in [-4.2,4.2]:
     var o=Vector3(mid[i]+u,rise[i]+6.36,-(BACK+i*STEP))
     quad(lid,o+Vector3(-.5,0,-.6),o+Vector3(.5,0,-.6),o+Vector3(.5,0,-3.4),o+Vector3(-.5,0,-3.4),Color(1.,.86,.6,0.))
   # Earth on top.
   for j in cols-1:
    if U[j]<-13. or U[j+1]>13.: continue
    var top=func(q,c): return Vector3(mid[q]+U[c],lerpf(hill[q*cols+11],hill[q*cols+22],(U[c]+13.)/26.),-(BACK+q*STEP))
    quad(list,top.call(i,j),top.call(i,j+1),top.call(i+1,j+1),top.call(i+1,j),grass[1])
  pin(list,true,true)
  pin(lid)
  var body=StaticBody3D.new()
  var col=CollisionShape3D.new()
  col.shape=ConcavePolygonShape3D.new()
  col.shape.backface_collision=true
  col.shape.set_faces(solid)
  body.add_child(col)
  body.collision_layer=1|land().SHOT
  ctx.world.add_child(body)
  k+=20
 var s=TUNNEL[0]+20.
 while s<TUNNEL[1]:
  var l=OmniLight3D.new()
  l.light_color=Color("ffce8a")
  l.omni_range=20.
  l.light_energy=2.2
  l.distance_fade_enabled=true
  l.distance_fade_begin=130.
  l.distance_fade_length=40.
  ctx.world.add_child(l)
  l.position=at(s,0.)+Vector3.UP*5.
  s+=30.
 portal(TUNNEL[0],cx(TUNNEL[0]),climb_at(TUNNEL[0]),true)
 portal(TUNNEL[1],cx(TUNNEL[1]),climb_at(TUNNEL[1]),true,true)

func overpass(s,yaw=0.):
 var p=at(s,0.)
 var y=p.y+6.6
 var stone=Color("b3a893")
 box(Vector3(p.x-12.,y+.5,p.z),Vector3(110.,1.,9.),stone,yaw)
 for d in [-1.,1.]: box(Vector3(p.x-12.,y+1.4,p.z)+Vector3(0,0,d*4.3).rotated(Vector3.UP,yaw),Vector3(110.,.9,.3),Color("d9cfba"),yaw,false)
 for u in [-13.2,12.6,-39.]: box(Vector3(p.x,p.y+2.,p.z)+Vector3(u,0,0).rotated(Vector3.UP,yaw),Vector3(1.3,9.,6.),Color("a59d90"),yaw)

# A green board over the road.
func gantry(s,left,right):
 var p=at(s,0.)
 var y=p.y
 for u in [-12.,12.]: box(Vector3(p.x+u,y+3.2,p.z),Vector3(.35,7.4,.35),Color("8c949a"))
 box(Vector3(p.x,y+6.9,p.z),Vector3(24.3,.35,.35),Color("8c949a"),0.,false)
 for q in [[-5.4,left],[5.4,right]]: if q[1]!="": sign_board(Vector3(p.x+q[0],y+6.5,p.z+.25),Vector2(9.4,2.5),q[1],Color("2f6b4c"),0.)

func sign_board(p,size,text,color,yaw,ink=Color("f4efdf")):
 var b=box(p,Vector3(size.x,size.y,.14),color,yaw,false)
 var rim_box=box(p-Vector3(0,0,.03).rotated(Vector3.UP,yaw),Vector3(size.x+.16,size.y+.16,.1),ink,yaw,false)
 var l=Label3D.new()
 l.text=text
 l.font=ctx.font if ctx.get("font") else null
 l.font_size=64
 l.outline_size=0
 l.modulate=ink
 var lines=text.split("\n")
 var longest=1
 for t in lines: longest=maxi(longest,t.length())
 l.pixel_size=minf(size.x*.9/(longest*39.),size.y*.8/(lines.size()*84.))
 l.shaded=true
 l.position=p+Vector3(0,0,.09).rotated(Vector3.UP,yaw)
 l.rotation.y=yaw
 ctx.world.add_child(l)
 return [b,rim_box]

func billboard(s,u,text,color,ink=Color("f4efdf")):
 var p=at(s,u)
 var yaw=.35 if u<0. else -.35
 for d in [-3.,3.]: box(p+Vector3(d,2.6,0).rotated(Vector3.UP,yaw),Vector3(.3,7.,.3),Color("7a5234"),yaw,false)
 sign_board(p+Vector3.UP*7.4,Vector2(10.,4.2),text,color,yaw,ink)

# ---------------------------------------------------------------- what stands around

func road_prop(id,s,u,turn,half_size,tall,scale=1.):
 var p=at(s,u)
 return street_prop(id,p.x,p.z,turn+heading(s),half_size,tall,scale)

# Things that give way: they fly off when a car goes through them.
func loose_prop(id,s,u,turn,size=1.,r=.6,drag=.97):
 var p=at(s,u)
 var n
 if id=="cone":
  n=MeshInstance3D.new()
  n.mesh=cone()
  n.material_override=land().skin
  ctx.world.add_child(n)
 else: n=land().piece(id,ctx.world)
 n.set_meta("id","bush")
 n.position=p-Vector3.UP*.02
 n.rotation.y=turn+heading(s)
 n.scale=Vector3.ONE*size
 var key=int(floorf(s/20.))
 if not smash.has(key): smash[key]=[]
 smash[key].append([n,r,drag,id])
 return n

var cone_mesh
func cone():
 if cone_mesh: return cone_mesh
 var list=[]
 var bands=[[.17,.05,Color("e8662a")],[.12,.3,Color("f4efdf")],[.085,.48,Color("e8662a")],[.03,.75,Color("e8662a")]]
 for k in 3:
  for i in 7:
   var a=TAU*i/7.
   var b=TAU*(i+1)/7.
   var c=[Vector3(sin(a),0,cos(a)),Vector3(sin(b),0,cos(b))]
   quad(list,c[0]*bands[k][0]+Vector3.UP*bands[k][1],c[1]*bands[k][0]+Vector3.UP*bands[k][1],c[1]*bands[k+1][0]+Vector3.UP*bands[k+1][1],c[0]*bands[k+1][0]+Vector3.UP*bands[k+1][1],bands[k][2])
 for d in [[-1,-1,1,-1],[1,-1,1,1],[1,1,-1,1],[-1,1,-1,-1]]: quad(list,Vector3(d[0]*.22,0,d[1]*.22),Vector3(d[2]*.22,0,d[3]*.22),Vector3(d[2]*.2,.05,d[3]*.2),Vector3(d[0]*.2,.05,d[1]*.2),Color("c9542a"))
 quad(list,Vector3(-.2,.05,-.2),Vector3(-.2,.05,.2),Vector3(.2,.05,.2),Vector3(.2,.05,-.2),Color("c9542a"))
 cone_mesh=land().faces(list)
 return cone_mesh

var planted={}
func plant(id,s,u,size,turn,solid=0.):
 var p=at(s,u)
 var key=[id,int(floorf(s/200.))]
 if not planted.has(key): planted[key]=[]
 planted[key].append(Transform3D(Basis(Vector3.UP,turn).scaled(Vector3.ONE*size),p-Vector3.UP*.05))
 if solid>0.: land().pads.append([Vector2(p.x,p.z),solid])

func sow():
 for key in planted:
  var many=MultiMesh.new()
  many.transform_format=MultiMesh.TRANSFORM_3D
  many.mesh=land().lib[key[0]][0].mesh
  many.instance_count=planted[key].size()
  for i in many.instance_count: many.set_instance_transform(i,planted[key][i])
  var n=MultiMeshInstance3D.new()
  n.multimesh=many
  n.material_override=land().skin
  if key[0].begins_with("tuft"): land().off(n)
  ctx.world.add_child(n)
 planted={}

func build():
 ground_work()
 stripes_all()
 rails()
 tunnel()
 fields()
 country()
 highway()
 town()
 sow()
 for kind_name in HUES:
  for hue in HUES[kind_name]+CALM.get(kind_name,[]):
   var e={"parts":{}}
   e=land().assemble(kind_name,ctx.world)
   land().trucks.dye(e,kind_name,hue)
   e.root.queue_free()
 for i in 9:
  var n=land().piece("car%d"%(i%5),ctx.world)
  n.set_meta("id","tuft")
  coming.append([n,1700.+i*90.,[-19.6,-23.8,-27.6,-32.2][i%4],19.+i%3*3.])

func fields():
 var r=RandomNumberGenerator.new()
 r.seed=12
 road_prop("barn",40.,-34.,.5,Vector2(7.4,11.2),9.)
 road_prop("silo",74.,-38.,0.,Vector2(2.1,2.1),12.)
 road_prop("farmhouse",20.,30.,-1.2,Vector2(5.,4.4),7.)
 road_prop("tractor",86.,-13.,.8,Vector2(.95,1.6),2.)
 road_prop("windmill",150.,52.,0.,Vector2(1.6,1.6),12.)
 road_prop("fallen",470.,30.,.4,Vector2(1.9,.35),.9)
 road_prop("shack",610.,-48.,.4,Vector2(1.9,1.6),2.6)
 road_prop("machine",640.,34.,.4,Vector2(.9,.5),1.9)
 for q in [[330.,-50.],[700.,55.],[520.,-60.]]: road_prop("silo",q[0],q[1],0.,Vector2(2.1,2.1),12.)
 for q in [[42.,9.],[58.,12.],[104.,8.]]: loose_prop("scarecrow",q[0]+90.,q[1]+14.,0.,1.,.5)
 # Board fences between the fields. They are only boards.
 for s in [230.,505.,768.]:
  var u=-72.
  while u<73.:
   if absf(u)>3.6: loose_prop("wfence",s,u,0.,1.,1.3,.985)
   u+=2.8
 for i in 84:
  var s=r.randf_range(120.,860.)
  var u=r.randf_range(7.,66.)*(1. if r.randf()<.5 else -1.)
  loose_prop("hay" if i%3 else "bales",s,u,r.randf()*TAU,1.25,1.,.88)
 # Maize to plough through.
 for f in [[300.,470.,14.,46.],[560.,700.,-52.,-18.],[800.,880.,10.,50.]]:
  for i in 620: plant("corn",r.randf_range(f[0],f[1]),r.randf_range(f[2],f[3]),r.randf_range(1.1,1.6),r.randf()*TAU)
 for i in 420: plant("sunflower",r.randf_range(110.,225.),r.randf_range(-60.,-8.),r.randf_range(1.2,1.7),r.randf()*TAU)
 for i in 3200: plant("tuft%d"%(i%2),r.randf_range(-40.,FIELD),r.randf_range(4.,60.)*(1. if i%4<2 else -1.),r.randf_range(1.4,2.8),r.randf()*TAU)
 for i in 150:
  var s=r.randf_range(-60.,FIELD)
  plant(["birch0","pine0","apple0","birch2","pine2"][i%5],s,r.randf_range(80.,118.)*(1. if i%2 else -1.),r.randf_range(1.4,2.4),r.randf()*TAU)

func country():
 var r=RandomNumberGenerator.new()
 r.seed=31
 for i in 330:
  var s=r.randf_range(FIELD+30.,RAMP+90.)
  var side=1. if i%2 else -1.
  var room=lerpf(9.,14.,r.randf()) if i%3==0 else r.randf_range(14.,72.)
  if side<0. and s>1420. and room<44.: continue
  var solid=.3 if room<47. and s<1500. else 0.
  plant(["pine0","birch1","pine1","birch2","pine2"][i%5],s,side*room,r.randf_range(1.4,2.5),r.randf()*TAU,solid)
 for i in 260: plant("tuft%d"%(i%2),r.randf_range(FIELD,RAMP),r.randf_range(6.,40.)*(1. if i%4<2 else -1.),r.randf_range(1.,1.9),r.randf()*TAU)
 for i in 24: road_prop("pole",FIELD+40.+i*24.,-7.8,PI*.5,Vector2(.12,.12),6.)
 road_prop("farmhouse",1060.,24.,-1.4,Vector2(5.,4.4),7.)
 road_prop("barn",1320.,-30.,1.3,Vector2(7.4,11.2),9.)
 road_prop("tractor",1235.,3.,PI,Vector2(.95,1.6),2.)
 for q in [[1000.,3.4],[1130.,-3.2],[1395.,3.]]:
  for k in 3: loose_prop("hay",q[0]+k*2.4,q[1]+k*.3,k*1.,1.1,.9,.9)
 billboard(1180.,-15.,"BOAR BURGER\nNEXT EXIT",Color("b23b34"))
 sign_board(at(1470.,8.6)+Vector3.UP*2.6,Vector2(3.4,1.7),"HIGHWAY 9\nAHEAD",Color("2f6b4c"),-.1)
 box(at(1470.,8.6)+Vector3.UP*.8,Vector3(.16,2.4,.16),Color("8c949a"),0.,false)
 # Fences that funnel you onto the ramp.
 for k in 18:
  var s=1442.+k*5.
  var b=bounds(s)
  for q in b: road_prop("barrier",s,q+signf(q)*.3,signf(q)*1.2,null,0.)
 far_mouth(1560.)

# Only the far side goes into the hill here.
func far_mouth(s):
 var x=cx(s)
 var y=climb_at(s)
 var list=[]
 var stone=Color("b3a893")
 var z=-s-.2
 for w in [[-46.,-36.4,-5.,9.,stone],[-15.6,-13.4,-5.,9.,stone],[-36.4,-15.6,6.,9.,stone],[-36.4,-15.6,-.3,6.,Color("17181b",.99)]]:
  quad(list,Vector3(x+w[0],y+w[2],z),Vector3(x+w[1],y+w[2],z),Vector3(x+w[1],y+w[3],z),Vector3(x+w[0],y+w[3],z),w[4])
 pin(list,true,true)

func highway():
 var r=RandomNumberGenerator.new()
 r.seed=44
 for q in [[2010.,.06],[2660.,-.1],[4260.,.12],[4860.,0.]]: overpass(q[0],q[1])
 gantry(1830.,"HIGHWAY 9\nTOWN 4 KM","")
 gantry(3100.,"TUNNEL\nLIGHTS ON","TOWN 2 KM")
 gantry(4420.,"HIGHWAY 9\nCLOSED AHEAD","EXIT 12\n700 M")
 gantry(5030.,"HIGHWAY 9\nCLOSED","EXIT 12\nTOWN  >>")
 billboard(1960.,22.,"TITAN TIRES\nTHEY STAY ON",Color("3f6f8f"))
 billboard(2820.,24.,"LOST A LEG?\nDR. HAM CAN HELP",Color("f0e2c0"),Color("8a2f2a"))
 billboard(3420.,-46.,"BOAR BURGER\nTURN BACK NOW",Color("b23b34"))
 billboard(4120.,24.,"QUIET TOWN\nNO SHOOTING",Color("5d7a45"))
 billboard(4720.,-46.,"BUCK'S USED CARS\nSOME HOLES",Color("d98a2b"),Color("2b2c30"))
 # Roadworks: the two left lanes are closed. There is a heap in there.
 for k in 9: loose_prop("cone",2350.+k*5.,lerpf(-9.6,.2,k/8.),0.,1.3,.3)
 for k in 28: loose_prop("cone",2398.+k*6.,.4,0.,1.3,.3)
 for k in 3: loose_prop("barrier",2400.,-8.2+k*2.9,0.,1.,1.,.93)
 road_prop("forklift",2430.,-8.9,2.,Vector2(.7,1.5),2.)
 road_prop("pipe",2446.,-9.4,.1,Vector2(.9,1.1),1.9)
 road_prop("bricks",2540.,-8.8,.3,Vector2(.6,.5),.9)
 sign_board(at(2392.,-9.6)+Vector3.UP*2.4,Vector2(2.6,1.6),"ROAD WORK",Color("e08a2a"),0.,Color("2b2c30"))
 # Somebody lost his load.
 for q in [[2950.,-5.4,.5,0],[2984.,4.,1.35,1],[3022.,-1.6,.25,2],[3046.,7.6,.9,3]]: road_prop("box%d"%q[3],q[0],q[1],q[2],Vector2(1.2,3.1),2.6)
 for k in 8: loose_prop("crate",2938.+k*13.,r.randf_range(-8.,8.),r.randf()*TAU,1.3,.6,.98)
 # Broken down on the shoulder.
 for q in [[2210.,9.6,0],[3270.,-9.6,3],[3560.,9.5,2],[4190.,9.6,1]]: road_prop("car%d"%q[2],q[0],q[1],.05,Vector2(.98,2.12),1.2)
 toll(4560.)
 # The end of the highway.
 portal(STUB,bend(EXIT),climb_at(EXIT),false)
 for k in 12:
  var s=EXIT+48.+k*7.4
  var u=bounds(s)[0]-.5
  road_prop("barrier",s,u,PI*.5,null,0.,1.25)
 sign_board(Vector3(bend(EXIT)-3.,climb_at(EXIT)+2.6,-(STUB-26.)),Vector2(6.,2.),"HIGHWAY CLOSED",Color("e08a2a"),0.,Color("2b2c30"))
 for d in [-5.4,-.6]: box(Vector3(bend(EXIT)+d,climb_at(EXIT)+.8,-(STUB-25.9)),Vector3(.18,2.4,.18),Color("8c949a"),0.,false)
 for i in 560:
  var s=r.randf_range(ROAD-100.,TOWN-60.)
  var side=1. if i%2 else -1.
  var room=r.randf_range(23.,110.) if side>0. else r.randf_range(46.,120.)
  if s>TUNNEL[0]-12. and s<TUNNEL[1]+12.: room=r.randf_range(20.,90.)
  if side<0. and s>EXIT-30. and s<STUB+20.: continue
  plant(["pine0","birch1","pine1","pine2","birch0"][i%5],s,side*room,r.randf_range(1.5,2.7),r.randf()*TAU)
 for q in [[2140.,52.],[2560.,-70.],[3340.,60.],[4340.,56.]]:
  var id=["barn","farmhouse","windmill","silo"][int(q[0])%4]
  land().place(id,at(q[0],q[1]),r.randf()*TAU,1.1)
 for q in [[2300.,40.],[3180.,-60.],[4050.,48.],[4780.,46.]]: land().place("mast",at(q[0],q[1]),0.,1.4)
 for i in 12: land().place("skyline",at(TOWN-60.+(i%4)*150.,(60.+(i%3)*34.)*(1. if i%2 else -1.)),PI*.5*(1. if i%2 else -1.),1.1+.25*(i%4)).position.y=climb_at(TOWN)-1.

func toll(s):
 var p=at(s,0.)
 var stone=Color("d9cfba")
 for u in [-4.3,4.3]:
  var o=at(s,u)
  box(o+Vector3.UP*.12,Vector3(1.3,.5,10.),stone)
  box(o+Vector3.UP*1.5,Vector3(1.15,2.4,2.1),Color("4f8f9a"))
  box(o+Vector3.UP*2.76,Vector3(1.5,.16,2.6),Color("efe2c6"),0.,false)
  keep_out(o.x-.65,o.z-5.,o.x+.65,o.z+5.)
  for z in [-3.2,3.2]: box(o+Vector3(0,3.,z),Vector3(.3,5.6,.3),Color("8c949a"),0.,false)
  loose_prop("tyres",s-6.4,u,0.,1.2,.6,.9)
 box(p+Vector3.UP*6.,Vector3(25.,.7,9.),Color("b23b34"),0.,true)
 box(p+Vector3.UP*6.45,Vector3(25.6,.25,9.6),Color("efe2c6"),0.,false)
 sign_board(p+Vector3(0,6.,4.6),Vector2(9.,.62),"TOLL   $2",Color("b23b34"),0.)
 for u in [-7.6,-2.1,1.6,7.6]:
  var n=box(at(s+1.5,u)+Vector3.UP*1.,Vector3(3.,.14,.1),Color("efe2c6"),0.,false)
  n.set_meta("id","bush")
  var red=box(Vector3.ZERO,Vector3(.7,.15,.11),Color("c8443a"),0.,false)
  red.set_meta("id","bush")
  red.reparent(n,false)
  red.position=Vector3.ZERO
  var key=int(floorf((s+1.5)/20.))
  if not smash.has(key): smash[key]=[]
  smash[key].append([n,1.4,.99,"wfence"])

func town():
 var r=RandomNumberGenerator.new()
 r.seed=6
 var ids=[["shop0",9.],["shop1",10.],["shop2",8.],["shop3",11.],["shop4",9.],["shop5",8.],["flat0",10.],["flat1",9.],["flat2",12.]]
 var last=-1
 for side in [-1.,1.]:
  var s=TOWN+14.
  while s<GOAL+26.:
   var pick=r.randi()%ids.size()
   if pick==last: pick=(pick+1)%ids.size()
   last=pick
   var wide=ids[pick][1]
   var p=at(s+wide*.5,side*15.3)
   var h=land().lights.fixed_part(land().piece(ids[pick][0],ctx.world))
   h.position=p-Vector3.UP*.02
   h.rotation.y=-side*PI*.5
   land().block(p+Vector3.UP*6.,Vector3(9.,14.,wide))
   s+=wide+.02
 # The street stops at the safe house.
 var end=at(GOAL+4.,0.)
 var g=land().piece("garage",ctx.world)
 g.position=at(GOAL+8.,0.)-Vector3.UP*.02
 for d in [-1.,1.]:
  var h=land().piece(["shop1","flat1"][int(d>0.)],ctx.world)
  h.position=at(GOAL+13.,d*11.6)
 for d in [-1.,0.,1.]:
  var h=land().piece(["flat2","flat0","shop4"][int(d)+1],ctx.world)
  h.position=at(GOAL+20.,d*11.)
 land().block(end+Vector3(0,6.,-14.),Vector3(40.,14.,2.))
 for k in 15:
  for d in [-1.,1.]:
   var s=TOWN+22.+k*33.+(8. if d>0. else 0.)
   if s<GOAL-24.: loose_prop("streetlamp",s,d*6.3,PI*.5*-d+PI*.5,1.,.3,.95)
 for q in [["car0",30.,-6.8],["car3",96.,6.9],["car1",150.,-6.9],["car2",228.,6.8],["car4",300.,-6.8],["car0",372.,6.9],["car2",430.,-6.9]]: road_prop(q[0],TOWN+q[1],q[2],.02,Vector2(.98,2.12),1.2)
 for q in [["cafe",60.,8.6],["cafe",64.,-8.8],["mailbox",84.,-8.],["stall",130.,8.8],["planter",176.,-8.6],["hydrant",190.,6.4],["bench",206.,8.8],["dumpster",252.,-9.],["stall",330.,8.8],["cafe",350.,-8.8],["planter",404.,8.6]]: loose_prop(q[0],TOWN+q[1],q[2],PI*.5 if q[2]<0. else -PI*.5,1.,.8,.92)
 # A gate that shuts behind you.
 gate_node=ctx.group(ctx.world,at(GOAL-26.,0.)+Vector3(-22.,0,0))
 var n=land().piece("gate",gate_node)
 n.scale=Vector3(1.35,1.2,1.)
 n.set_meta("id","tuft")
 sign_board(at(GOAL+2.6,0.)+Vector3.UP*4.3,Vector2(4.,.9),"SAFE HOUSE",Color("2f6b4c"),0.)

# ---------------------------------------------------------------- the other cars

func begin():
 super.begin()
 ctx.cam.far=900.
 fill_pool()
 if part_no==0: ctx.say("THEY KNOW YOU HAVE THE TRUCK   /   GET TO TOWN",6.)

func fill_pool():
 var T=land().trucks
 first=T.trucks.size()
 for i in POOL+OTHERS:
  var kinds=["sedan","coupe","ute","van"]
  var t=T.create(at(BACK+20.,0.),0.,false,kinds[i%4],HUES[kinds[i%4]][0])
  t.asleep=true
  t.root.hide()
  t.hull.collision_layer=0
  T.follow_pad(t)
  T.trucks.append(t)

func pack(calm=false):
 var T=land().trucks.trucks
 return T.slice(first+POOL,first+POOL+OTHERS) if calm else T.slice(first,first+POOL)

func hunted():
 # The truck they are after: the foremost one with somebody in it.
 var T=land().trucks
 var got=null
 for t in T.trucks.slice(0,first):
  if t.wrecked: continue
  var full=T.me==t or ctx.party.wire.taken(t,1) or ctx.party.wire.taken(t,-1)
  if full and (got==null or t.root.position.z<got.root.position.z): got=t
 return got

# Somebody walking, when nobody drives.
func prey_at():
 var t=hunted()
 if t: return [t.root.position,Vector2(t.speed,t.slip).length()*signf(t.speed),t]
 var p=ctx.origin
 for h in wire().hunters():
  if not h.down and (h.p.z<p.z or land().down>0.): p=h.p
 return [p,0.,null]

func progress():
 var s=-1e9
 for h in wire().hunters():
  if not h.down: s=maxf(s,-h.p.z)
 return s

func woken(t):
 t.crew=[]
 t.wish=0.
 t.aim_u=0.
 t.think=0.
 t.age=0.
 t.stuck=0.
 t.back=0.
 t.role=0
 t.ram=randf_range(5.,11.)
 t.behind=0.
 if t.foe:
  t.shy=false
  for row in Cars.CREW[t.k.kind]:
   # Whoever leans out has wound the window down.
   if row[0]=="front": land().trucks.gone(t.parts.glass_r)
 else:
  t.shy=true
  t.foe=true
  var d=land().assemble(["pal","hunter","scout"][t.name%3],t.parts.frame.node)
  d.root.position=t.k.drive+Vector3(0,.04,-.05)
  for name in d.parts:
   if name.begins_with("leg") or name.begins_with("shin"): d.parts[name].node.hide()
  for name in ["arm_l","arm_r"]: if d.parts.has(name): d.parts[name].node.rotation.x=1.15

func clear_crew(t):
 for e in t.get("crew",[]):
  if is_instance_valid(e.root) and e.has("car"): land().bury(e)
 t.crew=[]
 # Crews arrive on the wire one by one, so look for strays too.
 for e in land().actors.duplicate():
  if e.has("car") and e.car[0]==land().trucks.trucks.find(t): land().bury(e)

func awake(t): return not t.asleep and not t.wrecked and not t.has("out")

func chasing():
 var n=0
 for t in pack(): n+=int(awake(t))
 return n

func call_car(dt):
 var prey=prey_at()
 var s=-prey[0].z
 # Whatever fell far behind or burned out goes back into the garage.
 for t in pack()+pack(true):
  if t.asleep: continue
  var gap=-t.root.position.z-s
  t.behind=t.behind+dt if gap<-150. or gap>420. or (gap<-80. and not awake(t)) else 0.
  if (t.behind>3. and gap<-80.) or t.behind>12.: land().trucks.rest(t)
  elif t.age>4. and awake(t) and gap<-260.: land().trucks.rest(t)
 if best<140. or done>0. or best>GOAL-130.: return
 var heat_now=HEAT[part_no]
 next_car-=dt
 if next_car<=0. and prey[2]!=null:
  next_car=1.
  var most=heat_now[0]+(1 if ctx.party.active and ctx.party.players.size()>1 and best>ROAD else 0)
  if chasing()<most:
   var free=pack().filter(func(t): return t.asleep)
   if free:
    next_car=heat_now[1]*randf_range(.7,1.2)
    send_car(free[0],s,prey[1])
 next_calm-=dt
 if next_calm<=0. and s>ROAD-60. and s<EXIT-420.:
  next_calm=randf_range(4.,8.)
  var free=pack(true).filter(func(t): return t.asleep)
  if free:
   var kinds=CALM.keys()
   var kind_name=kinds[randi()%kinds.size()]
   var there=s+randf_range(230.,290.)
   # Nobody appears inside the works, the lost load or the tunnel wall.
   if not blocked(there,5.8): land().trucks.wake(free[0],kind_name,CALM[kind_name][randi()%CALM[kind_name].size()],at(there,[1.9,6.2,6.2,-2.1][randi()%4]),heading(there),12.,false)

func blocked(s,u):
 var p=at(s,u)
 for t in land().trucks.trucks:
  if not t.asleep and t.root.position.distance_to(p)<12.: return true
 return land().trucks.near_by(Vector2(p.x,p.z),7.).size()>0

var last_kind=-1
func send_car(t,s,fast):
 var list=["sedan","coupe","sedan","ute","van"] if best>FIELD else ["sedan","ute"]
 var pick=randi()%list.size()
 if pick==last_kind: pick=(pick+1)%list.size()
 last_kind=pick
 var kind_name=list[pick]
 var hue=HUES[kind_name][randi()%HUES[kind_name].size()]
 var from=s-85.
 var u=randf_range(-6.,6.)
 var b=bounds(maxf(from,BACK+70.))
 if best<FIELD-60.:
  # Out of the crops on both sides.
  from=s+randf_range(-45.,30.) if best<FIELD-200. else s-70.
  u=randf_range(52.,66.)*(1. if randf()<.5 else -1.)
 elif from<BOUNDS[1][0]: from=s-60.
 u=clampf(u,b[0]+3.,b[1]-3.)
 for i in 6:
  if not blocked(from,u): break
  u=clampf(u+3.5 if u<4. else u-9.,b[0]+3.,b[1]-3.)
 var i=land().trucks.trucks.find(t)
 var h=heading(from)
 if best<FIELD-60.: h=lerp_angle(h,atan2(u,1.)*.6,.6)
 land().trucks.wake(t,kind_name,hue,at(from,u),h,maxf(8.,fast+4.),true)
 var c=land().trucks.trucks[i]
 # The crew follows a moment later, one body a frame.
 var guns=[2,3,4,8,0] if best>ROAD else [0,2,4,6]
 c.boarding=[["drive",0.]]+Cars.CREW[kind_name].duplicate()
 c.guns_for=guns

func board_one(t):
 var row=t.boarding.pop_front()
 var i=land().trucks.trucks.find(t)
 var seat=t.crew.size()
 land().foes.add(t.root.position,0,t.guns_for[randi()%t.guns_for.size()] if row[0]!="drive" else 0,null,1,-1,[i,seat,row[0],row[1]])

# Called for every body that belongs to a car, on every screen.
func take_seat(e):
 var T=land().trucks.trucks
 if e.car[0]>=T.size(): return
 var t=T[e.car[0]]
 if not t.has("crew"): t.crew=[]
 if not t.crew.any(func(o): return is_same(o,e)): t.crew.append(e)
 e.seated=true
 e.hp=45. if e.car[2]=="drive" else 70.
 e.burst=0
 e.pause=randf_range(.5,1.6)
 for name in (["shin_l","shin_r"] if e.car[2]=="drive" else (["leg_l","leg_r"] if e.car[2] in ["front","rear"] else [])):
  if e.parts.has(name): e.parts[name].node.hide()

func driver(t):
 for e in t.get("crew",[]):
  if e.has("car") and e.car[2]=="drive": return e
 return null

# ---------------------------------------------------------------- how they drive

func steer_car(t,dt):
 t.age+=dt
 var s=-t.root.position.z
 var v=t.speed
 if t.has("doom"):
  t.doom-=dt
  if t.doom<=0. and t.air==null:
   if Vector2(t.speed,t.slip).length()>6.5: roll_over(t)
   else: finish_car(t)
  return [0.,t.doom_side,false]
 if t.has("out") or t.over: return [0.,0.,true]
 if t.shy: return calm_drive(t,s,v,dt)
 if t.has("boarding") and t.boarding.is_empty() and driver(t)==null: return [0.,0.,true]
 var prey=prey_at()
 var goal_s=-prey[0].z
 var goal_u=across(prey[0])
 var fast=prey[1]
 # Everybody has a place: two alongside, the rest behind.
 var side=1. if t.role%2==0 else -1.
 var ds=-1.5
 var du=side*4.3
 if t.role>1:
  ds=-9.-6.*(t.role-1)
  du=side*2.6
 if t.k.kind=="van" or t.k.kind=="ute":
  ds-=3.
 # The shooter leans out on the right, so the left flank suits them.
 var gap=goal_s+ds-s
 t.ram-=dt
 if t.ram<0. and t.role<2 and absf(gap)<4. and prey[2]:
  du=0.
  ds=1.
  if t.ram<-1.3: t.ram=randf_range(8.,14.)
 elif t.ram<-3.: t.ram=randf_range(4.,8.)
 var want=fast+clampf(gap*.55,-9.,11.)
 if prey[2]==null or absf(fast)<2.:
  # You stopped: they pull up around you and keep shooting.
  gap=goal_s-13.-t.role*4.-s
  want=clampf(gap*.7,-3.,16.)
  if absf(gap)<3.: want=0.
 if s>GOAL-60. or (shut>0. and s>GOAL-110.): want=0.
 want=clampf(want,-4.,t.k.top)
 t.think-=dt
 if t.think<=0.:
  t.think=.1
  var b=bounds(s+maxf(6.,v*.7))
  t.aim_u=free_lane(t,s,v,clampf(goal_u+du,b[0]+1.7,b[1]-1.7),prey[2] if t.ram<0. else null)
 return follow_lane(t,s,v,want,dt)

func calm_drive(t,s,v,dt):
 if not t.has("lane"): t.lane=across(t.root.position)
 t.think-=dt
 if t.think<=0.:
  t.think=.2
  t.aim_u=free_lane(t,s,v,t.lane,null)
 return follow_lane(t,s,v,0. if t.has("scared") and t.scared<0. else 12.5,dt)

func follow_lane(t,s,v,want,dt):
 var far=clampf(absf(v)*.72,6.5,17.)
 if want<-.5 or t.back>0.: far=7.
 var there=Vector3(cx(s+far)+t.aim_u,0,-(s+far))
 var to=there-t.root.position
 var err=angle_difference(t.heading,atan2(-to.x,-to.z))
 var turn=clampf(-err*(2.6 if absf(v)>8. else 3.6),-1.,1.)
 # Hung up on something: back off and try again.
 if t.back>0.:
  t.back-=dt
  return [-1.,-turn,false]
 if want>4. and absf(v)<1.:
  t.stuck+=dt
  if t.stuck>1.1:
   t.stuck=0.
   t.back=1.3
 else: t.stuck=maxf(0.,t.stuck-dt)
 if absf(err)>1.2: want=minf(want,8.)
 var gas=clampf(want/t.core.limit(1.,t.drag,t.loose.size()),-1.,1.)
 if want<0.: gas=clampf(want/6.,-1.,0.)
 return [gas,turn if v>-.3 else -turn,v>want+5.]

# The lane nearest to u that has nothing in it for the next second or two.
func free_lane(t,s,v,u,skip):
 var T=land().trucks
 var reach=clampf(absf(v)*1.5,10.,38.)
 var seen=[]
 var d=5.
 while d<reach+8.:
  var c=Vector2(cx(s+d),-(s+d))
  for o in T.near_by(c,15.): seen.append([o[0].x-cx(-o[0].y),-o[0].y-s,o[1]])
  d+=13.
 for o in T.trucks:
  if is_same(o,t) or is_same(o,skip) or o.asleep: continue
  var q=o.root.position
  var ahead_by=-q.z-s
  if ahead_by<-3. or ahead_by>reach+10.: continue
  # Something moving just as fast is no obstacle until it is close.
  var closing=v-o.speed
  if ahead_by>6.+maxf(0.,closing)*1.6: continue
  seen.append([across(q),ahead_by,1.3])
 var b=bounds(s+12.)
 var top=INF
 var pick=u
 for shift in [0.,1.8,-1.8,3.6,-3.6,5.4,-5.4,7.2,-7.2,10.,-10.]:
  var w=u+shift
  if w<b[0]+1.6 or w>b[1]-1.6: continue
  var cost=absf(shift)*.5+absf(w-t.aim_u)*.12
  for o in seen:
   if o[1]<1. or o[1]>reach: continue
   var room=absf(o[0]-w)-o[2]-t.k.wide-.35
   if room<0.: cost+=(22.-o[1]*.3)*minf(1.,-room+.4)
  if cost<top:
   top=cost
   pick=w
 return pick

# Two flanks go to whoever is nearest to them already.
func hand_out():
 var list=pack().filter(func(t): return awake(t) and not t.has("doom") and t.has("crew"))
 list.sort_custom(func(a,b): return a.root.position.z<b.root.position.z)
 for i in list.size(): list[i].role=i
 if list.size()>1 and across(list[0].root.position)<across(list[1].root.position):
  list[0].role=1
  list[1].role=0

# ---------------------------------------------------------------- losing control

func wheel_knock(_t): return 8.
func plate(t,_part):
 if t.k.kind!="wagon": return 0.          # they do not shoot each other up
 return 1.

func wheel_gone(t,i):
 if not t.foe or not ctx.party.wire.drives(t): return
 spin_out(t,-1. if i%2==0 else 1.,"TIRE")

func spin_out(t,side,why):
 if t.has("doom") or t.has("out") or t.asleep: return
 t.doom=randf_range(.35,.7)
 t.doom_side=side
 t.why=why
 if absf(t.speed)<6.5: t.doom=.8

# Over she goes: the outside wheels dig in and the car rolls along its own way.
func roll_over(t):
 var T=land().trucks
 var way=T.ahead(t.heading)*t.speed+Vector3(-cos(t.heading),0,sin(t.heading))*t.slip
 var fast=way.length()
 t.doom=INF
 T.launch(t,Vector3.ZERO,Vector3.ZERO,0.,way+Vector3.UP*clampf(fast*.24,2.8,5.6))
 if t.air==null: return
 t.rolling=false
 var along_car=T.ahead(t.heading)
 t.air.angular_velocity=along_car*t.doom_side*clampf(fast*.5,6.2,9.5)+along_car.cross(Vector3.UP)*randf_range(-2.4,.6)+Vector3.UP*-t.doom_side*randf_range(.6,2.)
 t.air.gravity_scale*=.85
 t.rolled=true
 T.clang(t.root.position+Vector3.UP,.6,2.)
 pay_for(t)
 # Whoever hangs out of a window does not stay there.
 for e in t.crew.duplicate():
  if e.has("car") and not e.dead and e.car[2]!="drive": thrown.append([randf_range(.08,.6),e])

var thrown=[]
func finish_car(t):
 t.out=true
 t.erase("doom")
 pay_for(t)
 for e in t.crew.duplicate():
  if e.has("car") and not e.dead and t.has("rolled"): land().kill(e,Vector3.ZERO)

func pay_for(t):
 if t.has("paid") or t.shy or not wire().boss(): return
 t.paid=true
 downed+=1
 wire().pay(PRIZE)
 wire().tell("CAR DOWN   /   +$%d"%PRIZE,1.6)

func car_gone(t):
 if not t.foe or not t.has("crew"): return
 if wire().boss():
  for e in t.crew.duplicate():
   if e.has("car") and not e.dead: land().kill(e,Vector3.UP*4.)
  pay_for(t)
 t.out=true
 t.erase("doom")

func bumped(t,b,closing,_at):
 for q in [[t,b],[b,t]]:
  var c=q[0]
  if not c.foe or c.k.kind=="wagon" or c.asleep or not ctx.party.wire.drives(c): continue
  if c.get("shy",false):
   c.scared=1.
   if closing>5.: spin_out(c,1. if randf()<.5 else -1.,"HIT")
   continue
  # One good knock, then they fall back into their lane.
  if q[1].k.kind=="wagon" and c.ram<0.: c.ram=randf_range(8.,14.)
  # A hard shove from the truck puts a light car into a spin.
  if q[1].k.kind=="wagon" and closing>6.5:
   var side=signf(land().trucks.local(q[1],c.root.position).x)
   spin_out(c,side if side!=0. else 1.,"HIT")

# ---------------------------------------------------------------- the people inside

func seat_of(t,e):
 var k=t.k
 var f=t.parts.frame.node.global_transform
 match e.car[2]:
  "drive": return f*Transform3D(Basis.IDENTITY,k.drive)
  "front","rear":
   var q=k[e.car[2]]
   return f*Transform3D(Basis(Vector3.BACK,-e.car[3]*.52),Vector3(q.x*e.car[3],q.y,q.z))
 return f*Transform3D(Basis.IDENTITY,k[e.car[2]])

# People move with their car before any bullet looks for them.
func settle():
 var T=land().trucks.trucks
 for i in range(first,mini(T.size(),first+POOL)):
  var t=T[i]
  if t.asleep or not t.has("crew"): continue
  for e in t.crew:
   if e.dead or not e.has("car") or not is_instance_valid(e.root) or not e.has("rode"): continue
   e.root.global_transform=seat_of(t,e)*e.rode

func crew_tick(dt):
 var T=land().trucks.trucks
 var eye=ctx.cam.global_position
 for i in range(first,mini(T.size(),first+POOL)):
  var t=T[i]
  if t.asleep or not t.has("crew"): continue
  for e in t.crew.duplicate():
   if not e.has("car") or not is_instance_valid(e.root):
    t.crew.erase(e)
    continue
   var xf=seat_of(t,e)
   e.p=xf.origin
   e.v=t.speed
   e.speed=Vector3.ZERO
   if e.dead:
    # Slumped over the wheel for good.
    e.root.global_transform=xf*e.get("slump",Transform3D.IDENTITY)
    continue
   var far=xf.origin.distance_squared_to(eye)
   if far>40000.: continue
   e.beat=e.get("beat",0.)+1.
   e.root.show()
   if far<1200. or int(e.beat+i)%3==0:
    e.lost=land().foes.lost(e)
    land().body.pose(e,sitting(t,e,xf),dt)
   elif e.car[2] in ["drive","front","rear"]: e.root.global_transform=xf
   else: e.root.global_position=xf.origin
   e.rode=xf.affine_inverse()*e.root.global_transform

func sitting(t,e,xf):
 var s=land().foes.state(e)
 s.flat=true
 s.velocity=Vector3.ZERO
 s.run=false
 if e.car[2]=="drive":
  s.doing="drive"
  s.seat=xf
  s.turn=-t.steer*.3+.15*sin(ctx.elapsed*1.3+e.car[0])
  if is_instance_valid(t.parts.steer.node):
   var w=t.parts.steer.node.global_transform
   s.grab=[w*Vector3(.165,.03,0),w*Vector3(-.165,.03,0)]
  return s
 if e.car[2] in ["front","rear"]:
  s.doing="aim"
  s.seat=xf
  var rel=wrapf(e.yaw-t.heading,-PI,PI)
  s.turn=rel
  s.ads=.0 if e.reload>0. else 1.
 else:
  s.origin=xf.origin
  s.ads=1. if e.reload<=0. else 0.
  s.height=1.5
 return s

# Somebody dies or falls out. Null: an ordinary body. False: stays where he is.
func unseat(e):
 var T=land().trucks.trucks
 var t=T[e.car[0]] if e.car[0]<T.size() else null
 if t==null or not t.has("crew"): return null
 if e.car[2]=="drive" and not t.wrecked:
  e.slump=Transform3D.IDENTITY
  if is_instance_valid(e.parts.body.node): e.parts.body.node.rotate_object_local(Vector3.RIGHT,-.55)
  if not e.parts.head.lost: e.parts.head.node.rotate_object_local(Vector3.RIGHT,-.6)
  if wire().boss() and not t.has("doom"): spin_out(t,1. if randf()<.5 else -1.,"DRIVER")
  if wire().boss(): wire().pay(10)
  return false
 var car=e.car
 e.erase("car")
 t.crew.erase(e)
 for name in ["shin_l","shin_r","leg_l","leg_r"]:
  if e.parts.has(name) and not e.parts[name].lost: e.parts[name].node.show()
 e.root.show()
 var way=land().trucks.ahead(t.heading)*t.speed
 if t.air: way=t.air.linear_velocity
 var side=t.root.global_basis.x*(car[3] if car[3]!=0. else (1. if randf()<.5 else -1.))
 if t.wrecked: return [way*.6+Vector3.UP*7.+land().random_unit()*4.,land().random_unit()*6.]
 return [way*.8+side*2.6+Vector3.UP*2.2,land().random_unit()*4.]

func seated(e,dt):
 var T=land().trucks.trucks
 if e.car[0]>=T.size() or T[e.car[0]].asleep: return
 var t=T[e.car[0]]
 if e.bleed>0.:
  e.hp-=e.bleed*dt
  if e.hp<=0.:
   land().kill(e,Vector3.ZERO)
   return
 e.cd-=dt
 e.flash=maxf(0.,e.flash-dt)
 e.cycle+=dt/maxf(.05,ctx.guns[e.gun_id][4])
 if e.car[2]=="drive": return
 var F=land().foes
 if e.reload>0.:
  e.reload-=dt
  if e.reload<=0.: e.ammo=ctx.guns[e.gun_id][3]
 var got=null
 var near=62.
 for h in wire().hunters():
  if h.down or h.limp: continue
  var d=h.p.distance_to(e.p)
  if d<near:
   near=d
   got=h
 e.sees=got!=null
 if got==null or arms_of(e)==0:
  e.yaw=rotate_toward(e.yaw,t.heading,dt*2.)
  e.pitch=lerpf(e.pitch,0.,dt*3.)
  e.burst=0
  return
 var ride=null
 if got.get("cab",false) or got.get("bed",false):
  var far=8.
  for q in T.slice(0,first):
   var d=q.root.position.distance_to(got.p)
   if d<far:
    far=d
    ride=q
 var v=got.v
 if ride: v=land().trucks.ahead(ride.heading)*ride.speed
 if e.burst<=0 or not e.has("spot_on"): e.spot_on=pick_spot(got,ride)
 var goal=(ride.root.global_transform*e.spot_on) if ride else got.p+e.spot_on
 var from=e.p+Vector3.UP*1.35
 var way=goal-from
 e.yaw=rotate_toward(e.yaw,atan2(-way.x,-way.z),dt*5.)
 e.pitch=lerpf(e.pitch,atan2(way.y,maxf(1.,Vector2(way.x,way.z).length())),1.-exp(-dt*9.))
 e.pause-=dt
 if e.reload>0. or t.has("doom") or t.air: return
 if e.ammo<=0:
  e.reload=ctx.guns[e.gun_id][7]+.6
  e.burst=0
  return
 if e.burst<=0:
  if e.pause<=0. and t.age>2.5 and F.shooters()<4 and F.seen(from,goal):
   e.burst=1 if e.gun_id in [1,5,6,7] else (randi_range(2,3) if e.gun_id in [0,4] else randi_range(3,6))
   # The longer they have been beside you the better they get.
   e.cone=lerpf(.075,.042,clampf(t.age/25.,0.,1.))
  return
 if e.cd<=0. and Vector3.FORWARD.rotated(Vector3.UP,e.yaw).dot((way*Vector3(1,0,1)).normalized())>.98:
  var from_shot=land().shots.size()
  F.shoot(e,{"v":v-land().trucks.ahead(t.heading)*t.speed},goal)
  for k in range(from_shot,land().shots.size()): land().shots[k].skip=t
  e.burst-=1
  if e.burst<=0: e.pause=randf_range(.7,1.7)*(1.2 if best<FIELD else 1.)

func arms_of(e): return ctx.limbs.arms(land().foes.lost(e))

func pick_spot(h,ride):
 var u=randf()
 if ride==null: return Vector3(randf_range(-.2,.2),h.h*randf_range(.45,.85),0)
 # In truck space: at whoever sits there, at a tire, or just at the truck.
 if u<.3:
  var q=ride.root.global_transform.affine_inverse()*h.p
  return Vector3(q.x,q.y+randf_range(.75,1.3),q.z+.2)
 if u<.5:
  var a=ride.k.axles[randi()%4]
  return Vector3(a.x,.45,a.z)
 return Vector3(randf_range(-1.,1.),randf_range(.8,1.5),randf_range(-2.4,3.))

# ---------------------------------------------------------------- every frame

func tick(dt):
 var s=progress()
 if s>-1e8: best=maxf(best,minf(s,GOAL+5.))
 if ctx.party.active and not wire().boss(): pass
 else:
  while part_no<STOPS.size()-1 and best>=STOPS[part_no+1][0]:
   part_no+=1
   ctx.data.getaway=maxi(int(ctx.data.get("getaway",0)),part_no)
 if wire().boss():
  hand_out()
  call_car(dt)
  for t in pack():
   if t.asleep: continue
   if t.has("boarding") and t.boarding and Engine.get_process_frames()%3==0: board_one(t)
   if t.has("rolled") and t.air==null and not t.has("out"): finish_car(t)
  for q in thrown.duplicate():
   q[0]-=dt
   if q[0]>0.: continue
   thrown.erase(q)
   if q[1].has("car") and not q[1].dead and is_instance_valid(q[1].root): land().kill(q[1],Vector3.UP)
  arrive(dt)
 for e in land().foes.list:
  if e.has("car") and not e.has("seated"): take_seat(e)
 for t in pack()+pack(true):
  if t.has("scared"): t.scared-=dt
 crew_tick(dt)
 crash_through(dt)
 traffic(dt,s)
 if land().lights.clouds:
  land().lights.clouds.position=Vector3(ctx.cam.global_position.x,0,ctx.cam.global_position.z)
  for m in land().lights.mists: m.visible=false
 if best>EXIT-620. and not told_exit:
  told_exit=true
  ctx.say("HIGHWAY CLOSED AHEAD   /   TAKE EXIT 12 ON THE RIGHT",6.)
 if best>GOAL-14.: shut=minf(1.,shut+dt*1.4)
 if gate_node and is_instance_valid(gate_node): gate_node.position.x=at(GOAL-26.,0.).x-22.*(1.-smoothstep(0.,1.,shut))
 if done>0.:
  done+=dt
  if done>4. and wire().boss():
   done=-99.
   ctx.sound.own("clear")
   ctx.menu("MADE IT TO TOWN    /    %d CARS WRECKED    /    $%d BANKED"%[downed,ctx.earned])

func arrive(_dt):
 if done!=0.: return
 for h in wire().hunters():
  if not h.down and -h.p.z>GOAL-3. and absf(across(h.p))<8.:
   done=.01
   wire().pay(600)
   wire().tell("SAFE   /   +$600",4.)
   ctx.sound.own("job")
   for t in pack():
    if not t.asleep: t.out=true
   return

func crash_through(dt):
 for t in land().trucks.trucks:
  if t.asleep or absf(t.speed)+absf(t.slip)<2.: continue
  var s=-t.root.position.z
  var key=int(floorf(s/20.))
  for k in [key-1,key,key+1]:
   for q in smash.get(k,[]).duplicate():
    var l=land().trucks.local(t,q[0].global_position)
    if absf(l.x)>t.k.wide+q[1]*.8 or l.z<t.k.nose-q[1]*.5 or l.z>t.k.tail+q[1]*.4 or absf(l.y)>1.8: continue
    smash[k].erase(q)
    t.speed*=q[2]
    var way=land().trucks.ahead(t.heading)*t.speed
    flying.append([q[0],way*randf_range(.6,1.05)+Vector3(randf_range(-3,3),randf_range(3.,7.),randf_range(-3,3)),land().random_unit()*randf_range(3.,9.),5.])
    var noise={"wfence":"crash_small","hay":"step_leaves","bales":"step_leaves","cone":"step_leaves"}.get(q[3],"crash_small")
    if q[0].global_position.distance_to(ctx.cam.global_position)<60.: ctx.sound.hear(noise,q[0].global_position,-2.)
    if q[3] in ["hay","bales"]:
     for i in 5: land().trucks.puff(q[0].global_position+Vector3.UP,way*.4+land().random_unit()*2.,Color("d8b860"),.25,1.1,.9,.7)
 for f in flying.duplicate():
  f[1].y-=14.*dt
  f[0].position+=f[1]*dt
  if f[2].length_squared()>.01: f[0].rotation+=f[2]*dt
  var low=height(f[0].position)+.15
  if f[0].position.y<low:
   f[0].position.y=low
   f[1]=Vector3(f[1].x*.6,absf(f[1].y)*.3,f[1].z*.6)
   f[2]*=.5
  f[3]-=dt
  if f[3]<0.:
   f[0].queue_free()
   flying.erase(f)

func traffic(dt,s):
 for c in coming:
  c[1]-=c[3]*dt
  if c[1]<s-170.: c[1]=s+randf_range(380.,520.)
  elif c[1]>s+560.: c[1]=s+randf_range(-100.,480.)
  var on=c[1]>1566. and c[1]<EXIT-8. and (c[1]<TUNNEL[0]-3. or c[1]>TUNNEL[1]+3.)
  c[0].visible=on
  if not on: continue
  c[0].position=at(c[1],c[2])
  c[0].rotation.y=heading(c[1])+PI

# ---------------------------------------------------------------- dying and trying again

func died():
 if ctx.party.active: return true
 again()
 return true

func lost_all():
 if wait>0.: return
 wait=4.
 again()

# Back to the last stretch you reached, with a whole truck.
func again():
 tries+=1
 restart()

func restart():
 var L=land()
 var T=L.trucks
 if T.me: T.leave(true)
 T.drop()
 for t in T.trucks.slice(first): clear_crew(t)
 for e in L.actors.duplicate(): L.bury(e)
 L.foes.list.clear()
 thrown.clear()
 best=STOPS[part_no][0]
 set_out()
 T.reset()
 fill_pool()
 next_car=5.
 next_calm=2.
 done=0.
 shut=0.
 L.clear_puppet()
 L.limbs.clear()
 L.down=0.
 L.hurt=0.
 L.shove=Vector3.ZERO
 if ctx.party.active:
  var ids=ctx.party.players.keys()
  ids.sort()
  var spot=spawn_point(ids.find(wire().me()))
  ctx.origin=spot[0]
 else: ctx.origin=start
 ctx.origin.y=height(ctx.origin)
 ctx.hp=100.
 ctx.height=1.68
 ctx.yaw=start_yaw
 ctx.pitch=-.03
 ctx.speed=Vector3.ZERO
 ctx.vertical=0.
 ctx.ammo=ctx.profile.cap()
 ctx.say("TRY AGAIN   /   "+STOPS[part_no][1],3.)
 if not ctx.party.active and T.trucks.size(): T.enter(T.trucks[0],1)

func snapshot(): return [part_no,best,tries,shut,done,downed]

func receive(s):
 if s[2]!=tries:
  tries=s[2]
  part_no=s[0]
  restart()
 part_no=s[0]
 best=maxf(best,s[1])
 done=s[4]
 downed=s[5]

func press(k):
 var T=land().trucks
 # On its roof with you inside: one key puts it back on its wheels.
 if k==KEY_F and T.seat and T.me and T.me.over and not T.me.wrecked:
  T.flip(T.me)
  return true
 return press_ladder(k)

func left(): return chasing()

func hud():
 ctx.rect(25,23,300,70,ctx.INK)
 ctx.txt(41,44,STOPS[part_no][1],16,ctx.MINT)
 var n=chasing()
 ctx.txt(41,65,"%.1f KM TO TOWN"%(maxf(0.,GOAL-best)/1000.),14)
 ctx.txt(192,65,"%d ON YOUR TAIL"%n if n else "ROAD CLEAR",14,ctx.GOLD if n else ctx.WHITE)
 ctx.rect(41,76,268,5,Color("423f3b"))
 ctx.rect(41,76,268*clampf(best/GOAL,0.,1.),5,ctx.GOLD)
 for q in STOPS.slice(1): ctx.rect(41+268*q[0]/GOAL,74,2,9,ctx.WHITE)
 var T=land().trucks
 if T.seat and T.me and T.me.over: T.hint("F   ROLL THE TRUCK BACK OVER")
 if done>0.: ctx.rect(0,0,1280,720,Color(0,0,0,smoothstep(2.6,3.9,done)))
 if land().down<=0. and T.me==null and T.trucks.size() and best<200.: point_at(T.trucks[0].root.position+Vector3.UP*2.6,"YOUR TRUCK")
