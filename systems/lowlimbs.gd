extends "res://systems/system.gd"

# Your own lost limbs on the low poly level. The rules (hop, crawl, one handed
# aim, headbutt) are the shared ones in limbs.gd. This file shows them on the low
# poly body and holds the hands-and-feet limits for this level's own systems.
const HEAD=4
const PARTS=["arm_l","arm_r","leg_l","leg_r","head"]
const NEEDS={"cache":2,"gun":2,"lift":2,"fit":2,"gate":1,"flip":1,"cab":0}

const REACH=2.1
const TIME=2.2            # seconds of holding E to put a limb back on
var loose={}              # limb number -> the piece lying in the world
var carry=null            # [whose, which limb] in your hands
var left={}               # limb number -> since when nobody holds it
var work=0.

func land():
 return ctx.lowland

func gone(i):
 return ctx.limbs.missing(ctx.lost,i)

func arms():
 return ctx.limbs.arms(ctx.lost)

func legs():
 return ctx.limbs.legs(ctx.lost)

# The model was drawn facing the other way, so sides go by where a part sits.
func part_name(e,i):
 if i==HEAD: return "head"
 var kind="arm_" if i<2 else "leg_"
 var left=e.parts[kind+"l"].pivot.x<0.
 return kind+("l" if left==(i%2==0) else "r")

# The piece that comes off, cut from a copy of whoever ctx.data is dressed as.
func cut_loose(i,at,yaw,push):
 var e=land().looks.build(ctx.world)
 e.root.position=at
 e.root.rotation.y=yaw
 e.person=true
 e.dead=true
 e.marks=0
 land().looks.hinge(e,float(ctx.nv_down))
 var name=part_name(e,i)
 # Only what is on show goes with the piece: one haircut, not all of them.
 for key in e.parts:
  if not e.parts[key].node.visible:
   e.parts[key].lost=true
   if key!=name and e.parts[key].parent==name: e.parts[key].node.free()
 var side=Vector3(cos(yaw),0,-sin(yaw))*(0. if i==HEAD else (-1. if i%2==0 else 1.))
 land().sever(e,name,(side+push).normalized())
 e.root.queue_free()
 # It stays where it falls until somebody comes for it.
 for row in land().gibs:
  if row[0]==e.parts[name].body: row[1]=-1e6
 return e.parts[name].body

# One that is shot off you while you are already down.
func tear(i,dir):
 var puppet=land().puppet
 var name=part_name(puppet,i)
 if gone(i) or puppet.parts[name].lost: return
 land().sever(puppet,name,dir)
 ctx.lost|=1<<i
 var body=puppet.parts[name].get("body")
 if not is_instance_valid(body): return
 loose[i]=body
 for row in land().gibs:
  if row[0]==body: row[1]=-1e6

func remove(i):
 if gone(i) or land().down>0.: return
 var piece=cut_loose(i,ctx.origin,ctx.yaw,-ctx.cam.global_basis.z*Vector3(.5,0,.5))
 ctx.lost|=1<<i
 ctx.wear[i]=0.
 loose[i]=piece
 if i<HEAD: ctx.say("%s OFF   /   GO GET IT"%ctx.limbs.NAMES[i],3.)
 ctx.sound.own("hit_flesh")
 ctx.sound.hurt_self()
 land().hurt=.4
 changed()
 if i<2:
  land().arms.loading=0.
  land().arms.count=0
  if arms()<2:
   land().trucks.drop()
   land().trucks.release_gun()
 if ctx.limbs.finished(ctx.lost): die()

func restore(i):
 if not gone(i): return
 ctx.lost&=~(1<<i)
 ctx.wear[i]=0.
 if loose.has(i):
  if is_instance_valid(loose[i]): loose[i].queue_free()
  loose.erase(i)
 ctx.sound.own("patch")
 changed()

func clear():
 var had=ctx.lost!=0
 ctx.limbs.clear()
 # Whole again, so nothing of you is lying about any more.
 for b in loose.values():
  if is_instance_valid(b): b.queue_free()
 loose={}
 flying={}
 left={}
 work=0.
 if had: changed()

func changed():
 land().looks.dress(land().shade)
 if land().trucks.rider: land().looks.dress(land().trucks.rider)
 land().arms.settle_mag()

# No head, or nothing left to crawl with. You come back whole.
func die():
 land().wound(999.,Vector3.ZERO)

