extends "res://maps/hunt.gd"

# Harvest Flats: seven working places around a river valley, a county loop that
# joins them, and hogs that come in waves until you call the helicopter.
# The run itself (waves, jobs, shops, perks) lives in systems/lowharvest.gd.
const LOOP=[Vector2(-62,112),Vector2(-10,103),Vector2(46,111),Vector2(98,101),Vector2(126,58),Vector2(130,2),Vector2(121,-52),Vector2(94,-94),Vector2(44,-119),Vector2(0,-110),Vector2(-50,-118),Vector2(-104,-94),Vector2(-126,-46),Vector2(-127,6),Vector2(-119,62),Vector2(-98,100)]
const SITES=[
 ["Ranch",Vector3(-74,0,86),1,450,".44"],
 ["Mill",Vector3(74,0,80),7,850,"PUMP"],
 ["Hay yard",Vector3(108,0,14),2,1100,"AK-47"],
 ["Barn",Vector3(-12,0,24),4,1450,"M14"],
 ["Silos",Vector3(-104,0,20),3,1900,"SCAR-H"],
 ["Orchard",Vector3(-78,0,-84),5,2200,"RIFLE"],
 ["Tower",Vector3(66,0,-88),8,2900,"LMG"]]
const LZ=Vector3(4,0,-134)
const LEVEL_SPOTS=[[-74,86,17,30],[74,80,13,26],[108,14,15,26],[-12,26,18,32],[-104,20,14,26],[-78,-84,20,34],[66,-88,13,25],[4,-134,14,26],[-62,112,9,18]]
const WATER=-1.05
# [middle x, z, half x, half z, what grows, spacing]
const FIELDS=[[-34,66,15,17,"corn",1.55],[40,58,14,16,"wheat",.95],[-62,48,11,13,"sunflower",1.5],[52,24,17,9,"wheat",.95],[-58,12,14,7,"cabbage",1.35],[96,56,9,11,"corn",1.55],[-32,-70,13,15,"pumpkin",1.9],[30,-66,13,14,"sunflower",1.5],[100,-32,8,7,"cabbage",1.35],[-104,58,8,11,"wheat",.95]]
var loop
var paths=[]
var run
var plants={}
var sails

func level(_id):
 title="HARVEST FLATS"
 edge=165.
 start=Vector3(-58,0,106)
 start_yaw=-.5
 camp=Vector3(0,0,900)
 camp_size=1.
 respawns=false
 grass_near=2600
 grass=[Color("9db45c"),Color("93ab55"),Color("abbd66")]
 dirt=Color("cda970")
 field=LZ
 parked=[[Vector3(-52,0,104),-1.2,ctx.armored]]
 tip="3   KNIFE     4   RPG     M   MAP + JOBS     F   HORN IN THE TRUCK"
 loop=curve(LOOP,true)
 paths=[
  curve([Vector2(20,106),Vector2(18,74),Vector2(15,42),Vector2(16,6),Vector2(15,-34),Vector2(10,-74),Vector2(0,-110)]),
  curve([Vector2(-127,6),Vector2(-96,2),Vector2(-60,0),Vector2(-20,4),Vector2(16,6),Vector2(62,6),Vector2(130,2)]),
  curve([Vector2(-62,112),Vector2(-66,98),Vector2(-68,90)]),
  curve([Vector2(98,101),Vector2(86,92),Vector2(78,86)]),
  curve([Vector2(-104,-94),Vector2(-92,-90),Vector2(-84,-88)]),
  curve([Vector2(94,-94),Vector2(80,-92),Vector2(72,-90)]),
  curve([Vector2(0,-110),Vector2(3,-122),Vector2(4,-130)]),
  curve([Vector2(-20,4),Vector2(-14,10),Vector2(-12,16)]),
  curve([Vector2(-44,1),Vector2(-42,-14),Vector2(-42,-34),Vector2(-44,-60),Vector2(-52,-84),Vector2(-66,-88)])]
 bake()
 run=preload("res://systems/lowharvest.gd").new(ctx)
 run.map=self
 herd=[]

