extends "res://maps/hunt.gd"

# Bristle Ridge, by day and by night. A ranger station in the south, a gravel
# loop around a real ridge with a fire lookout on top, a pond, a logging camp,
# a wrecked hunting camp and the hollow where the big one sleeps.
const LOOP=[Vector2(-2,60),Vector2(-34,55),Vector2(-70,34),Vector2(-70,-10),Vector2(-42,-46),Vector2(2,-60),Vector2(46,-57),Vector2(79,-28),Vector2(80,14),Vector2(48,46)]
const POND=Vector3(-37,0,21)
const HOLLOW=Vector3(-56,0,-76)
const CAMP=Vector3(27,0,-84)
const LOGS=Vector3(66,0,62)
const FIELD=Vector3(9,0,31)
const TOWER=Vector3(20,0,-11)
const WATER=-.52
const STANDS=[[Vector3(-88,0,10),-1.3],[Vector3(42,0,20),2.5],[Vector3(-14,0,-76),.25]]
# Groups that might be here today. Every hunt picks some of them.
const GRAZE=[[-20,8],[-51,32],[-24,34],[8,14],[28,30],[-4,42],[62,30],[58,52],[-52,-6],[30,-40],[-10,-42],[90,2],[-86,34],[14,-74],[-84,-22],[36,72]]
const PACKS=[[-62,64],[12,-36],[88,34],[60,-36],[-88,-8],[-22,-30]]
const BIG=[[-56,-76],[56,-76],[86,-40]]

var loop
var paths=[]
var night=false

func level(id):
 night=id==2
 dark=night
 title="NIGHT RIDGE" if night else "BRISTLE RIDGE"
 edge=105.
 start=Vector3(-1.5,0,87)
 start_yaw=.06
 camp=Vector3(7,0,82)
 camp_size=6.4
 respawns=false
 grass_near=1900
 field=FIELD
 grass=[Color("8fae58"),Color("83a350"),Color("99b45e")]
 parked=[[Vector3(-6.4,0,80),-.12,ctx.armored]]
 tip="L   FLASHLIGHT     N   NIGHT VISION     M   MAP" if night else "1  2   GUNS     3   KNIFE     4   RPG     M   MAP"
 loop=curve(LOOP,true)
 paths=[
  curve([Vector2(-1.5,104),Vector2(-1,80),Vector2(-2,60)]),
  curve([Vector2(-42,-46),Vector2(-48,-58),Vector2(-55,-70)]),
  curve([Vector2(24,-59),Vector2(25,-70),Vector2(27,-82)]),
  curve([Vector2(56,41),Vector2(61,50),Vector2(65,60)])]
 bake()
 var r=RandomNumberGenerator.new()
 r.randomize()
 herd=[]
 var pick=func(list,n):
  var rest=list.duplicate()
  var out=[]
  for i in n: out.append(rest.pop_at(r.randi()%rest.size()))
  return out
 for q in pick.call(GRAZE,10): herd.append(["forager",float(q[0]),float(q[1])])
 for q in pick.call(PACKS,3):
  for i in 3: herd.append(["pack",q[0]+3.4*sin(i*TAU/3.),q[1]+3.4*cos(i*TAU/3.)])
 herd.append(["titan",float(BIG[0][0]),float(BIG[0][1])])
 var other=BIG[1+r.randi()%2]
 herd.append(["titan",float(other[0]),float(other[1])])

func flat(p,at,inner,outer):
 return smoothstep(outer,inner,Vector2(p.x-at.x,p.z-at.z).length())

func path(p):
 var d=along(p,loop)
 for line in paths: d=minf(d,along(p,line)+.35)
 # The way up to the lookout is only a footpath.
 return minf(d,along(p,FOOT)+1.05)

const FOOT=[Vector2(6,33),Vector2(3,22),Vector2(9,13),Vector2(18,8),Vector2(15,0),Vector2(20,-6)]

