extends "res://systems/system.gd"

# The player's whole body as somebody else would see it. state() boils the local
# player down to a plain dictionary and pose() stands any figure up from one, so
# a hunter on the far end of a wire could be posed by the same code.
# Everything in pose() works in the figure's own space: ahead is -z, right is +x.
const HOLD=.36            # wrist joint to the middle of the mitt
const REACH=.632          # comfortable arm length, shoulder to mitt
const LEG=.758
const ANKLE=.1
var third=false
var back=0.
var viewed=-1
var shown=false
var rise=0.
var names={}
var e_gap=0.

const Swim=preload("res://systems/lowswim.gd")
func land():
 return ctx.lowland

func arms():
 return ctx.lowland.arms

# ---------------------------------------------------------------- what the player is doing

func state():
 var A=arms()
 var T=land().trucks
 var s=A.SPEC[A.id]
 var k=A.kit()
 var a=smoothstep(0.,1.,ctx.ads)
 # How far the gun has left its resting place: recoil, draw, sprint and reload.
 var line=s.optic.y+.047 if k[3] and A.id!=5 else s.eye[0]
 var deep=(-.33-s.optic.z if k[3]==1 else -.25-s.optic.z) if k[3] and A.id!=5 else s.eye[1]
 if s.left==null: deep=minf(deep,-.4)
 var rest=s.hip.lerp(Vector3(0,-line,deep),a)
 var lean=Vector3(0,.035*(1.-a),0)
 if k[0]:
  var rail=rest+s.laser+Vector3(-.017,0,0)
  lean=Vector3(atan2(-rail.y,25.),atan2(rail.x,25.),0)
 var parts={}
 for name in A.parts:
  if name=="gun": continue
  var n=A.parts[name].node
  parts[name]=[n.transform,n.visible]
 var loose=[]
 var inv=A.e.root.global_transform.affine_inverse()
 for n in A.extra+A.links:
  if n.is_visible_in_tree() or n.visible: loose.append([mesh_key(n.mesh),inv*n.global_transform])
 var seat=T.seat
 var doing=""
 if T.climb>0.: doing="climb"
 elif T.gunner: doing="minigun"
 elif T.feeding>0.: doing="cache"
 elif T.carried: doing="wheel"
 elif seat and T.gun_up>0.: doing="aim"
 elif seat==1: doing="drive"
 elif seat==-1: doing="ride"
 var out={"origin":ctx.origin,"yaw":ctx.yaw,"pitch":ctx.pitch,"velocity":ctx.speed,"vertical":ctx.vertical,"stride":ctx.stride,"height":ctx.height,
  "air":not T.bed and doing=="" and (not land().standing() if land().step.ready() else ctx.origin.y>land().height(ctx.origin)+.07),"flat":T.bed or T.riding(),
  "gun":A.id,"kit":k.duplicate(),"ads":a,"raise":A.raise,"cycle":A.cycle,"loading":(A.total-A.loading)/A.total if A.loading>0. else -1.,"reload":s.kind,"flash":A.flash,
  "sway":[A.e.root.position-rest,A.e.root.rotation-lean],"line":line,"deep":deep,"left":A.reach_l,"right":A.reach_r,"shift":A.reach_shift,"parts":parts,"loose":loose,
  "goggles":ctx.nv.amount(ctx.nv_down,ctx.nv_phase),"flip":land().looks.reaching(),"lost":ctx.lost,"swing":ctx.swing,
  "run":A.sprint>.5,"doing":doing,"lamp":A.lamp_on,"rise":rise,"down":land().down,"peek":land().peek}
 if land().prone and ctx.height<.8 and doing=="": out.prone=true
 # Everybody sees which way you are looking.
 if doing=="" and land().gaze.x!=0.: out.turn=clampf(land().gaze.x,-1.35,1.35)
 place_in_truck(out)
 var K=land().kit
 if doing=="" and land().step.busy():
  out.grab=land().step.palms()
  out.air=true
 elif doing=="" and land().map.home and land().map.swim!=null and land().map.swim.on: land().map.swim.pose(out)
 elif doing=="" and land().map.home and land().map.knot!=null and land().map.knot.hang():
  out.grab=land().map.knot.rig()
  out.air=true
 elif doing=="" and land().map.home and land().map.frost!=null and land().map.frost.busy():
  land().map.frost.pose(out)
 elif doing=="" and land().map.climbing>0.:
  var h=land().map.rungs_at()
  out.grab=[h[0],h[1]]
  out.air=true
 elif land().haul.hold: land().haul.pose(out)
 elif land().limbs.carry and doing=="": land().limbs.pose(out)
 elif ctx.party.wire.helping>0. and doing=="": ctx.party.wire.serum_pose(out)
 elif doing=="" and K.busy() and is_instance_valid(K.node):
  # The first person hold, moved from the eye to where this body's eyes are.
  var eye=Transform3D(Basis(Vector3.UP,ctx.yaw)*Basis(Vector3.RIGHT,clampf(ctx.pitch,-1.1,1.1)),ctx.origin+Vector3.UP*(ctx.height-.08))
  if K.doing=="mine": eye=ctx.cam.global_transform
  out.grab=[eye*K.held[0],eye*K.held[1]]
  out.tool=[K.shown,[eye*K.node.transform,K.item.visible]]
  if K.rocket: out.tool.append([eye*(K.node.transform*K.rocket.transform),K.rocket.visible,"rocket"])
  if K.pin: out.tool.append([eye*(K.node.transform*K.pin.transform),K.pin.visible,"pin"])
 elif land().map.hub or ctx.porch.smith.on():
  # At home the hands are empty and swing along, unless there is a gun on the bench.
  out.calm=true
  out.grip=0.
  var B=ctx.porch.smith
  if B.on() and B.palms: out.grab=B.palms
  else:
   var xf=Transform3D(Basis(Vector3.UP,ctx.yaw),ctx.origin)
   var w=clampf(ctx.speed.length()/5.,0.,1.)
   out.grab=[]
   for d in [1.,-1.]: out.grab.append(xf*Vector3(.4*d,ctx.height-.84+.05*w,-.07-d*sin(ctx.stride)*.27*w))
 return out

func mesh_key(m):
 if names.is_empty():
  for row in land().lib.gear: names[row.mesh]=["gear",row.name]
 return names.get(m,["gear","small"])

