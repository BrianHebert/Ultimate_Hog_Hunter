extends "res://maps/paved.gd"

# City Run, rebuilt. Down Market Street, past the park, over the canal bridge,
# along the building site and into Boar Square, where they make their stand.
const SHOPS=[["shop0",9.],["shop1",10.],["shop2",8.],["shop3",11.],["shop4",9.],["shop5",8.],["flat0",10.],["flat1",9.],["flat2",12.]]
const SQUARE=Vector3(-20,0,-70)
const REWARD=60
const BONUS=500
const HOLD=110.
# Who waits where, sector by sector. Then balconies as [x, z, facing x, facing z].
const POSTS=[
 [[-2,52],[4,44],[-4,33],[3,24],[-28,42],[-24,24],[5,12],[-3,3],[4.6,17]],
 [[18,-3],[27,3],[24,18],[34,13],[38,24],[28,26],[40,-4],[46,2],[31,-22],[37,-24.4]],
 [[57,-3],[63,-9],[56,-14],[59,-21],[58,-24],[64,1]],
 [[56,-41],[63,-48],[59.5,-56],[60,-70],[48,-64],[40,-72],[29,-66],[24,-84],[36,-90],[14,-72]],
 [[-6,-58],[-14,-80],[-30,-62],[-36,-78],[-22,-52]]]
const LEDGES=[[],[[34,-7,0,1]],[[53,-18,1,0],[67,-12,-1,0]],[[67,-50,-1,0],[44,-76,0,1],[30,-62,0,-1]],[]]
const LAST=[[-45,-60,1,0],[5,-85,-1,0],[-30,-92,0,1]]
const WAVES=[7,8,9]
# Where waves come out: x, z, name and the balcony that goes with it.
const DOORS=[[-56,-71.5,"WEST",0],[-21,-104,"NORTH",2],[12,-69,"EAST",1],[-21,-41,"SOUTH",0]]
# How each sector ends and the ground it covers.
const EXITS=[[4,0],[49,0],[60,-34.5],[8,-69],[-20,-64]]
const GROUND=[Rect2(-40,-7,66,92),Rect2(8,-27,45,58),Rect2(53,-36,14,44),Rect2(5,-98,62,60),Rect2(-46,-93,51,46)]
const GATES=[[[7.6,0,PI*.5,.88],[22,31,0.,.25]],[[52.6,0,PI*.5,.88],[41,-23,PI*.5,.37]],[[60,-37.4,0.,.88]],[[5.4,-69,PI*.5,.88]]]
const NAMES=["MARKET STREET","CITY PARK","BRIDGE STREET","THE BUILDING SITE","BOAR SQUARE"]
const KITS=[[-5.8,38],[-31,31],[37,27],[9,5.6],[65.4,-16],[54.6,-58],[21,-94],[-42,-55],[2,-88]]
var gates=[]
var kits=[]
var sector=0
var holding=false
var pulse=0
var pulse_wait=0.
var hold_left=HOLD
var settled=false

func level(_id):
 title="CITY RUN"
 edge=122.
 start=Vector3(0,0,79)
 start_yaw=0.
 camp=Vector3(0,0,300)
 camp_size=1.
 respawns=false
 parked=[]
 field=Vector3(-32,0,-70)
 herd=[]
 tip="CLEAR THE STREETS   /   REACH BOAR SQUARE"
 canal=Rect2(-40,-36,152,10)
 streets=[Rect2(-7,-7,14,91),Rect2(7,-7,46,14),Rect2(20,7,22,23),Rect2(53,-76,14,83),Rect2(5,-76,48,14),Rect2(18,-98,24,22),Rect2(-45,-92,50,44),
  # Ways around, for whoever wants the flank.
  Rect2(-26,40,19,5),Rect2(-34,20,14,25),Rect2(-20,20,13,5),Rect2(7,50,17,4),Rect2(20,30,4,20),Rect2(28,-26,6,19),Rect2(34,-26,19,6),
  # Where the last of them gather.
  Rect2(-60,-74,15,5),Rect2(-24,-108,6,16),Rect2(-24,-48,6,12)]
 roads=[Rect2(-4,-4,8,88),Rect2(4,-4,49,8),Rect2(56,-73,8,77),Rect2(5,-73,51,8),Rect2(53,-4,4,8)]
 plan()

func places():
 return [["START",start],["PARK",Vector3(31,0,18)],["BRIDGE",Vector3(60,0,-31)],["BUILDING SITE",Vector3(30,0,-88)],["BOAR SQUARE",SQUARE]]