func ground(p):
 var y=1.1*sin(p.x*.047+1.)*cos(p.z*.041)+.7*sin(p.z*.083+p.x*.03)+.3*sin(p.x*.17)*sin(p.z*.15)
 # The ridge: a long back with a knuckle at each end.
 var q=Vector2(p.x,p.z)
 var c=Geometry2D.get_closest_point_to_segment(q,Vector2(-22,-7),Vector2(50,-15))
 var d=q.distance_to(c)
 var u=(c.x+22.)/72.
 var crest=10.6+3.*sin(u*PI)+1.5*sin(u*9.+.6)
 y+=crest*exp(-d*d/(2.*13.*13.))
 y=lerpf(y,13.2,flat(p,TOWER,3.6,9.))
 # Roads iron the bumps out.
 var t=smoothstep(7.,1.8,path(p)) if absf(p.x)<104. and absf(p.z)<106. else 0.
 y=lerpf(y,.55*sin(p.x*.047+1.)*cos(p.z*.041)+crest*exp(-d*d/(2.*13.*13.)),t*.85)
 y=lerpf(y,.15,flat(p,camp,9.,20.))
 y=lerpf(y,.1,flat(p,FIELD,9.,19.))
 y=lerpf(y,.2,flat(p,LOGS,9.,18.))
 y=lerpf(y,.3,flat(p,CAMP,7.,15.))
 y=lerpf(y,0.,flat(p,POND,17.,28.))
 y=lerpf(y,-1.75,flat(p,POND+Vector3(1.6*sin(p.z*.3),0,1.6*sin(p.x*.27)),7.,17.5))
 # The hollow is a bowl with a broken rim.
 var h=Vector2(p.x-HOLLOW.x,p.z-HOLLOW.z).length()
 y=lerpf(y,-1.5+smoothstep(6.,18.,h)*2.9,smoothstep(26.,17.,h))
 var r=q.length()
 var turn=atan2(p.x,p.z)
 return y+smoothstep(edge-3.,edge+44.,r)*(19.+8.*sin(turn*5.)+5.*sin(turn*11.+2.))

func track_width(): return 1.9

func tint(m,color):
 var bed=flat(m,POND,9.,20.)
 if m.y<WATER+.18: return Color("a9946a").lerp(Color("5c6a55"),clampf((WATER-m.y)*1.2,0.,1.))
 if m.y<WATER+.42 and bed>0.: return color.lerp(Color("c4ad79"),.75)
 var h=Vector2(m.x-HOLLOW.x,m.z-HOLLOW.z).length()
 if h<11.: color=color.lerp(Color("8f7650"),.85)
 elif h<15.: color=color.lerp(Color("8f7650"),.4)
 for spot in [[LOGS,8.5],[CAMP,5.4]]:
  if m.distance_to(spot[0])<spot[1]: color=color.lerp(Color("b2905c"),.8)
 # Dry grass on the high ground, bare stone on the steep sides.
 if Vector2(m.x,m.z).length()<edge:
  color=color.lerp(Color("b6ab62"),smoothstep(5.,11.,m.y)*.7)
  var g=Vector2(height(m+Vector3.RIGHT*2.)-height(m-Vector3.RIGHT*2.),height(m+Vector3.BACK*2.)-height(m-Vector3.BACK*2.)).length()*.25
  color=color.lerp(Color("9a9186"),smoothstep(.42,.56,g))
 return color

func open_ground(p,gap):
 var y=height(p)
 if y<WATER+.35: return false
 if gap<0.: return m_far(p,LOGS)>8. and m_far(p,CAMP)>5. and m_far(p,HOLLOW)>10.
 if m_far(p,FIELD)<15. or m_far(p,LOGS)<12. or m_far(p,CAMP)<9. or m_far(p,HOLLOW)<13. or m_far(p,TOWER)<6. or m_far(p,POND)<13.: return false
 for s in STANDS:
  if m_far(p,s[0])<4.+gap: return false
 for list in [GRAZE,PACKS,BIG]:
  for q in list:
   if Vector2(p.x-q[0],p.z-q[1]).length()<(2.2 if list==GRAZE else 5.): return false
 return true

func m_far(p,at): return Vector2(p.x-at.x,p.z-at.z).length()