# Where the hands and hips go when the truck decides it, in world space.
func place_in_truck(s):
 var T=land().trucks
 match s.doing:
  "drive","ride","aim":
   if s.has("seat"): return
   if s.doing=="aim": s.turn=wrapf(ctx.yaw-T.me.heading,-PI,PI)
   var f=T.me.parts.frame.node.global_transform
   s.seat=f*Transform3D(Basis.IDENTITY,Vector3(-T.seat*.56,.16,-.5)+Vector3(-T.seat*.4,.06,-.05)*T.leaning)*Transform3D(Basis(Vector3.BACK,T.seat*.35*T.leaning),Vector3.ZERO)
   if s.doing=="drive" and is_instance_valid(T.me.parts.steer.node):
    var w=T.me.parts.steer.node.global_transform
    s.grab=[w*Vector3(.185,.045,0),w*Vector3(-.185,.045,0)]
    s.turn=-T.me.steer*.3
  "minigun":
   var g=T.me.guns[T.gunner].e.parts.pivot.node.global_transform
   s.grab=[g*Vector3(.235,-.02,.54),g*Vector3(-.235,-.02,.54)]
   # Stand square behind the grips, whichever way the gun is turned.
   var p=g*Vector3(0,0,1.02)
   s.origin=Vector3(p.x,(T.me.root.global_transform*Vector3(0,T.DECK,0)).y,p.z)
   var way=-g.basis.z
   s.yaw=atan2(-way.x,-way.z)
   s.velocity=Vector3.ZERO
  "cache":
   var A=arms()
   var g=T.me.guns[T.feed_side]
   var f=T.me.parts.frame.node.global_transform
   var can=T.can_at(g).origin
   var focus=can.lerp(g.e.root.transform*(g.e.parts.pivot.node.transform*Vector3(g.side*.36,0,0)),smoothstep(T.SEAT[1],T.DRAG[0],T.feeding))
   var ends=T.feed_hold
   s.grab=[f*ends[0],f*ends[1]]
   s.grip=ends[2]
   s.origin=f*Vector3(clampf(focus.x+g.side*.5,-.86,.86),T.DECK,focus.z)
   var way=f.basis*Vector3(-g.side,0,0)
   s.yaw=atan2(-way.x,-way.z)
   s.velocity=Vector3.ZERO
   s.bend=1.
  "climb":
   var f=T.me.root.global_transform
   var side=signf(T.climb_from.x) if absf(T.climb_from.x)>1.15 else 0.
   var u=1.-T.climb/.6
   var way=(f.basis*((T.climb_to-T.climb_from)*Vector3(1,0,1))).normalized()
   s.yaw=atan2(-way.x,-way.z)
   var rail=T.climb_from.lerp(T.climb_to,.38)
   if side: rail.x=side*1.2
   else: rail.z=3.42
   rail.y=1.62 if side else 1.1
   var span=Vector3(0,0,.2) if side else Vector3(.2,0,0)
   var a=f*(rail+span)
   var b=f*(rail-span)
   var right=Vector3(-way.z,0,way.x)
   if (a-b).dot(right)<0.:
    var c=a
    a=b
    b=c
   s.grab=[a,b]
   s.u=u
  "wheel":
   var b=T.carried[0].loose[T.carried[1]]
   var right=Vector3(cos(s.yaw),0,-sin(s.yaw))
   s.grab=[b.global_position+right*.2,b.global_position-right*.2]

# ---------------------------------------------------------------- joints

# e.parts names go by the drawing, which faced the other way. Ask by side instead.
func limb(e,kind,right):
 return e.parts[kind+("l" if (e.parts[kind+"l"].pivot.x>0.)==right else "r")]

func frame(along,pole):
 var x=along.normalized()
 var z=x.cross(pole)
 if z.length_squared()<1e-6: z=x.cross(Vector3(.31,.2,.93))
 z=z.normalized()
 return Basis(x,z.cross(x),z)

# Two bones from a joint on the torso to a point, elbow or knee toward the pole.
func bend(torso,upper,lower,tip,target,pole,rest_pole):
 var from=torso*upper.rest
 var u=lower.rest
 var a=u.length()
 var b=tip.length()
 var to=target-from
 var d=clampf(to.length(),absf(a-b)+.03,a+b-.002)
 var along=to.normalized() if to.length()>.001 else Vector3.DOWN
 var x=(a*a-b*b+d*d)/(2.*d)
 var side=pole-along*pole.dot(along)
 side=side.normalized() if side.length()>.001 else along.cross(Vector3.RIGHT).normalized()
 var joint=from+along*x+side*sqrt(maxf(0.,a*a-x*x))
 var end=from+along*d
 var top=frame(joint-from,side)*frame(u,rest_pole).inverse()
 var low=frame(end-joint,side)*frame(tip,rest_pole).inverse()
 upper.node.basis=(torso.basis.inverse()*top).orthonormalized()
 lower.node.basis=(top.inverse()*low).orthonormalized()
 return [end,joint,low]

# ---------------------------------------------------------------- the pose

func memory(e,s):
 if not e.has("mem"):
  e.mem={"gait":0.,"feet":[],"hip":.86,"squash":0.,"rate":0.,"air":false,"fall":0.,"twist":-.4,"lean":Vector2.ZERO,"root":s.origin,"hands":[null,null],"run":0.,"busy":0.}
  for i in 2: e.mem.feet.append({"at":Vector3.INF,"yaw":s.yaw,"from":Vector3.ZERO,"turn":s.yaw,"t":1.,"down":true})
 return e.mem

func pose(e,s,dt):
 var m=memory(e,s)
 var sitting=s.doing in ["drive","ride","aim"]
 e.root.global_transform=Transform3D(Basis(Vector3.UP,s.yaw),s.origin) if not sitting else s.seat
 if m.root.distance_to(s.origin)>1.6:
  for f in m.feet: f.at=Vector3.INF
 # Carrying a can across is a walk, even though nobody pressed a key.
 if s.has("bend") and dt>0. and m.root.distance_to(s.origin)<1.: s.velocity=((s.origin-m.root)/dt).limit_length(3.)
 m.root=s.origin
 var gone=[ctx.limbs.missing(s.lost,1),ctx.limbs.missing(s.lost,0)]     # right hand first
 var cut=[ctx.limbs.missing(s.lost,3),ctx.limbs.missing(s.lost,2)]
 var legs=ctx.limbs.legs(s.lost)
 var torso
 if sitting: torso=sit(e,s)
 elif s.has("swim"): torso=Swim.body(self,e,s)
 elif legs==0: torso=crawl(e,s,dt)
 elif s.has("prone"): torso=lie(e,s,dt)
 else: torso=stand(e,s,dt,cut)
 e.parts.body.node.transform=torso
 # The head keeps looking where the player looks, whatever the chest does.
 var head=e.parts.head
 var look=Basis(Vector3.UP,s.get("turn",0.))*Basis(Vector3.RIGHT,clampf(s.pitch*.85,-.9,.75))*Basis(Vector3.BACK,-.16*s.ads*(0. if arms().SPEC[s.gun].left==null else 1.))
 if sitting: look=Basis(Vector3.UP,s.get("turn",0.))*Basis(Vector3.RIGHT,s.pitch*.7 if s.doing=="aim" else 0.)
 if arms_left(s)==0: look=look*Basis(Vector3.RIGHT,-.35*sin(PI*clampf(s.swing/.43,0.,1.)))
 head.node.basis=(torso.basis.inverse()*look).orthonormalized()
 land().looks.hinge(e,s.goggles)
 hold(e,s,dt,torso,gone)

