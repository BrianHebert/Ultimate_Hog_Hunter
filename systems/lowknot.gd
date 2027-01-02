extends "res://systems/lowtown.gd"

# Knothole, the town in the trees: ziplines, rope swings, a net, a lift, and after dark
# the Night Hunt. Somebody rings the dinner bell and titans come to ram the trunks.
const HANG=2.25          # from the cable down to the feet
const TITAN_FULL=100.
var ride=null            # what you hang on right now
var lift
var lift_body
var lift_deck
var lift_y=0.
var lift_up=true
var lift_wait=0.
var ropes=[]             # [node, pivot, way out, deck height, how far it swings]
var lines=[]
var flies
var flies2
const GLOWS=["4fe8c8","6fc8f8","b08cf8"]
var crops={}             # part and sort -> the mushrooms that grow there
var fell=0.
var hunt=[0,0,100,0,0]   # on, wave, how well the town holds, titans left, seconds to the next wave
var pack=[]              # the animals of this hunt, host only
var rest=0.
var alone=0.
var paid=0

func _init(session):
 super(session)
 key="knot"
 mine="mega"

func tree(i):
 var q=G.trees[i]
 return Vector3(q[0]-1552.,center.y+q[2],q[1]-2168.)
func spot3(q): return Vector3(q[0]-1552.,center.y+q[1],q[2]-2168.)

func rope(a,b,wide,color):
 var list=[]
 var d=(b-a).normalized()
 var s=d.cross(Vector3.UP if absf(d.y)<.9 else Vector3.RIGHT).normalized()*wide
 var u=s.cross(d).normalized()*wide
 var n_=14
 var dip=a.distance_to(b)*.02 if absf(d.y)<.9 else 0.
 for i in n_:
  var p=a.lerp(b,float(i)/n_)+Vector3.DOWN*dip*sin(PI*i/n_)
  var q=a.lerp(b,float(i+1)/n_)+Vector3.DOWN*dip*sin(PI*(i+1)/n_)
  for e in [s,u]: list.append_array([[p-e,q-e,q+e,color],[p-e,q+e,p+e,color],[p-e,q+e,q-e,color],[p-e,p+e,q+e,color]])
 var m=MeshInstance3D.new()
 m.mesh=land().faces(list)
 m.material_override=land().skin
 m.visibility_range_end=420.
 return m

func things():
 ride=null
 pack=[]
 hunt=[0,0,100,0,0]
 ropes=[]
 lines=[]
 for z in G.zips:
  var a=Vector3(z[0]-1552.,center.y+z[1],z[2]-2168.)
  var b=Vector3(z[3]-1552.,center.y+z[4],z[5]-2168.)
  lines.append([a,b])
  ctx.world.add_child(rope(a+Vector3.UP*(HANG+.45),b+Vector3.UP*HANG,.022,Color("2b2f33")))
  if z[4]<1.:          # the far end stands in the wood on a post of its own
   var n=map().plank(b+Vector3.UP*1.1+(b-a).normalized()*Vector3(1,0,1)*.8,Vector3(.24,3.,.24),Color("7d5c3c"))
   map().bake_node(n)
 for q in G.swings:
  var p=Vector3(q[0]-1552.,center.y+q[1],q[2]-2168.)
  var n=Node3D.new()
  ctx.world.add_child(n)
  n.position=p
  var l=q[1]-q[5]-.35
  var m=rope(Vector3.ZERO,Vector3.DOWN*l,.03,Color("c9b88a"))
  n.add_child(m)
  ropes.append([n,p,Vector3(q[3],0,q[4]).normalized(),center.y+q[5],0.])
 var q=G.lift
 lift=put("kn_lift",Vector3(q[0]-1552.,center.y+q[4],q[1]-2168.),q[2])
 map().add_deck(lift.position,q[2],Vector2(1.65,1.75),lift.position.y)
 lift_deck=map().decks.back()
 lift_y=q[4]
 lift_up=true
 lift_body=AnimatableBody3D.new()
 var c=CollisionShape3D.new()
 c.shape=BoxShape3D.new()
 c.shape.size=Vector3(3.3,.3,3.5)
 c.position.y=-.16
 lift_body.add_child(c)
 lift_body.sync_to_physics=false
 lift_body.collision_layer=1|land().step.SOLID
 ctx.world.add_child(lift_body)
 lift_body.transform=lift.transform
 # The net is a floor that throws you back.
 var net=Vector3(G.net[0]-1552.,center.y+G.net[2]-.55,G.net[1]-2168.)
 for k in 3: map().add_deck(net,k*PI/3.,Vector2(8.9,5.1),net.y)
 var mat=StaticBody3D.new()
 var disc=CollisionShape3D.new()
 disc.shape=CylinderShape3D.new()
 disc.shape.radius=9.3
 disc.shape.height=.2
 mat.add_child(disc)
 mat.collision_layer=1|land().step.SOLID
 ctx.world.add_child(mat)
 mat.position=net-Vector3.UP*.1
 flies=land().lights.specks(110,center+Vector3.UP*2.,Vector3(46,24,46),Color(1.5,2.3,.5),.024,0.,1.1)
 flies2=land().lights.specks(70,center+Vector3.UP*14.,Vector3(40,12,40),Color(.6,2.2,1.9),.026,0.,1.4)
 for f in [flies,flies2]:
  if f is GeometryInstance3D: f.custom_aabb=AABB(center-Vector3(70,10,70),Vector3(140,60,140))