# Called after a body is dressed: hide what is missing and close the wounds.
func show(e):
 if e.has("stumps"):
  for n in e.stumps:
   if is_instance_valid(n): n.queue_free()
 e.stumps=[]
 for i in 5:
  var name=part_name(e,i)
  var off=gone(i)
  var part=e.parts[name]
  part.node.visible=not off
  for key in e.parts:
   if key==name or e.parts[key].parent==name: e.parts[key].lost=off
  if not off or (e==land().shade and not land().body.shown): continue
  var cut=land().section(part,name)
  var holder=e.parts[part.parent]
  var at=part.node.global_position
  var out=(part.node.global_basis*cut[0]).normalized()
  if i<2: out=(holder.node.global_basis*Vector3(signf(part.pivot.x),-.25,0)).normalized()
  var exit=land().trace_part(holder,at+out*cut[1]*6.,at-out*.05)
  var inv=holder.node.global_transform.affine_inverse()
  land().cap(holder.node,inv*(exit.at if exit else at),(inv.basis*out).normalized(),cut[1],true)
  e.stumps.append(holder.node.get_child(-1))

# Why the missing limbs rule out an action, or nothing when it is fine.
func refuse(a):
 if ctx.lost==0 or a.is_empty(): return ""
 var need=NEEDS.get(a[0],0)
 if arms()<need: return "THAT TAKES TWO HANDS" if need==2 else "NO HANDS"
 if a[0]=="cab" and a[2]==1:
  if arms()==0: return "NO HANDS FOR THE WHEEL"
  if legs()==0: return "NO FEET FOR THE PEDALS"
 return ""

func headbutt():
 if ctx.cd>0.: return
 ctx.cd=ctx.limbs.HEADBUTT_DELAY
 ctx.swing=.43
 ctx.sound.own("swing_big")
 var from=land().body.standing_eye() if land().body.back>0. else ctx.cam.global_position
 var dir=-ctx.cam.global_basis.z
 var best={}
 for e in land().actors+land().rivals():
  var h=land().trace_actor(e,from,from+dir*(ctx.limbs.HEADBUTT_REACH+.55))
  if h and (best.is_empty() or h.d<best.d): best=h
 if best.is_empty(): return
 land().strike(best,{"power":float(ctx.limbs.HEADBUTT_DAMAGE)},dir)
 land().shake=.5

# ---------------------------------------------------------------- picking them up

func wire(): return ctx.party.wire

func able():
 var L=land()
 return L.map!=null and not L.map.hub and L.down<=0. and L.puppet==null and not L.trucks.riding() and L.trucks.carried==null and L.haul.hold==null and L.map.climbing<=0. and not L.map.riding and not L.looks.open

func piece_of(of,i):
 var b=loose.get(i) if of==wire().me() else wire().mates.get(of,{}).get("pieces",{}).get(i)
 return b if is_instance_valid(b) else null

# Who has this one in his hands, or -1. Two at once: the lower number keeps it.
func holder(of,i):
 var best=-1
 if carry and carry[0]==of and carry[1]==i: best=wire().me()
 for id in wire().mates:
  var m=wire().mates[id]
  if m.has("view") and m.view.extra.get("bit")==[of,i] and (best<0 or id<best): best=id
 return best

# Everything lying around: [whose, which, body]
func lying():
 var out=[]
 for i in loose: if is_instance_valid(loose[i]): out.append([wire().me(),i,loose[i]])
 for id in wire().mates:
  var all=wire().mates[id].get("pieces",{})
  for i in all: if is_instance_valid(all[i]): out.append([id,i,all[i]])
 return out

# How far off the middle of the picture something is.
func off_centre(p): return (p-ctx.cam.global_position).angle_to(-ctx.cam.global_basis.z)

# What E would pick up now.
func reach():
 if carry or not able(): return null
 var best=null
 var score=9.
 for q in lying():
  # Your own you can always get hold of, teeth if need be.
  if q[0]!=wire().me() and arms()==0: continue
  if holder(q[0],q[1])>=0: continue
  var d=q[2].global_position-ctx.origin
  var flat=Vector2(d.x,d.z).length()
  if absf(d.y)>2.2 or flat>REACH: continue
  var k=off_centre(q[2].global_position)+flat*.3
  if k<score:
   score=k
   best=q
 # Standing at somebody who is down, the serum goes first unless you look at the limb.
 var body=wire().patient()
 if best and body!=null and off_centre(best[2].global_position)>off_centre(body): return null
 return best