func arms_left(s):
 return ctx.limbs.arms(s.lost)

func floor_under(s,at):
 # Height of the ground below a point, in figure space.
 if s.flat: return 0.
 var y=land().height(at)-s.origin.y
 # On a floor high up the ground below is none of the feet's business.
 return y if absf(y)<.55 or not land().map.home else 0.

func sit(e,s):
 var torso=Transform3D(Basis(Vector3.UP,s.get("turn",0.) if s.doing=="aim" else 0.)*Basis(Vector3.RIGHT,-.05),e.parts.body.rest)
 for right in [true,false]:
  var hip=limb(e,"leg_",right)
  var shin=limb(e,"shin_",right)
  var d=1. if right else -1.
  var made=bend(torso,hip,shin,Vector3(.01*d,-.39,0),torso*hip.rest+Vector3(.05*d,-.22,-.56),Vector3(.12*d,1.,-.35),Vector3.FORWARD)
  seat_boot(e,right,made,Basis(Vector3.RIGHT,.3))
 return torso

func crawl(e,s,_dt):
 var phase=s.stride
 return Transform3D(Basis(Vector3.UP,.16*sin(phase))*Basis(Vector3.RIGHT,-1.49)*Basis(Vector3.BACK,.1*cos(phase)),Vector3(0,.215+.025*cos(phase*2.),.3))

# Flat on the belly, legs out behind. Knees come up in turn to push along.
func lie(e,s,dt):
 var torso=crawl(e,s,dt)
 var v=clampf(Vector2(s.velocity.x,s.velocity.z).length(),0.,1.)
 for right in [true,false]:
  var hip=limb(e,"leg_",right)
  var shin=limb(e,"shin_",right)
  if hip.lost or shin.lost: continue
  var d=1. if right else -1.
  var pull=maxf(0.,sin(s.stride+(0. if right else PI)))*v
  var ankle=torso*hip.rest+Vector3(.1*d+.2*d*pull,.1-(torso*hip.rest).y,.74-.34*pull)
  var made=bend(torso,hip,shin,Vector3(.01*d,-.39,0),ankle,Vector3(d,.15,0),Vector3.FORWARD)
  seat_boot(e,right,made,Basis(Vector3.UP,-.35*d)*Basis(Vector3.RIGHT,-1.25))
 return torso