func build():
 var L=land()
 var rng=L.rng
 pool(POND,19.,WATER)
 station()
 lookout()
 logging()
 old_camp()
 hollow()
 pond()
 for s in STANDS: deer_stand(s[0],s[1])
 # Woods: solid at the rim, groves inside, thin on the ridge top.
 var made=0
 for i in 4000:
  if made>=430: break
  var r=edge*sqrt(rng.randf())
  var p=Vector3.FORWARD.rotated(Vector3.UP,rng.randf()*TAU)*r
  var grove=.5+.5*sin(p.x*.071+1.3*sin(p.z*.05))*cos(p.z*.063+.8)
  if rng.randf()>maxf(smoothstep(.45,.75,grove)*.85,smoothstep(78.,98.,r)): continue
  if height(p)>6.5 and rng.randf()<.75: continue
  if not L.clear_spot(p,1.9): continue
  var s=rng.randf_range(1.35,2.2)
  # Birch groves break the pines up, thickest by the water.
  var leafy=rng.randf()<smoothstep(48.,18.,m_far(p,POND))*.7+smoothstep(.62,.8,.5+.5*sin(p.x*.043+2.)*sin(p.z*.039))*.55
  if leafy: L.place("birch%d"%rng.randi_range(0,2),p,rng.randf()*TAU,rng.randf_range(1.1,1.7),.2*s,3.4*s)
  elif rng.randf()<.05: L.place("dead",p,rng.randf()*TAU,rng.randf_range(1.1,1.6),.2*s,3.*s)
  else: L.place("pine%d"%rng.randi_range(0,2),p,rng.randf()*TAU,s,.2*s,4.*s)
  made+=1
 for i in 330:
  var turn=rng.randf()*TAU
  var p=Vector3(sin(turn),0,cos(turn))*rng.randf_range(edge+3.,edge+44.)
  L.place("pine%d"%rng.randi_range(0,2),p,rng.randf()*TAU,rng.randf_range(1.7,3.))
 spread("crag",22,2.4,[.8,1.5],1.15,1.5,func(p): return height(p)>3.5 or rng.randf()<.25)
 spread("rock",60,1.4,[.7,1.9],.55,.62,func(_p): return true)
 spread("bush",85,1.,[.8,1.5],0.,1.,func(_p): return true)
 spread("stump",16,1.2,[.8,1.2],.32,.4,func(p): return m_far(p,LOGS)<45.)
 spread("fallen",9,2.6,[.9,1.2],0.,1.,func(_p): return true)
 L.scatter("grass",grass_near,["tuft0","tuft1"],false)

func spread(id,count,gap,size,radius,tall,fits):
 var rng=land().rng
 var made=0
 for i in count*30:
  if made>=count: return
  var p=Vector3.FORWARD.rotated(Vector3.UP,rng.randf()*TAU)*sqrt(rng.randf())*(edge-3.)
  if not fits.call(p) or not land().clear_spot(p,gap): continue
  var s=rng.randf_range(size[0],size[1])
  var name=id if id in ["bush","stump","fallen"] else id+str(rng.randi_range(0,2))
  var n=land().place(name,p,rng.randf()*TAU,s,radius*s,tall*s)
  if id=="fallen":
   land().wall(n,Vector2.ZERO,Vector2(1.9,.25))
   land().block(n.position+Vector3.UP*.25*s,Vector3(3.8,.55,.5)*s,n.rotation.y)
  made+=1

# A solid prop with a box you and the hogs walk around.
func prop(id,p,yaw,size,half_size=null,tall=1.):
 var n=land().place(id,p,yaw,size)
 if half_size!=null:
  land().wall(n,Vector2.ZERO,half_size)
  land().block(n.position+Vector3.UP*tall*.5*size,Vector3(half_size.x*2.,tall,half_size.y*2.)*size,yaw)
 return n

func lamp_post(p,yaw,power=1.6):
 var n=prop("lantern",p,yaw,1.25)
 land().pads.append([Vector2(p.x,p.z),.12])
 land().lights.omni(n.transform*Vector3(-.4,1.8,0),"ffb45c",11.,power)