# Whose body the limb in your hands can go back on right now, or null.
func fits():
 if carry==null or not able(): return null
 if carry[0]==wire().me(): return carry[0]
 var m=wire().mates.get(carry[0])
 # Somebody who is dead is put back together the same way, lying there.
 if m==null or not m.has("view") or (m.view.extra.has("rag") and not m.view.extra.has("dead")): return null
 return carry[0] if m.view.origin.distance_to(ctx.origin)<2.4 else null

func press(k):
 if carry:
  if k==KEY_Q:
   throw(Vector3(-sin(ctx.yaw),0,-cos(ctx.yaw))*1.2)
   return true
  return k==KEY_F and (fits()!=null or wire().patient()!=null)
 if k!=KEY_F: return false
 var q=reach()
 if q==null: return false
 carry=[q[0],q[1]]
 work=0.
 wind=-1.
 land().kit.tool=""
 land().arms.loading=0.
 ctx.ads=0.
 ctx.sound.own("cloth",4.)
 return true

# Away with it. The owner's own machine lets it roll.
func throw(v):
 var of=carry[0]
 var i=carry[1]
 var at=mine(i)
 at.origin=at.origin.lerp(ctx.origin+Vector3(-sin(ctx.yaw),0,-cos(ctx.yaw))*.5+Vector3.UP*1.2,.5)
 carry=null
 work=0.
 wind=-1.
 land().arms.raise=1.
 ctx.sound.own("swing")
 if of==wire().me(): tossed(i,at,v)
 else: wire().to(of,"toss",[i,at,v])

# Hold the button to wind up, let go and it flies. A tap is an easy toss.
const WIND=3.            # seconds to full power
const EASY=9.
const LAUNCH=32.
var wind=-1.             # how far wound up, 0 to 1, or -1
func toss(): if wind<0.: wind=0.

func wind_up(dt):
 if wind<0.: return
 if carry==null:
  wind=-1.
  return
 if ctx.party.mouse_down(MOUSE_BUTTON_LEFT):
  if wind<1. and wind+dt/WIND>=1.: ctx.sound.own("ui_switch",-4.)
  wind=minf(1.,wind+dt/WIND)
  return
 var k=wind
 wind=-1.
 # Not wound up by the time of a quick click.
 if k<.07: k=0.
 throw(-ctx.cam.global_basis.z*lerpf(EASY,LAUNCH,k)+Vector3.UP*lerpf(1.8,4.,k)+ctx.speed*.6)
 if k>.5:
  ctx.sound.own("swing_big")
  land().shake=maxf(land().shake,.35*k)

# The word to let go can be here before the news that his hands are empty.
var flying={}            # limb number -> [when, where, how fast]
func tossed(i,at,v):
 if loose.has(i): flying[i]=[ctx.elapsed,at,v]

func let_fly(i):
 var b=loose.get(i)
 var at=flying[i][1]
 var v=flying[i][2]
 flying.erase(i)
 if not is_instance_valid(b): return
 b.freeze=false
 b.global_transform=at.orthonormalized()
 left.erase(i)
 var spin=land().random_unit()*(5. if v.length()>3. else 1.)
 # A body that was held still takes its push one step later.
 await ctx.get_tree().physics_frame
 if not is_instance_valid(b): return
 b.sleeping=false
 b.set_meta("fast",v.length()*1.05)
 b.linear_velocity=v
 b.angular_velocity=spin

# A head is held upright and looks where its carrier goes, the rest lies across both hands.
func rest(i):
 if i==HEAD: return Transform3D(Basis.IDENTITY,Vector3(0,-.12,0))
 return Transform3D(Basis(Vector3.BACK,PI*.5),Vector3(-.3 if i<2 else -.4,0,0))

func in_hands(s,i):
 # Winding up it goes back over the head, for everybody to see.
 var w=s.extra.get("wind",0.) if s.has("extra") else maxf(0.,wind)
 return Transform3D(Basis(Vector3.UP,s.yaw),s.origin+Vector3.UP*(s.height-.5+.62*w)+Vector3(-sin(s.yaw),0,-cos(s.yaw))*(.45-.35*w))*rest(i)