func build():
 pave(Color("7d7f84"),Color("b9ad98"),Color("d9cfba"))
 var dash=[]
 for z in range(10,82,5): dash.append([-.09,z,.09,z+2.4])
 for x in range(9,50,5): dash.append([x,-.09,x+2.4,.09])
 for z in range(-60,-8,5): dash.append([59.91,z,60.09,z+2.4])
 for x in range(8,52,5): dash.append([x,-69.09,x+2.4,-68.91])
 for i in 7:
  dash.append([-3.7+i*1.1,6.,-3.1+i*1.1,8.6])
  dash.append([56.3+i*1.1,-8.6,56.9+i*1.1,-6.])
  dash.append([56.3+i*1.1,-62.4,56.9+i*1.1,-60.])
 stripes(dash,Color("ece2c4"))
 # The square has a stone ring around its fountain and the park has lawn.
 var ring=[]
 for i in 20:
  for q in [[4.4,7.2,Color("c9785a")],[7.2,7.9,Color("e4d8be")],[10.8,11.5,Color("c9785a")]]:
   var a=TAU*i/20.
   var b=TAU*(i+1)/20.
   var c=[Vector3(sin(a),0,cos(a)),Vector3(sin(b),0,cos(b))]
   ring.append([SQUARE+c[0]*q[0]+Vector3.UP*(CURB+.012),SQUARE+c[0]*q[1]+Vector3.UP*(CURB+.012),SQUARE+c[1]*q[1]+Vector3.UP*(CURB+.012),q[2]])
   ring.append([SQUARE+c[0]*q[0]+Vector3.UP*(CURB+.012),SQUARE+c[1]*q[1]+Vector3.UP*(CURB+.012),SQUARE+c[1]*q[0]+Vector3.UP*(CURB+.012),q[2]])
 lay(ring)
 var lawn=Color("86a552")
 stripes([[21.5,8.5,29.5,17.5],[32.5,8.5,40.5,17.5],[21.5,20.5,29.5,28.5],[32.5,20.5,40.5,28.5]],lawn,CURB+.02)
 stripes([[18.6,-97.4,41.4,-77.6]],Color("b2905c"),CURB+.016)
 front_houses(SHOPS,9)
 plug(Color("a86a52"),Color("d8c39a"),4.2)
 fence_off(26.)
 water_strip(-1.15)
 quay(Color("b3a893"))
 bridge()
 dress()
 # Far off, more of the town, and hills behind it.
 for i in 26:
  var a=TAU*i/26.
  var p=Vector3(12,0,-12)+Vector3(sin(a),0,cos(a))*(124.+18.*(i%3))
  land().place("skyline",p,a+PI,1.1+.35*(i%4)).position.y=-1.
 for i in GATES.size(): gate(i)
 for q in KITS:
  var n=street_prop("medkit",q[0],q[1],q[0],null,0.)
  kits.append(n)

func bridge():
 # Humped only in looks: stone sides and arches under a level road.
 for x in [53.25,66.75]:
  box(Vector3(x,.5,-31),Vector3(.5,1.1,11.),Color("b3a893"))
  box(Vector3(x,1.1,-31),Vector3(.66,.14,11.2),Color("d9cfba"),0.,false)
  keep_out(x-.25,-36.5,x+.25,-25.5)
  for z in [-36.2,-31.,-25.8]: box(Vector3(x,.75,z),Vector3(.8,1.6,.8),Color("a59d90"),0.,false)
 box(Vector3(60,-.35,-31),Vector3(14.,.5,10.),Color("a59d90"),0.,false)
 for z in [-34.2,-27.8]: box(Vector3(60,-1.4,z),Vector3(13.6,1.8,1.2),Color("8d877e"),0.,false)

func car(i,x,z,yaw): street_prop("car%d"%i,x,z,yaw,Vector2(.98,2.12),1.2)