func river(x): return -34.+9.*sin(x*.035)+4.*sin(x*.09+1.)

func path(p):
 var d=along(p,loop)
 for line in paths: d=minf(d,along(p,line)+.45)
 return d

func ground(p):
 var y=1.3*sin(p.x*.031+1.)*cos(p.z*.027)+.8*sin(p.z*.061+p.x*.02)+.25*sin(p.x*.15)*sin(p.z*.13)
 # The mill sits on a rise, the mast on a taller one.
 y+=4.2*exp(-((p.x-74.)*(p.x-74.)+(p.z-80.)*(p.z-80.))/(2.*24.*24.))+6.*exp(-((p.x-66.)*(p.x-66.)+(p.z+88.)*(p.z+88.))/(2.*24.*24.))
 var base={}
 for s in LEVEL_SPOTS:
  var d=Vector2(p.x-s[0],p.z-s[1]).length()
  if d<s[3]:
   var want=1.3*sin(s[0]*.031+1.)*cos(s[1]*.027)+(4.6 if s[0]==74 else (6.4 if s[0]==66 else 0.))
   y=lerpf(y,want,smoothstep(s[3],s[2],d))
 var away=absf(p.z-river(p.x))
 var road=path(p)
 var flatten=smoothstep(8.,2.,road)
 y=lerpf(y,1.3*sin(p.x*.031+1.)*cos(p.z*.027)+4.2*exp(-((p.x-74.)*(p.x-74.)+(p.z-80.)*(p.z-80.))/(2.*24.*24.))+6.*exp(-((p.x-66.)*(p.x-66.)+(p.z+88.)*(p.z+88.))/(2.*24.*24.)),flatten*.8)
 # Banks ease down to the river. Roads cross on a level causeway, one leaps it.
 var bank=smoothstep(30.,13.,away)
 y=lerpf(y,0.,bank)
 var bed_y=lerpf(y,-2.35,smoothstep(11.5,5.5,away))
 var jump=absf(p.x+42.)<6. and away<34.
 if jump:
  var ramp=2.1*smoothstep(28.,11.5,away)*smoothstep(10.4,11.6,away)
  y=maxf(bed_y,ramp*smoothstep(6.,3.6,absf(p.x+42.)))
 else: y=lerpf(bed_y,.12,smoothstep(6.4,4.6,road)*bank)
 var r=Vector2(p.x,p.z).length()
 var turn=atan2(p.x,p.z)
 return y+smoothstep(edge-4.,edge+48.,r)*(17.+8.*sin(turn*5.)+5.*sin(turn*9.+1.))*smoothstep(9.,24.,away)

func track_width(): return 2.3

func tint(m,c):
 var away=absf(m.z-river(m.x))
 if m.y<WATER+.25 and away<14.: return Color("ab966c").lerp(Color("5a6b58"),clampf((WATER-m.y)*.9,0.,1.))
 if away<14. and m.y<WATER+.75: return c.lerp(Color("c9b07c"),.7)
 if trail(m)<track_width(): return c
 for f in FIELDS:
  if absf(m.x-f[0])<f[2]+.6 and absf(m.z-f[1])<f[3]+.6: return Color("a87c4c") if int(floorf(m.x*.5))%2==0 else Color("9d7245")
 for s in SITES:
  var d=Vector2(m.x-s[1].x,m.z-s[1].z).length()
  if d<9. and s[0]!="Orchard": c=c.lerp(Color("bf9b66"),.75)
 if Vector2(m.x-LZ.x,m.z-LZ.z).length()<9.: c=c.lerp(Color("b8b07a"),.6)
 return c

func wet(p):
 if absf(p.z-river(p.x))<12. and p.y<WATER-.12: return WATER-p.y
 return 0.

func m_far(p,at): return Vector2(p.x-at.x,p.z-at.z).length()