func notice(): pass

# ---------------------------------------------------------------- hanging on and letting go

func hang(): return ride!=null and ride.kind!="fly"
func rig():
 # Where both hands are, for whoever looks at you.
 var side=Vector3(cos(ctx.yaw),0,-sin(ctx.yaw))
 var top=ctx.origin+Vector3.UP*(HANG-.1)-Vector3(sin(ctx.yaw),0,cos(ctx.yaw))*.12
 return [top+side*.2,top-side*.2]

func able():
 var T=land().trucks
 return ride==null and not(T.riding() or T.carried or T.bed or land().haul.hold or land().limbs.carry or land().puppet or land().down>0. or land().looks.open) and ctx.limbs.arms(ctx.lost)>0

func offer():
 if not near or ride!=null: return ""
 if at_lift() and not land().puppet and land().down<=0.: return "lift" if land().haul.hold==null else ""
 if not able(): return ""
 var rungs=map().ladder()
 for l in lines: if within(l[0],1.7) and (rungs.is_empty() or l[0].distance_to(ctx.origin)<rungs[0].distance_to(ctx.origin)): return "zip"
 for r in ropes: if within(r[1]*Vector3(1,0,1)+Vector3.UP*r[3]-r[2]*4.6,1.9): return "swing"
 if within(spot3(G.dinner),2.2): return "dinner"
 return "talk" if facing() else ""

func at_lift():
 var l=lift.global_transform.affine_inverse()*ctx.origin
 if absf(l.x)<1.7 and absf(l.z)<1.8 and absf(l.y)<1.: return true
 # The lever on the deck, or the foot of it.
 var top=center.y+G.lift[4]
 var low=center.y+G.lift[3]
 var flat=Vector2(l.x,l.z)
 return (absf(ctx.origin.y-top)<1. and flat.distance_to(Vector2(2.5,3.4))<1.3) or (ctx.origin.y<low+1.5 and flat.length()<4.)

func press(k):
 if ride!=null:
  if k in [KEY_SPACE,KEY_F]: let_go()
  return k in [KEY_SPACE,KEY_F,KEY_Z,KEY_C,KEY_V] and ride!=null
 if k!=KEY_F: return false
 match offer():
  "lift": call_lift()
  "zip":
   for l in lines:
    if within(l[0],1.7):
     var d=l[1]-l[0]
     ride={"kind":"zip","a":l[0],"b":l[1],"u":0.,"v":2.,"long":d.length(),"way":d.normalized()}
     ctx.yaw=atan2(-d.x,-d.z)
     hands_up()
     ctx.sound.own("gear",2.)
     break
  "swing":
   for r in ropes:
    if within(r[1]*Vector3(1,0,1)+Vector3.UP*r[3]-r[2]*4.6,1.9):
     ride={"kind":"swing","rope":r,"th":-.47,"w":.35,"l":(r[1].y-r[3]-HANG+.2)/cos(.47)}
     ctx.yaw=atan2(-r[2].x,-r[2].z)
     hands_up()
     ctx.sound.own("creak",-2.)
     break
  "dinner":
   if hunt[0]: ctx.say("THEY HEARD YOU THE FIRST TIME",2.)
   elif map().sky()<.99: ctx.say("THE TITANS ONLY COME AFTER DARK",2.5)
   else: wire().ask("map",["dinner",[]])
  "talk":
   var f=facing()
   f.line+=1
   f.says=4.2
   ctx.sound.hear("man_notice",f.e.p+Vector3.UP*1.6,-13.,1.35 if f.extra=="bonnet" or f.name in ["TWIG","WILLA","JUNIPER"] else .95+.02*fposmod(f.long,7.))
  _: return false
 return true

