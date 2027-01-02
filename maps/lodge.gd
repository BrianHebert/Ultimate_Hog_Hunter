extends "res://maps/map.gd"

# High Porch, home between hunts. Walk to a station and press E. Nothing shoots
# here. The stations themselves are drawn and handled by porch_session.gd.
const FLOOR=.5
# The house is laid out below as if its porch looked south. It stands the other way round,
# toward the island: turned() takes a spot in the house to where it really is, and back.
const TURN=Transform3D(Vector3(-1,0,0),Vector3(0,1,0),Vector3(0,0,-1),Vector3.ZERO)
static func turned(p): return Vector3(-p.x,p.y,-p.z)
# name, where you stand near, how close, and what the camera looks at while open
const STATIONS=[
 ["MAP TABLE",Vector3(0,.5,.6),2.5],
 ["GUN BENCH",Vector3(-5.4,.5,4.4),2.1],
 ["MIRROR",Vector3(-7.6,.5,-3.55),1.9],
 ["FIELD GUIDE",Vector3(7.,.5,4.),1.9],
 ["TRUCKS",Vector3(-18,0,-8.4),4.6]]
var wall_guns=[]
var statue
var statue_kind=-1
var mirror
var spin=0.

func level(_id):
 title="HIGH PORCH"
 hub=true
 edge=58.
 start=Vector3(0,.5,-3.4)
 start_yaw=PI
 camp=Vector3(9,0,-18)
 camp_size=3.6
 respawns=true
 free_guns=false
 parked=[[Vector3(-14.9,0,-2.2),0.,false],[Vector3(-21.1,0,-2.2),0.,true]]
 herd=[["pal",-6.6,17.2],["scout",-9.,21.]]
 stroll=[Vector3(-6.4,0,17.),Vector3(-9.2,0,21.4),Vector3(-12.,0,17.4),Vector3(-4.,0,21.),Vector3(3.,0,16.),Vector3(-15,0,22)]
 grass_near=800
 free_look=0.

func indoors(p): return absf(p.x)<9.3 and p.z<6.4 and p.z>-9.25

func soil(p):
 var r=Vector2(p.x,p.z).length()
 var y=.3*sin(p.x*.09+1.)*cos(p.z*.08)*smoothstep(18.,30.,r)
 # The hill falls away in front, so the porch looks over the valley.
 y-=7.*smoothstep(26.,58.,p.z)*smoothstep(50.,18.,absf(p.x))
 var turn=atan2(p.x,p.z)
 return y+smoothstep(edge-10.,edge+34.,r)*(15.+7.*sin(turn*5.)+4.*sin(turn*9.))*lerpf(1.,.0,smoothstep(.75,.2,absf(turn)))

func bed(p): return minf(soil(p),-.12) if absf(p.x)<10. and p.z>-7.5 and p.z<9.6 else soil(p)

func height(p):
 if indoors(p): return FLOOR
 if absf(p.x)<2.05 and p.z>=9.25 and p.z<10.5: return lerpf(FLOOR,soil(p),clampf((p.z-9.25)/1.2,0.,1.))
 if absf(p.x-18.)<6.4 and absf(p.z-2.2)<5.: return .04
 return soil(p)

func trail(p):
 p=turned(p)
 var d=absf(p.x-1.2*sin(p.z*.12)) if p.z>9.6 else 99.
 if p.z>6. and p.z<16. and p.x>-1.: d=minf(d,absf(p.z-11.6-.02*(p.x-18.)*(p.x-18.)))
 if absf(p.x-18.)<5.6 and p.z>6. and p.z<12.: d=0.
 return minf(d,absf(p.z-17.6-.1*p.x)+smoothstep(-9.,-8.,p.x)*0. if p.x>-9. and p.x<0. else 99.)

func track_width(): return 1.5

func open_ground(p,gap):
 p=turned(p)
 if absf(p.x)<11. and p.z>-8.5 and p.z<11.5: return false
 if absf(p.x-18.)<8. and p.z>-4. and p.z<13.: return false
 if gap<0.: return true
 # Keep the view from the porch open.
 return not (p.z>10. and absf(p.x)<9.+p.z*.42 and p.z<edge)

func places(): return []