func mine(i):
 if land().body.back>0.: return in_hands({"yaw":ctx.yaw,"origin":ctx.origin,"height":ctx.height},i)
 var bob=Vector3(.012*sin(ctx.stride),-.012*absf(cos(ctx.stride)),0)*clampf(ctx.speed.length()/5.,0.,1.)
 return ctx.cam.global_transform*Transform3D(Basis.IDENTITY,Vector3(0,-.44 if i==HEAD else -.3,-.66)+bob+Vector3(.06,.06,.16)*maxf(0.,wind)+Vector3(sin(ctx.elapsed*41.),sin(ctx.elapsed*53.),0)*.006*maxf(0.,wind))*rest(i)

# Where the two palms go, in the space of whoever carries it: right, left.
func palms(at,i):
 if i==HEAD: return [at*Vector3(.15,.14,0),at*Vector3(-.15,.14,0)]
 var b=at*rest(i).affine_inverse()
 return [b*Vector3(.17,-.05,.02),b*Vector3(-.17,-.05,.02)]

func pose(s):
 var at=in_hands(s,carry[1])
 if work>0.: at=fitting(carry[0],carry[1],at,work)
 s.grab=palms(at,carry[1])
 # Down on your knees for what is low.
 if (s.grab[0].y+s.grab[1].y)*.5<s.origin.y+.85: s.bend=1.

# ---------------------------------------------------------------- putting them back on

func figure(id):
 if id==wire().me(): return land().puppet if land().puppet else land().shade
 return wire().mates.get(id,{}).get("figure")

# Where limb i belongs on this body right now, however it stands or lies.
func socket(e,i):
 var part=e.parts[part_name(e,i)]
 var holder=e.parts[part.parent].node
 return holder.global_transform.orthonormalized()*Transform3D(Basis.IDENTITY,part.rest)

# The whole move, u from 0 to 1. Arms are screwed in, legs are pounded in with two
# blows, a head goes on the wrong way round and is turned to the front.
func fitting(id,i,from,u):
 var e=figure(id)
 if e==null or not is_instance_valid(e.root): return from
 var home=socket(e,i)
 var at=home
 if i<2:
  var side=signf(e.parts[part_name(e,i)].pivot.x)
  var s=smoothstep(.3,.76,u)
  var down=smoothstep(.84,1.,u)
  at=home*Transform3D(Basis(Vector3.BACK,side*PI*.5*(1.-down)),Vector3(side*.34*(1.-s),.03*sin(down*PI*3.)*(1.-down),0))*Transform3D(Basis(Vector3.UP,-side*TAU*2.*(1.-s)),Vector3.ZERO)
 elif i<HEAD:
  var gap=.44-.06*smoothstep(.3,.36,u)
  if u>.42: gap=lerpf(.46,.16,smoothstep(.5,.55,u))+.08*smoothstep(.42,.5,u)*(1.-smoothstep(.5,.55,u))
  if u>.58: gap=lerpf(lerpf(.16,.34,smoothstep(.58,.7,u)),0.,smoothstep(.75,.8,u))
  var shiver=sin(u*90.)*.09*(1.-smoothstep(.8,.97,u))*float(u>.8)
  at=home*Transform3D(Basis(Vector3.RIGHT,shiver),Vector3(0,-gap,0))
 else:
  var drop=smoothstep(.3,.5,u)
  var spin=smoothstep(.58,.8,u)
  var past=.35*sin(PI*clampf((u-.78)/.14,0.,1.))
  var pat=.035*sin(PI*clampf((u-.9)/.07,0.,1.))
  at=home*Transform3D(Basis(Vector3.UP,PI*(1.-spin)-past),Vector3(0,.4*(1.-drop)-pat,0))
 return from.orthonormalized().interpolate_with(at.orthonormalized(),smoothstep(0.,.28,u)) if u<.28 else at