func stand(e,s,dt,cut):
 var m=e.mem
 var local=Basis(Vector3.UP,-s.yaw)
 var flow=local*(s.velocity*Vector3(1,0,1))
 var v=flow.length()
 var way=flow/v if v>.05 else Vector3.ZERO
 var hop=cut[0]!=cut[1]
 var crouch=clampf((1.68-s.height)/.6,0.,1.2)
 if s.has("bend"):
  # Down to whatever the hands are after.
  var low=minf(s.grab[0].y,s.grab[1].y)-s.origin.y
  m.busy=lerpf(m.busy,clampf(1.05-low,.1,.95),1.-exp(-dt*9.))
  crouch=maxf(crouch,m.busy)
 # Landing pushes the knees down and they spring back.
 if m.air and not s.air: m.rate-=clampf(-m.fall*.42,.6,2.6)
 m.air=s.air
 m.fall=minf(s.vertical,0.) if s.air else 0.
 var steps=maxi(1,ceili(dt/.008))
 for i in steps:
  m.rate+=(-260.*m.squash-19.*m.rate)*dt/steps
  m.squash=clampf(m.squash+m.rate*dt/steps,-.26,.05)
 m.run=lerpf(m.run,smoothstep(4.6,6.2,v),1.-exp(-dt*9.))
 # A step covers more ground the faster it goes. Feet stay put once planted.
 var cycle=lerpf(1.35,3.2,clampf((v-1.)/5.4,0.,1.))
 var stance=clampf(cycle*.42,.5,.82)*lerpf(1.,.8,crouch)*(.8 if way.z>.3 else 1.)
 var hold_part=clampf(stance/cycle,.22,.6)
 if v>.35: m.gait=fposmod(m.gait+v*dt/cycle,1.)
 var hop_u=fposmod(s.stride/TAU,1.)
 var hover=ctx.limbs.flight(s.stride)
 var lifted=hop and hover>0. and hover<1. and not s.air
 var bounce=hover*(1.-hover)*.62 if hop else 0.
 var targets=[]
 for i in 2:
  var d=1. if i==0 else -1.
  var f=m.feet[i]
  var home=Vector3(.135*d if not hop else .03*d,0,(.05 if i==0 else -.07)*(1.-minf(1.,v)))+way*0.
  if s.has("bend"): home=Vector3(.17*d,0,.0)
  var world=Transform3D(Basis(Vector3.UP,s.yaw),s.origin)
  if f.at==Vector3.INF:
   f.at=world*home
   f.yaw=s.yaw
   f.down=true
   f.t=1.
  var lift=0.
  if s.air or s.doing=="climb":
   # Knees come up on the way up and the feet reach for the ground on the way down.
   var tuck=clampf(.5+s.vertical*.09,.1,.85) if s.air else sin(PI*s.u)*1.05
   var at=home+way*(.18*d*minf(1.,v*.3))+Vector3(0,.12+.3*tuck+(.12*d if s.air else 0.),-.1*tuck+.16*(1.-tuck)*(-d))
   f.at=world*at
   f.yaw=s.yaw
   f.down=false
   targets.append([at,s.yaw,false])
   continue
  if hop:
   if lifted:
    if f.down: f.from=f.at
    f.down=false
    f.at=f.from.lerp(world*(home+way*.16),smoothstep(0.,1.,hover))
    lift=bounce*.9
   else: f.down=true
   if (world.affine_inverse()*f.at-home).length()>.42: f.at=world*home
   f.yaw=s.yaw
  elif v>.35:
   var p=fposmod(m.gait+(0. if i==0 else .5),1.)
   if p<hold_part:
    f.down=true
    f.t=1.
   else:
    if f.down:
     f.from=f.at
     f.turn=f.yaw
     f.down=false
    var u=(p-hold_part)/(1.-hold_part)
    var ahead=world*(home+way*stance*.5)
    f.at=f.from.lerp(ahead,smoothstep(0.,1.,u)*.35+u*.65)
    f.yaw=lerp_angle(f.turn,s.yaw,u)
    lift=sin(PI*pow(u,.85))*lerpf(.11,.3,m.run)*lerpf(1.,.7,crouch)
   # Never let a planted foot trail out of reach after a sudden turn.
   var off=world.affine_inverse()*f.at-home
   off.y=0.
   if off.length()>stance*.5+.24: f.at=world*(home+off.limit_length(stance*.5+.24))
  else:
   # Standing: shuffle back under the hips, one foot at a time.
   var off=world.affine_inverse()*f.at-home
   off.y=0.
   var other=m.feet[1-i]
   if f.t>=1. and other.t>=1. and (off.length()>.13 or absf(angle_difference(f.yaw,s.yaw))>.55):
    f.t=0.
    f.from=f.at
    f.turn=f.yaw
   if f.t<1.:
    f.t=minf(1.,f.t+dt*5.2)
    f.at=f.from.lerp(world*home,smoothstep(0.,1.,f.t))
    f.yaw=lerp_angle(f.turn,s.yaw,f.t)
    lift=.09*sin(PI*f.t)
    if off.length()>.6: f.at=world*home
   f.down=f.t>=1.
  var spot=world.affine_inverse()*f.at
  spot.y=floor_under(s,f.at)+lift
  targets.append([spot,f.yaw,true])
 var twist=-.42 if arms().SPEC[s.gun].left!=null else -.12
 if arms_left(s)<2 or s.has("grab"): twist=0.
 twist*=1.-.55*m.run
 if arms_left(s)==1 and ctx.limbs.missing(s.lost,1): twist=.25
 elif arms_left(s)==1: twist=-.25
 # Chest turns a little into a strafe.
 twist-=clampf(way.x,-1.,1.)*.22*minf(1.,v*.4)
 m.twist=lerpf(m.twist,twist,1.-exp(-dt*9.))
 # Hips as high as the legs allow, lower when crouching.
 var hip=.86-.36*crouch-.012*absf(sin(m.gait*TAU))*minf(1.,v)+m.squash
 if s.doing=="climb": hip=.8
 if hop: hip=.83-.05*(1.-clampf(hover*4.,0.,1.))+bounce-.3*crouch
 if not s.air and s.doing!="climb":
  for i in 2:
   if cut[i]: continue
   var gap=targets[i][0]-Basis(Vector3.UP,m.twist)*Vector3(.11 if i==0 else -.11,0,0)-Vector3(0,0,.05*minf(1.,crouch))
   gap.y=0.
   # A trailing foot rolls up onto its toe, which buys the leg some length.
   var ahead=gap.dot(Vector3(-sin(targets[i][1]-s.yaw),0,-cos(targets[i][1]-s.yaw)))
   var roll=clampf((-ahead-.17)*1.9,0.,.75) if m.feet[i].down else 0.
   targets[i].append(roll)
   var prop=ANKLE+.2*sin(roll)
   if m.feet[i].down: hip=minf(hip,targets[i][0].y+prop+sqrt(maxf(.05,LEG*LEG-gap.length_squared())))
 m.hip=lerpf(m.hip,hip,1.-exp(-dt*((60. if hip<m.hip else 24.) if not s.air else 12.)))
 var want=Vector2(clampf(-flow.z*.016+.12*m.run,-.1,.3),clampf(-flow.x*.014,-.09,.09))
 m.lean=m.lean.lerp(want,1.-exp(-dt*8.))
 m.peek=lerpf(m.get("peek",0.),s.get("peek",0.),1.-exp(-dt*16.))
 var butt=sin(PI*clampf(s.swing/.43,0.,1.)) if arms_left(s)==0 else 0.
 var tip=-m.lean.x-.42*minf(1.,crouch)+.3*s.pitch*(1.-crouch*.4)-.55*butt-.75*s.rise-(.2+.55*crouch if s.has("bend") and s.doing!="haul" else 0.)+.7*s.flash
 # Hauling: weight back on the heels, a jerk with every step.
 # Bent over it, or upright with it overhead.
 if s.doing=="haul":
  var want_tip=lerpf(-.42,.24+.07*sin(m.gait*TAU*2.),s.get("strain",0.))
  var mid=local*((s.grab[0]+s.grab[1])*.5-s.origin)
  if mid.y>m.hip+.75: want_tip=.05+.05*sin(m.gait*TAU*2.)+s.get("sag",0.)*(-.35+.12*sin(ctx.elapsed*11.))
  while mid.y<=m.hip+.75 and want_tip>-1.35:
   var shoulder=Vector3(0,m.hip,.05)+Basis(Vector3.RIGHT,want_tip)*Vector3(0,.52,0)
   if shoulder.distance_to(mid)<REACH*.9: break
   want_tip-=.04
  m.haul=lerpf(m.get("haul",want_tip),want_tip,1.-exp(-dt*14.))
  tip=m.haul
 if s.doing=="climb": tip=-.5*sin(PI*s.u)
 var sway=.022*sin(m.gait*TAU)*minf(1.,v)+.05*sin(s.stride)*float(hop)+(.09 if cut[1] else -.09)*float(hop)
 var basis=Basis(Vector3.UP,m.twist)*Basis(Vector3.RIGHT,tip)*Basis(Vector3.BACK,m.lean.y+sway-.44*m.peek)
 # Rotate about the hips, not the belt the drawing pivots on.
 var breathe=.004*sin(ctx.elapsed*1.9)
 var torso=Transform3D(basis,Vector3(.1*m.peek,m.hip+breathe,.05*minf(1.,crouch)+.12*s.rise+(.1*butt))-basis*Vector3(0,-.06,0))
 for i in 2:
  if cut[i]: continue
  step(e,s,torso,i==0,targets[i])
 return torso