func dress():
 for q in [[0,-2.7,64,.0],[2,2.8,55,PI],[1,.8,42,1.35],[4,-2.6,31,.06],[3,2.7,19,PI+.05],[0,-1.4,9.5,1.7],[2,16,2.7,1.57],[1,30,-2.6,-1.6],[4,44,.6,.9],
  [3,57.4,-11,0],[0,62.7,-19,PI],[2,60,-43,1.4],[1,57.3,-54,0.],[4,62.4,-66,.4],[3,45,-66.5,1.57],[2,20,-71.4,1.5]]: car(q[0],q[1],q[2],q[3])
 # A tram stopped across the way.
 street_prop("tram",34.,-69.4,PI*.5+.14,Vector2(1.25,5.7),3.)
 for q in [[-1.2,71,.2],[3.6,49,0],[-3.2,46,.1],[0,25,0],[4.6,30,.1],[-4.4,14,0],[11.5,-1,1.6],[23,-3.2,1.5],[36,3.6,1.6],[37.4,-1.6,1.4],[49,-2.4,1.6],
  [60.4,-6,0],[56,-17,0],[63.6,-24.6,0],[57,-29.5,.05],[62.6,-33,0],[59,-49.,0],[63,-58,.1],[56.6,-63,1.4],[52,-71.6,1.6],[26,-65.4,1.5],[12,-66.6,1.6],[11,-71.4,1.5],
  [-4,-62,.4],[-4,-76,-.4],[-13,-86,1.4],[-27,-84,1.7],[-39,-66,.1],[-39,-73.5,0],[-28,-53,1.6],[-12,-52.5,1.5]]: street_prop("barrier",q[0],q[1],q[2],Vector2(1.2,.33),1.)
 for q in [[-24,41.4,1.57],[-32.8,34,0],[-22,22,1.57],[22.6,47,0],[9.6,52.9,PI],[29,-10.5,1.57],[36,-20.9,PI],[19.4,-79,1.57],[-52,-70,PI],[-19.3,-100,1.57]]: street_prop("dumpster",q[0],q[1],q[2],Vector2(1.18,.66),1.25)
 for q in [[-29,28,.3],[-28.,29.2,.1],[21,33,.2],[50.6,-21,.4],[-23,-44,.2],[27,-79,.1],[23.4,26.6,.2]]: street_prop("crate",q[0],q[1],q[2],Vector2(.38,.38),.7,1.55)
 for q in [[-5.6,60,0],[5.6,36,PI],[-5.6,18,0],[14,5.6,-PI*.5],[38,-5.6,PI*.5],[54.4,-9,0],[65.6,-44,PI],[54.6,-52,0],[44,-63.4,-PI*.5],[16,-74.6,PI*.5],[-8,-50,PI],[-42.,-50,PI*.5],[-42,-90,0],[2,-54,PI]]:
  street_prop("streetlamp",q[0],q[1],q[2]+PI*.5,null,5.)
  land().pads.append([Vector2(q[0],q[1]),.16])
  land().block(Vector3(q[0],2.4,q[1]),Vector3(.2,4.8,.2))
 for q in [[-5.8,68],[5.8,28],[25,-5.8],[65.7,-28],[8,-74.6]]:
  street_prop("hydrant",q[0],q[1],0.,Vector2(.2,.2),.7)
 for q in [[5.9,62,PI],[-5.9,26,0],[46,-5.9,0],[54.2,-40,PI*.5]]: street_prop("mailbox",q[0],q[1],q[2],Vector2(.28,.24),1.4)
 for q in [[21.4,18.9],[40.6,18.9],[31,8.6],[31,28.6],[-8.5,-58],[-31.5,-58],[-8.5,-82],[-31.5,-82],[-5.9,10],[5.9,70]]: street_prop("planter",q[0],q[1],q[0],Vector2(.74,.74),.66)
 for q in [[25.5,13],[36.5,13],[25.5,24.6],[36.7,24.4]]:
  var tree=land().place("birch%d"%(int(q[0])%3),Vector3(q[0],0,q[1]),q[1],1.5,.3,3.4)
  tree.position.y=CURB
 for q in [[29.6,19,0],[32.6,11,PI*.5],[24,19,PI],[-20,-60,0],[-10.6,-70,PI*.5],[-20,-80,PI]]: street_prop("bench",q[0],q[1],q[2],Vector2(.75,.18),.5,1.15)
 for q in [[-4.9,55,PI*.5],[-4.9,50.6,PI*.5],[4.9,58,-PI*.5],[-38,-88,0],[-33,-88.4,0],[-1,-87,.2]]: street_prop("stall",q[0],q[1],q[2],Vector2(1.35,.85),1.1)
 for q in [[-5.4,22],[5.2,65],[44.6,5.2],[-2,-52],[-6,-54.5],[-40,-83]]: street_prop("cafe",q[0],q[1],q[0],Vector2(.5,.5),.78)
 street_prop("fountain",SQUARE.x,SQUARE.z,0.,Vector2(2.3,2.3),1.3)
 # The building site.
 street_prop("scaffold",30,-95.6,0.,Vector2(2.5,.75),1.,1.)
 street_prop("scaffold",21.4,-88,PI*.5,Vector2(2.5,.75),1.,1.)
 for q in [[35,-81,1.2],[25.4,-90,.1],[38.4,-92,2.]]: street_prop("pipe",q[0],q[1],q[2],Vector2(.95,1.1),1.9)
 for q in [[31,-85,.3],[32.4,-84.6,.2],[23,-80.6,.1],[39.4,-79.4,.4]]: street_prop("bricks",q[0],q[1],q[2],Vector2(.62,.52),1.)
 for q in [[28,-81.6],[36.4,-88.4]]: street_prop("barrel",q[0],q[1],0.,Vector2(.3,.3),.9,1.1)
 for list in LEDGES+[LAST]:
  for b in list: balcony(b)

