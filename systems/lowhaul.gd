extends "res://systems/system.gd"

# Carrying dead hogs off, held up over your head. The host lifts the trunk and keeps
# it over the hands that hold it, head and legs dangle from it like on any ragdoll,
# and the others see the same body in the same place.
const HANDS={"forager":1,"pack":2,"titan":4}    # room for this many
const NEED={"forager":1,"pack":2,"titan":3}     # and it takes this many
const NAMES={"forager":"FORAGER","pack":"PACK HOG","titan":"TITAN"}
# Share of a normal walk you still manage.
const PACE={"forager":.85,"pack":.66,"titan":.52}
const PALMS=1.93         # height of the hands
const THICK={"forager":.36,"pack":.62,"titan":1.4}   # from the belly to the middle
const LONG={"forager":.3,"pack":.55,"titan":.55}     # how far apart carriers stand
const REST={"forager":.55,"pack":.85,"titan":1.65}  # its middle on the ground
const LIFT_TIME={"forager":.55,"pack":.8,"titan":1.1}
const RATE=.05
var hold=null            # {"e"} what you have your hands on
var effort=0.
var beat=0.
var under=0.             # how far you are pushed down
var gasp=0.
var ducks={}             # player id -> [when, how far he is bent down], host only
var send_in=0.
var unseen={}            # bodies of the hog left out of your own first person view
# Seen from outside the camera steps out from under the hog: right, up, back.
const VIEW={"forager":Vector3(.7,.75,3.6),"pack":Vector3(.5,1.15,4.6),"titan":Vector3(0,2.3,7.8)}

func land(): return ctx.lowland
func wire(): return ctx.party.wire
func open(): return land().map!=null and land().map.hauling

# A plate seen from above with a ball on it: the ball runs to the low side.
func level_gauge(e):
 var list=crew(e)
 var n=list.size()
 var tip=e.get("tip",Vector2.ZERO)/SPILL
 var c=Vector2(640,560)
 var big=50.
 # Turned the way you look, so up on the plate is ahead of you.
 var spin=ctx.yaw-heading(e)
 var flat=func(v): return v.rotated(spin)
 var bad=tip.length()
 var color=ctx.MINT if bad<.4 else (ctx.GOLD if bad<.7 else ctx.RED)
 ctx.ui.draw_circle(c,big+9,Color(ctx.INK,.82))
 ctx.ui.draw_arc(c,big,0,TAU,48,color,3.,true)
 ctx.ui.draw_arc(c,big*.34,0,TAU,32,Color(ctx.WHITE,.35),1.5,true)
 var mine=Vector2.ZERO
 for i in n:
  var way=corner(e,i,n)
  var at=c+flat.call(way)*big
  var me=list[i][0]==wire().me()
  if me: mine=way
  var push=list[i][1].get("push",false)
  ctx.ui.draw_circle(at,11. if push else 7.,Color(wire().tint(list[i][0])) if ctx.party.active else ctx.WHITE)
  if me: ctx.ui.draw_arc(at,14.,0,TAU,24,ctx.WHITE,2.,true)
 ctx.ui.draw_circle(c+flat.call(tip.limit_length(1.))*(big-10.),9.,color)
 var low=tip.dot(mine)
 if low>.28: ctx.center(490,"YOUR SIDE IS LOW   /   SHOVE",18,ctx.RED if low>.6 else ctx.GOLD)
 elif low< -.3 and pushing(): ctx.center(490,"YOUR SIDE IS HIGH   /   EASE OFF",18,ctx.GOLD)
 elif bad>.55: ctx.center(490,"HOLD STILL",18,ctx.GOLD)

func stop():
 bodies={}
 if hold: drop_view()
 hold=null
 effort=0.

func able():
 var L=land()
 return open() and L.down<=0. and L.puppet==null and not L.trucks.riding() and L.trucks.carried==null and L.map.climbing<=0. and not L.map.riding and not L.looks.open and not L.kit.busy() and L.limbs.carry==null and L.limbs.arms()>0 and L.limbs.legs()>0 and not L.prone

func carcass(e): return e.dead and HANDS.has(e.kind) and is_instance_valid(e.parts.body.node) and e.parts.body.has("body")

func middle(e): return e.parts.body.node.global_transform*e.parts.body.box.get_center()

