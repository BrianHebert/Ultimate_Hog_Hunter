extends "res://maps/paved.gd"

# The arena: a container yard small enough that nobody hides for long. Alone
# you fight a crew that keeps coming back. In a lobby it is hunter on hunter.
const GOAL=15
const CREW=5
const DUEL=10
const SPAWNS=[Vector3(-18,0,14),Vector3(18,0,-14),Vector3(-18,0,-14),Vector3(18,0,14),Vector3(0,0,15.5),Vector3(0,0,-15.5)]
# container: colour, x, z, quarter turns, height above ground
const BOXES=[[0,-10,8,0,0],[1,-10,8,0,2.6],[2,10,-8,0,0],[3,10,-8,0,2.6],[1,-9.6,-7.2,1,0],[0,9.6,7.2,1,0],[3,-19.4,3,0,0],[2,19.4,-3,0,0],[0,-2.4,-14,1,0],[1,2.4,14,1,0],[2,0,3.1,1,0],[3,0,-3.1,1,0]]
var kills=0
var deaths=0
var back=[]
var over=0.

func level(_id):
 title="THE YARD"
 edge=60.
 area=Rect2i(-26,-22,52,44)
 streets=[]
 roads=[Rect2(-23,-19,46,38)]
 start=SPAWNS[0]
 start_yaw=-PI*.25-PI*.5+PI*.25
 camp=Vector3(0,0,300)
 camp_size=1.
 respawns=false
 versus=ctx.party.active
 pvp=versus
 parked=[]
 tip="FIRST TO %d KILLS"%(DUEL if versus else GOAL)
 plan()

func bed(p):
 var r=Vector2(p.x,p.z).length()
 return -.12 if absf(p.x)<27. and absf(p.z)<23. else -.4+smoothstep(40.,84.,r)*(9.+4.*sin(atan2(p.x,p.z)*5.))

func height(p): return 0. if absf(p.x)<26. and absf(p.z)<22. else bed(p)
func tint(_m,c): return c

func places(): return [["CRANE",Vector3.ZERO]]

func build():
 pave(Color("a49a8a"),Color("b9ad98"),Color("d9cfba"))
 var lines=[]
 for x in range(-22,23,4): lines.append_array([[x-.06,-18.4,x+.06,-16.6],[x-.06,16.6,x+.06,18.4]])
 lines.append_array([[-23,-.08,-13,.08],[13,-.08,23,.08],[-6.6,-18.8,-6.44,18.8],[6.44,-18.8,6.6,18.8]])
 stripes(lines,Color("e6b957"))
 fence_off(1.)
 for q in BOXES:
  var yaw=q[3]*PI*.5
  var n=land().lights.fixed_part(land().piece("box%d"%q[0],ctx.world))
  n.position=Vector3(q[1],q[4],q[2])
  n.rotation.y=yaw
  land().block(n.position+Vector3.UP*1.3,Vector3(2.5,2.6,6.16),yaw)
  if q[4]==0: land().wall(n,Vector2.ZERO,Vector2(1.25,3.08))
 var crane=land().place("crane",Vector3.ZERO,PI*.5,1.3)
 for x in [-1,1]:
  for z in [-1,1]:
   var foot=crane.transform*Vector3(5.75*x,0,2.5*z)
   land().pads.append([Vector2(foot.x,foot.z),.3])
   land().block(foot+Vector3.UP*2.,Vector3(.5,4.,.5),0.)
 for q in [[-15.6,-3.4,.2],[15.6,3.4,.2+PI],[-4.6,8.6,1.4],[4.6,-8.6,1.4],[-14.6,14.6,.8],[14.6,-14.6,.8],[-6,-.4,0],[6,.4,0]]: street_prop("barrier",q[0],q[1],q[2],Vector2(1.2,.33),1.)
 for q in [[-15,8.4,.4],[15,-8.4,.4+PI]]: street_prop("forklift",q[0],q[1],q[2],Vector2(.62,1.2),1.4)
 for q in [[-4.6,-8.4],[4.6,8.4],[-20.6,-9.6],[20.6,9.6],[-12.4,-16.6],[12.4,16.6]]: street_prop("tyres",q[0],q[1],q[0],Vector2(.36,.36),.8,1.25)
 for q in [[-21.4,10,.1],[21.4,-10,.1],[-21.2,11.6,.5],[21.2,-11.6,.5],[7.4,-14.6,.2],[-7.4,14.6,.2],[-16.4,-9.8,.3],[16.4,9.8,.3]]: street_prop("crate",q[0],q[1],q[2],Vector2(.38,.38),.7,1.6)
 for q in [[-18.6,-16.4],[18.6,16.4],[-19.4,-16.],[19.4,16.]]: street_prop("barrel",q[0],q[1],0.,Vector2(.3,.3),.9,1.15)
 # Sheet metal all the way round, houses and trees beyond it.
 for q in [[0,-19.1,0.,2.9],[0,19.1,0.,2.9],[-23.1,0,PI*.5,2.4],[23.1,0,PI*.5,2.4]]:
  for s in [-1,1]:
   var n=land().lights.fixed_part(land().piece("gate",ctx.world))
   n.scale=Vector3(q[3]*.5,1.12,1.)
   n.rotation.y=q[2]
   n.position=Vector3(q[0],0,q[1])+Vector3(8.*q[3]*.5*s,0,0).rotated(Vector3.UP,q[2])
  land().block(Vector3(q[0],3.,q[1]),Vector3(16*q[3],7.,.6),q[2])
 for i in 90:
  var a=land().rng.randf()*TAU
  var p=Vector3(sin(a),0,cos(a))*land().rng.randf_range(38.,86.)
  if absf(p.x)<30. and absf(p.z)<26.: continue
  land().place("pine%d"%(i%3),p,a*5.,land().rng.randf_range(1.6,2.9))
 for q in [[-34,-9,PI*.5],[-35,6,PI*.5],[34,-4,-PI*.5],[35,10,-PI*.5],[-8,-31,0],[5,-32,0]]: land().place(["flat0","shop4","flat2","shop1","flat1","shop3"][absi(int(q[0]))%6],Vector3(q[0],0,q[1]),q[2],1.)
 for q in [[-22.6,-18.6,.8],[22.6,18.6,.8+PI],[-22.6,18.6,2.3],[22.6,-18.6,-.8]]: street_prop("streetlamp",q[0],q[1],q[2],null,5.,1.3)