func hands_up():
 land().kit.tool=""
 land().arms.loading=0.
 land().prone=false
 ctx.ads=0.
 ctx.vertical=0.

func call_lift():
 ctx.sound.own("wrench",-3.)
 wire().ask("map",["lift",[]])

func let_go():
 if ride==null or ride.kind=="fly": return
 var v=Vector3.ZERO
 if ride.kind=="zip": v=ride.way*ride.v
 else:
  v=(ride.rope[2]*cos(ride.th)+Vector3.UP*sin(ride.th))*ride.w*ride.l
  v.y=maxf(v.y,0.)+1.6
 ride={"kind":"fly","v":v,"t":0.}
 ctx.sound.own("cloth",3.)

# Runs instead of walking while you hang on something or sail through the air.
func glide(dt):
 if ride==null: return false
 if land().puppet or land().down>0.:
  ride=null
  return false
 match ride.kind:
  "zip":
   var was=ride.u
   ride.v=move_toward(ride.v,8.5-22.*ride.way.y,dt*5.)
   ride.u+=ride.v*dt
   var f=minf(1.,ride.u/ride.long)
   ctx.origin=ride.a.lerp(ride.b,f)+Vector3.UP*(.5*(1.-smoothstep(.0,.06,f))*0.-ride.long*.02*sin(PI*f)+.35*(1.-f))
   if int(was/2.6)!=int(ride.u/2.6): ctx.sound.own("roll_road" if false else "gear",-9.,1.5)
   land().shake=maxf(land().shake,.05)
   if f>=1.:
    ctx.origin=ride.b
    ctx.origin.y=maxf(map().height(ride.b),map().deck(ride.b+Vector3.UP*.5))
    ctx.speed=ride.way*Vector3(1,0,1)*4.
    ride=null
    ctx.sound.own("land")
  "swing":
   var g_=13./ride.l
   ride.w+=-g_*sin(ride.th)*dt-ride.w*.05*dt
   ride.th+=ride.w*dt
   var r=ride.rope
   var d=r[2]*sin(ride.th)-Vector3.UP*cos(ride.th)
   ctx.origin=r[1]+d*ride.l-Vector3.UP*HANG*.92
   r[0].basis=Basis(Vector3.UP,atan2(r[2].x,r[2].z))*Basis(Vector3.RIGHT,-ride.th)
   r[4]=ride.th
  "fly":
   ride.t+=dt
   ride.v.y-=13.*dt
   var want=Vector3.ZERO
   var ahead=Vector3(-sin(ctx.yaw),0,-cos(ctx.yaw))
   if ctx.key(KEY_W): want+=ahead
   if ctx.key(KEY_S): want-=ahead
   if ctx.key(KEY_D): want+=ahead.cross(Vector3.UP)
   if ctx.key(KEY_A): want-=ahead.cross(Vector3.UP)
   ride.v+=want*4.*dt
   var S=land().step
   S.stand=false
   var was=ctx.origin
   var got=S.go(was,ride.v*Vector3(1,0,1)*dt,ride.v.y*dt,ctx.height+.11)
   var p=got[0]
   if p.y<map().soil(p):
    p.y=map().soil(p)
    S.stand=true
   # Walls take the speed out of you.
   var real=(p-was)/maxf(dt,.0001)
   if Vector2(real.x,real.z).length()<Vector2(ride.v.x,ride.v.z).length()*.6:
    ride.v.x=real.x*.5
    ride.v.z=real.z*.5
   if got[1]: ride.v.y=minf(0.,ride.v.y)
   if S.stand and ride.v.y<0.:
    if on_net(p) and ride.v.y<-4.:
     S.stand=false
     ride.v=Vector3(ride.v.x*.3+(G.net[0]-1552.-p.x)*.25,ride.v.y*-.6,ride.v.z*.3+(G.net[1]-2168.-p.z)*.25)
     ctx.sound.own("cloth",5.,.8)
     ctx.sound.own("creak",-4.,1.4)
    else:
     ctx.speed=ride.v*Vector3(1,0,1)*.5
     if ride.v.y<-6.: land().shake=maxf(land().shake,.35)
     ride=null
     ctx.sound.own("land",2.)
   ctx.origin=p
 ctx.vertical=0.
 if ride!=null and ride.kind!="fly": ctx.speed=Vector3.ZERO
 ctx.height=lerpf(ctx.height,1.68,1.-exp(-dt*10.))
 ctx.cam.position=ctx.origin+Vector3.UP*ctx.height
 ctx.cam.rotation=Vector3(ctx.pitch,ctx.yaw,.03*sin(ctx.elapsed*2.) if ride!=null and ride.kind!="fly" else 0.)
 return true