# [moment, sound, loudness, blood]
const BEATS=[[[.4,"wrench",-4.,0],[.52,"wrench",-3.,3],[.64,"wrench",-2.,3],[.76,"bone",3.,10],[.97,"cloth",2.,0]],[[.55,"bone",0.,8],[.8,"bone",4.,14]],[[.5,"body_fall",-3.,10],[.7,"wrench",-2.,3],[.8,"bone",3.,8],[.935,"cloth",3.,0]]]
var told={}              # carrier -> how far his work was last frame
func beat(h,id,i,u):
 var was=told.get(h,0.)
 told[h]=u
 if u<=was: return
 var e=figure(id)
 if e==null or not is_instance_valid(e.root): return
 for b in BEATS[0 if i<2 else (1 if i<HEAD else 2)]:
  if was<b[0] and u>=b[0]:
   var p=socket(e,i).origin
   ctx.sound.hear(b[1],p,b[2])
   if b[3]: land().spray(p,Vector3.UP*.8,b[3])
   if b[3]>=8 and (h==wire().me() or id==wire().me()): land().shake=maxf(land().shake,.3)

# While you work on yourself the eyes go to the shoulder or the hip.
func look_to_work():
 if work<=0. or carry==null or carry[0]!=wire().me() or land().body.back>0.: return
 var w=smoothstep(0.,.25,work)*(1.-smoothstep(.9,1.,work))
 var i=carry[1]
 if i<2:
  ctx.cam.rotation.y+=(1. if i==0 else -1.)*1.05*w
  ctx.cam.rotation.x=lerp_angle(ctx.cam.rotation.x,-.32,w)
 else: ctx.cam.rotation.x=lerp_angle(ctx.cam.rotation.x,-1.15,w)

func low_work(): return work>0. and carry!=null and (carry[1] in [2,3] or wire().mates.get(carry[0],{}).get("view",{}).get("extra",{}).has("dead"))

# Close enough to reach it, and eyes on it.
func step_up(dt):
 var e=figure(carry[0])
 if e==null or carry[0]==wire().me(): return
 var at=socket(e,carry[1]).origin
 var off=(ctx.origin-at)*Vector3(1,0,1)
 if off.length()<.05: off=Vector3(sin(ctx.yaw),0,cos(ctx.yaw))
 var k=1.-exp(-dt*7.)
 var to=ctx.origin.lerp(Vector3(at.x,ctx.origin.y,at.z)+off.normalized()*.74,k)
 ctx.origin=Vector3(to.x,ctx.origin.y,to.z)
 var look=at-(ctx.origin+Vector3.UP*ctx.height)
 ctx.yaw=lerp_angle(ctx.yaw,atan2(-look.x,-look.z),k)
 ctx.pitch=lerpf(ctx.pitch,clampf(atan2(look.y,Vector2(look.x,look.z).length()),-1.2,.5),k)

func hands():
 var at=mine(carry[1])
 if work>0.: at=fitting(carry[0],carry[1],at,work)
 var g=palms(at,carry[1])
 var inv=ctx.cam.global_transform.affine_inverse()
 land().arms.grab(inv*g[0],inv*g[1],Vector3(.3,-.44,.02))

# Every piece follows its holder, or else its owner's word on where it lies.
func follow(dt):
 for q in lying():
  var h=holder(q[0],q[1])
  var b=q[2]
  var own=q[0]==wire().me()
  if own and flying.has(q[1]) and (h<0 or ctx.elapsed-flying[q[1]][0]>.6):
   let_fly(q[1])
   continue
  if h>=0:
   b.freeze=true
   var at
   if h==wire().me():
    at=mine(q[1])
    if work>0.: at=fitting(q[0],q[1],at,work)
    beat(h,q[0],q[1],work)
   else:
    var v=wire().mates[h].view
    at=in_hands(v,q[1])
    var u=v.extra.get("fit",0.)
    if u>0.: at=fitting(q[0],q[1],at,u)
    beat(h,q[0],q[1],u)
    # Their word comes twenty times a second, the move has to run smoothly.
    if b.global_position.distance_to(at.origin)<1.2: at=b.global_transform.orthonormalized().interpolate_with(at.orthonormalized(),1.-exp(-dt*(22. if u>0. else 30.)))
   b.global_transform=at
   b.reset_physics_interpolation()
   if own: left[q[1]]=ctx.elapsed
  elif own:
   # Somebody who vanished with it in his hands drops it.
   if left.has(q[1]) and ctx.elapsed-left[q[1]]>.6:
    left.erase(q[1])
    b.freeze=false
   var p=b.global_position
   if land().map.hauling and Vector2(p.x,p.z).length()>land().map.edge-1.5:
    # Over the fence of the open field: it drops back in right there.
    var in_side=Vector3(p.x,0,p.z).normalized()*(land().map.edge-2.5)
    b.linear_velocity=Vector3(0,minf(0.,b.linear_velocity.y),0)
    b.global_position=Vector3(in_side.x,maxf(p.y,.3),in_side.z)
   elif p.y<land().height(p)-1.5 or land().map.rim(p,-4.):
    b.linear_velocity=Vector3.ZERO
    b.global_position=ctx.origin+Vector3(-sin(ctx.yaw),0,-cos(ctx.yaw))*1.4+Vector3.UP
  else:
   b.freeze=true
   var x=wire().mates[q[0]]
   var row=x.now.extra.get("bits",{}).get(q[1]) if x.now else null
   if row:
    var to=Transform3D(Basis(row[1]),row[0])
    b.global_transform=b.global_transform.orthonormalized().interpolate_with(to,1.-exp(-dt*16.)) if b.global_position.distance_to(row[0])<4. else to