func open_ground(p,gap):
 if absf(p.z-river(p.x))<13.: return false
 for f in FIELDS:
  if absf(p.x-f[0])<f[2]+1. and absf(p.z-f[1])<f[3]+1.: return false
 if gap<0.: return true
 for s in SITES:
  if m_far(p,s[1])<16.: return false
 return m_far(p,LZ)>16. and m_far(p,Vector3(-60,0,106))>15. and m_far(p,Vector3(-12,0,38))>14. and not (absf(p.x+42.)<9. and absf(p.z-river(p.x))<46.)

func places():
 var out=[["LANDING FIELD",LZ]]
 for s in SITES: out.append([s[0].to_upper(),s[1]])
 return out

# ---------------------------------------------------------------- building it

func prop(id,p,yaw,size=1.,half_size=null,tall=1.):
 var n=land().place(id,p,yaw,size)
 if half_size!=null:
  land().wall(n,Vector2.ZERO,half_size)
  land().block(n.position+Vector3.UP*tall*.5*size,Vector3(half_size.x*2.,tall,half_size.y*2.)*size,yaw)
 return n

func build():
 var L=land()
 var rng=L.rng
 stream()
 bridges()
 ranch()
 mill()
 hay_yard()
 barn()
 silos()
 orchard()
 mast()
 for f in FIELDS: sow(f)
 for i in 26:
  var a=TAU*i/26.
  prop("wfence",LZ+Vector3(sin(a),0,cos(a))*13.4,a,1.05,Vector2(1.35,.08),1.) if i%7!=6 and i not in [0,1,25] else null
 # Trees in lines along the fields and in clumps toward the hills.
 var made=0
 for i in 5000:
  if made>=330: break
  var p=Vector3.FORWARD.rotated(Vector3.UP,rng.randf()*TAU)*edge*sqrt(rng.randf())
  var grove=.5+.5*sin(p.x*.047+1.7*sin(p.z*.031))*cos(p.z*.043+.4)
  if rng.randf()>maxf(smoothstep(.72,.9,grove)*.8,smoothstep(135.,158.,p.length())): continue
  if not L.clear_spot(p,1.9): continue
  var s=rng.randf_range(1.4,2.2)
  if rng.randf()<.45: L.place("birch%d"%rng.randi_range(0,2),p,rng.randf()*TAU,rng.randf_range(1.2,1.9),.2*s,3.4*s)
  else: L.place("pine%d"%rng.randi_range(0,2),p,rng.randf()*TAU,s,.2*s,4.*s)
  made+=1
 for i in 360:
  var a=rng.randf()*TAU
  var p=Vector3(sin(a),0,cos(a))*rng.randf_range(edge+3.,edge+48.)
  if absf(p.z-river(p.x))>12.: L.place("pine%d"%(i%3) if i%4 else "birch%d"%(i%3),p,a*9.,rng.randf_range(1.7,3.))
 for q in [["rock",60,1.4,.7,1.8,.5],["bush",90,1.,.8,1.5,0.]]:
  made=0
  for i in q[1]*20:
   if made>=q[1]: break
   var p=Vector3.FORWARD.rotated(Vector3.UP,rng.randf()*TAU)*sqrt(rng.randf())*(edge-4.)
   if not L.clear_spot(p,q[2]): continue
   var s=rng.randf_range(q[3],q[4])
   L.place(q[0] if q[0]=="bush" else "rock%d"%rng.randi_range(0,2),p,rng.randf()*TAU,s,q[5]*s,.62*s)
   made+=1
 for i in 60:
  var x=rng.randf_range(-150.,150.)
  var p=Vector3(x,0,river(x)+(8.6+rng.randf()*1.6)*(1. if i%2 else -1.))
  if trail(p)>7.: L.place("reeds",p,rng.randf()*TAU,rng.randf_range(1.,1.7))
 L.scatter("grass",grass_near,["tuft0","tuft1"],false)
 run.build()

