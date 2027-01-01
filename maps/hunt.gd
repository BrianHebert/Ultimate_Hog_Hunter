extends "res://maps/map.gd"

# The hunt itself: every hog pays, and when the last one is down a helicopter
# comes for you. It waits on the landing field until you climb in.
const APPROACH=11.
const DEPART=8.5
var field=Vector3.ZERO
var quiet=0.
var stage=""             # "", "coming", "waiting", "leaving"
var clock=0.
var ride
var blades
var pad=Vector3.ZERO
var way_in=0.
var smoke=0.
var look=Vector2.ZERO

# Seats in the open door, for up to four.
var aboard_for=0.
var outcome=""

func died():
 if ctx.party.active: return true
 ctx.sound.own("fail")
 ctx.menu("DOWNED    /    $%d BANKED"%ctx.earned)
 return true

func begin():
 ctx.earned=0

func killed(e):
 if e.person or stage=="leaving": return
 var money=ctx.payout[{"forager":0,"pack":1,"titan":2}[e.kind]]
 wire().pay(money)

func tick(dt):
 if stage!="": fly_ride(dt)
 elif wire().boss() and not wire().fallen() and left()==0:
  quiet+=dt
  if quiet>2.5: call_ride()

func call_ride():
 stage="coming"
 clock=0.
 # Land clear of the truck if it was left on the field.
 pad=field
 for i in 8:
  var ok=true
  for t in land().trucks.trucks: ok=ok and Vector2(t.root.position.x-pad.x,t.root.position.z-pad.z).length()>8.
  if ok: break
  pad=field+Vector3.FORWARD.rotated(Vector3.UP,i*TAU/8.)*9.
 pad.y=height(pad)
 way_in=atan2(field.x-start.x,field.z-start.z)+.6
 make_ride()
 ctx.sound.own("clear")
 wire().tell("ALL CLEAR   /   HELICOPTER INBOUND",5.)
 fly_ride(0.)

func make_ride():
 ride=land().assemble("heli",ctx.world)
 for p in ride.parts.values(): p.mesh.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
 blades=ctx.sound.attach("rotor",ride.root,15.,420.,"Details",1.)

func fly_ride(dt):
 clock+=dt
 ride.parts.rotor.node.rotation.y+=dt*31.
 ride.parts.tail.node.rotation.x+=dt*37.
 var from=Vector3(sin(way_in),0,cos(way_in))
 var hover=.05*sin(ctx.elapsed*1.7)
 var turn=way_in+PI
 match stage:
  "coming":
   var u=clampf(clock/APPROACH,0.,1.)
   # Fast and level, then nose up to brake, then straight down.
   var along=pow(1.-smoothstep(0.,.8,u),1.4)
   var tall=lerpf(34.,9.,smoothstep(0.,.62,u))*(1.-smoothstep(.72,1.,u))
   var nose=-.2*(1.-smoothstep(0.,.35,u))+.2*sin(PI*smoothstep(.35,.8,u))
   ride.root.transform=Transform3D(Basis(Vector3.UP,turn-.5*(1.-smoothstep(.3,.8,u)))*Basis(Vector3.RIGHT,nose),pad-from*0.+from*190.*along+Vector3.UP*(tall+.1+hover*(1.-u)))
   if u>=1. and wire().boss():
    stage="waiting"
    clock=0.
    ctx.sound.hear("crash_small",pad,-2.,.8)
    block_ride()
  "waiting":
   ride.root.transform=Transform3D(Basis(Vector3.UP,turn),pad+Vector3.UP*(.1+hover*.2))
   if wire().boss() and ctx.party.active:
    # Off once everybody who can walk is in, or when waiting gets too long.
    var list=wire().hunters().filter(func(h): return h.aboard or not h.down)
    var inside=list.filter(func(h): return h.aboard).size()
    aboard_for=aboard_for+dt if inside>0 else 0.
    if inside>0 and (inside==list.size() or aboard_for>20.): take_off()
  "leaving":
   if not blocked_off:
    blocked_off=true
    land().pads.pop_back()
   var u=clampf(clock/DEPART,0.,1.)
   var tall=26.*smoothstep(.06,.95,u)*smoothstep(.06,.95,u)+1.2*smoothstep(0.,.2,u)
   var out=95.*pow(smoothstep(.22,1.25,u),1.6)
   var bank=.8*smoothstep(.15,.9,u)
   var heading=turn+bank
   ride.root.transform=Transform3D(Basis(Vector3.UP,heading)*Basis(Vector3.RIGHT,-.13*smoothstep(.1,.45,u))*Basis(Vector3.BACK,.12*sin(PI*smoothstep(.1,.95,u))),pad+Vector3(-sin(heading),0,-cos(heading))*out+Vector3.UP*(tall+.1))
   if u>=1.:
    var n=ctx.earned
    if not wire().boss(): return
    riding=false
    ctx.sound.own("clear")
    ctx.menu(outcome if outcome!="" else "%s CLEARED    /    $%d BANKED"%[title.replace("BRISTLE ",""),n])
    return
 blades.volume_db=-13. if riding else 1.
 blades.pitch_scale=.95+.1*sin(clock*.4)
 # Orange smoke marks the spot from the moment it is called.
 smoke-=dt
 if smoke<=0. and stage!="leaving":
  smoke=.13
  var at=pad+Vector3(5.2,.1,3.4)
  land().trucks.puff(at,Vector3(randf_range(-.4,.4)+.7,randf_range(2.,3.4),randf_range(-.4,.4)),Color("ff8a2c"),.25,2.1,3.4,.42)
 # Dust under the rotor.
 var low=ride.root.position.y-pad.y
 if low<9. and stage!="waiting" and randf()<dt*26.:
  var a=randf()*TAU
  land().trucks.puff(pad+Vector3(sin(a)*2.5,.2,cos(a)*2.5),Vector3(sin(a),.12,cos(a))*randf_range(5.,9.),Color("d9c9a0"),.3,1.5,.9,.4)