func on_net(p): return Vector2(p.x-G.net[0]+1552.,p.z-G.net[1]+2168.).length()<9.6 and absf(p.y-(center.y+G.net[2]-.55))<.7

func always(dt):
 flies.visible=near and land().lights.turn>.4
 flies2.visible=flies.visible
 lift.visible=near
 var goal=G.lift[4] if lift_up else G.lift[3]
 var old=lift_y
 lift_y=move_toward(lift_y,goal,dt*2.3)
 if lift_y!=old or not near:
  lift.position.y=center.y+lift_y
  lift_deck[2]=lift.position.y
  lift_body.position=lift.position
 if near and lift_y!=old and int(old*.7)!=int(lift_y*.7): ctx.sound.hear("creak",lift.position,-6.,.7)
 # Falling into the net the ordinary way.
 if ride==null:
  if near and fell<-5. and ctx.vertical==0. and on_net(ctx.origin) and land().puppet==null: ride={"kind":"fly","v":Vector3(ctx.speed.x*.6,fell*-.6,ctx.speed.z*.6),"t":0.}; ctx.sound.own("cloth",5.,.8)
  fell=ctx.vertical
 # With a hog on your shoulders there is no hand for the lever: it goes when you stand still.
 if near and land().haul.hold and at_lift() and lift_y==goal and absf(ctx.origin.y-lift.position.y)<.5 and ctx.speed.length()<.3:
  lift_wait+=dt
  if lift_wait>1.2:
   lift_wait=-4.
   call_lift()
 else: lift_wait=minf(0.,lift_wait+dt) if lift_wait<0. else 0.