func stream():
 var list=[]
 var from=-215.
 while from<215.:
  for j in 4:
   var q=[]
   for c in [[0,j],[6,j],[6,j+1],[0,j+1]]: q.append(Vector3(from+c[0],WATER,river(from+c[0])-10.5+c[1]*5.25))
   var hue=Color("4d909c",.62).lightened(.05+.05*sin(from*.7+j*3.3))
   list.append([q[0],q[1],q[2],hue])
   list.append([q[0],q[2],q[3],hue.lightened(.03)])
  from+=6.
 wave(list,Vector3.ZERO)

func bridges():
 # Wherever a road meets the river, except at the jump.
 for x in [15.2,125.,-125.6]:
  var z=river(x)
  var p=Vector3(x,0,z)
  # Turn it along the road.
  var best=0.
  var turn=0.
  for i in 24:
   var a=PI*i/24.
   var score=0.
   for s in [-9.,-5.,5.,9.]: score-=trail(p+Vector3(sin(a),0,cos(a))*s)
   if i==0 or score>best:
    best=score
    turn=a
  var n=land().lights.fixed_part(land().piece("bridge",ctx.world))
  n.position=Vector3(x,.02,z)
  n.rotation.y=turn
  n.scale.x=.98
  for s in [-1,1]:
   land().wall(n,Vector2(4.3*s,0),Vector2(.3,8.))
   land().block(n.transform*Vector3(4.3*s,.6,0),Vector3(.6,1.3,16.),turn)
 for s in [-1,1]:
  var p=Vector3(-37.6,0,river(-42.)+34.*s)
  prop("sign",p,0. if s>0 else PI,1.2)

func ranch():
 var c=SITES[0][1]
 prop("farmhouse",c+Vector3(-11,0,-8),.5,1.15,Vector2(4.9,3.7),5.6)
 prop("greenhouse",c+Vector3(6,0,-15),1.3,1.,Vector2(2.7,4.6),2.)
 prop("shack",c+Vector3(-15,0,8),1.4,1.1,Vector2(1.7,1.4),2.5)
 for i in 4: prop("wfence",c+Vector3(12.6,0,-9.+i*2.8),PI*.5,1.05,Vector2(1.35,.08),1.)
 prop("trough",c+Vector3(9.4,0,2.6),.3,1.,Vector2(1.25,.38),.6)
 lamp_post(c+Vector3(5.6,0,8.),1.)
 lamp_post(Vector3(-64,0,104),2.)

func mill():
 var c=SITES[1][1]
 var e=land().assemble("windmill",ctx.world)
 for p in e.parts.values(): land().lights.fixed_part(p.mesh)
 sails=e.parts.sails.node
 e.parts.sails.mesh.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
 e.root.position=Vector3(c.x+9.,height(c+Vector3(9,0,-7)),c.z-7.)
 e.root.rotation.y=-.6
 land().pads.append([Vector2(e.root.position.x,e.root.position.z),3.2])
 land().block(e.root.position+Vector3.UP*4.6,Vector3(4.6,9.2,4.6),.4)
 for q in [[-8,-7,.3],[-9.2,-5.6,.8]]: prop("bales",c+Vector3(q[0],0,q[1]),q[2],1.1,Vector2(1.2,.45),1.2)
 prop("tractor",c+Vector3(-9.,0,8.),2.2,1.15,Vector2(.95,1.6),1.8)
 lamp_post(c+Vector3(-3,0,8.),0.)

func hay_yard():
 var c=SITES[2][1]
 for q in [[-8,-8,.2],[-6.2,-9.4,.4],[9,7,1.2],[10,-6,.7],[-11,3,1.5]]: prop("hay",c+Vector3(q[0],0,q[1]),q[2],1.25,Vector2(.8,.75),1.5)
 for q in [[3,-10,0.],[-9,9,.6],[12,1.5,1.4]]: prop("bales",c+Vector3(q[0],0,q[1]),q[2],1.3,Vector2(1.2,.45),1.2)
 prop("tractor",c+Vector3(7.5,0,11.),-.7,1.15,Vector2(.95,1.6),1.8)
 lamp_post(c+Vector3(-4,0,-6.),0.)