# The leg finds the ankle, then the boot lies flat on whatever is under it.
func step(e,s,torso,right,goal):
 var hip=limb(e,"leg_",right)
 var shin=limb(e,"shin_",right)
 var d=1. if right else -1.
 var turn=goal[1]-s.yaw-.12*d
 var toe=Vector3(-sin(turn),0,-cos(turn))
 var roll=goal[3] if goal.size()>3 else 0.
 var slope=0.
 var up=0.
 if goal[2]:
  if not s.flat:
   var world=e.root.global_transform
   var front=floor_under(s,world*(goal[0]+toe*.18))
   var heel=floor_under(s,world*(goal[0]-toe*.11))
   slope=atan2(front-heel,.29)
   var side=toe.cross(Vector3.UP)*.09
   for p in [toe*.18+side,toe*.18-side,-toe*.11+side,-toe*.11-side]: up=maxf(up,floor_under(s,world*(goal[0]+p))-floor_under(s,world*goal[0])-tan(slope)*p.dot(toe))
  # Off the ground the toe hangs while the leg swings through.
  if not e.mem.feet[0 if right else 1].down: roll=.45*clampf((goal[0].y-floor_under(s,e.root.global_transform*goal[0]))/.2,0.,1.)
 else: roll=.35
 var ankle=goal[0]+Vector3.UP*(ANKLE+up+(.2*sin(roll) if goal[2] else 0.))+toe*(.2*(1.-cos(roll)))
 var made=bend(torso,hip,shin,Vector3(.01*d,-.39,0),ankle,toe+Vector3(.08*d,0,0),Vector3.FORWARD)
 seat_boot(e,right,made,Basis(Vector3.UP,turn)*Basis(Vector3.RIGHT,slope-roll))

func seat_boot(e,right,made,sole):
 var i=0 if right else 1
 boots(e)
 var n=e.boots[i]
 if not is_instance_valid(n): return
 var joint=Vector3(.01 if right else -.01,-.39,0)
 n.basis=(made[2].inverse()*sole).orthonormalized()
 n.position=joint-n.basis*joint

# The drawing has shin and boot in one piece. Split them so the ankle can bend.
func boots(e):
 if not e.has("boots"): e.boots=[null,null]
 for i in 2:
  var shin=limb(e,"shin_",i==0)
  if shin.lost or not is_instance_valid(shin.mesh): continue
  if is_instance_valid(e.boots[i]) and shin.mesh.mesh==e.boots[i].get_meta("calf"): continue
  var pair=split(shin.mesh.mesh)
  if not is_instance_valid(e.boots[i]):
   e.boots[i]=MeshInstance3D.new()
   e.boots[i].material_override=shin.mesh.material_override
   e.boots[i].cast_shadow=shin.mesh.cast_shadow
   shin.node.add_child(e.boots[i])
  e.boots[i].mesh=pair[1]
  e.boots[i].set_meta("calf",pair[0])
  shin.mesh.mesh=pair[0]

var halves={}
func split(mesh):
 if halves.has(mesh): return halves[mesh]
 if halves.size()>24: halves.clear()
 var a=mesh.surface_get_arrays(0)
 var bins=[[PackedVector3Array(),PackedVector3Array(),PackedColorArray()],[PackedVector3Array(),PackedVector3Array(),PackedColorArray()]]
 var v=a[Mesh.ARRAY_VERTEX]
 for i in range(0,v.size(),3):
  var bin=bins[1 if maxf(v[i].y,maxf(v[i+1].y,v[i+2].y))<-.284 else 0]
  for j in 3:
   bin[0].append(v[i+j])
   bin[1].append(a[Mesh.ARRAY_NORMAL][i+j])
   bin[2].append(a[Mesh.ARRAY_COLOR][i+j])
 halves[mesh]=[land().build(bins[0][0],bins[0][1],bins[0][2]),land().build(bins[1][0],bins[1][1],bins[1][2])]
 return halves[mesh]

# ---------------------------------------------------------------- gun and hands

func grips(s):
 var q=arms().SPEC[s.gun]
 var right=q.right[1]+Vector3(0,-.036,.006) if q.right[0]=="w" else q.right[1]+arms().DOWN*(q.right[2]+.004)
 var left
 if q.left==null: left=right+Vector3(-.045,-.012,-.012)
 elif s.kit[1] and q.has("fore"): left=q.fore+Vector3.DOWN*.062
 else: left=Vector3(0,q.left[0]-.012,q.left[1])
 return [right,left+s.shift]

