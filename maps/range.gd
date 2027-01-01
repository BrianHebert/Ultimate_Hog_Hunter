extends "res://maps/map.gd"

# The training range: a roofed firing line, steel at measured distances, dummies
# that come apart, walkers, a hog lane, the limb board and the day lever.
var plates=[]

func level(_id):
 title="TRAINING RANGE"
 edge=66.
 start=Vector3(0,0,14.5)
 start_yaw=0.
 camp=Vector3(0,0,300)
 camp_size=1.
 board=[Vector3(-12.6,0,12.4),-PI*.5-.35]
 free_guns=true
 switchable=true
 dark=bool(ctx.data.get("low_night",false))
 parked=[[Vector3(25.5,0,14),.3,false],[Vector3(31.5,0,13),.2,true]]
 stroll=[Vector3(9,0,18),Vector3(12,0,19)]
 tip="1-9   GUNS     /     TAB   PARTS     /     T   RESET"
 grass_near=700
 # [kind, x, z, patrol to x, patrol to z, pace]. No patrol means it stands still.
 herd=[["hunter",-3.,-1.,null],["pal",0.,-1.,null],["scout",3.,-1.,null],
  ["pal",-15.,-10.,Vector2(-5.,-10.),1.6],["hunter",6.,-24.,Vector2(6.,-6.),1.8],
  ["forager",9.,-14.,Vector2(17.,-14.),2.6],["forager",17.,-20.,Vector2(9.,-20.),4.4],["pack",9.,-28.,Vector2(18.,-28.),6.]]

func height(p):
 var r=Vector2(p.x,p.z).length()
 var y=.35*sin(p.x*.08)*sin(p.z*.07+1.)*smoothstep(24.,40.,absf(p.x))
 # Earth bank behind the furthest steel.
 y+=5.4*smoothstep(-43.,-51.,p.z)*smoothstep(34.,22.,absf(p.x))
 y+=smoothstep(edge-6.,edge+34.,r)*(12.+6.*sin(atan2(p.x,p.z)*5.))
 return y

func trail(p):
 if absf(p.x)<22. and p.z>8.6 and p.z<21.: return 0.
 return absf(p.z-22.-2.*sin(p.x*.05)) if p.z>17. else 99.

func track_width(): return 1.8

func tint(m,c):
 if absf(m.x)<20. and m.z<8.6 and m.z>-44.:
  c=c.lerp(Color("c9b98a"),.55)
  if fposmod(m.z,10.)<2.: c=c.lerp(Color("e2d6ae"),.6)
 if m.z<=-43. and absf(m.x)<32.: c=c.lerp(Color("b08a5c"),.75)
 return c

func open_ground(p,gap):
 if gap<0.: return absf(p.x)>20.5 or p.z<-45.
 return (absf(p.x)>24. or p.z<-56.) and p.distance_to(Vector3(28,0,13))>10.

func places(): return [["FIRING LINE",Vector3(0,0,12)],["TRUCKS",Vector3(28,0,13)]]

func build():
 var L=land()
 for x in [-7.8,0.,7.8]:
  var roof=L.place("cover",Vector3(x,0,12.6),0.,1.)
  for px in [-3.9,-1.3,1.3,3.9]:
   for pz in [-1.6,1.6]:
    if pz<0 or absf(px)>2.: L.pads.append([Vector2(roof.position.x+px,roof.position.z+pz),.12])
 for x in [-9.4,-6.2,-3.,3.,6.2,9.4]: solid_prop("counter",Vector3(x,0,9.6),PI,Vector2(1.3,.46),1.05)
 for q in [[-11.8,14.6,.3],[-11.2,15.8,.1],[11.9,14.4,.2]]: solid_prop("crate",Vector3(q[0],0,q[1]),q[2],Vector2(.38,.38),.7,1.2)
 for q in [[12.,16.],[12.8,15.6]]: solid_prop("barrel",Vector3(q[0],0,q[1]),0.,Vector2(.3,.3),.9)
 for i in 14:
  for s in [-1,1]: solid_prop("fence",Vector3(20.4*s,0,7.4-i*2.9),PI*.5,Vector2(1.3,.08),1.,1.1)
 # Steel: distance, x, size.
 for q in [[10.,-8.5,.75],[10.,8.6,.75],[20.,-9.5,1.],[20.,-2.4,1.],[20.,3.,.8],[30.,-6.,1.15],[30.,1.,1.],[30.,-14.,1.15],[45.,-10.,1.5],[45.,0.,1.5],[45.,8.,1.2],[45.,15.,1.5]]: steel("target",Vector3(q[1],0,9.-q[0]),q[2],1.8)
 for q in [[15.,-6.,.9],[15.,-17.,1.],[25.,17.,1.1],[35.,5.,1.2],[45.,-18.,1.4]]: steel("bull",Vector3(q[1],0,9.-q[0]),q[2],2.1)
 for d in [10,20,30,45]:
  for s in [-1,1]:
   var text=Label3D.new()
   text.text="%d m"%d
   text.font_size=96
   text.pixel_size=.008
   text.outline_size=10
   text.modulate=Color("fff3d2")
   ctx.world.add_child(text)
   text.position=Vector3(18.9*s,1.5,9.-d)
 var made=0
 for i in 1500:
  if made>=120: break
  var a=L.rng.randf()*TAU
  var p=Vector3(sin(a),0,cos(a))*L.rng.randf_range(24.,edge)
  if L.rng.randf()>smoothstep(26.,60.,p.length()) or not L.clear_spot(p,1.9): continue
  var s=L.rng.randf_range(1.4,2.3)
  L.place("pine%d"%L.rng.randi_range(0,2) if i%5 else "birch%d"%(i%3),p,a*7.,s,.2*s,4.*s)
  made+=1
 for i in 170:
  var a=L.rng.randf()*TAU
  L.place("pine%d"%(i%3),Vector3(sin(a),0,cos(a))*L.rng.randf_range(edge+3.,edge+34.),a*7.,L.rng.randf_range(1.7,3.))
 for i in 24:
  var a=L.rng.randf()*TAU
  var p=Vector3(sin(a),0,cos(a))*L.rng.randf_range(26.,60.)
  if L.clear_spot(p,1.2): L.place("rock%d"%(i%3),p,a*3.,L.rng.randf_range(.8,1.8),.5,.8)
 L.scatter("grass",grass_near,["tuft0","tuft1"],false)