func balcony(b):
 var out=Vector3(b[2],0,b[3])
 var n=land().lights.fixed_part(land().piece("balcony",ctx.world))
 n.position=Vector3(b[0],3.74,b[1])
 n.rotation.y=atan2(out.x,out.z)
 land().block(n.transform*Vector3(0,-.08,.8),Vector3(3.8,.18,1.64),n.rotation.y)
 land().block(n.transform*Vector3(0,.45,1.55),Vector3(3.8,.9,.14),n.rotation.y)
 for s in [-1,1]: land().block(n.transform*Vector3(s*1.84,.45,.8),Vector3(.14,.9,1.6),n.rotation.y)

func gate(i):
 var made=[]
 for row in GATES[i]:
  var n=land().lights.fixed_part(land().piece("gate",ctx.world))
  n.position=Vector3(row[0],0,row[1])
  n.rotation.y=row[2]
  n.scale.x=row[3]
  var b=StaticBody3D.new()
  var c=CollisionShape3D.new()
  c.shape=BoxShape3D.new()
  c.shape.size=Vector3(16*row[3],3.2,.4)
  b.add_child(c)
  ctx.world.add_child(b)
  b.transform=Transform3D(Basis(Vector3.UP,row[2]),n.position+Vector3.UP*1.6)
  var xf=Transform3D(Basis(Vector3.UP,row[2]),n.position)
  var pad=[Vector2(row[0],row[1]),8.*row[3]+.4,xf.affine_inverse(),xf,Vector2.ZERO,Vector2(8.*row[3],.3)]
  made.append([n,b,pad])
 gates.append(made)