func hold(e,s,dt,torso,gone):
 var m=e.mem
 var count=arms_left(s)
 var q=arms().SPEC[s.gun]
 var small=q.left==null
 var stowed=s.has("grab") and s.doing!="ride"
 arm(e,s)
 var gun=e.gun.root
 gun.visible=count>0 and s.doing!="drive" and not s.has("calm")
 var A=[limb(e,"arm_",true),limb(e,"arm_",false)]
 var F=[limb(e,"fore_",true),limb(e,"fore_",false)]
 var tips=[]
 var shoulders=[]
 for i in 2:
  var d=1. if i==0 else -1.
  tips.append(Vector3(.015*d,-HOLD,0))
  shoulders.append(torso*A[i].rest)
 var lefty=count==1 and gone[0]
 var flip=-1. if lefty else 1.
 var aim=Basis(Vector3.RIGHT,clampf(s.pitch,-1.25,1.25))
 if s.doing=="aim": aim=Basis(Vector3.UP,s.get("turn",0.))*aim
 var prone=(ctx.limbs.legs(s.lost)==0 or s.has("prone")) and s.doing==""
 var held
 if stowed:
  # Slung across the back while both hands are needed.
  held=torso*Transform3D(Basis(Vector3.BACK,.75)*Basis(Vector3.UP,PI*.5)*Basis(Vector3.BACK,0),Vector3(.02,.3,.25))
  if small:
   # A pistol hangs at the belt, muzzle down.
   held=torso*Transform3D(Basis(Vector3.RIGHT,-PI*.5),Vector3(.25,.02,.03))
   held.origin-=held.basis*grips(s)[0]
 else:
  var chest=torso*Vector3(0,.46,0)
  var hip=chest+aim*(Vector3(.09*flip,-.06,-.46) if small else Vector3(.13*flip,-.12,-.36))
  if count==1 and not small: hip=chest+aim*Vector3(.2*flip,-.2,-.24)
  var eye=e.parts.body.node.transform*Transform3D(e.parts.head.node.basis,e.parts.head.rest)*Vector3(0,.205,-.12)
  var sights=eye+aim*Vector3((.0 if small else .045)*flip,-s.line,minf(s.deep,-.24))
  var at=hip.lerp(sights,s.ads)
  var turn=Vector3.ZERO
  if prone:
   at=torso*Vector3(.1*flip,.62,0)
   at=Vector3(.13*flip,maxf(.2,at.y+.03),at.z-.12)
  # Sprinting carries the gun across the chest.
  var carry=m.run*(1.-s.ads)*float(s.loading<0.)
  if not small and count==2: turn+=Vector3(-.1,.55,.25)*carry; at+=Vector3(-.03,-.05,.07)*carry
  if s.doing=="ride":
   at=torso*Vector3(.1*flip,.2,-.34)
   turn=Vector3(.75,.35*flip,0)
  var sway=s.sway[0]*Vector3(flip,1,1)
  var tilt=s.sway[1]*Vector3(1,flip,flip)
  sway.z*=1.7
  held=Transform3D(aim*Basis.from_euler(turn+tilt),at+aim*sway)
  # Both hands must be able to stay on it, so the gun gives way, never the arms.
  var g=grips(s)
  var owners=[[0 if not lefty else 1,g[0]]]
  if count==2: owners.append([1,g[1]])
  for pass_no in 5:
   for o in owners:
    var gap=held*o[1]-shoulders[o[0]]
    if gap.length()>REACH: held.origin-=gap.normalized()*(gap.length()-REACH)
    elif gap.length()<.2: held.origin+=(gap.normalized() if gap.length()>.01 else Vector3.FORWARD)*(.2-gap.length())
 gun.transform=held
 e.held=held
 # Targets for each mitt.
 var g=grips(s)
 var aims=[held*g[0],held*g[1]]
 var on=[true,true]
 if s.has("grab"):
  for i in 2: aims[i]=e.root.global_transform.affine_inverse()*s.grab[i]
  on=[s.get("grip",1.)>.5,s.get("grip",1.)>.5]
 elif s.doing!="ride" and count==2:
  aims[0]=aims[0].lerp(outside(torso,held*s.right[0]),s.right[1])
  aims[1]=aims[1].lerp(outside(torso,held*s.left[0]),s.left[1])
  on=[s.right[1]<=0. or s.right[1]>=1.,s.left[1]<=0. or s.left[1]>=1.]
 elif lefty: aims[1]=aims[0]
 if s.flip>0. and count==2 and not s.has("grab"):
  var nvg=e.parts.nvg
  var hand=torso*e.parts.head.node.transform*nvg.node.transform*Vector3(-.17,-.135,-.03)
  aims[1]=aims[1].lerp(hand,s.flip)
  on[1]=s.flip>=1.
 if prone and count==2 and s.loading<0.:
  # The off hand digs in and drags.
  var pull=sin(s.stride)
  aims[1]=Vector3(-.36,.07+.09*maxf(0.,cos(s.stride)),-.62-.2*pull)
  on[1]=false
 e.miss=[0.,0.]
 e.slip=Vector3.ZERO
 for i in 2:
  if gone[i]: continue
  var d=1. if i==0 else -1.
  # Swing a free arm when the other is gone or the gun is one handed.
  if count==1 and not s.has("grab") and (i==0)==lefty: continue
  var pole=Vector3(.75*d,-1.,.45)
  if s.ads>.5 and i==0 and not small: pole=Vector3(1.,-.55,.3)
  if s.flip>0. and i==1: pole=Vector3(-1.,-.5,.2)
  if prone: pole=Vector3(1.2*d,.35,.4)
  if s.doing in ["drive","minigun","aim"]: pole=Vector3(.8*d,-1.,.1)
  var goal=aims[i]
  # A change of job slides the hand over instead of snapping it.
  var made=bend(torso,A[i],F[i],tips[i],goal,pole,Vector3.BACK)
  e.miss[i]=made[0].distance_to(goal) if on[i] else 0.
  # A pocket out of reach: whatever the hand carries stays in the hand.
  if i==1 and count==2 and s.left[1]>.98 and not s.has("grab") and s.flip<=0.:
   e.slip=held.basis.inverse()*(made[0]-held*s.left[0])
   e.miss[i]=0.
  e.hands[i]=made[0]
 mirror(e,s)
 show_tool(e,s,[made_at(e,s,0),made_at(e,s,1)])

# How far the arm fell short, so what it holds stays in the hand.
func made_at(e,s,i):
 if not s.has("grab"): return Vector3.ZERO
 return e.root.global_transform*e.hands[i]-s.grab[i] if e.hands[i]!=null else Vector3.ZERO

func show_tool(e,s,off):
 var want=s.get("tool",null)
 if not e.has("tools"): e.tools=[]
 while e.tools.size()<2:
  var n=MeshInstance3D.new()
  n.material_override=land().skin
  ctx.world.add_child(n)
  n.set_meta("of",e)
  e.tools.append(n)
 for i in 2:
  var n=e.tools[i]
  if not is_instance_valid(n): continue
  n.visible=want!=null and want.size()>i+1 and want[i+1][1] and e.root.is_visible_in_tree()
  if not n.visible: continue
  n.mesh=land().lib[want[0] if i==0 else want[i+1][2]][0].mesh
  n.global_transform=want[i+1][0].translated(off[0])
  n.cast_shadow=e.parts.body.mesh.cast_shadow

# Keep a reaching hand from passing through the belly on the way to a pocket.
func outside(torso,p):
 var q=torso.affine_inverse()*p
 if q.y>.5 or q.y<-.2: return p
 var r=Vector2(q.x/.29,q.z/.24)
 if r.length()>=1.: return p
 r=(r.normalized() if r.length()>.05 else Vector2(-.6,-.8))
 return torso*Vector3(r.x*.29,q.y,r.y*.24)

# The real gun with its attachments, rebuilt only when the choice changes.
func arm(e,s):
 var key=[s.gun]+s.kit
 if e.has("gun") and e.gun.key==key and is_instance_valid(e.gun.root): return
 if e.has("gun") and is_instance_valid(e.gun.root): e.gun.root.queue_free()
 e.gun=build_gun(e.root,s.gun,s.kit)
 e.hands=[Vector3.ZERO,Vector3.ZERO]
 dress_shadow(e)

