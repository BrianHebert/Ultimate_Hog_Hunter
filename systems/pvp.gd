extends "res://systems/system.gd"

# Hunter versus hunter damage. Only the host resolves hits. Everyone else
# receives health through the snapshot and feedback through party.hunter_hit.

# Weapon damage is tuned for hogs. Hunters have 100 HP.
const BULLET_SCALE=.4
# Gunmen are easier to drop than another player.
const GUNMAN_SCALE=.8
const FACTORS={"head":2.,"body":1.,"arm":.7,"leg":.7}
const KNIFE_DAMAGE=50
const KNIFE_REACH=2.1
var pending={}

func enabled():
 return ctx.limbs.is_host() if ctx.city.active() else ctx.party.active and ctx.party.hosting

# Player fields are swapped onto ctx while the host steps a guest.
func state(id):
 if id<0: return ctx.gunmen.entry(id)
 if id==ctx.party.sim_id: return ctx
 if id==1: return ctx.party.host_state
 return ctx.party.guests.get(id)

func targets(shooter):
 var found=[]
 if not enabled(): return found
 # City Run is hunters against gunmen, with no friendly fire on either side.
 if ctx.city.active():
  if shooter>0:
   for i in ctx.gunmen.list.size():
    if ctx.gunmen.live(ctx.gunmen.list[i]): found.append(-i-1)
  else:
   for id in ctx.gunmen.hunters():
    if state(id)!=null and state(id).hp>0: found.append(id)
  return found
 for id in ctx.party.players:
  if id==shooter or (id==1 and ctx.party.watching): continue
  var s=state(id)
  if s!=null and s.hp>0: found.append(id)
 return found

# Capsules matching the full-body pose: [zone, from, to, radius, limb or -1].
# solid_body skips the ragdoll shortcut so blasts can still pick limbs.
func volumes(s,solid_body=false):
 if s.puppet!=null and not solid_body and is_instance_valid(ctx.chest):
  var spine=ctx.chest.global_basis.y.normalized()*.38
  var mid=ctx.chest.global_position
  return [["body",mid-spine,mid+spine,.26,-1]]
 var list=[]
 var lost=s.lost
 var body
 var feet=[]
 if s.seat or s.gun_side:
  var place=Vector3(-.621,ctx.SEATED_Y,.576*s.seat) if s.seat else Vector3(2.14,ctx.DECK+.946,.82*s.gun_side)
  body=(ctx.truck.transform*Transform3D(Basis(Vector3.UP,PI*.5),place)).orthonormalized()
  for d in [-1,1]: feet.append(body*Vector3(.15*d,-.2 if s.seat else -.85,0))
 elif ctx.limbs.legs(lost)<2: body=ctx.limbs.root(s)
 else: body=Transform3D(Basis(Vector3.UP,s.yaw),s.origin+Vector3.UP*(.946-(1.68-s.height)*.65))
 var crawling=ctx.limbs.legs(lost)==0
 if not ctx.limbs.missing(lost,4):
  var top=Vector3(0,.72,.02) if not crawling else Vector3(0,.67,.13)
  list.append(["head",body*top,body*(top+Vector3.UP*(.07 if not crawling else .02)),.17,4])
 list.append(["body",body.origin,body*Vector3(0,.43,0),.21,-1])
 for j in 2:
  var d=j*2-1
  if not ctx.limbs.missing(lost,j):
   var shoulder=Vector3(.29*d,.36,0)
   var elbow=Vector3(.33*d,.12,-.18)
   if crawling:
    shoulder=Vector3(.29*d,.36,-.02)
    elbow=Vector3(.36*d,.55,-.04)
   list.append(["arm",body*shoulder,body*elbow,.095,j])
  var hip=body*Vector3(.13*d,-.12,0)
  if ctx.limbs.missing(lost,2+j): list.append(["leg",hip,body*Vector3(.17*d,-.36,.1),.12,-1])
  else:
   var foot=feet[j] if not feet.is_empty() else s.origin+Basis(Vector3.UP,s.yaw)*Vector3(.14*d,.1,0)
   list.append(["leg",hip,foot,.155,2+j])
 return list