func block_ride():
 # Solid while it stands there: nose, cabin and tail.
 var g=ride.root.global_transform
 land().pads.append([Vector2(g.origin.x,g.origin.z),6.6,Transform3D(Basis(Vector3.UP,ride.root.rotation.y),Vector3(pad.x,0,pad.z)).affine_inverse(),Transform3D(Basis(Vector3.UP,ride.root.rotation.y),Vector3(pad.x,0,pad.z)),Vector2(0,1.9),Vector2(1.15,4.2)])

func can_board():
 return stage=="waiting" and land().down<=0. and land().puppet==null and land().trucks.carried==null and not land().trucks.riding() and Vector2(ctx.origin.x-pad.x,ctx.origin.z-pad.z).length()<4.4

func press(k):
 if riding: return true
 if k==KEY_E and can_board():
  board_ride()
  return true
 return press_ladder(k)

func board_ride():
 riding=true
 if not ctx.party.active: take_off()
 else: ctx.say("ABOARD   /   WAITING FOR THE OTHERS",4.)
 land().kit.tool=""
 land().kit.doing=""
 land().kit.map_open=false
 land().arms.loading=0.
 ctx.ads=0.
 ctx.sound.own("step_metal",3.)
 ctx.sound.own("door_shut",-4.)
 look=Vector2.ZERO
 ctx.yaw=0.
 ctx.pitch=0.

var blocked_off=false
func take_off():
 stage="leaving"
 clock=0.

func snapshot(): return [stage,clock,pad,way_in]

func receive(s):
 if s[0]!="" and ride==null:
  pad=s[2]
  way_in=s[3]
  make_ride()
 if s[0]=="waiting" and stage!="waiting":
  stage=s[0]
  fly_ride(0.)
  block_ride()
 if stage!=s[0] or absf(clock-s[1])>.4: clock=s[1]
 stage=s[0]

# In the open door, feet on the skid, looking out at the valley you cleared.
func carry(dt):
 if not riding: return climb_step(dt)
 var g=ride.root.global_transform
 ctx.yaw=clampf(wrapf(ctx.yaw,-PI,PI),-1.5,1.5)
 ctx.pitch=clampf(ctx.pitch,-1.,.7)
 var shake=Vector3(sin(clock*53.),sin(clock*61.),0)*.004
 ctx.cam.global_transform=g*Transform3D(Basis(Vector3.UP,(-PI*.5+.35 if seat_no()<2 else PI*.5-.35)+ctx.yaw)*Basis(Vector3.RIGHT,ctx.pitch-.22*smoothstep(.1,.5,clock/DEPART if stage=="leaving" else 0.)),Vector3(1.22 if seat_no()<2 else -1.22,1.62,-.35+.8*(seat_no()%2))+shake)
 ctx.cam.fov=lerpf(ctx.cam.fov,74.,1.-exp(-dt*5.))
 ctx.origin=Vector3(ctx.cam.global_position.x,height(ctx.cam.global_position),ctx.cam.global_position.z)
 ctx.speed=Vector3.ZERO
 return true

func seat_no():
 if not ctx.party.active: return 0
 var ids=ctx.party.players.keys()
 ids.sort()
 return maxi(0,ids.find(wire().me()))

func climb_step(dt):
 if climbing<=0.: return false
 climb(dt)
 return true

func hud():
 ctx.rect(25,23,300,51,ctx.INK)
 ctx.txt(41,44,title,16,ctx.MINT)
 ctx.txt(41,64,"HOGS LEFT %d"%left(),14)
 ctx.txt(180,64,"$%d BANKED"%ctx.earned,14,ctx.GOLD)
 if stage!="":
  ride_hud()
  return
 hint_ladder()
 if left()>0 and left()<=3:
  # The last few are easy to lose in the trees.
  for e in land().actors:
   if not e.dead and not e.person: point_at(e.p+Vector3.UP*1.6,"",Color("ffb060"))

func ride_hud():
 if riding:
  ctx.rect(0,0,1280,720,Color(0,0,0,smoothstep(.88,.99,(clock/DEPART if stage=="leaving" else 0.))))
  return
 hint_ladder()
 if can_board(): land().trucks.hint("E   CLIMB ABOARD")
 else: point_at(pad+Vector3.UP*3.,"HELICOPTER" if stage=="waiting" else "LANDING FIELD")

# A small marker on screen, or on the edge of it when the spot is behind you.
func point_at(p,label,color=null):
 if color==null: color=ctx.GOLD
 var l=ctx.cam.global_transform.affine_inverse()*p
 var q=Vector2(640,360)
 if l.z<-.3: q=ctx.cam.unproject_position(p)*Vector2(1280./ctx.ui.size.x,720./ctx.ui.size.y)
 else: q=Vector2(640,360)+Vector2(l.x,maxf(-l.y,.2)).normalized()*900.
 q=q.clamp(Vector2(50,110),Vector2(1230,600))
 ctx.ui.draw_colored_polygon(PackedVector2Array([q+Vector2(0,9),q+Vector2(-7,-3),q+Vector2(0,-9),q+Vector2(7,-3)]),color)
 if label!="": ctx.txt(q.x-80,q.y-16,"%s   %d m"%[label,int(ctx.origin.distance_to(p))],13,color,160,HORIZONTAL_ALIGNMENT_CENTER)