func begin():
 ctx.earned=0
 var F=land().foes
 F.survey(area,func(p): return kind(p)==2)
 F.push_in=true
 if not versus:
  for i in CREW: newcomer(i+1)
 # Look into the yard, wherever you start.
 ctx.yaw=atan2(ctx.origin.x,ctx.origin.z)

func newcomer(i):
 var best=SPAWNS[i%SPAWNS.size()]
 if kills+deaths>0:
  var list=SPAWNS.duplicate()
  list.sort_custom(func(a,b): return a.distance_squared_to(ctx.origin)>b.distance_squared_to(ctx.origin))
  best=list[land().rng.randi()%3]
 var c=land().foes.open_cell(best+Vector3(randf_range(-1.5,1.5),0,randf_range(-1.5,1.5)))
 var e=land().foes.add(Vector3(c.x+.5,0,c.y+.5),0,land().rng.randi()%9)
 e.roused=true
 e.last=ctx.origin
 e.stay=randf_range(.3,1.5)

func killed(e):
 if e.kind!="gunman": return
 kills+=1
 back.append(3.)
 if kills>=GOAL:
  over=4.
  ctx.say("YARD CLEARED   /   YOU WIN",4.)

func spawn_point(i): return [SPAWNS[i%SPAWNS.size()],atan2(SPAWNS[i%SPAWNS.size()].x,SPAWNS[i%SPAWNS.size()].z)]

func scored(id,points):
 if points>=DUEL and over<=0.:
  over=4.
  wire().tell("%s WINS"%wire().title(id),4.)

func tick(dt):
 if versus:
  if over>0.:
   over-=dt
   if over<=0.: ctx.menu("THE YARD    /    MATCH OVER")
  return
 if over>0.:
  over-=dt
  for e in land().foes.list: e.awake=e.dead
  if over<=0.: ctx.menu("THE YARD    /    %d TO %d"%[kills,deaths])
  return
 for i in back.size(): back[i]-=dt
 while back and back[0]<=0.:
  back.pop_front()
  newcomer(land().rng.randi())

func died():
 # Up again on the quietest corner.
 deaths+=1
 var best=SPAWNS[0]
 var far=0.
 for s in SPAWNS:
  var near=INF
  for m in wire().mates.values():
   if m.has("view"): near=minf(near,s.distance_to(m.view.origin))
  for e in land().foes.list:
   if not e.dead: near=minf(near,s.distance_to(e.p))
  if near>far:
   far=near
   best=s
 start=best
 start_yaw=atan2(best.x,best.z)
 return false

func left(): return land().foes.alive()

func hud():
 ctx.rect(25,23,300,51,ctx.INK)
 ctx.txt(41,44,title,16,ctx.MINT)
 if versus:
  ctx.txt(41,64,"HUNTER VS HUNTER   /   FIRST TO %d"%DUEL,13,ctx.WHITE)
  return
 ctx.txt(41,64,"YOU  %d"%kills,15,ctx.GOLD)
 ctx.txt(130,64,"CREW  %d"%deaths,15,ctx.WHITE)
 ctx.txt(225,64,"FIRST TO %d"%GOAL,13,ctx.DIM)