# Mushrooms, mold and roots for one part of a titan, grown out of its own hide.
func crop(part,name,sort):
 var id=name+str(sort)
 if crops.has(id): return crops[id]
 var r=RandomNumberGenerator.new()
 r.seed=hash(id)
 var list=[]
 var spots=[]
 var sum=0.
 var B=part.box
 for i in range(0,part.tris.size()-2,3):
  var a=part.tris[i]
  var b=part.tris[i+1]
  var c=part.tris[i+2]
  var n=(c-a).cross(b-a)
  var size=n.length()*.5
  if size<.004: continue
  n=n.normalized()
  var mid=(a+b+c)/3.
  # Some hides are wound the other way round.
  if n.dot(mid-B.get_center())<0.: n=-n
  if n.y<-.25: continue
  var w=size*(1.+2.2*maxf(0.,n.y))
  sum+=w
  spots.append([sum,a,b,c,n])
 if spots.is_empty(): return null
 var many={"body":46,"head":15}.get(name,7)
 var glow=Color(GLOWS[sort],.01)
 for k in many*2:
  var want=r.randf()*sum
  var q=spots[spots.size()-1]
  for o in spots:
   if o[0]>=want:
    q=o
    break
  var u=r.randf()
  var v=r.randf()
  if u+v>1.:
   u=1.-u
   v=1.-v
  var at=q[1]+(q[2]-q[1])*u+(q[3]-q[1])*v
  var n=q[4]
  var side=n.cross(Vector3.UP if absf(n.y)<.9 else Vector3.RIGHT).normalized()
  var other=n.cross(side)
  if k>=many:
   # A patch of mold, flat on the skin.
   var wide=r.randf_range(.05,.16)
   var m=6
   for i in m:
    var p=at+n*.012+(side*cos(i*TAU/m)+other*sin(i*TAU/m))*wide*r.randf_range(.7,1.)
    var t=at+n*.012+(side*cos((i+1)*TAU/m)+other*sin((i+1)*TAU/m))*wide*.9
    var tone=Color(glow.darkened(.35),.01)
    list.append([at+n*.016,p,t,tone])
    list.append([at+n*.016,t,p,tone])
   continue
  # Small ones in crowds, now and then a big one on the back.
  var big=r.randf()<.24
  var tall=r.randf_range(.26,.46) if big else r.randf_range(.10,.22)
  if name.begins_with("leg") or name.begins_with("shin"): tall*=.6
  for o in (1 if big else 3):
   var foot=at+(side*r.randf_range(-.13,.13)+other*r.randf_range(-.13,.13) if o else Vector3.ZERO)-n*.03
   var h=tall*(1. if o==0 else r.randf_range(.5,.8))
   var up=(n+Vector3.UP*.55+side*r.randf_range(-.25,.25)).normalized()
   var s_=up.cross(Vector3.FORWARD if absf(up.z)<.8 else Vector3.RIGHT).normalized()
   var t_=up.cross(s_)
   var top=foot+up*h
   var cap=h*r.randf_range(.55,.75)
   var m=8 if big else 6
   for i in m:
    var d0=s_*cos(i*TAU/m)+t_*sin(i*TAU/m)
    var d1=s_*cos((i+1)*TAU/m)+t_*sin((i+1)*TAU/m)
    var c0=Color("cfd8c4",.97).darkened(.06*(i%2))
    for f in [[foot+d0*cap*.26,foot+d1*cap*.26,top+d1*cap*.18,c0],[foot+d0*cap*.26,top+d1*cap*.18,top+d0*cap*.18,c0]]:
     list.append(f)
     list.append([f[0],f[2],f[1],f[3]])
    var rim0=top+d0*cap-up*cap*.12
    var rim1=top+d1*cap-up*cap*.12
    var dome0=top+d0*cap*.62+up*cap*.36
    var dome1=top+d1*cap*.62+up*cap*.36
    var tone=Color(glow.lightened(.05*(i%2)),.01)
    var under=Color(glow.darkened(.45),.01)
    for f in [[rim0,rim1,dome1,tone],[rim0,dome1,dome0,tone],[dome0,dome1,top+up*cap*.55,tone],[rim0,rim1,top,under]]:
     list.append(f)
     list.append([f[0],f[2],f[1],f[3]])
 crops[id]=land().faces(list)
 return crops[id]

func overgrow(e):
 var sort=int(absf(e.home[1]*7.+e.home[2]*3.))%3
 e.grown=sort
 for name in e.parts:
  var part=e.parts[name]
  if part.lost or not (name in ["body","head"] or name.begins_with("leg") or name.begins_with("shin")): continue
  var mesh=crop(part,name,sort)
  if mesh==null: continue
  var n=MeshInstance3D.new()
  n.mesh=mesh
  n.material_override=land().skin
  n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  part.mesh.add_child(n)
 # Cloudy eyes of the same color.
 var H=e.parts.head
 if H.lost: return
 var list=[]
 var B=H.box
 for d in [-1.,1.]:
  var at=Vector3(B.get_center().x+d*B.size.x*.30,B.end.y-B.size.y*.33,B.get_center().z-B.size.z*.05)
  for i in 6:
   var a=Vector3(0,cos(i*TAU/6.),sin(i*TAU/6.))*.11
   var b=Vector3(0,cos((i+1)*TAU/6.),sin((i+1)*TAU/6.))*.11
   for x in [-.09,.09]:
    list.append([at+a,at+b,at+Vector3(x,0,0),Color(Color(GLOWS[sort]).lightened(.5),.01)])
    list.append([at+b,at+a,at+Vector3(x,0,0),Color(Color(GLOWS[sort]).lightened(.5),.01)])
 var n=MeshInstance3D.new()
 n.mesh=land().faces(list)
 n.material_override=land().skin
 H.mesh.add_child(n)

func prowlers(): return land().actors.filter(func(e): return e.kind=="titan" and not e.dead and e.p.distance_to(center)<150.)