func solid_prop(id,p,yaw,half_size,tall,size=1.):
 var n=land().place(id,p,yaw,size)
 land().wall(n,Vector2.ZERO,half_size)
 land().block(n.position+Vector3.UP*tall*.5*size,Vector3(half_size.x*2.,tall,half_size.y*2.)*size,yaw)
 return n

func steel(id,p,size,tall):
 var n=land().place(id,p,0.,size)
 land().lights.fixed_part(n)
 n.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
 var b=StaticBody3D.new()
 var c=CollisionShape3D.new()
 c.shape=BoxShape3D.new()
 c.shape.size=(Vector3(1.9,.95,.1) if id=="target" else Vector3(1.05,1.05,.14))*size
 b.add_child(c)
 ctx.world.add_child(b)
 b.position=n.position+Vector3(0,(.85 if id=="target" else 1.5)*size,.05)
 b.collision_layer=1|land().SHOT
 b.set_meta("steel",plates.size())
 plates.append({"n":n,"swing":0.,"rate":0.,"far":9.-p.z})

# A round stopped on something solid.
func ping(body,at,s):
 if not body.has_meta("steel"): return false
 var t=plates[body.get_meta("steel")]
 t.rate-=clampf(s.power*.035,1.2,6.)
 ctx.sound.hear("gong",at,0.,[1.,.89,1.12][absi(int(at.x))%3])
 ctx.say("STEEL   /   %d m"%roundi(at.distance_to(ctx.origin)),1.)
 land().mark=.16
 for i in 6: land().chip(at,(Vector3.BACK+land().random_unit()).normalized()*randf_range(2.,5.),Color("ffd27a"),.025)
 return true

func tick(dt):
 for t in plates:
  if absf(t.swing)+absf(t.rate)<.002: continue
  t.rate+=(-70.*t.swing-3.2*t.rate)*dt
  t.swing+=t.rate*dt
  t.n.rotation.x=t.swing

# Dummies stand or walk their line. Nobody here is afraid of anything.
func mind(e,dt):
 var row=e.home
 if row.size()<4: return false
 e.fear=0.
 e.alert=0.
 e.wave=0.
 var a=Vector3(row[1],0,row[2])
 if row[3]==null:
  e.v=0.
  e.yaw=rotate_toward(e.yaw,PI,dt*3.)
  e.p=e.p.lerp(Vector3(a.x,height(a),a.z),1.-exp(-dt*4.))
 else:
  var b=Vector3(row[3].x,0,row[3].y)
  var goal=b if e.get("out",true) else a
  if Vector2(e.p.x-goal.x,e.p.z-goal.z).length()<.7: e.out=not e.get("out",true)
  land().steer(e,goal,row[4]*(1. if land().legs_lost(e)==0. else .4),dt,7.)
  e.p+=Vector3(-sin(e.yaw),0,-cos(e.yaw))*e.v*dt
  e.p.y=height(e.p)
 e.beat+=e.v*dt*(4.4 if e.person else [3.9,3.3,1.75][["forager","pack","titan"].find(e.kind)])
 if e.bleed>0.:
  e.hp-=e.bleed*dt
  if e.hp<=0.: land().kill(e,Vector3.ZERO)
 return true

func hud():
 ctx.rect(25,23,250,51,ctx.INK)
 ctx.txt(41,55,title,18,ctx.MINT)
 ctx.rect(745,23,510,51,ctx.INK)
 ctx.txt(761,55,"T   RESET      O   OUTFIT      J   "+("DAY" if dark else "NIGHT")+"      V   VIEW",16,ctx.GOLD)