# Everybody with hands on this one, in the same order on every screen: [id, view].
func crew(e):
 var out=[]
 if hold and is_same(hold.e,e): out.append([wire().me(),{"p":ctx.origin,"v":ctx.speed,"yaw":ctx.yaw,"push":pushing()}])
 if ctx.party.active:
  for id in wire().mates:
   var m=wire().mates[id]
   if m.has("view") and m.view.extra.has("haul") and m.view.extra.haul==e.get("nid",-1): out.append([id,{"p":m.view.origin,"v":m.view.velocity,"yaw":m.view.yaw,"push":m.view.extra.has("push")}])
 out.sort_custom(func(a,b): return a[0]<b[0])
 return out

# Alone you manage any of them. A small party never needs more hands than it has.
func needed(e):
 if not ctx.party.active: return 1
 var up=0
 for h in wire().hunters(): up+=int(not h.down)
 return clampi(NEED[e.kind],1,maxi(1,up))

# Off the ground, or right in your own hands: nothing to bump into.
func lifted(e): return e.has("up") or (hold!=null and is_same(hold.e,e) and moving(e)) or (carcass(e) and raised(e)>.35)

func moving(e): return crew(e).size()>=needed(e)

# Where carrier i of n stands under the hog, in its own space: nose toward -z.
func place(e,i,n):
 var l=LONG[e.kind]
 match n:
  1: return Vector3.ZERO
  2: return Vector3(0,0,-l if i==0 else l)
  3: return [Vector3(0,0,-l),Vector3(-.47,0,l),Vector3(.47,0,l)][i]
 return Vector3(-.47 if i%2==0 else .47,0,-l if i<2 else l)

# Middle and heading of the trunk over these carriers.
func target(e,list):
 var n=list.size()
 var turn
 if n==1:
  # Across the shoulders, head to the right.
  turn=list[0][1].yaw-PI*.5
 else:
  var front=Vector3.ZERO
  var back=Vector3.ZERO
  var a=0
  for i in n:
   if place(e,i,n).z<0.:
    front+=list[i][1].p
    a+=1
   else: back+=list[i][1].p
  var way=(front/a-back/(n-a))*Vector3(1,0,1)
  turn=atan2(-way.x,-way.z) if way.length()>.15 else e.get("turned",0.)
 e.turned=turn
 var at=Vector3.ZERO
 for i in n: at+=(list[i][1].p-place(e,i,n).rotated(Vector3.UP,turn))/n
 at.y+=PALMS+THICK[e.kind]
 return [at,turn]

# ---------------------------------------------------------------- keeping it level

# Two or more of you balance it. It is top heavy: whichever way it leans, it wants to
# go further. Space shoves your own corner up, so the ones on the low side push and
# the others keep still. Starting, stopping and walking out of step all tip it.
# tip is how far each side hangs, x to the right of the hog and y toward its tail.
const SPILL=.45          # further than this and over it goes
const TOPPLE=.7
const SHOVE=.45
const SWAY={"pack":.08,"titan":.12}

# The body leans further than the numbers do, and sinks on the low side.
const SHOW=1.5

# Height of the belly right above this spot, sloping the way it hangs now.
func belly(e,p):
 var c=middle(e)
 var n=e.parts.body.node.global_basis.orthonormalized().y
 if n.y<.5: return c.y-THICK[e.kind]
 return c.y-(THICK[e.kind]+n.x*(p.x-c.x)+n.z*(p.z-c.z))/n.y

# How far whoever stands here is being pushed down. Read off the hog itself, so it
# is the same on every screen.
func sag(e,p):
 if not shared_load(e) or not moving(e): return 0.
 return clampf(p.y+PALMS-.08-belly(e,p),0.,.72)*smoothstep(.5,.8,raised(e))

func pushing(): return hold!=null and ctx.key(KEY_SPACE) and land().down<=0.

func shared_load(e): return crew(e).size()>1

# Which way a carrier's corner lies from the middle, in the hog's own space.
func corner(e,i,n):
 var q=place(e,i,n)
 return Vector2(q.x,q.z).normalized()

func heading(e):
 var z=e.parts.body.node.global_basis.z
 return atan2(z.x,z.z)