func barn():
 var at=Vector3(-14,0,40)
 var n=land().place("barn",at,.0,1.)
 # Both ends stand open: you can walk, and even drive, right through.
 for s in [-1,1]:
  land().wall(n,Vector2(7.*s,0),Vector2(.25,10.))
  land().block(n.transform*Vector3(7.*s,2.6,0),Vector3(.3,5.2,20.))
  for z in [-10.,10.]:
   land().wall(n,Vector2(4.8*s,z),Vector2(2.3,.25))
   land().block(n.transform*Vector3(4.8*s,2.6,z),Vector3(4.6,5.2,.3))
  for z in [-5.,0.,5.]:
   var foot=n.transform*Vector3(3.6*s,0,z)
   land().pads.append([Vector2(foot.x,foot.z),.2])
   land().block(foot+Vector3.UP*2.5,Vector3(.26,5.,.26))
 land().block(n.transform*Vector3(0,8.4,0),Vector3(10.,.3,20.))
 for q in [[-5.6,-7,.1],[-5.6,-4.6,.0],[5.6,6.,1.6],[5.4,3.4,1.5]]: prop("bales",at+Vector3(q[0],0,q[1]),q[2],1.,Vector2(1.2,.45),1.2)
 for q in [[5.8,-7.],[5.8,-5.9]]: prop("barrel",at+Vector3(q[0],0,q[1]),0.,1.1,Vector2(.3,.3),.9)
 land().lights.omni(n.transform*Vector3(0,4.4,3.),"ffc070",15.,1.8)
 land().lights.omni(n.transform*Vector3(0,4.4,-6.),"ffc070",12.,1.3)
 lamp_post(SITES[3][1]+Vector3(9,0,-7.),0.)

func silos():
 var c=SITES[4][1]
 for q in [[-7,-9,1.],[-2.2,-10.4,1.12],[-11.6,-5.6,.9]]:
  var p=c+Vector3(q[0],0,q[1])
  land().place("silo",p,q[0],q[2],2.2*q[2],10.)
 prop("shack",c+Vector3(10.4,0,7.),-1.2,1.1,Vector2(1.7,1.4),2.5)
 prop("barrel",c+Vector3(8,0,-8),0.,1.1,Vector2(.3,.3),.9)
 lamp_post(c+Vector3(5,0,-6.),0.)

func orchard():
 var c=SITES[5][1]
 for x in range(-3,4):
  for z in range(-3,4):
   var p=c+Vector3(x*6.2+3.,0,z*6.2-2.)
   if m_far(p,c)<7.5 or trail(p)<3.6: continue
   land().place("apple%d"%posmod(x+z,2),p,x*2.+z,land().rng.randf_range(1.,1.25),.22,1.8)
 lamp_post(c+Vector3(5,0,5.),0.)

func mast():
 var c=SITES[6][1]
 land().place("mast",c+Vector3(-9,0,-8),.2,1.25)
 for k in 3:
  var a=k*TAU/3.+PI/6.+.0
  var p=c+Vector3(-9,0,-8)+Vector3(cos(a),0,-sin(a)).rotated(Vector3.UP,.2)*2.1
  land().pads.append([Vector2(p.x,p.z),.2])
 land().lights.omni(Vector3(c.x-9.,height(c)+21.8,c.z-8.),"ff5038",26.,2.2)
 prop("shack",c+Vector3(9.,0,-8.),-.5,1.2,Vector2(1.7,1.4),2.5)
 for i in 5: prop("fence",c+Vector3(-15.,0,-13.+i*2.9),PI*.5,1.1,Vector2(1.3,.08),1.)
 lamp_post(c+Vector3(4,0,-7.),0.)

func lamp_post(p,yaw,power=1.6):
 var n=prop("lantern",p,yaw,1.25)
 land().pads.append([Vector2(p.x,p.z),.12])
 land().lights.omni(n.transform*Vector3(-.4,1.8,0),"ffb45c",11.,power)