func build_gun(parent,id,k):
 var g=land().assemble("g%d"%id,parent)
 var q=arms().SPEC[id]
 g.fitted=[[],[],[],[],[],[]]
 var P=g.parts
 g.key=[id]+k
 g.id=id
 for name in ["mag","mag2"]:
  if P.has(name): P[name].node.visible=(name=="mag2")==(k[4]>0)
 if id==5:
  P.mag2.node.visible=k[4]>0
  P.round.node.hide()
 for name in ["iron","iron2"]:
  if P.has(name): P[name].node.visible=k[3]==0
 for name in ["iron","iron2"]:
  if P.has(name): g.fitted[3].append(P[name].node)
 for name in ["mag","mag2"]:
  if P.has(name): g.fitted[4].append(P[name].node)
 var top=P.cover if id==8 else P.gun
 var side=P.barrels if id==6 else P.gun
 var tip=q.tip
 if k[3] and id!=5:
  if id not in [3,8]: g.fitted[3].append(fit("riser",top,q.optic))
  g.fitted[3].append(fit("reflex" if k[3]==1 else "scope",top,q.optic))
 if k[2]:
  g.fitted[2].append(fit("can",P.gun,Vector3(0,q.bore,q.tip+.012)))
  tip-=.125
 if k[0]:
  g.emitter=fit("laser%d"%k[0],side,q.laser)
  g.fitted[0].append(g.emitter)
 if k[1] and q.has("fore"): g.fitted[1].append(fit("grip%d"%k[1],P.gun,q.fore))
 if k[5]:
  var lens=fit("lamp%d"%k[5],side,q.lamp)
  g.fitted[5].append(lens)
  g.lamp=SpotLight3D.new()
  g.lamp.light_color=Color("fff0cf")
  g.lamp.spot_angle=33. if k[5]==1 else 15.
  g.lamp.spot_range=42. if k[5]==1 else 95.
  g.lamp.light_energy=15. if k[5]==1 else 42.
  g.lamp.spot_angle_attenuation=.6
  g.lamp.light_volumetric_fog_energy=3.
  g.lamp.spot_attenuation=.8
  g.lamp.shadow_enabled=true
  g.lamp.position=Vector3(.02,0,-.06)
  g.lamp.hide()
  lens.add_child(g.lamp)
 g.flash=land().off(MeshInstance3D.new())
 g.flash.mesh=land().lib.view.filter(func(r): return r.name=="flash")[0].mesh
 g.flash.material_override=land().skin
 g.root.add_child(g.flash)
 g.flash.position=Vector3(0,q.bore,tip)
 g.flash.scale=Vector3.ONE*(.2 if q.left==null else .3)
 g.flash.hide()
 g.glow=OmniLight3D.new()
 g.glow.light_color=Color("ffb45a")
 g.glow.omni_range=9.
 g.glow.light_energy=0.
 g.root.add_child(g.glow)
 g.glow.position=g.flash.position+Vector3(0,.04,-.18)
 g.muzzle=Vector3(0,q.bore,tip)
 g.loose=[]
 return g

func fit(name,part,at):
 var n=MeshInstance3D.new()
 n.mesh=arms().gear(name)
 n.material_override=land().skin
 part.node.add_child(n)
 n.position=at-part.pivot
 return n

# Slides, bolts, magazines, drums, belts and loose rounds follow the state.
func mirror(e,s):
 var g=e.gun
 for name in s.parts:
  if not g.parts.has(name): continue
  g.parts[name].node.transform=s.parts[name][0]
  g.parts[name].node.visible=s.parts[name][1]
  if name in ["mag","mag2"]: g.parts[name].node.position+=e.get("slip",Vector3.ZERO)*smoothstep(.02,.12,g.parts[name].node.position.distance_to(g.parts[name].rest))
 while g.loose.size()<s.loose.size():
  var n=MeshInstance3D.new()
  n.material_override=land().skin
  g.root.add_child(n)
  n.cast_shadow=g.parts.gun.mesh.cast_shadow
  g.loose.append(n)
 for i in g.loose.size():
  var n=g.loose[i]
  n.visible=i<s.loose.size()
  if not n.visible: continue
  var key=s.loose[i][0]
  n.mesh=arms().gear(key[1])
  n.transform=s.loose[i][1]
 g.flash.visible=s.flash>0. and shown
 g.flash.rotation.z=ctx.elapsed*61.
 g.glow.light_energy=s.flash*70. if shown else 0.
 if g.has("lamp"): g.lamp.visible=s.lamp and shown

# ---------------------------------------------------------------- the local player

func start():
 third=false
 back=0.
 rise=0.
 shown=false
 viewed=-1

func toggle():
 third=not third
 ctx.sound.own("ui_switch",-5.)
 ctx.say("THIRD PERSON" if third else "FIRST PERSON",1.)

var view_off=Vector3.ZERO
func outside_view():
 var T=land().trucks
 return third and land().down<=0. and land().puppet==null and not land().looks.open and not (T.seat and not T.chase)

# Runs once a frame, after the eye is placed and before anything aims with it.
func view(dt):
 if viewed==Engine.get_process_frames(): return
 viewed=Engine.get_process_frames()
 var T=land().trucks
 var on=outside_view() and not T.seat and T.crossing<=0.
 # A scope has to be looked through, so it brings the eye back in.
 var scoped=arms().kit()[3]==2 and not T.gunner and not T.carried
 var want=1. if on else 0.
 back=move_toward(back,want,dt*4.) if on else 0.
 if back<=0.: return
 var near=smoothstep(.35,.9,ctx.ads) if scoped else 0.
 var eye=ctx.cam.global_position
 var a=smoothstep(0.,1.,ctx.ads)*(0. if scoped else 1.)
 var off=Vector3(lerpf(.62,.52,a),lerpf(.2,.1,a),lerpf(2.5,1.35,a))
 if T.gunner: off=Vector3(.75*-T.gunner,.55,2.3)
 var H=land().haul
 view_off=view_off.lerp(H.VIEW[H.hold.e.kind] if H.hold else off,1.-exp(-dt*7.)) if back>=1. else (H.VIEW[H.hold.e.kind] if H.hold else off)
 off=view_off if H.hold or view_off.distance_to(off)>.6 else off
 # Leaning left looks past the other shoulder.
 off.x*=1.-2.*maxf(0.,-land().peek)
 off*=smoothstep(0.,1.,back)*(1.-near)
 var b=ctx.cam.global_basis
 # Out to the side first, then back, so a wall at the shoulder cannot be crossed.
 var p=clear(eye,b*Vector3(off.x,off.y,0),.16)
 p=clear(p,b*Vector3(0,0,off.z),.22)
 if not T.gunner: p.y=maxf(p.y,land().height(p)+.22)
 ctx.cam.global_position=p
 e_gap=p.distance_to(eye)

func clear(from,to,margin):
 var far=to.length()
 if far<.001: return from
 var dir=to/far
 var hit=ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+dir*(far+margin),1|land().SHOT))
 return from+dir*(far if hit.is_empty() else maxf(0.,from.distance_to(hit.position)-margin))

func standing_eye():
 return ctx.origin+Vector3.UP*ctx.height+land().peek_off()