func balance(e,list,dt):
 var n=list.size()
 if not e.has("tip"):
  e.tip=Vector2.ZERO
  e.reel=Vector2.ZERO
  e.went=Vector3.ZERO
 if n<2 or e.up<1.:
  e.tip=e.tip.move_toward(Vector2.ZERO,dt*.5)
  e.reel=Vector2.ZERO
  e.went=Vector3.ZERO
  return
 var mean=Vector3.ZERO
 for q in list: mean+=q[1].v*Vector3(1,0,1)/n
 var turn=e.get("turned",0.)
 var into=func(v):
  var l=v.rotated(Vector3.UP,-turn)
  return Vector2(l.x,l.z)
 # Its weight stays behind when you set off and runs on when you stop.
 var jerk=into.call(((mean-e.went)/maxf(dt,.001)).limit_length(30.))
 e.went=mean
 var t=ctx.elapsed+e.get("nid",0)*7.
 var gust=Vector2(sin(t*.83)+.6*sin(t*1.9+1.),sin(t*.67+2.)+.6*sin(t*1.53))*SWAY.get(e.kind,.1)
 var force=e.tip*TOPPLE+gust-jerk*.05
 for i in n:
  var way=corner(e,i,n)
  # Whoever walks his own way drags his corner down.
  force+=way*minf(1.5,(list[i][1].v*Vector3(1,0,1)-mean).length())*.4/n
  if list[i][1].get("push",false): force-=way*SHOVE
 # With one in front and one behind there is no left and right to fall to.
 if n==2: force.x=-e.tip.x*4.
 e.reel=(e.reel+force*dt)*exp(-dt*2.5)
 e.tip+=e.reel*dt
 if e.tip.length()>SPILL: spill(e,list)

# Too far over. It goes down on the low side, and the high side gets away with it.
func spill(e,list):
 var turn=e.get("turned",0.)
 var low=e.tip.normalized()
 e.spare=[]
 e.owed=[]
 for i in list.size():
  if corner(e,i,list.size()).dot(low)<-.1: e.spare.append(list[i][0])
  elif corner(e,i,list.size()).dot(low)>.3: e.owed.append(list[i][0])
 for id in e.spare:
  if bodies.has(id) and is_instance_valid(bodies[id]): bodies[id].set_meta("ghost",ctx.elapsed+1.6)
 if ctx.party.active and e.has("nid"): wire().spread("dropped",[e.nid])
 wire().tell("IT TIPPED OVER",2.)
 lost(e)
 e.barred=ctx.elapsed+.7
 var way=Vector3(low.x,0,low.y).rotated(Vector3.UP,turn)
 lift(e,[],.016)
 for name in owners(e): e.parts[name].body.linear_velocity=way*1.5
 e.tip=Vector2.ZERO
 e.reel=Vector2.ZERO

# ---------------------------------------------------------------- taking hold

func reach_for():
 if not able(): return null
 var look=Vector3(-sin(ctx.yaw),0,-cos(ctx.yaw))
 var best=null
 var best_by=9.
 for e in land().actors:
  if not carcass(e): continue
  # Its own legs keep you further off a big one.
  var top=minf(best_by,2.3 if e.kind=="titan" else 1.25)
  if crew(e).size()>=(HANDS[e.kind] if ctx.party.active else 1): continue
  for name in e.parts:
   var p=e.parts[name]
   if p.lost or name in land().SMALL or not is_instance_valid(p.node): continue
   # From the skin, not from the middle: a big one is as easy to grab as a small one.
   var box=land().core(p)
   var hand=p.node.global_transform.affine_inverse()*(ctx.origin+Vector3.UP*.7)
   var to=(p.node.global_transform*hand.clamp(box.position,box.end)-ctx.origin)*Vector3(1,0,1)
   var d=to.length()
   if d<top and (d<.45 or maxf(to.normalized().dot(look),((middle(e)-ctx.origin)*Vector3(1,0,1)).normalized().dot(look))>.2):
    top=d
    best_by=d
    best={"e":e}
 return best

func press(k):
 if not open(): return false
 if hold:
  if k in [KEY_E,KEY_Q]:
   let_go()
   return true
  return k==KEY_SPACE
 if k!=KEY_E or land().limbs.carry: return false
 var got=reach_for()
 if got==null: return false
 hold=got
 beat=0.
 under=0.
 land().kit.tool=""
 land().arms.loading=0.
 ctx.ads=0.
 ctx.sound.own("cloth",4.)
 ctx.sound.hear("hit_flesh",middle(got.e),-9.,.7)
 return true

func let_go():
 if hold==null: return
 drop_view()
 hold=null
 ctx.sound.own("cloth",1.)
 land().arms.raise=1.