func mend(dt):
 for i in loose.keys():
  if not is_instance_valid(loose[i]) or not gone(i): loose.erase(i)
 if carry and (not able() or piece_of(carry[0],carry[1])==null or holder(carry[0],carry[1])!=wire().me()):
  # Hit, in a car or gone: it slips out of your hands.
  if piece_of(carry[0],carry[1])!=null and holder(carry[0],carry[1])==wire().me(): throw(Vector3.UP)
  carry=null
 follow(dt)
 var on=fits()
 if on==null or not ctx.key(KEY_F) or wire().helping>0.:
  work=0.
  return
 if work==0.: ctx.sound.own("cloth",4.)
 work+=dt/TIME
 step_up(dt)
 if work<1.: return
 work=0.
 var i=carry[1]
 carry=null
 land().arms.raise=1.
 if on==wire().me():
  ctx.sound.own("hit_flesh",-3.)
  ctx.say("%s BACK ON"%ctx.limbs.NAMES[i],2.)
  restore(i)
 else:
  wire().to(on,"attach",[i])
  ctx.say("PUT IT BACK ON",2.)

func attached(i):
 if not gone(i): return
 if land().down>0.:
  restore(i)
  land().remake_puppet()
  return
 ctx.sound.own("hit_flesh",-3.)
 ctx.say("YOUR %s IS BACK ON"%ctx.limbs.NAMES[i],2.)
 restore(i)

# ---------------------------------------------------------------- out of your own eyes, dead

var gaze_yaw=0.
var gaze_tip=0.
var gaze_roll=0.
var gaze_at=Vector3.ZERO
var gazing=false

func head_view(dt):
 var xf=null
 var by=-1
 var b=loose.get(HEAD) if gone(HEAD) else null
 if is_instance_valid(b):
  xf=b.global_transform.orthonormalized()
  by=holder(wire().me(),HEAD)
  blind(b)
 elif land().puppet and is_instance_valid(land().puppet.parts.head.node) and not land().puppet.parts.head.lost:
  xf=land().puppet.parts.head.node.global_transform.orthonormalized()
  blind(land().puppet.parts.head.node)
 if xf==null: return false
 var f=-xf.basis.z
 # Nose in the dirt or in the sky: look the way the chin or the crown points instead.
 var flat=f
 if absf(f.y)>.75: flat=xf.basis.y*(1. if f.y<0. else -1.)
 var yaw=atan2(-flat.x,-flat.z)
 var tip=clampf(asin(clampf(f.y,-1.,1.)),-.1,.6)
 var roll=clampf(asin(clampf(xf.basis.x.y,-1.,1.)),-.4,.4)
 var at=xf*Vector3(0,.2,-.05)
 if by>=0 and wire().mates.has(by):
  var v=wire().mates[by].view
  yaw=v.yaw
  tip=clampf(v.pitch*.6,-.35,.5)
  roll=0.
  at=xf*Vector3(0,.2,-.17)
 else: at.y=maxf(at.y,land().height(at)+.24)
 var k=1.-exp(-dt*(9. if by<0 else 16.))
 if not gazing:
  gazing=true
  gaze_yaw=ctx.yaw
  gaze_tip=0.
  gaze_roll=0.
  gaze_at=at
 gaze_yaw=lerp_angle(gaze_yaw,yaw,k)
 gaze_tip=lerpf(gaze_tip,tip,k)
 gaze_roll=lerpf(gaze_roll,roll,k)
 # Held, the eyes stay exactly in the hands. Lagging behind put his arms in the picture.
 gaze_at=gaze_at.lerp(at,1.-exp(-dt*24.)) if by<0 and gaze_at.distance_to(at)<3. else at
 ctx.cam.global_transform=Transform3D(Basis.from_euler(Vector3(gaze_tip,gaze_yaw,gaze_roll)),gaze_at)
 ctx.cam.fov=78.
 return true