func moves(_dt):
 for e in land().actors:
  if e.dead and e.has("grown"):
   e.erase("grown")
   if e.has("flare"): land().flare(e,0.)
 # They slept too long under the mushrooms. Now the mushrooms walk around.
 if hunt[0]:
  for e in prowlers():
   if not e.has("grown"): overgrow(e)
   if not e.has("flare"): land().flare(e,0.)
   if not is_instance_valid(e.flare): continue
   var angry=e.mode in ["windup","rush"]
   e.flare.omni_range=11.
   e.flare.light_color=Color("ff1905") if angry else Color(GLOWS[e.grown])
   if e.mode!="windup": e.flare.light_energy=9.+1.5*sin(ctx.elapsed*2.3+e.p.x)
   e.spore=e.get("spore",0.)-_dt
   if e.spore<=0. and e.p.distance_to(ctx.origin)<70.:
    e.spore=randf_range(.12,.3)
    var at=e.parts.body.mesh.global_transform*e.parts.body.box.get_center()
    land().trucks.puff(at+Vector3(randf_range(-.8,.8),randf_range(.5,1.3),randf_range(-1.,1.)),Vector3(randf_range(-.3,.3),randf_range(.2,.7),randf_range(-.3,.3)),Color(GLOWS[e.grown]),.035,.02,1.8,.9,true)
 for r in ropes:
  if ride!=null and ride.kind=="swing" and ride.rope==r: continue
  r[4]*=exp(-_dt*.35)
  var th=r[4]*cos(ctx.elapsed*1.15)+.03*sin(ctx.elapsed*.9+r[1].x)
  r[0].basis=Basis(Vector3.UP,atan2(r[2].x,r[2].z))*Basis(Vector3.RIGHT,-th)

func hud():
 if ride!=null and ride.kind!="fly": land().trucks.hint("SPACE   LET GO")
 else:
  match offer():
   "lift": land().trucks.hint("F   LIFT "+("DOWN" if lift_up else "UP"))
   "zip": land().trucks.hint("F   RIDE THE ZIPLINE")
   "swing": land().trucks.hint("F   GRAB THE ROPE")
   "dinner": land().trucks.hint("F   RING THE DINNER BELL" if map().sky()>=.99 else "DINNER BELL   /   ONLY AFTER DARK")
   "talk": land().trucks.hint("F   TALK TO "+facing().name)
 if not hunt[0] or not near: return
 if hunt[3] in [1,2]: for e in prowlers(): map().point_at(e.p+Vector3.UP*3.2,"TITAN",ctx.RED)
 ctx.rect(430,20,420,62,ctx.INK)
 ctx.center(46,"NIGHT HUNT   /   ROUND %d"%hunt[1] if hunt[1]>0 else "NIGHT HUNT",19,ctx.GOLD)
 ctx.center(66,("NEXT ROUND IN %d"%hunt[4]) if hunt[4]>0 else "%d LEFT"%hunt[3],14,ctx.WHITE)
 ctx.rect(450,73,380.,4,ctx.DIM)
 ctx.rect(450,73,380.*hunt[2]/100.,4,ctx.MINT if hunt[2]>50 else (ctx.GOLD if hunt[2]>25 else ctx.RED))

# ---------------------------------------------------------------- told around

func asked(what):
 match what:
  "lift":
   var up=not lift_up
   wire().spread("town",["lift",int(up)])
   heard("lift",int(up))
  "dinner":
   if hunt[0] or map().sky()<.99: return
   hunt=[1,0,100,0,10]
   rest=10.
   alone=0.
   paid=0
   pack=[]
   wire().spread("town",["dinner",0])
   heard("dinner",0)
   wire().spread("map",[map().snapshot(),ctx.earned])
   wire().tell("DINNER BELL   /   GET UP IN THE TREES",4.)

func heard(what,a):
 match what:
  "lift": lift_up=bool(a)
  "dinner":
   for i in 5: ctx.sound.later(i*.38,func(): ctx.sound.hear("gong" if false else "hit_metal",spot3(G.dinner)+Vector3.UP*2.,9.,1.5,4.))
   for f in folk:
    if f.e and is_instance_valid(f.e.root) and f.e.root.visible and f.extra!="rag": f.says=5.; f.shout="THEY'RE COMING!" if int(f.long)%2 else "HOLD ON TO SOMETHING!"
  "ram": rammed(a)

func state(): return hunt+[int(lift_up)]
func receive(s):
 hunt=s.slice(0,5)
 if s.size()>5: lift_up=bool(s[5])