# From under it you see what hangs there: the belly over you, a leg here, the snout
# there, all depending on where you stand, and a leg may well swing into your face.
# Only a piece your eyes are inside of is left out of your own picture.
func clear_view():
 var off={}
 if hold and open() and not land().body.third and carcass(hold.e):
  var eye=ctx.cam.global_position
  for name in owners(hold.e):
   var p=hold.e.parts[name]
   var kept=unseen.has(p.body)
   var local=p.node.global_transform.affine_inverse()*eye
   var gone=p.box.grow(.05 if kept else -.02).has_point(local)
   if gone: off[p.body]=hold.e
 for b in unseen:
  if not off.has(b): show_parts(unseen[b],b,true)
 for b in off:
  if not unseen.has(b): show_parts(off[b],b,false)
 unseen=off

func show_parts(e,b,on):
 for p in e.parts.values():
  if p.has("body") and is_instance_valid(p.mesh) and is_same(p.body,b): p.mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

# ---------------------------------------------------------------- letting it fall

const CRUSH={"forager":18.,"pack":34.,"titan":58.}
const HEAVE={"forager":4.4,"pack":3.9,"titan":4.3}
var bodies={}            # player id -> the shape hogs bump into, host only

# One big push and it goes off in front of you, whoever else is under it.
func heave():
 if hold==null or not moving(hold.e) or raised(hold.e)<.75: return
 var e=hold.e
 var way=Vector3(-sin(ctx.yaw),0,-cos(ctx.yaw))
 ctx.sound.own("swing",3.)
 if wire().boss(): launch(e,way)
 else:
  wire().ask("heave",[e.nid,way])
  let_go()

func launch(e,way):
 if ctx.party.active and e.has("nid"): wire().spread("dropped",[e.nid])
 lost(e)
 e.barred=ctx.elapsed+.7
 lift(e,[],.016)
 e.pushed=.6
 for name in owners(e):
  var b=e.parts[name].body
  b.linear_velocity=way*HEAVE[e.kind]+Vector3.UP*(2. if name=="body" else 1.5)

func thrown_by_friend(nid):
 var e=wire().by_id.get(nid)
 if e: lost(e)

# Where every player is, as something solid: upright, or a log on the ground.
func stand_ins():
 var seen=[]
 for h in wire().hunters():
  if h.down or h.limp or h.get("cab",false) or h.get("bed",false): continue
  seen.append(h.id)
  if not bodies.has(h.id) or not is_instance_valid(bodies[h.id]):
   var n=AnimatableBody3D.new()
   n.sync_to_physics=false
   n.collision_layer=land().PEOPLE
   n.collision_mask=0
   # Slippery: whoever crawls leaves the hog behind instead of wearing it.
   n.physics_material_override=PhysicsMaterial.new()
   n.physics_material_override.friction=0.
   n.physics_material_override.rough=false
   for q in [[Vector3(.42,1.2,.38),Vector3(0,.7,0)],[Vector3(.4,.5,.42),Vector3(0,1.53,-.02)],[Vector3(.46,.34,1.7),Vector3(0,.19,.35)]]:
    var c=CollisionShape3D.new()
    c.shape=BoxShape3D.new()
    c.shape.size=q[0]
    c.position=q[1]
    n.add_child(c)
   ctx.world.add_child(n)
   bodies[h.id]=n
  var n=bodies[h.id]
  var duck=ducks.get(h.id,[-9.,0.])
  n.global_transform=Transform3D(Basis(Vector3.UP,h.yaw),h.p+Vector3.DOWN*(duck[1] if ctx.elapsed-duck[0]<.1 else 0.))
  var flat=h.h<.75 or n.get_meta("flat",0.)>ctx.elapsed
  var ghost=n.get_meta("ghost",0.)>ctx.elapsed
  n.get_child(0).disabled=flat or ghost
  n.get_child(1).disabled=flat or ghost
  n.get_child(2).disabled=not flat or ghost
 for id in bodies.keys():
  if not id in seen:
   if is_instance_valid(bodies[id]): bodies[id].queue_free()
   bodies.erase(id)