func station():
 var L=land()
 var home=L.place("ranger",Vector3(14.,0,79),PI*.5-.12,1.5)
 L.wall(home,Vector2(0,.0),Vector2(2.75,1.85))
 L.block(home.transform*Vector3(0,1.2,0),Vector3(5.4,3.2,3.6)*1.5,home.rotation.y)
 for x in [-2.5,2.5]: L.pads.append([Vector2((home.transform*Vector3(x,0,-3.1)).x,(home.transform*Vector3(x,0,-3.1)).z),.16])
 for x in [.95]:
  var pane=home.transform*Vector3(-x,1.4,-1.85)
  L.lights.cone(pane,home.transform*Vector3(-x,-.2,-6.),"ffb861",11.,54.,7.,true)
 L.lights.omni(home.transform*Vector3(.9,2.1,-2.3),"ffb050",6.,1.5)
 camp_fire(Vector3(5.4,0,86))
 for q in [[Vector3(7.8,0,86.8),PI*.5-.2],[Vector3(5.2,0,88.6),.1]]: prop("bench",q[0],q[1],1.15,Vector2(.75,.17),.45)
 prop("table",Vector3(8.6,0,73.6),.4,1.15,Vector2(.8,.95),.8)
 lamp_post(Vector3(-3.6,0,74),0.)
 lamp_post(Vector3(3.6,0,92),PI)
 prop("sign",Vector3(2.4,0,65.5),.5,1.2)
 for i in 3: prop("crate",Vector3(15.+.95*i,0,87.5+.3*i),.2*i,1.05,Vector2(.38,.38),.7)
 prop("barrel",Vector3(18.2,0,86.6),0.,1.05,Vector2(.3,.3),.9)
 prop("logs",Vector3(15.6,0,70.4),.2,1.25,Vector2(.7,.5),.8)
 for i in 7:
  if i in [3]: continue
  fence(Vector3(-13.5,0,74.+i*2.7),PI*.5)
 for i in 4: fence(Vector3(4.6+i*2.7,0,68.6),0.)

func fence(p,yaw): prop("fence",p,yaw,1.05,Vector2(1.3,.08),1.)

func camp_fire(p):
 var L=land()
 L.place("fire",p,0.,1.)
 L.pads.append([Vector2(p.x,p.z),.8])
 L.flame=L.off(L.piece("flame",ctx.world))
 L.flame.position=Vector3(p.x,height(p)+.06,p.z)
 L.fire_light=L.lights.hearth(L.flame.position+Vector3.UP*.7)

func lookout():
 var L=land()
 var n=L.place("lookout",TOWER,.18,1.)
 for x in [-1,1]:
  for z in [-1,1]:
   var foot=n.transform*Vector3(x*2.25,0,z*2.25)
   L.pads.append([Vector2(foot.x,foot.z),.2])
   L.block(foot+Vector3.UP*4.5,Vector3(.36,9.,.36),.18)
 L.block(n.transform*Vector3(0,9.1,0),Vector3(4.6,.2,4.6),.18)
 L.block(n.transform*Vector3(0,9.75,0),Vector3(3.1,1.1,3.1),.18)
 L.lights.omni(n.transform*Vector3(0,10.7,0),"ffc46a",16.,2.4)
 # A walkway runs around the cab. The cab itself is glass and maps.
 var top=n.position.y+9.2
 for q in [[Vector3(0,0,1.9),Vector2(2.2,.33)],[Vector3(0,0,-1.9),Vector2(2.2,.33)],[Vector3(1.9,0,0),Vector2(.33,2.2)],[Vector3(-1.9,0,0),Vector2(.33,2.2)]]: add_deck(n.transform*q[0],.18,q[1],top)
 rungs(n,9.2,2.42)
 ladders.append([n.transform*Vector3(0,0,2.85),n.transform*Vector3(0,9.2,1.95)])

# A steep ladder made of plain sticks.
func rungs(n,tall,z):
 for x in [-.27,.27]: land().lights.stick(n.transform*Vector3(x,-.2,z+.1),n.transform*Vector3(x,tall+.5,z-.05),.04,Color("6d4128"))
 for i in int(tall/.42): land().lights.stick(n.transform*Vector3(-.27,.35+i*.42,z+.09),n.transform*Vector3(.27,.35+i*.42,z+.09),.025,Color("a56a40"))

func deer_stand(p,yaw):
 var L=land()
 var n=L.place("stand",p,yaw,1.)
 for x in [-1,1]:
  for z in [-1,1]:
   var foot=n.transform*Vector3(x*1.1,0,z*1.)
   L.pads.append([Vector2(foot.x,foot.z),.12])
   L.block(foot+Vector3.UP*1.7,Vector3(.2,3.4,.2),yaw)
 L.block(n.transform*Vector3(0,3.44,0),Vector3(2.,.1,2.),yaw)
 add_deck(n.position,yaw,Vector2(.82,.84),n.position.y+3.48)
 ladders.append([n.transform*Vector3(0,0,-1.75),n.transform*Vector3(0,3.48,-.45)])

