extends "res://maps/hunt.gd"

# Basics Hog Hunting. A flat field, one hog of each kind and a painted square that
# buys whatever you carry onto it.
const ZONE=Vector3(9,0,22)
const HALF=3.2
const PRICE={"forager":55,"pack":105,"titan":275}
const HOMES={"forager":Vector3(-9,0,2),"pack":Vector3(14,0,-14),"titan":Vector3(-12,0,-32)}
const AGAIN=6.           # seconds until the next one of that kind walks in
var waiting=[]           # [seconds, kind]
var sold=0

func level(_id):
 title="BASICS HOG HUNTING"
 edge=52.
 start=Vector3(0,0,22)
 start_yaw=0.
 camp=Vector3(0,0,900)
 camp_size=1.
 hauling=true
 respawns=true
 pvp=ctx.party.active
 rescue=ctx.party.active
 tip="KILL A HOG   /   CARRY IT TO THE SELLING ZONE"
 herd=[]
 for kind in HOMES: herd.append([kind,HOMES[kind].x,HOMES[kind].z])

func height(p): return smoothstep(58.,100.,Vector2(p.x,p.z).length())*(10.+4.*sin(atan2(p.x,p.z)*5.))
func trail(_p): return 99.
func places(): return [["SELLING ZONE",ZONE]]

func build():
 var L=land()
 for i in 44:
  var a=TAU*i/44.
  var p=Vector3(sin(a),0,cos(a))*(edge+.6)
  var n=L.place("fence",p,a,1.45*edge/52.*1.95)
  n.scale.y=1.3
 for i in 90:
  var a=L.rng.randf()*TAU
  L.place(["pine0","pine1","pine2","birch0"][i%4],Vector3(sin(a),0,cos(a))*L.rng.randf_range(62.,96.),L.rng.randf()*TAU,L.rng.randf_range(1.6,2.7))
 L.scatter("grass",300,["tuft0","tuft1"],false)
 zone()

func zone():
 var L=land()
 var list=[]
 var y=.03
 var flat=func(x0,z0,x1,z1,color,h): 
  var a=ZONE+Vector3(x0,h,z0)
  var c=ZONE+Vector3(x1,h,z1)
  list.append([a,c,Vector3(c.x,h,a.z),color])
  list.append([a,Vector3(a.x,h,c.z),c,color])
 flat.call(-HALF,-HALF,HALF,HALF,Color("8a8f86"),y)
 var gold=Color("f0b43c")
 var ink=Color("2b2c30")
 # A border of hazard blocks.
 var n=16
 for i in n:
  var a=-HALF+HALF*2.*i/n
  var b=-HALF+HALF*2.*(i+1)/n
  var color=gold if i%2==0 else ink
  flat.call(a,-HALF,b,-HALF+.32,color,y+.015)
  flat.call(a,HALF-.32,b,HALF,color,y+.015)
  flat.call(-HALF,a,-HALF+.32,b,color,y+.02)
  flat.call(HALF-.32,a,HALF,b,color,y+.02)
 var m=MeshInstance3D.new()
 m.mesh=L.faces(list)
 m.material_override=L.skin
 m.set_meta("id","skyline")
 ctx.world.add_child(L.off(m))
 L.lights.fixed_part(m)
 label("SELL",ZONE+Vector3(0,.07,.1),Vector3(-PI*.5,0,0),.02,gold)
 # The price board behind it.
 var at=ZONE+Vector3(0,0,HALF+1.3)
 for d in [-1.7,1.7]: panel(at+Vector3(d,1.2,.08),Vector3(.16,2.4,.16),Color("7a5234"))
 panel(at+Vector3(0,2.05,0),Vector3(4.2,2.1,.14),Color("2f4a3c"))
 panel(at+Vector3(0,3.16,0),Vector3(4.4,.14,.24),Color("d9cfba"))
 L.block(at+Vector3.UP*1.5,Vector3(4.2,3.,.3))
 L.pads.append([Vector2(at.x-1.7,at.z),.2])
 L.pads.append([Vector2(at.x+1.7,at.z),.2])
 label("WE BUY HOGS\nFORAGER   $%d\nPACK HOG   $%d\nTITAN   $%d"%[PRICE.forager,PRICE.pack,PRICE.titan],at+Vector3(0,2.05,-.09),Vector3(0,PI,0),.0052,Color("f4efdf"))

func label(text,at,turn,size,color):
 var l=Label3D.new()
 l.text=text
 l.font_size=72
 l.outline_size=0
 l.pixel_size=size
 l.modulate=color
 l.shaded=true
 l.position=at
 l.rotation=turn
 ctx.world.add_child(l)

func panel(at,size,color):
 var n=MeshInstance3D.new()
 var h=size*.5
 var list=[]
 for d in [Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.FORWARD,Vector3.BACK]:
  var u=Vector3(d.y,d.z,d.x)
  var v=d.cross(u)
  var q=[(d-u-v)*h,(d+u-v)*h,(d+u+v)*h,(d-u+v)*h]
  list.append([q[0],q[1],q[2],color])
  list.append([q[0],q[2],q[3],color])
 n.mesh=land().faces(list)
 n.material_override=land().skin
 ctx.world.add_child(n)
 land().lights.fixed_part(n)
 n.position=at

func killed(_e): pass        # a dead hog is worth nothing until it is sold
func died(): return false

# Nobody left to help anybody: everyone starts over, the hogs stay where they are.
func lost_all():
 if not wire().boss(): return
 wire().wiped=0.
 wire().tell("EVERYBODY DOWN   /   STARTING OVER",3.)
 wire().spread("again",[])
 wire().on_again(1)

func inside(p): return absf(p.x-ZONE.x)<HALF and absf(p.z-ZONE.z)<HALF

func tick(dt):
 if not wire().boss(): return
 for e in land().actors.duplicate():
  if land().haul.carcass(e) and inside(land().haul.middle(e)): sell(e)
 for w in waiting.duplicate():
  w[0]-=dt
  var home=HOMES[w[1]]
  if w[0]>0. or wire().nearest(home)<9.: continue
  waiting.erase(w)
  land().add([w[1],home.x,home.z])

func sell(e):
 var kind=e.kind
 waiting.append([AGAIN,kind])
 sold+=1
 if e.has("nid"): wire().spread("sold",[e.nid])
 vanish(e)
 wire().pay(PRICE[kind],"%s SOLD   /   +$%d"%[land().haul.NAMES[kind],PRICE[kind]])

func gone_for(nid):
 var e=wire().by_id.get(nid)
 if e: vanish(e)

func vanish(e):
 var at=land().haul.middle(e) if land().haul.carcass(e) else e.p
 for i in 9: land().trucks.puff(at+land().random_unit()*.4,land().random_unit()*1.6+Vector3.UP*.8,Color("f3ead2"),.15,.8,.6,.6)
 ctx.sound.own("cash")
 if e.has("nid"): wire().by_id.erase(e.nid)
 land().haul.lost(e)
 land().bury(e)

func snapshot(): return []
func receive(_s): pass
func press(k): return press_ladder(k)
func carry(_dt): return false
func left(): return 0

func hud():
 ctx.rect(25,23,300,51,ctx.INK)
 ctx.txt(41,44,title,16,ctx.MINT)
 ctx.txt(41,64,"$%d EARNED"%ctx.earned,14,ctx.GOLD)
 ctx.txt(180,64,"CARRY HOGS TO THE ZONE",11)
 if land().haul.hold: point_at(ZONE+Vector3.UP*.6,"SELL")