# Is this point of the map under the trunk or the head, up to this height?
func over(e,p,tall,wide=.2):
 for name in ["body","head"]:
  var q=e.parts[name]
  if q.lost or not is_instance_valid(q.node): continue
  var box=land().core(q)
  var back=q.node.global_transform.affine_inverse()
  var h=.15
  while h<=tall:
   var c=p+Vector3.UP*h
   var l=back*c
   if (c-q.node.global_transform*l.clamp(box.position,box.end)).length()<wide: return true
   h+=.2
 return false

# Straight below the trunk, whatever way it is lying.
func below(e,p,wide):
 var q=e.parts.body
 var box=land().core(q)
 var at=q.node.global_transform
 var c=Vector3(p.x,(at*box.get_center()).y,p.z)
 var l=at.affine_inverse()*c
 return ((c-at*l.clamp(box.position,box.end))*Vector3(1,0,1)).length()<wide

func on_top(e): return below(e,ctx.origin,.2) or over(e,ctx.origin,.5,.2)

# On its way down. Anybody still under it gets all of it.
func come_down(e,dt):
 e.falling-=dt
 e.pushed=maxf(0.,e.get("pushed",0.)-dt)
 var trunk=e.parts.body.body
 if not is_instance_valid(trunk): return
 # Resting on the last few heads counts as well. One thrown over you has to come down first.
 if not e.get("owed",[]) and trunk.linear_velocity.y>-.8 and (e.pushed>0. or e.falling>2.35): return
 var list=wire().hunters().filter(func(h): return not h.down and not h.limp and not h.id in e.hit and not h.id in e.get("spare",[]) and not h.get("cab",false))
 # Whoever was already on his knees under the low side does not get out in time.
 if e.falling<2.3:
  for h in list:
   if h.id in e.get("owed",[]) and ((h.p-middle(e))*Vector3(1,0,1)).length()<2.2: flatten(e,h)
  e.owed=[]
  list=list.filter(func(h): return not h.id in e.hit)
 var tall=func(h): return maxf(.3,h.h)
 if not list.any(func(h): return over(e,h.p,tall.call(h)) or (below(e,h.p,.16) and middle(e).y-THICK[e.kind]<h.p.y+tall.call(h)+.13)): return
 # It does not stay up on the heads of the others.
 for h in list:
  if not below(e,h.p,.4) and not over(e,h.p,tall.call(h)): continue
  flatten(e,h)

func flatten(e,h):
 e.hit.append(h.id)
 if bodies.has(h.id) and is_instance_valid(bodies[h.id]): bodies[h.id].set_meta("flat",ctx.elapsed+1.)
 ctx.sound.hear("ram",h.p+Vector3.UP*.5,-2.,.8)
 if ctx.party.active: wire().to(h.id,"crushed",[e.get("nid",-1),CRUSH[e.kind]])
 else: squash(e,CRUSH[e.kind])

# It landed on you: flat on your face, legs gone, and it is still lying there.
func squash(e,amount):
 var L=land()
 if L.down>0. or L.puppet!=null: return
 if hold: let_go()
 L.prone=true
 L.pinned=e
 L.pinned_at=ctx.elapsed
 L.peek_to=0.
 ctx.height=.5
 ctx.speed=Vector3.ZERO
 L.arms.loading=0.
 ctx.ads=0.
 ctx.sound.own("ram",2.,.8)
 ctx.sound.own("bone",4.)
 for i in [2,3]: L.limbs.remove(i)
 L.shake=1.
 L.wound(amount,Vector3.ZERO)
 if L.down<=0.: ctx.say("CRUSHED   /   CRAWL OUT FROM UNDER IT",3.)

func drop_view():
 for b in unseen: show_parts(unseen[b],b,true)
 unseen={}

# It was taken out of your hands.
func lost(e):
 if hold and is_same(hold.e,e): let_go()

# ---------------------------------------------------------------- walking with it

func raised(e): return clampf((middle(e).y-land().height(middle(e))-REST[e.kind])/(PALMS+THICK[e.kind]-.1-REST[e.kind]),0.,1.)

func pace(speed):
 if hold==null: return speed
 var e=hold.e
 if not moving(e): return 1.6
 if raised(e)<.8: return .7
 var v=4.2*PACE[e.kind]
 # One more than it takes makes light work.
 v*=1.+.22*(crew(e).size()-needed(e))
 # Level it nearly runs by itself, on the tilt you can hardly take a step.
 if shared_load(e): v*=lerpf(1.25,.4,smoothstep(.08,.85,e.get("tip",Vector2.ZERO).length()/SPILL))
 if e.kind!="forager": v*=.9+.14*sin(ctx.elapsed*6.)
 return minf(speed,v)