func solid_prop(id,at,yaw,half_size,tall,size=1.):
 at=turned(at)
 yaw+=PI
 var n=land().lights.fixed_part(land().piece(id,ctx.world))
 n.position=Vector3(at.x,at.y if at.y>0. else height(at)-.02,at.z)
 n.rotation.y=yaw
 n.scale=Vector3.ONE*size
 if half_size!=null:
  land().wall(n,Vector2.ZERO,half_size)
  land().block(n.position+Vector3.UP*tall*.5*size,Vector3(half_size.x*2.,tall,half_size.y*2.)*size,yaw)
 return n

func slab(x0,z0,x1,z1,y0,y1):
 var c=turned(Vector3((x0+x1)*.5,(y0+y1)*.5,(z0+z1)*.5))
 land().block(c,Vector3(x1-x0,y1-y0,z1-z0))

func rail(x0,z0,x1,z1):
 var c=turned(Vector3((x0+x1)*.5,0,(z0+z1)*.5))
 var xf=Transform3D(Basis.IDENTITY,c)
 var h=Vector2(x1-x0,z1-z0)*.5
 land().pads.append([Vector2(c.x,c.z),h.length(),xf.affine_inverse(),xf,Vector2.ZERO,h])

func build():
 home_build()
 yard_build()

func stations(): return STATIONS
func stop(): mirror.stop()

func home_build():
 var L=land()
 var home=L.lights.fixed_part(L.piece("lodge",ctx.world))
 home.transform=TURN
 for q in [[-9.3,-6.3,9.3,-5.8],[-9.3,-6.3,-8.8,6.3],[8.8,-6.3,9.3,6.3],[-9.3,5.8,-1.42,6.2],[1.42,5.8,9.3,6.2]]:
  rail(q[0],q[1],q[2],q[3])
 # Bullets do not fly here, but the camera and shadows need the walls.
 for q in [[-9.2,-6.2,9.2,-5.85,.5,4.4],[-9.2,-6.2,-8.85,-2.4,.5,4.4],[-9.2,2.4,-8.85,6.2,.5,4.4],[8.85,-6.2,9.2,-2.4,.5,4.4],[8.85,2.4,9.2,6.2,.5,4.4],[-9.2,5.85,-7.,6.2,.5,4.4],[-3.4,5.85,-1.5,6.2,.5,4.4],[1.5,5.85,3.4,6.2,.5,4.4],[7.,5.85,9.2,6.2,.5,4.4]]: slab(q[0],q[1],q[2],q[3],q[4],q[5])
 slab(-9.3,-6.3,9.3,9.2,-.3,.48)
 rail(-9.3,8.85,-2.1,9.15)
 rail(2.1,8.85,9.3,9.15)
 for x in [-9.25,9.25]: rail(x-.15,6.,x+.15,9.1)
 var y=FLOOR
 solid_prop("maptable",Vector3(0,y,-.9),0.,Vector2(1.5,.95),.95)
 solid_prop("gunwall",Vector3(0,y+.15,-5.68),0.,null,1.)
 solid_prop("workbench",Vector3(5.4,y,-5.3),0.,Vector2(1.5,.5),1.)
 solid_prop("wardrobe",Vector3(7.75,y,5.4),PI,Vector2(1.,.38),2.4)
 mirror=load("res://systems/lowmirror.gd").new(ctx)
 mirror.build()
 rail(8.55,2.6,8.8,4.5)
 for q in [[-3.9,-5.6],[-6.,-5.6]]: solid_prop("bookcase",Vector3(q[0],y,q[1]),0.,Vector2(.95,.2),2.1)
 solid_prop("plinth",Vector3(-7.4,y,-4.4),0.,Vector2(.5,.5),.9)
 solid_prop("rug",Vector3(-5.8,y,0.),PI*.5,null,0.)
 solid_prop("rug",Vector3(0,y,3.6),0.,null,0.,.9)
 for q in [[-5.3,-1.5,-PI*.5-.35],[-5.3,1.5,-PI*.5+.35]]: solid_prop("armchair",Vector3(q[0],y,q[1]),q[2],Vector2(.6,.55),.9)
 L.pads.append([Vector2(8.3,0),1.3])
 for q in [[8.1,-1.2,.2],[8.2,-.1,0.]]: solid_prop("crate",Vector3(q[0],y,q[1]),q[2],Vector2(.38,.38),.7)
 solid_prop("chandelier",Vector3(0,y+3.25,-.6),0.,null,0.)
 var glow=L.lights.omni(Vector3(0,y+3.,.6),"ffd6a0",16.,6.)
 L.lights.always.append(glow)
 for q in [[Vector3(5.4,3.,-4.4),1.5],[Vector3(-6.6,2.9,-4.),1.2],[Vector3(6.6,3.,3.4),1.5]]: L.lights.always.append(L.lights.omni(turned(q[0]),"ffd6a0",8.5,q[1]*1.9))
 L.flame=L.off(L.piece("flame",ctx.world))
 L.flame.position=Vector3(8.1,y+.06,0)
 L.fire_light=L.lights.hearth(Vector3(7.7,y+.8,0))
 for q in [[-2.1,9.05],[2.1,9.05]]:
  L.lights.omni(Vector3(-q[0],3.,-q[1]),"ffb45c",8.,1.2)
 for q in [["forager",-2.,.82],["pack",0.,.72],["forager",2.,.82]]: trophy(q[0],Vector3(q[1]*.0+q[1]*1.,y+3.42,-5.62),q[2])
 # Outside.
 var shed=L.lights.fixed_part(L.piece("garage",ctx.world))
 shed.transform=TURN
 shed.position=Vector3(-18,.03,-2.2)
 for q in [[11.6,-2.4,12.,6.8],[24.,-2.4,24.4,6.8],[11.6,-2.4,24.4,-2.],[17.8,6.4,18.2,6.8]]:
  rail(q[0],q[1],q[2],q[3])
  slab(q[0],q[1],q[2],q[3],0.,3.6)
 for x in [14.9,21.1]: L.lights.always.append(L.lights.omni(Vector3(-x,3.3,-3.),"fff0d0",9.,1.3))
 var pit=camp
 L.place("fire",pit,0.,1.)
 L.pads.append([Vector2(pit.x,pit.z),.8])
 var blaze=L.off(L.piece("flame",ctx.world))
 blaze.position=pit+Vector3.UP*(height(pit)+.06)
 L.lights.omni(pit+Vector3.UP*(height(pit)+.8),"ff8c3a",13.,2.)
 for q in [[2.5,0,PI*.5],[-2.5,.3,PI*.5+.1],[0,2.6,0.]]: solid_prop("bench",turned(pit)+Vector3(q[0],0,q[1]),q[2],Vector2(.75,.17),.45,1.15)
 for q in [[-3.6,12.4,0.],[4.4,14.,PI],[9.6,12.6,PI]]: lamp_post(Vector3(q[0],0,q[1]),q[2])
 solid_prop("logs",Vector3(-11.4,0,4.),.3,Vector2(.7,.5),.8,1.25)