# A titan went head first into a trunk. Whoever stands up there feels it.
func rammed(a):
 var i=a%100
 var hard=a>=100
 var t=tree(i)
 var foot=Vector3(t.x,map().soil(t),t.z)
 ctx.sound.hear("tree_ram",foot+Vector3.UP,6.,1.,3.)
 if not near: return
 var d=Vector2(ctx.origin.x-t.x,ctx.origin.z-t.z).length()
 var up=ctx.origin.y>center.y+4.
 if up and d<(15. if i==0 else 11.5):
  land().shake=1.1
  if ride==null:
   var way=Vector3(ctx.origin.x-t.x,0,ctx.origin.z-t.z).normalized().rotated(Vector3.UP,randf_range(-.9,.9))
   land().shove=way*(7.5 if hard else 4.)
   ctx.vertical=4.6 if hard else 2.2
   if land().prone: land().shove*=.3; ctx.vertical=1.
  ctx.sound.own("creak",4.,.7)
 elif up and d<50.: land().shake=maxf(land().shake,.35)
 for k in 16:
  var p=t+Vector3(randf_range(-9,9),randf_range(4.,11.),randf_range(-9,9))
  land().trucks.puff(p,Vector3(randf_range(-.6,.6),-2.2,randf_range(-.6,.6)),Color(["4a7843","6d8450","8a6a3a"][k%3]),.10,.12,2.4,1.)

# ---------------------------------------------------------------- the Night Hunt, run by the host

func watch():
 if not hunt[0]: return
 var close=wire().hunters().filter(func(h): return Vector2(h.p.x-center.x,h.p.z-center.z).length()<150. and not h.down)
 alone=alone+.3 if close.is_empty() else 0.
 var live=pack.filter(func(e): return e in land().actors and not e.dead)
 hunt[3]=live.size()
 if map().sky()<.99: return over_with("SUN'S UP   /   YOU MADE IT THROUGH THE NIGHT",400+100*hunt[1])
 if hunt[2]<=0: return over_with("KNOTHOLE COULDN'T TAKE ANY MORE   /   %d ROUNDS, $%d"%[maxi(0,hunt[1]-1),paid],0)
 if alone>7.: return over_with("NOBODY LEFT UP THERE   /   %d ROUNDS, $%d"%[maxi(0,hunt[1]-1),paid],0)
 # Room for the next ones.
 var dead=pack.filter(func(e): return e in land().actors and e.dead and not e.has("up"))
 if dead.size()>5: wire().vanish([dead[0]])
 if rest>0.:
  rest-=.3
  hunt[4]=maxi(0,ceili(rest))
  if rest<=0.: wave()
 elif live.is_empty():
  var pay=75+75*int(hunt[1])
  paid+=pay
  wire().pay(pay,"ROUND %d HELD   /   +$%d"%[hunt[1],pay])
  hunt[2]=mini(100,hunt[2]+20)
  rest=12.
  hunt[4]=12
 wire().spread("map",[map().snapshot(),ctx.earned])

func wave():
 hunt[1]+=1
 hunt[4]=0
 var w=int(hunt[1])
 var n=mini(9,ceili((.3+.68*w)*(.75+.25*wire().hunters().size())))
 wire().tell("ROUND %d   /   %d TITANS"%[w,n] if n>1 else "ROUND %d   /   A TITAN"%w,3.)
 var from=randf()*TAU
 for i in n:
  var p=null
  for k in 24:
   var a=from+randf_range(-.5,.5)*(1.+w*.4)+k*.26
   var q=center+Vector3(cos(a),0,sin(a))*randf_range(88.,112.)
   if map().soil(q)>map().water_level(q)+.3 and map().steepness(q).length()<.55:
    p=q
    break
  if p==null: continue
  var e=land().add(["titan",p.x,p.z])
  e.hunted=true
  e.hp*=.62+.06*w
  e.max=e.hp
  e.tree=pick(e)
  e.mode="stalk"
  pack.append(e)
 hunt[3]=n

# Most of them go for a tree with somebody in it.
func pick(e):
 var list=[]
 for h in wire().hunters():
  if h.down or h.p.y<center.y+4.: continue
  for i in G.trees.size(): if Vector2(h.p.x-tree(i).x,h.p.z-tree(i).z).length()<(14.5 if i==0 else 11.): list.append(i)
 if list and randf()<.7: return list[randi()%list.size()]
 var best=0
 var far=INF
 for i in G.trees.size():
  var d=tree(i).distance_to(e.p)*randf_range(.7,1.3)
  if d<far:
   far=d
   best=i
 return best