# Several people under one hog cannot walk off in different directions.
func tether(p):
 if hold==null: return p
 var e=hold.e
 var list=crew(e)
 var n=list.size()
 if n<needed(e):
  var d=(p-middle(e))*Vector3(1,0,1)
  var far=1.5 if e.kind!="titan" else 2.3
  if d.length()<=far: return p
  d=d.normalized()*far
  return Vector3(middle(e).x+d.x,p.y,middle(e).z+d.z)
 if n==1: return p
 var goal=target(e,list)
 var spot=goal[0]
 for i in n: if list[i][0]==wire().me(): spot+=place(e,i,n).rotated(Vector3.UP,goal[1])
 var off=(p-spot)*Vector3(1,0,1)
 if off.length()<=.22: return p
 # Eased back into place, never yanked.
 var fix=off.normalized()*minf(off.length()-.22,3.*ctx.get_process_delta_time())
 return p-fix

# ---------------------------------------------------------------- every frame

func tick(dt):
 if not open(): return
 if hold and (not hold.e in land().actors or not carcass(hold.e) or not able()):
  drop_view()
  hold=null
 if hold and ((middle(hold.e)-ctx.origin)*Vector3(1,0,1)).length()>(4. if hold.e.kind=="titan" else 3.): let_go()
 effort=lerpf(effort,clampf(ctx.speed.length()/1.6,0.,1.) if hold else 0.,1.-exp(-dt*6.))
 for e in land().actors:
  if not carcass(e): continue
  # The others have not heard yet that it is out of their hands.
  if wire().boss(): lift(e,crew(e) if e.get("barred",0.)<ctx.elapsed else [],dt)
  else: glide(e,dt)
 if wire().boss():
  stand_ins()
  for e in land().actors:
   if not carcass(e): continue
   if e.get("falling",0.)>0.: come_down(e,dt)
   if e.get("hit",[]) and not e.has("up") and is_instance_valid(e.parts.body.body):
    var b=e.parts.body.body
    b.linear_velocity*=Vector3(exp(-dt*12.),1.,exp(-dt*12.))
    b.angular_velocity*=exp(-dt*6.)
 if wire().boss() and ctx.party.active:
  send_in-=dt
  if send_in<=0.:
   send_in=RATE
   for e in land().actors:
    if carcass(e) and e.has("nid"): share(e)

# Host only. Up off the ground, over the heads, and from then on wherever they go.
func lift(e,list,dt):
 var trunk=e.parts.body.body
 if not is_instance_valid(trunk): return
 if list.size()<needed(e) or list.is_empty():
  if e.has("up"):
   # Let go of: it keeps its speed and comes down as a heap.
   e.erase("up")
   trunk.gravity_scale=1.
   trunk.collision_mask|=land().PEOPLE
   e.falling=2.5
   e.hit=[]
   if not e.has("spare"): e.spare=[]
   trunk.linear_velocity=trunk.linear_velocity.limit_length(3.)
   e.age=0.
  return
 if not e.has("up"):
  e.up=0.
  e.falling=0.
  trunk.collision_mask&=~land().PEOPLE
  e.erase("spare")
  e.erase("owed")
  e.erase("tip")
  e.rest=[middle(e),e.parts.body.node.global_basis.orthonormalized().get_rotation_quaternion()]
  ctx.sound.hear("body_fall",middle(e),-10.,1.3)
 e.up=minf(1.,e.up+dt/LIFT_TIME[e.kind])
 balance(e,list,dt)
 if not e.has("up"): return
 var goal=target(e,list)
 goal[0].y-=LONG[e.kind]*sin(e.tip.length()*SHOW)
 # Heads get out of the way of the low side, or it would rest on them.
 for i in list.size():
  var q=place(e,i,list.size())
  ducks[list[i][0]]=[ctx.elapsed,clampf(LONG[e.kind]*sin(e.tip.length()*SHOW)+q.z*sin(e.tip.y*SHOW)+q.x*sin(e.tip.x*SHOW),0.,.8)*1.15]
 var over=smoothstep(0.,.75,e.up)
 var high=smoothstep(.1,1.,e.up)
 var v=Vector3.ZERO
 for q in list: v+=q[1].v*Vector3(1,0,1)/list.size()
 # A bounce in every step, and heavy ones rock.
 var fast=clampf(v.length()/2.,0.,1.)
 var rock=Vector3(.045*sin(ctx.elapsed*8.)*fast,0,.05*sin(ctx.elapsed*4.)*fast)
 var at=Vector3(lerpf(e.rest[0].x,goal[0].x,over),lerpf(e.rest[0].y,goal[0].y+.03*sin(ctx.elapsed*16.)*fast,high),lerpf(e.rest[0].z,goal[0].z,over))
 var face=e.rest[1].slerp(Basis.from_euler(Vector3(rock.x+e.tip.y*SHOW,goal[1],rock.z-e.tip.x*SHOW)).get_rotation_quaternion(),over)
 for name in owners(e): e.parts[name].body.sleeping=false
 trunk.gravity_scale=0.
 trunk.linear_velocity=((at-middle(e))*minf(16.,.7/dt)).limit_length(5.)+v*over
 var now=e.parts.body.node.global_basis.orthonormalized().get_rotation_quaternion()
 var to=(face*now.inverse()).normalized()
 if to.w<0.: to=-to
 var angle=to.get_angle()
 trunk.angular_velocity=(to.get_axis()*angle*minf(14.,.7/dt)).limit_length(8.) if angle>.002 else Vector3.ZERO