# Earliest hunter crossed by a segment, or an empty dictionary.
func trace(a,b,shooter,pad=0.,skip=[]):
 var best={}
 var length=a.distance_to(b)
 if length<.0001: return best
 for id in targets(shooter):
  if id in skip: continue
  var s=state(id)
  var middle=s.origin+Vector3.UP
  if s.puppet==null and middle.distance_squared_to(Geometry3D.get_closest_point_to_segment(middle,a,b))>6.: continue
  for v in volumes(s):
   var near=Geometry3D.get_closest_points_between_segments(a,b,v[1],v[2])
   var radius=v[3]+pad
   var gap=near[0].distance_squared_to(near[1])
   if gap>=radius*radius: continue
   var at=maxf(0.,a.distance_to(near[0])-sqrt(radius*radius-gap))
   if best.is_empty() or at<best.distance: best={"id":id,"zone":v[0],"limb":v[4],"distance":at,"point":a.lerp(b,at/length)}
 return best

func shoot(hit,b):
 var shooter=b.get("shooter",1)
 var amount=b.damage*FACTORS[hit.zone]*(GUNMAN_SCALE if hit.id<0 else BULLET_SCALE)
 var strain=b.damage
 if shooter<0:
  amount*=ctx.gunmen.POWER
  strain*=ctx.gunmen.LIMB_POWER
 # Losing the head or every limb is always fatal. Only the head rules out a revive.
 # A gunman only takes a hunter's head with a shot that was lethal anyway.
 var spare=shooter<0 and hit.limb==4 and amount<state(hit.id).hp
 if not spare and ctx.limbs.wound(hit.id,hit.limb,strain,b.v.normalized()): amount=maxf(amount,state(hit.id).hp)
 hurt(hit.id,amount,b.get("shooter",1),hit.point)

func stab(forward):
 var eye=ctx.cam.position
 var butt=ctx.limbs.arms(ctx.lost)==0
 var reach=ctx.limbs.HEADBUTT_REACH if butt else KNIFE_REACH
 var hit=trace(eye,eye+forward*reach,ctx.party.sim_id,.18 if butt else .1)
 if hit.is_empty() or ctx.projectiles.blocked_before(hit.point): return false
 hurt(hit.id,(ctx.limbs.HEADBUTT_DAMAGE if butt else KNIFE_DAMAGE)*(2 if hit.id<0 else 1),ctx.party.sim_id,hit.point)
 flush()
 return true

func hurt(id,amount,shooter,point):
 var s=state(id)
 if s==null or s.hp<=0: return
 s.hp-=maxi(1,roundi(amount))
 s.hurt=.43
 report(shooter,id,point,s.hp<=0)
 if id<0:
  if s.hp<=0: ctx.gunmen.fell(id,shooter)
  else: ctx.gunmen.struck(id,shooter)

# Merge the pellets of one shot into a single message.
func report(shooter,id,point,fatal):
 if not enabled() or shooter==id or (not ctx.party.players.has(shooter) and not ctx.city.active()): return
 var key=[shooter,id]
 if pending.has(key): fatal=fatal or pending[key][1]
 pending[key]=[point,fatal]

func flush():
 for key in pending:
  var row=pending[key]
  if ctx.party.active: ctx.party.hunter_hit.rpc(ctx.party.round_id,key[0],key[1],row[0],row[1])
  feedback(key[0],key[1],row[0],row[1])
 pending.clear()

func title(id):
 if id<0: return "A GUNMAN"
 return "HOST" if id==1 else "HUNTER "+str(ctx.party.players.keys().find(id)+1)

func feedback(shooter,id,point,fatal):
 ctx.projectiles.burst(point,"872633")
 if shooter==ctx.party.local_id:
  ctx.mark=.22
  if fatal: ctx.say("YOU DOWNED "+title(id),2.)
 elif id==ctx.party.local_id and fatal: ctx.say("DOWNED BY "+title(shooter),2.5)