# Is the body itself on screen right now?
func on_screen():
 var T=land().trucks
 if land().puppet or land().down>0. or land().looks.open: return false
 if T.seat: return T.chase
 return third and back>.12 and e_gap>.55

# First person shoots from the eye. In third person the crosshair picks the spot
# and the round leaves the real muzzle for it.
func source(dir):
 var eye=ctx.cam.global_position
 if land().trucks.seat and land().trucks.chase:
  # Out of the window, to wherever the crosshair over the roof is pointing.
  var t=land().trucks
  var tip=t.me.root.global_transform*Vector3(-t.seat*1.3,1.8,-.6)
  var skip=maxf(0.,(tip-eye).dot(dir))+.5
  var spot=eye+dir*(skip+arms().reach(eye+dir*skip,dir,220.))
  return [tip,(spot-tip).normalized()]
 if back<=0. or land().trucks.seat or not third: return [eye,dir]
 var from=standing_eye()
 var skip=maxf(0.,(from-eye).dot(dir))+.35
 var spot=eye+dir*(skip+arms().reach(eye+dir*skip,dir,220.))
 var gun=land().shade.gun
 var tip=gun.root.global_transform*gun.muzzle
 var wall=ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,tip,land().SHOT))
 if wall or (spot-tip).dot(dir)<.4: tip=from
 return [tip,(spot-tip).normalized()]

func dress_shadow(e):
 var kind=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shown or e!=land().shade else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
 for p in e.parts.values():
  if is_instance_valid(p.mesh): p.mesh.cast_shadow=kind
 if e.has("boots"):
  for n in e.boots:
   if is_instance_valid(n): n.cast_shadow=kind
 if e.has("gun") and is_instance_valid(e.gun.root):
  for n in e.gun.root.find_children("*","MeshInstance3D",true,false):
   if n!=e.gun.flash: n.cast_shadow=kind

func tick(dt):
 var e=land().shade
 var T=land().trucks
 rise=maxf(0.,rise-dt*1.7)
 if e==null: return
 var hidden=land().puppet!=null or land().down>0. or land().looks.open or (T.seat and not T.chase)
 e.root.visible=not hidden
 if hidden: return
 var s=state()
 var see=on_screen()
 if see!=shown:
  shown=see
  # Closed wounds are only drawn on a body that can be seen.
  land().looks.dress(e)
  dress_shadow(e)
 # From inside the head the shadow stands a touch further back.
 if not see and s.doing=="": s.origin+=Vector3(sin(s.yaw),0,cos(s.yaw))*.12
 pose(e,s,dt)
 if see and T.carried and not T.seat: hug(e,s,dt)
 if back>0. and third and not T.riding():
  arms().root.visible=false
  land().looks.visor.hide()
  laser(e)
 elif (T.gunner and third) or (T.seat and T.chase): arms().root.visible=false

# A carried wheel sits against the chest when it is seen from outside.
func hug(e,s,_dt):
 var b=land().trucks.carried[0].loose[land().trucks.carried[1]]
 b.global_transform=e.root.global_transform*Transform3D(Basis(Vector3.UP,PI*.5),Vector3(0,1.04-.4*clampf((1.68-s.height)/.6,0.,1.),-.44))
 var right=e.root.global_basis.x
 s.grab=[b.global_position+right*.36,b.global_position-right*.36]
 # The rim is what the hands hold, on either side of the tread.
 pose(e,s,0.)

func laser(e):
 var A=arms()
 A.beam.hide()
 A.dot.hide()
 A.spot=Vector3.ZERO
 if not e.gun.has("emitter") or not e.gun.root.visible or A.raise>.05: return
 var from=e.gun.emitter.global_transform*Vector3(-.017,0,-.038)
 var hit=source(-ctx.cam.global_basis.z)
 var end=hit[0]+hit[1]*A.reach(hit[0],hit[1],120.)
 var gap=from.distance_to(end)
 A.beam.visible=true
 A.beam.mesh.bottom_radius=.0016
 A.beam.mesh.top_radius=.0016+gap*.00085
 A.beam.global_transform=Transform3D(land().aim((end-from).normalized()).scaled_local(Vector3(1.,gap,1.)),(from+end)*.5)
 A.dot.visible=gap<119.
 A.dot.global_transform=Transform3D(Basis().scaled(Vector3.ONE*(.028+ctx.cam.global_position.distance_to(end)*.009)*ctx.cam.fov/74.),end)

# ---------------------------------------------------------------- ragdoll

# Start the tumble from the pose the player was in, gun still in hand.
func hand_over(doll):
 var e=land().shade
 if e==null or not e.has("gun"): return
 if e.root.visible:
  for name in doll.parts:
   if not e.parts[name].lost and not doll.parts[name].lost: doll.parts[name].node.transform=e.parts[name].node.transform
 if ctx.limbs.arms(ctx.lost)==0: return
 var right=not ctx.limbs.missing(ctx.lost,1)
 var fore=limb(doll,"fore_",right)
 var k=arms().kit()
 var g=build_gun(doll.root,arms().id,k)
 mirror({"gun":g},{"parts":state().parts,"loose":[],"flash":0.,"lamp":false})
 # In the fist, barrel along the way a relaxed hand would point it.
 var q={"gun":arms().id,"kit":k,"shift":Vector3.ZERO}
 var tip=Vector3(.015 if right else -.015,-HOLD,0)
 var turn=Basis(Vector3.RIGHT,-.35)
 g.root.reparent(fore.node,false)
 g.root.transform=Transform3D(turn,tip-turn*grips(q)[0])
 # Held properly at that moment? Then exactly as it was held.
 var now=limb(e,"fore_",right).node.global_transform.affine_inverse()*e.gun.root.global_transform
 if e.root.visible and (now*grips(q)[0]).distance_to(tip)<.05: g.root.transform=now
 for n in g.root.find_children("*","MeshInstance3D",true,false):
  if n!=g.flash: n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
 if g.has("lamp"): g.lamp.visible=arms().lamp_on
 doll.gun=g
 doll.fist=[fore,tip,grips(q)[0]]

func weigh(doll):
 if not doll.has("gun"): return
 # A slim box so the gun rests on the ground, light enough not to lever the elbow.
 var body=doll.fist[0].body
 var box=doll.gun.parts.gun.box
 var col=CollisionShape3D.new()
 col.shape=BoxShape3D.new()
 col.shape.size=Vector3(.05,.06,minf(.42,box.size.z*.5))
 body.add_child(col)
 col.transform=body.global_transform.affine_inverse()*doll.gun.root.global_transform*Transform3D(Basis.IDENTITY,Vector3(0,.01,-.1))
 body.mass+=.4