# The arms of whoever holds your head are left out of your picture, and only there.
var bare=null            # the figure whose arms are out of sight
func clear_arms():
 var by=holder(wire().me(),HEAD) if gazing and gone(HEAD) else -1
 var e=wire().mates[by].figure if by>=0 and wire().mates.has(by) else null
 if bare!=null and not is_same(bare,e): show_arms(bare,true)
 bare=e
 if e!=null: show_arms(e,false)

func show_arms(e,on):
 for name in e.parts:
  var top=name
  while top!="" and not top.begins_with("arm_") and not top.begins_with("fore_"): top=e.parts[top].parent
  if top!="" and is_instance_valid(e.parts[name].mesh): e.parts[name].mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

# You do not see the inside of your own skull.
func blind(n):
 if n.has_meta("blind"): return
 n.set_meta("blind",true)
 for m in n.find_children("*","MeshInstance3D",true,false): m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

# ---------------------------------------------------------------- screen

func tag(p,label,color):
 var l=ctx.cam.global_transform.affine_inverse()*p
 var q=Vector2(1180. if l.x>0. else 100.,400.)
 if l.z<-.3: q=ctx.cam.unproject_position(p)*Vector2(1280./ctx.ui.size.x,720./ctx.ui.size.y)
 q=Vector2(clampf(q.x,100.,1180.),clampf(q.y,90.,560.))
 ctx.rect(q.x-72,q.y-30,144,24,Color(ctx.INK,.85))
 ctx.txt(q.x-62,q.y-13,label,14,color)
 ctx.ui.draw_circle(q,4.,color)

func whose(of,i): return ("YOUR " if of==wire().me() else wire().title(of)+"'S ")+("HEAD" if i==HEAD else ctx.limbs.NAMES[i])

func hud():
 if land().down<=0.:
  for i in loose:
   if not is_instance_valid(loose[i]) or holder(wire().me(),i)==wire().me(): continue
   var p=loose[i].global_position+Vector3.UP*.35
   tag(p,"%s   %d M"%[ctx.limbs.NAMES[i],roundi(p.distance_to(ctx.origin))],ctx.GOLD)
 if carry:
  var on=fits()
  ctx.rect(380,646,520,52,ctx.INK)
  ctx.center(670,"CARRYING "+whose(carry[0],carry[1]),18,ctx.GOLD)
  ctx.center(689,("HOLD F   "+("PUT IT BACK ON" if on==wire().me() else "PUT IT ON "+wire().title(on))+"      " if on!=null else "")+"HOLD LMB   THROW      Q   DROP",13,ctx.WHITE)
  if on!=null: ctx.rect(380,698,520.*clampf(work,0.,1.),4,ctx.MINT)
  if wind>0.:
   ctx.rect(540,596,200,14,ctx.INK)
   ctx.rect(543,599,194.*wind,8,ctx.RED if wind>=1. else ctx.GOLD)
  return
 # What is missing of a dead friend, wherever it lies.
 for id in wire().mates:
  var m=wire().mates[id]
  if land().down>0. or not wire().waits() or not m.has("view") or not m.view.extra.has("dead"): continue
  for i in m.get("pieces",{}):
   var b=m.pieces[i]
   if is_instance_valid(b) and holder(id,i)<0: tag(b.global_position+Vector3.UP*.35,"%s   %d M"%[ctx.limbs.NAMES[i],roundi(b.global_position.distance_to(ctx.origin))],Color(wire().tint(id)))
 var q=reach()
 if q==null and wire().broken()!="": land().trucks.hint("PUT BACK FIRST:   "+wire().broken())
 if q: land().trucks.hint("F   PICK UP "+whose(q[0],q[1]))

func tick(dt):
 wind_up(dt)
 mend(dt)
 clear_arms()
 ctx.swing=maxf(0.,ctx.swing-dt)
 ctx.bloom=move_toward(ctx.bloom,0.,dt*.12)