func open_gate(i):
 for g in gates[i]:
  land().pads.erase(g[2])
  if land().foes.grid: land().foes.bar(g[2],false)
  g[1].queue_free()
  var tw=g[0].create_tween()
  tw.tween_property(g[0],"position:y",-3.7,1.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
  tw.tween_callback(g[0].hide)
  ctx.sound.hear("barrier",g[0].position+Vector3.UP)
 gates[i]=[]

var ready_at=0.
func begin():
 ctx.earned=0
 var F=land().foes
 # Gates close after the ground is surveyed, so routes run through them later.
 F.survey(area,func(p): return kind(p) in [1,2])
 for made in gates:
  for g in made:
   land().pads.append(g[2])
   F.bar(g[2],true)
 F.lead(Vector3(EXITS[0][0],0,EXITS[0][1]))
 if not wire().boss(): return
 var r=land().rng
 r.randomize()
 var bag=[]
 for s in POSTS.size():
  for q in POSTS[s]:
   if bag.is_empty():
    bag=range(9)
    bag.shuffle()
   F.add(Vector3(q[0],0,q[1]),s,bag.pop_back()).awake=s==0
  for b in LEDGES[s]: F.add(Vector3.ZERO,s,[0,2,3,4,5,8][r.randi()%6],stand_on(b)).awake=s==0

func stand_on(b):
 var out=Vector3(b[2],0,b[3])
 return [Vector3(b[0],3.75,b[1])+out*.85,out]

func killed(e):
 if e.kind!="gunman": return
 wire().pay(REWARD)

func left():
 if not wire().boss(): return remaining
 return land().foes.alive() if holding else land().foes.alive(sector)

func tick(dt):
 var F=land().foes
 for n in kits:
  if not n.visible: continue
  if ctx.hp<96. and land().down<=0. and n.position.distance_to(ctx.origin)<1.3:
   ctx.hp=minf(100.,ctx.hp+45.)
   ctx.sound.own("patch")
   ctx.say("+45 HP",1.2)
   n.hide()
   if ctx.party.active: wire().ask("map",["kit",kits.find(n)])
 if stage!="":
  fly_ride(dt)
  return
 if not wire().boss() or wire().fallen(): return
 if sector<4 and F.alive(sector)==0:
  open_gate(sector)
  sector+=1
  F.lead(Vector3(EXITS[sector][0],0,EXITS[sector][1]))
  F.settle(sector,GROUND[sector])
  for e in F.list:
   if e.squad==sector: e.awake=true
  wire().tell("ROADBLOCK OPEN   /   "+NAMES[sector],3.)
 elif sector==4 and not holding:
  if wire().hunters().any(func(h): return not h.down and h.p.x<3. and h.p.z<-48.):
   holding=true
   F.push_in=true
   pulse_wait=6.
   wire().tell("HOLD THE SQUARE UNTIL YOUR RIDE COMES",4.)
 elif holding:
  hold_left-=dt
  pulse_wait-=dt
  if pulse<WAVES.size() and (pulse_wait<=0. or (F.alive()<=2 and pulse_wait<24.)):
   wave_in(pulse)
   pulse+=1
   pulse_wait=28.
  if hold_left<=0. or (pulse==WAVES.size() and F.alive()==0):
   if not settled:
    settled=true
    wire().pay(BONUS)
   call_ride()
   wire().tell("RIDE INBOUND   /   +$%d"%BONUS,4.)

func wave_in(i):
 var F=land().foes
 var r=land().rng
 # Only doors nobody is near or looking at.
 var doors=DOORS.duplicate()
 doors.sort_custom(func(a,b): return wire().nearest(Vector3(a[0],0,a[1]))>wire().nearest(Vector3(b[0],0,b[1])))
 # Two neighbouring streets, never both ends of the square at once.
 var open=doors.filter(func(d): return not F.watched(Vector3(d[0],0,d[1]),22.))
 if open.is_empty(): open=[doors[0]]
 var first=open[0] if i==0 else open[r.randi()%mini(2,open.size())]
 var at=DOORS.find(first)
 doors=[first]
 for d in open:
  if doors.size()<2 and (DOORS.find(d)-at)%2!=0: doors.append(d)
 for k in WAVES[i]+2*(wire().hunters().size()-1):
  var d=doors[k%doors.size()]
  var c=F.open_cell(Vector3(d[0]+r.randf_range(-2.,2.),0,d[1]+r.randf_range(-2.,2.)))
  var e=F.add(Vector3(c.x+.5,0,c.y+.5),4,r.randi()%9)
  e.roused=true
  e.last=land().foes.closest(e.p)
  e.stay=(k%3)*1.1+r.randf()
 var b=LAST[first[3]]
 var e=F.add(Vector3.ZERO,4,[2,3,4,8][r.randi()%4],stand_on(b))
 e.roused=true
 e.last=land().foes.closest(e.p)
 wire().tell("WAVE %d OF %d   /   FROM THE %s"%[i+1,WAVES.size()," AND ".join(doors.map(func(d): return d[2]))],4.)

var remaining=0
func snapshot(): return super.snapshot()+[sector,holding,pulse,hold_left,left(),kits.map(func(n): return n.visible)]

func receive(s):
 super.receive(s)
 while sector<s[4]:
  open_gate(sector)
  sector+=1
 holding=s[5]
 pulse=s[6]
 hold_left=s[7]
 remaining=s[8]
 for i in mini(kits.size(),s[9].size()): kits[i].visible=kits[i].visible and s[9][i]

func asked(_from,what,a):
 if what=="kit" and a>=0 and a<kits.size(): kits[a].hide()

func hud():
 ctx.rect(25,23,300,51,ctx.INK)
 ctx.txt(41,44,title,16,ctx.MINT)
 ctx.txt(140,44,NAMES[sector],14,ctx.WHITE)
 ctx.txt(41,64,"GUNMEN %d"%left(),14)
 ctx.txt(180,64,"$%d BANKED"%ctx.earned,14,ctx.GOLD)
 if riding or stage!="":
  ride_hud()
  return
 if holding:
  ctx.rect(25,78,300,24,ctx.INK)
  ctx.txt(41,95,"HOLD THE SQUARE   %ds"%ceili(maxf(0.,hold_left)),14,ctx.GOLD)
 elif sector==4: point_at(SQUARE+Vector3.UP*3.,"BOAR SQUARE")
 elif left()<=2:
  for e in land().foes.list:
   if not e.dead and e.awake: point_at(e.p+Vector3.UP*2.1,"",Color("ffb060"))