# Rows of one crop. Wheels and big hogs press it flat and it stays that way.
func sow(f):
 var rng=land().rng
 var spots=[]
 var gap=f[5]
 var z=f[1]-f[3]
 while z<=f[1]+f[3]:
  var x=f[0]-f[2]
  while x<=f[0]+f[2]:
   var p=Vector3(x+rng.randf_range(-.16,.16)*gap,0,z+rng.randf_range(-.16,.16)*gap)
   if trail(p)>track_width()+.8:
    p.y=height(p)-.03
    spots.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.85,1.2)),p))
   x+=gap
  z+=gap*(1.25 if f[4] in ["corn","sunflower"] else 1.)
 var many=MultiMesh.new()
 many.transform_format=MultiMesh.TRANSFORM_3D
 many.mesh=land().lib[f[4]][0].mesh
 many.instance_count=spots.size()
 for i in spots.size():
  many.set_instance_transform(i,spots[i])
  var key=Vector2i(floori(spots[i].origin.x*.5),floori(spots[i].origin.z*.5))
  if not plants.has(key): plants[key]=[]
  plants[key].append([many,i,spots[i]])
 var n=MultiMeshInstance3D.new()
 n.multimesh=many
 n.material_override=land().skin
 ctx.world.add_child(n if f[4] in ["corn","sunflower","pumpkin"] else land().off(n))
 if f[4]=="corn" or f[4]=="wheat":
  var c=Vector3(f[0]+f[2]*.3,0,f[1]-f[3]*.2)
  if trail(c)>4.: prop("scarecrow",c,rng.randf()*TAU,1.2)

func press_flat(p,wide):
 for x in range(floori((p.x-wide)*.5),floori((p.x+wide)*.5)+1):
  for z in range(floori((p.z-wide)*.5),floori((p.z+wide)*.5)+1):
   var key=Vector2i(x,z)
   if not plants.has(key): continue
   for q in plants[key].duplicate():
    if Vector2(q[2].origin.x-p.x,q[2].origin.z-p.z).length()>wide: continue
    var t=q[2]
    t.basis=Basis(Vector3.UP,0.)*Basis(Vector3.RIGHT.rotated(Vector3.UP,t.origin.x*3.),1.35)*t.basis.scaled(Vector3(1,.8,1))
    q[0].set_instance_transform(q[1],t)
    plants[key].erase(q)

# ---------------------------------------------------------------- hooks

func begin():
 ctx.earned=0
 run.begin()

func tick(dt):
 if sails: sails.rotation.z+=dt*.5
 for t in land().trucks.trucks:
  if absf(t.speed)+absf(t.slip)>1.5: press_flat(t.root.position,1.6)
 for e in land().actors:
  if not e.dead and e.kind=="titan" and e.v>3.: press_flat(e.p,1.1)
 if stage!="": fly_ride(dt)
 run.tick(dt)

func killed(e): run.killed(e)
func left(): return run.left()
func mind(e,dt): return run.mind(e,dt)
func loadout(): return [0,6]
func sky(): return run.sky()
func force(h,s): return run.force(h,s)
func haste(): return 1.25 if run.rally>0. else 1.
func stride(): return 1.2 if run.owns(3) else 1.
func hide(): return .5 if run.owns(5) else 1.
func heat(): return .5 if run.owns(4) else 1.
func mending(): return 2. if run.earned(3) else 1.
func guard(p): return run.guard(p)

func press(k):
 if riding: return true
 if k==KEY_E and can_board():
  board_ride()
  return true
 return run.press(k)

func hud():
 if stage!="":
  run.hud()
  ride_hud()
  return
 run.hud()

func notes(o,size): run.notes(o,size)
func snapshot(): return super.snapshot()+[run.snapshot()]
func receive(s):
 super.receive(s)
 run.receive(s[4])
func asked(from,what,a): run.asked(from,what,a)
func paid(_amount):
 if run.owns(0): ctx.hp=minf(100.,ctx.hp+5.)