func logging():
 for q in [[Vector3(-3.5,0,-4.),.2],[Vector3(2.6,0,-5.),-.1],[Vector3(6.4,0,1.5),1.5]]: prop("logpile",LOGS+q[0],q[1],1.25,Vector2(1.15,1.75),1.25)
 prop("sawbuck",LOGS+Vector3(-2.5,0,3.5),.8,1.1,Vector2(.5,.9),1.)
 prop("table",LOGS+Vector3(3.5,0,6.2),.2,1.1,Vector2(.8,.95),.8)
 for i in 3: prop("barrel",LOGS+Vector3(-7.4+.1*i,0,-.7+.72*i),i,1.05,Vector2(.3,.3),.9)
 for i in 2: prop("crate",LOGS+Vector3(-6.4,0,3.4+i*.95),.15*i,1.1,Vector2(.38,.38),.7)
 lamp_post(LOGS+Vector3(-4.4,0,7.),2.)

func old_camp():
 # Something came through here in the night.
 prop("tent0",CAMP+Vector3(-4.6,0,-1.),1.1,1.2,Vector2(.95,1.2),1.)
 var torn=prop("tent1",CAMP+Vector3(4.4,0,-2.4),-.9,1.2,Vector2(.95,1.2),.7)
 torn.rotation.z=.42
 torn.position.y-=.12
 prop("fire",CAMP+Vector3(0,0,1.),0.,1.,Vector2(.6,.6),.3)
 prop("bench",CAMP+Vector3(-1.9,0,2.6),.9,1.15,Vector2(.75,.17),.45)
 var over=prop("table",CAMP+Vector3(3.4,0,3.6),.5,1.1,Vector2(.6,.95),.8)
 over.rotation.z=1.35
 over.position.y+=.72
 prop("crate",CAMP+Vector3(-6.2,0,3.),.4,1.,Vector2(.38,.38),.7)
 lamp_post(CAMP+Vector3(-3.6,0,5.6),1.,1.2)

func hollow():
 for i in 7:
  var a=i*TAU/7.+.5
  if i==2: continue
  prop("spire" if i%2 else "crag%d"%(i%3),HOLLOW+Vector3(sin(a),0,cos(a))*(14.4+i%3),a*3.,1.2+.18*(i%3),Vector2(.95,.85),4. if i%2 else 1.5)
 for q in [[Vector3(4,0,5),.4,1.6],[Vector3(-6,0,2),2.1,1.9],[Vector3(1.5,0,-7),1.2,1.3]]: prop("bones",HOLLOW+q[0],q[1],q[2])
 for q in [Vector3(-9,0,-6),Vector3(8.5,0,-5)]: prop("dead",HOLLOW+q,q.x,1.6,Vector2(.2,.2),3.)

func pond():
 var L=land()
 var rng=L.rng
 var at=POND+Vector3(14.2,0,5.)
 var way=(POND-at).normalized()
 var yaw=atan2(way.x,way.z)
 var n=L.place("dock",at,yaw,1.)
 n.position=Vector3(at.x,WATER-.06,at.z)+way*1.2
 add_deck(n.position,yaw,Vector2(.95,3.2),n.position.y+.67)
 L.block(n.position+Vector3.UP*.6,Vector3(1.9,.1,6.4),yaw)
 var boat=L.place("canoe",POND+Vector3(9.4,0,11.),.9,1.15)
 boat.rotation.z=.14
 L.wall(boat,Vector2.ZERO,Vector2(.38,1.8))
 for i in 70:
  var a=rng.randf()*TAU
  var p=POND+Vector3(sin(a),0,cos(a))*rng.randf_range(10.,18.)
  var y=height(p)
  if absf(y-WATER)>.28 or p.distance_to(Vector3(n.position.x,0,n.position.z))<4.5: continue
  L.place("reeds",p,rng.randf()*TAU,rng.randf_range(.9,1.5))
 for i in 9:
  var a=rng.randf()*TAU
  var p=POND+Vector3(sin(a),0,cos(a))*rng.randf_range(4.,10.)
  if p.distance_to(Vector3(n.position.x,0,n.position.z))<4.5: continue
  L.place("lily",p,a*3.,rng.randf_range(.9,1.5)).position.y=WATER+.02

func places():
 return [["RANGER STATION",Vector3(12,0,79)],["POND",POND],["LOOKOUT",TOWER],["LOGGING CAMP",LOGS],["OLD CAMP",CAMP],["THE HOLLOW",HOLLOW],["LANDING FIELD",FIELD]]
