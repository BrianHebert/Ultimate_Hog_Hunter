extends "res://maps/map.gd"

# The little meadow every new thing gets tried out in.
func level(_id):
 title="TEST MEADOW"
 board=[Vector3(-5.2,0,10.6),-2.27]
 parked=[[Vector3(-7.6,0,3.6),.55,false],[Vector3(-13.6,0,1.4),.35,true]]
 free_guns=true
 switchable=true
 dark=bool(ctx.data.get("low_night",false))
 herd=[["forager",-9.,3.],["forager",-12.,-3.],["forager",13.,-7.],["forager",18.,9.],["forager",-19.,14.],
 ["pack",-7.,-32.],["pack",-11.,-35.],["pack",-3.,-36.],["titan",24.,-36.],
 ["hunter",2.4,1.4],["pal",6.8,2.],["scout",-1.5,7.]]
 stroll=[Vector3(2.6,0,1.6),Vector3(6.6,0,1.9),Vector3(6.4,0,6.2),Vector3(1.5,0,6.5),Vector3(-3.5,0,4.),Vector3(-2.,0,10.),Vector3(4.,0,11.),Vector3(-6.,0,8.),Vector3(9.5,0,8.5)]

func height(p):
 var r=Vector2(p.x,p.z).length()
 var y=.55*sin(p.x*.083+1.)*cos(p.z*.071)+.4*sin(p.z*.105+p.x*.04)
 # Level ground under the camp, rolling meadow past it, then a ring of hills.
 y*=smoothstep(12.,30.,Vector2(p.x-2.,p.z-3.).length())
 var rise=smoothstep(52.,96.,r)
 return y+rise*(11.+6.*sin(atan2(p.x,p.z)*5.)+3.5*sin(atan2(p.x,p.z)*11.+2.))

func trail(p):
 # Track from the south past the camp and up to the far meadow.
 return absf(p.x-(-3.+4.*sin(p.z*.075+.6)))

func open_ground(p,gap):
 return gap<0. or Vector2(p.x+10.6,p.z-2.5).length()>=9.

func build():
 forest()
 campfire()

func forest():
 var made=0
 for i in 900:
  if made>=95: break
  var r=edge*sqrt(land().rng.randf_range(.05,1.12))
  var p=Vector3.FORWARD.rotated(Vector3.UP,land().rng.randf()*TAU)*r
  # Thick at the edge, open in the middle so there is room to shoot.
  if land().rng.randf()>smoothstep(14.,48.,r)+.06: continue
  if not land().clear_spot(p,1.9): continue
  var s=land().rng.randf_range(1.35,2.1)
  land().place("pine%d"%land().rng.randi_range(0,2),p,land().rng.randf()*TAU,s,.2*s,4.*s)
  made+=1
 for i in 150:
  var turn=land().rng.randf()*TAU
  var p=Vector3(sin(turn),0,cos(turn))*land().rng.randf_range(58.,92.)
  land().place("pine%d"%land().rng.randi_range(0,2),p,land().rng.randf()*TAU,land().rng.randf_range(1.6,2.8))
 made=0
 for i in 200:
  if made>=20: break
  var p=Vector3(land().rng.randf_range(-44.,44.),0,land().rng.randf_range(-44.,44.))
  if not land().clear_spot(p,1.4): continue
  var s=land().rng.randf_range(.7,1.9)
  land().place("rock%d"%land().rng.randi_range(0,2),p,land().rng.randf()*TAU,s,.55*s,.62*s)
  made+=1
 made=0
 for i in 200:
  if made>=26: break
  var p=Vector3(land().rng.randf_range(-46.,46.),0,land().rng.randf_range(-46.,46.))
  if not land().clear_spot(p,1.): continue
  land().place("bush",p,land().rng.randf()*TAU,land().rng.randf_range(.8,1.5))
  made+=1
 land().scatter("grass",620,["tuft0","tuft1"],false)

func campfire():
 # Cabin faces the fire. Its wall blocks match the logs.
 var home=land().place("cabin",Vector3(6.5,0,-5.5),PI-.22,1.62)
 land().lights.cabin(home)
 for q in [[Vector3(0,1.6,0),Vector3(3.8,3.2,2.9)],[Vector3(0,.06,-1.92),Vector3(3.,.12,1.1)]]:
  land().block(home.transform*q[0],q[1]*1.62,home.rotation.y)
 land().wall(home,Vector2(0,.0),Vector2(1.95,1.5))
 for x in [-1.4,1.4]: land().pads.append([Vector2((home.transform*Vector3(x,0,-2.38)).x,(home.transform*Vector3(x,0,-2.38)).z),.14])
 var pit=land().place("fire",camp,0.,1.)
 land().pads.append([Vector2(camp.x,camp.z),.8])
 land().flame=land().off(land().piece("flame",ctx.world))
 land().flame.position=camp+Vector3.UP*.06
 land().fire_light=land().lights.hearth(camp+Vector3.UP*.75)
 for q in [[Vector3(6.9,0,4.1),PI*.5-.2],[Vector3(4.1,0,5.9),.12]]:
  var seat=land().place("bench",q[0],q[1],1.15)
  land().wall(seat,Vector2.ZERO,Vector2(.75,.17))
  land().block(seat.position+Vector3.UP*.25,Vector3(1.7,.55,.4),q[1])
 land().place("logs",Vector3(11.6,0,-3.2),-.3,1.25,.85,1.)
 for i in 5: 
  var rail=land().place("fence",Vector3(-9.5+i*2.75,0,-7.2-.35*i),.127,1.05)
  if i==4: rail.queue_free()
  else:
   land().wall(rail,Vector2.ZERO,Vector2(1.3,.08))
   land().block(rail.position+Vector3.UP*.5,Vector3(2.7,1.,.2),.127)

func hud():
 ctx.rect(25,23,250,51,ctx.INK)
 ctx.txt(41,55,title,18,ctx.MINT)
 ctx.rect(745,23,510,51,ctx.INK)
 ctx.txt(761,55,"T   RESET      O   OUTFIT      J   "+("DAY" if land().board.night() else "NIGHT")+"      V   VIEW",16,ctx.GOLD)