# ---------------------------------------------------------------- the same body everywhere

func owners(e):
 var out=[]
 for name in e.parts:
  var p=e.parts[name]
  if land().rider(name) or p.lost or not p.has("body") or not is_instance_valid(p.body): continue
  out.append(name)
 return out

func share(e):
 var busy=crew(e).size()>0
 for name in owners(e): busy=busy or e.parts[name].body.linear_velocity.length_squared()>.0025
 e.still=0. if busy else e.get("still",0.)+RATE
 # Once it lies still a reminder every second is plenty.
 if e.still>.6 and fposmod(e.still,1.)>=RATE: return
 var row={}
 for name in owners(e):
  var b=e.parts[name].body
  row[name]=[b.global_position,b.global_basis.get_rotation_quaternion()]
 wire().spread("carcass",[e.nid,row,e.get("tip",Vector2.ZERO)],false)

func heard(nid,row,tip):
 var e=wire().by_id.get(nid)
 if e==null or not e.dead: return
 e.tip=tip
 if not e.has("lie"): e.lie={}
 for name in row: e.lie[name]=Transform3D(Basis(row[name][1]),row[name][0])

# A guest's carcass does not fall by itself, it goes where the host's lies.
func glide(e,dt):
 if not e.has("lie") or not e.lie.has("body"): return
 # Your own feet know where it is before the host does.
 var ahead_by=Vector3.ZERO
 var list=crew(e)
 if list and hold and is_same(hold.e,e) and list.size()>=needed(e):
  var now=e.lie.body*e.parts.body.box.get_center()
  var up=smoothstep(1.2,2.,now.y-land().height(now))
  ahead_by=((target(e,list)[0]-now)*Vector3(1,0,1)*up).limit_length(1.2)
 for name in owners(e):
  if not e.lie.has(name): continue
  var b=e.parts[name].body
  if not b.freeze:
   b.freeze_mode=RigidBody3D.FREEZE_MODE_KINEMATIC
   b.freeze=true
  var to=e.lie[name].translated(ahead_by)
  b.global_transform=b.global_transform.orthonormalized().interpolate_with(to,1.-exp(-dt*18.)) if b.global_position.distance_to(to.origin)<3. else to

# ---------------------------------------------------------------- hands and pose

# Two palms under the belly, or on the flank of one that will not budge.
func grips(e,from,yaw):
 var c=middle(e)
 var right=Vector3(cos(yaw),0,-sin(yaw))
 var up=raised(e)
 if up<.05:
  var to=(c-from)*Vector3(1,0,1)
  var d=maxf(.1,to.length()-(.42 if e.kind!="titan" else 1.))
  var at=from+to.normalized()*minf(d,.62)+Vector3.UP*.42
  right=to.normalized().cross(Vector3.UP) if to.length()>.05 else right
  return [at+right*.2,at-right*.2]
 var base=from+(c-from)*Vector3(1,0,1)*(1.-smoothstep(.3,1.,up))*.7
 # The belly slopes, and every palm lies flat against it.
 var out=[base+right*.33,base-right*.33]
 for i in 2: out[i].y=lerpf(c.y-THICK[e.kind],belly(e,out[i]),smoothstep(.5,.9,up))
 return out