func yard_build():
 var L=land()
 solid_prop("sign",Vector3(3.4,0,20.),.6,null,0.,1.2)
 for i in 9: solid_prop("fence",Vector3(-22.+i*2.8,0,25.5+absf(i-4)*.0),0.,Vector2(1.3,.08),1.,1.05) if i not in [7,8] else null
 for i in 5: solid_prop("fence",Vector3(6.+i*2.8,0,25.5),0.,Vector2(1.3,.08),1.,1.05)
 var made=0
 for i in 1400:
  if made>=130: break
  var p=Vector3.FORWARD.rotated(Vector3.UP,L.rng.randf()*TAU)*L.rng.randf_range(13.,edge)
  if L.rng.randf()>smoothstep(12.,40.,p.length())+.12 or not L.clear_spot(p,1.9): continue
  var s=L.rng.randf_range(1.4,2.3)
  L.place("pine%d"%L.rng.randi_range(0,2) if i%6 else "birch%d"%(i%3),p,L.rng.randf()*TAU,s,.2*s,4.*s)
  made+=1
 for i in 220:
  var a=L.rng.randf()*TAU
  if absf(wrapf(a,-PI,PI))<.32: continue
  L.place("pine%d"%(i%3),Vector3(sin(a),0,cos(a))*L.rng.randf_range(edge+2.,edge+36.),a*7.,L.rng.randf_range(1.7,3.))
 for i in 200:
  var p=Vector3.FORWARD.rotated(Vector3.UP,L.rng.randf()*TAU)*L.rng.randf_range(12.,50.)
  if L.clear_spot(p,1.2): L.place("bush" if i%2 else "rock%d"%(i%3),p,i,L.rng.randf_range(.8,1.5))
  if i>90: break
 L.scatter("grass",grass_near,["tuft0","tuft1"],false)

func lamp_post(p,yaw):
 var n=solid_prop("lantern",p,yaw,null,0.,1.25)
 land().pads.append([Vector2(-p.x,-p.z),.12])
 land().lights.omni(n.transform*Vector3(-.4,1.8,0),"ffb45c",11.,1.6)