func mind(e,dt):
 if not e.get("hunted",false): return false
 # Anybody down on the ground is easier than a tree.
 for h in wire().hunters():
  if h.down or absf(h.p.y-e.p.y)>3.5 or Vector2(h.p.x-e.p.x,h.p.z-e.p.z).length()>42.: continue
  e.alert=6.
  if e.mode=="recover" and e.left>1.: e.left=.5
  return false
 var L=land()
 var t=tree(e.tree)
 var to=(t-e.p)*Vector3(1,0,1)
 var gap=to.length()
 var stumps=L.legs_lost(e)
 var limp=[1.,.62,.3,.2,.15][mini(4,ceili(stumps))]
 var facing=Vector3(-sin(e.yaw),0,-cos(e.yaw))
 var reach=8.6 if e.tree==0 else 5.4
 e.left-=dt
 e.bite=maxf(0.,e.bite-dt)
 e.lunge=maxf(0.,e.lunge-dt)
 match e.mode:
  "stun":
   e.v=0.
   if e.left<=0.:
    e.mode="recover"
    e.left=2.6
    e.goal=e.p-to.normalized().rotated(Vector3.UP,randf_range(-.7,.7))*15.
  "recover":
   L.steer(e,e.goal,6.*limp,dt,3.5)
   if e.left<=0.:
    e.mode="stalk"
    e.tree=pick(e)
  "windup":
   e.v=0.
   e.yaw=rotate_toward(e.yaw,atan2(-to.x,-to.z),4.*dt)
   e.puff-=dt
   if e.puff<=0.:
    e.puff=.105
    L.snort(e)
   if e.left<=0.:
    e.mode="rush"
    e.left=2.2
    e.dir=atan2(-to.x,-to.z)
    L.flare(e,0.)
  "rush":
   e.yaw=e.dir
   e.v=L.titan_pace(e)*maxf(.5,limp)
   if gap<reach+.4:
    var hard=randf()<.4
    wire().spread("town",["ram",e.tree+(100 if hard else 0)])
    heard("ram",e.tree+(100 if hard else 0))
    hunt[2]=maxi(0,hunt[2]-(4 if hard else 2))
    L.daze(e)
   elif e.left<=0.: e.mode="stalk"
  _:
   e.mode="stalk"
   L.steer(e,t,8.*limp,dt,4.)
   if gap<reach+9. and gap>reach+2. and facing.dot(to.normalized())>.85:
    e.mode="windup"
    e.left=.6
    e.puff=.1
   elif gap<=reach+2.:
    e.mode="recover"
    e.left=2.
    e.goal=e.p-to.normalized()*14.
 facing=Vector3(-sin(e.yaw),0,-cos(e.yaw))
 e.push=e.push.move_toward(Vector3.ZERO,dt*14.)
 var next=e.p+(facing*e.v+e.push)*dt
 for o in L.actors:
  if o==e or o.dead or e.mode=="rush": continue
  var apart=Vector2(next.x-o.p.x,next.z-o.p.z)
  var need=1.35+L.KIND[o.kind][5]
  if apart.length()<need and apart.length()>.01:
   var shift=apart.normalized()*minf(need-apart.length(),dt*3.)
   next+=Vector3(shift.x,0,shift.y)
 next=map().no_climb(e.p,L.slide(next,1.35),2.6)
 if e.mode=="stalk" and next.distance_to(e.p)<e.v*dt*.25 and e.v>2.:
  # Stuck behind something: around it.
  e.mode="recover"
  e.left=1.2
  e.goal=e.p+facing.rotated(Vector3.UP,1.5*e.side)*10.
 e.p=next
 e.p.y=map().hog_floor(e.p)
 e.beat+=e.v*dt*1.75
 if e.bleed>0.:
  e.hp-=e.bleed*dt
  if e.hp<=0.: L.kill(e,Vector3.ZERO)
 return true

func over_with(text,bonus):
 hunt=[0,0,100,0,0]
 var live=pack.filter(func(e): return e in land().actors and not e.dead)
 if live: wire().vanish(live)
 pack=[]
 wire().tell(text,5.)
 if bonus>0: wire().pay(bonus,"NIGHT BONUS   /   +$%d"%bonus)
 wire().spread("map",[map().snapshot(),ctx.earned])

func lost():
 if hunt[0]: over_with("KNOTHOLE IS ON ITS OWN   /   %d ROUNDS, $%d"%[maxi(0,hunt[1]-1),paid],0)
func ping(_body): return false
func marked(_e): pass