func stance(s,e,goes):
 var up=raised(e)
 var to=(middle(e)-s.origin)*Vector3(1,0,1)
 var look=s.yaw
 if up<.35 and to.length()>.1:
  s.yaw=atan2(-to.x,-to.z)
  s.turn=clampf(wrapf(look-s.yaw,-PI,PI),-1.2,1.2)
 s.doing="haul"
 s.bend=1.
 s.strain=1. if goes else .8+.2*sin(ctx.elapsed*9.)
 s.grab=grips(e,s.origin,s.yaw)
 # Pushed down under it: knees go, arms shake.
 var low=sag(e,s.origin)
 s.sag=low
 if low>.02:
  s.height=minf(s.height,1.68-1.67*low)
  for i in 2: s.grab[i]+=Vector3(sin(ctx.elapsed*27.+i*2.),sin(ctx.elapsed*33.+i),0)*.03*low
 s.ads=0.
 s.erase("tool")

func pose(s):
 if hold: stance(s,hold.e,moving(hold.e))

func mate_pose(s,nid):
 var e=wire().by_id.get(nid)
 if e and carcass(e): stance(s,e,moving(e))

func hands():
 var inv=ctx.cam.global_transform.affine_inverse()
 var g=grips(hold.e,ctx.origin,ctx.yaw)
 # A little ahead of you, so the palms show at the top of the picture.
 var up=raised(hold.e)
 var ahead=Vector3(-sin(ctx.yaw),0,-cos(ctx.yaw))
 for i in 2: g[i]+=(ahead*.42+Vector3.DOWN*.06)*smoothstep(.5,1.,up)
 var shake=Vector3(sin(ctx.elapsed*31.),sin(ctx.elapsed*37.),0)*(.006 if not moving(hold.e) else .002)
 land().arms.grab(inv*g[0]+shake,inv*g[1]-shake,Vector3(.3,-.42,.05))

# The view sways under the weight.
func sway(dt):
 if hold==null: return
 beat+=dt*(2.4+ctx.speed.length()*1.8)
 var low=1.-raised(hold.e)
 var k=effort*{"forager":.5,"pack":.8,"titan":1.1}[hold.e.kind]
 ctx.cam.position.y-=.5*low*low+.12*(1.-low)+.03*k*absf(sin(beat))
 var s=sag(hold.e,ctx.origin)
 under=lerpf(under,s,1.-exp(-dt*14.))
 # Your own knees give way too. From outside only your figure goes down.
 ctx.cam.position.y-=under*(1.-land().body.back)
 ctx.cam.position+=Vector3(sin(ctx.elapsed*29.),sin(ctx.elapsed*37.),0)*.018*under
 gasp-=dt
 if under>.2 and gasp<=0.:
  gasp=.75-.5*under
  ctx.sound.own("cloth",3.,.7)
 ctx.cam.rotation.z+=.02*k*sin(beat)

func extra(): return hold.e.nid if hold and hold.e.has("nid") else null

func hud():
 if not open() or land().down>0.: return
 if land().pinned!=null:
  ctx.rect(440,646,400,52,ctx.INK)
  ctx.center(670,"PINNED UNDER A %s"%NAMES[land().pinned.kind],18,ctx.RED)
  ctx.center(689,"W   CRAWL OUT FROM UNDER IT",13,ctx.WHITE)
  return
 if hold:
  var e=hold.e
  var n=crew(e).size()
  var need=needed(e)
  ctx.rect(440,646,400,52,ctx.INK)
  if n<need: ctx.center(670,"TOO HEAVY   /   %d OF %d LIFTING"%[n,need],18,ctx.RED)
  else: ctx.center(670,"CARRYING %s"%NAMES[e.kind]+("   /   %d OF YOU"%n if n>1 else ""),18,ctx.GOLD)
  ctx.center(689,("SPACE   SHOVE YOUR SIDE      " if n>1 else "")+"LMB   THROW      E   LET GO" if n>=need else "GET MORE HANDS ON IT      E   LET GO",13,ctx.WHITE)
  if n>1 and n>=need: level_gauge(e)
  return
 var got=reach_for()
 if got:
  var need=needed(got.e)
  land().trucks.hint("E   CARRY "+NAMES[got.e.kind]+("      TAKES %d"%need if need>1 else ""))