# A hog's head on a shield, cut from the animal's own model.
func trophy(kind,at,size):
 var plate=land().lights.fixed_part(land().piece("trophy",ctx.world))
 at=turned(at)
 plate.position=at
 plate.rotation.y=PI
 plate.scale=Vector3.ONE*(1.1 if kind=="pack" else .95)
 var e=land().assemble(kind,ctx.world,land().skin)
 e.root.position=at+Vector3(0,-e.parts.head.pivot.y*size,-.02-e.parts.head.pivot.z*size)
 e.root.rotation.y=0.
 e.root.scale=Vector3.ONE*size
 for name in e.parts:
  var keep=name=="head" or e.parts[name].parent=="head"
  e.parts[name].mesh.visible=keep
  land().lights.fixed_part(e.parts[name].mesh)

func begin():
 hang_guns()

# Nine places on the wall. What you do not own yet hangs there as a dark shape.
var dark_steel
func hang_guns():
 for n in wall_guns:
  if is_instance_valid(n): n.queue_free()
 wall_guns=[]
 if dark_steel==null:
  dark_steel=StandardMaterial3D.new()
  dark_steel.albedo_color=Color("2a2d30")
  dark_steel.roughness=.9
 for i in 9:
  var at=Vector3((i%3-1)*1.78,FLOOR+.15+.68+(2-i/3)*.78,-5.46)
  var kit=ctx.data.kits[i].duplicate()
  while kit.size()<6: kit.append(0)
  var g=land().body.build_gun(ctx.world,i,kit)
  g.flash.hide()
  var small=i in [0,1]
  g.root.scale=Vector3.ONE*(1.9 if small else 1.28)
  g.root.position=turned(at+Vector3(-.05 if small else -.24,.05,.05))
  g.root.rotation.y=-PI*.5
  if i not in ctx.data.owned:
   for m in g.root.find_children("*","MeshInstance3D",true,false): m.material_override=dark_steel
  wall_guns.append(g.root)

# Nothing in the hands that stops you from using the place.
func hands_full(): return false

func wall_pick():
 # Which gun is under the crosshair.
 var from=turned(ctx.cam.global_position)
 var dir=turned(-ctx.cam.global_basis.z)
 if dir.z>-.2 or from.z>-1.7 or from.z<-5.4 or absf(from.x)>8.7 or absf(from.y-2.)>2.: return -1
 var hit=from+dir*((-5.5-from.z)/dir.z)
 var best=-1
 for i in 9:
  var at=Vector3((i%3-1)*1.78,FLOOR+.9+(2-i/3)*.78,0)
  if absf(hit.x-at.x)<.86 and absf(hit.y-at.y)<.37: best=i
 return best

func show_statue(kind):
 if kind==statue_kind and statue: return
 clear_statue()
 statue_kind=kind
 var name=["forager","pack","titan"][kind]
 statue=land().assemble(name,ctx.world)
 var size=[.95,.72,.4][kind]
 statue.root.scale=Vector3.ONE*size
 statue.root.position=Vector3(7.4,FLOOR+.93,4.4)
 statue.kind=name
 statue.merge({"person":false,"v":0.,"beat":0.,"dead":false,"fear":0.,"mode":"graze","bite":0.,"lunge":0.,"jolt":0.,"p":statue.root.position,"yaw":0.,"wave":0.,"tilt":Vector2.ZERO,"home":[name,0.,0.],"left":1.,"alert":0.,"dir":0.,"sink":0.,"tick":0.,"push":Vector3.ZERO})

func clear_statue():
 if statue and is_instance_valid(statue.root): statue.root.queue_free()
 statue=null
 statue_kind=-1

func station():
 var best=""
 var score=.0
 for s in stations():
  var to=s[1]-ctx.origin
  if absf(to.y)>1.6: continue
  var d=Vector2(to.x,to.z).length()
  if d>s[2]: continue
  var look=Vector3(-sin(ctx.yaw),0,-cos(ctx.yaw)).dot((Vector3(to.x,0,to.z)).normalized()) if d>.5 else 1.
  var k=1.6-d/s[2]+look
  if look>-.2 and k>score:
   score=k
   best=s[0]
 return best

func tick(dt):
 # One pal keeps an eye on the fire, the other wanders. Nobody respawns.
 mirror.tick(dt,false)

func carry(dt): return ctx.porch.camera(dt)
func press(_k): return false
func hud(): pass
