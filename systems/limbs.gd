extends "res://systems/system.gd"

# Lost limbs in the PvP Arena and City Run. ctx.lost is a bitmask over NAMES and ctx.wear holds
# damage per limb. Only the host changes them. Poses follow the Test Range dummies.
const NAMES=["LEFT ARM","RIGHT ARM","LEFT LEG","RIGHT LEG","HEAD"]
const HEAD=4
# Unscaled weapon damage a limb takes before it comes off, as on the Test Range.
const LIMITS=[76.,76.,108.,108.,95.]
# One-handed shots land anywhere in this cone (radians). It widens while firing.
const BLOOM=.075
const BLOOM_SHOT=.02
const BLOOM_MAX=.07
const HEADBUTT_DAMAGE=35
const HEADBUTT_REACH=1.55
const HEADBUTT_DELAY=.8
const HOP_TIME=.69
const CRAWL_EYE=.46
const CRAWL_BACK=.45
var smooth=Vector3.ZERO

func enabled():
 return ctx.box_map()!=null

func missing(lost,i):
 return (lost&(1<<i))!=0

func arms(lost):
 return 2-(lost&1)-((lost>>1)&1)

func legs(lost):
 return 2-((lost>>2)&1)-((lost>>3)&1)

# No limbs left downs a hunter. Unlike a lost head, this can be revived.
func finished(lost):
 return missing(lost,HEAD) or lost&15==15

func clear():
 ctx.lost=0
 ctx.wear=[0.,0.,0.,0.,0.]
 ctx.bloom=0.

func is_host():
 return not ctx.party.active or ctx.party.hosting

# Damage

# Returns true when this hit takes the head or the last limb.
func wound(id,i,damage,dir):
 var s=ctx.pvp.state(id)
 if not enabled() or i<0 or s==null or missing(s.lost,i): return false
 s.wear[i]+=damage
 if s.wear[i]<LIMITS[i]: return false
 sever(id,i,dir)
 return finished(s.lost)

func sever(id,i,dir):
 var s=ctx.pvp.state(id)
 if s==null or missing(s.lost,i): return
 s.lost|=1<<i
 s.wear[i]=0.
 drop(id,i,dir)
 ctx.party.relay("sever",[id,i,dir])

# Blasts take the closest limbs. The head only comes off to gunfire.
func blast(id,p,ratio):
 if not enabled() or ratio<.55: return
 var s=ctx.pvp.state(id)
 var rows=[]
 for v in ctx.pvp.volumes(s,true):
  if v[4]>=0 and v[4]<HEAD: rows.append([p.distance_squared_to((v[1]+v[2])*.5),v[4],((v[1]+v[2])*.5-p).normalized()])
 rows.sort_custom(func(a,b): return a[0]<b[0])
 for row in rows.slice(0,2 if ratio>.78 else 1): sever(id,row[1],row[2])
 if finished(s.lost): s.hp=0

func restore(id):
 var s=ctx.pvp.state(id)
 s.lost=0
 s.wear=[0.,0.,0.,0.,0.]

# Detached copy of the visible meshes. Every peer runs its own.
func drop(id,i,dir):
 var rig=ctx.party.avatars.get(id)
 if id==ctx.party.local_id: rig=ctx.party.local_rig if ctx.party.medical_camera and is_instance_valid(ctx.party.local_rig) else ctx.avatar
 if id<0: rig=ctx.gunmen.entry(id).rig
 if not is_instance_valid(rig): return
 var nodes=[]
 for k in parts(i): nodes.append(rig.get_child(k))
 var origin=nodes[0].global_position
 var rb=ctx.ragdoll.physics_body(origin,Vector3.ONE*.19,[4.,4.,5.,5.,4.][i])
 for node in nodes:
  var copy=MeshInstance3D.new()
  copy.mesh=node.mesh
  copy.material_override=node.material_override
  rb.add_child(copy)
  copy.global_transform=node.global_transform
 # A dark cut face at the joint.
 var cut=rb.to_local(rig.to_global(joint(rig,i)))
 ctx.shape(rb,cut,Vector3.ONE*[.15,.15,.16,.16,.17][i],"812330",1)
 ctx.anatomy.fit_fragment(rb)
 ctx.carcasses.fling(rb,dir if dir.length_squared()>.001 else Vector3.UP,4.)
 for k in 3: ctx.projectiles.burst(rig.to_global(joint(rig,i)),"872633")
 ctx.sound.impact_sound(origin,1.,-7.)

# Child indices of a dressed hunter rig. A thigh stays behind as the stump.
func parts(i):
 if i==HEAD: return [2,3,4,5]
 var base=6+7*(i%2)
 return [base+2,base+3,base+4] if i<2 else [base+1,20+i%2]

func joint(rig,i):
 if i==HEAD: return Vector3(0,.48,0)
 var d=(i%2)*2.-1.
 if i<2: return Vector3(.255*d,.356,0)
 return rig.get_child(6+7*(i%2)).position*2.-Vector3(.129*d,-.09,0)

# Rules for the hunter currently swapped onto ctx

func enforce(dt):
 ctx.bloom=move_toward(ctx.bloom,0.,dt*.12)
 if ctx.lost==0: return
 var count=arms(ctx.lost)
 if count<2:
  if ctx.reload_time>0.:
   ctx.reload_time=0.
   ctx.magnum_stop=-1.
   ctx.twin_stop=-1.
  if ctx.slot==3: ctx.handling.change_slot(0)
 if count==0 and ctx.charge_kind!="": ctx.ragdoll.drop_charge()

func can_reload():
 return arms(ctx.lost)==2

func blocks_slot(next):
 if ctx.lost==0 or not is_host(): return false
 var count=arms(ctx.lost)
 if count==1 and next==3 and ctx.party.sim_id==ctx.party.local_id: ctx.say("THE RPG NEEDS TWO HANDS",1.4)
 return count==0 or (count==1 and next==3)

# Shared by every pellet of a shot, so a one-handed gun misses as a whole.
func shot_offset():
 if arms(ctx.lost)!=1: return Vector2.ZERO
 var cone=BLOOM+ctx.bloom
 ctx.bloom=minf(BLOOM_MAX,ctx.bloom+BLOOM_SHOT)
 return Vector2.from_angle(randf()*TAU)*sqrt(randf())*cone

func headbutt():
 if ctx.cd>0. or ctx.switch_time>0.: return
 ctx.utilities.slash()
 ctx.cd=HEADBUTT_DELAY

func pace(speed,run,aiming):
 var count=legs(ctx.lost)
 if count==2: return speed
 if count==0: return (1.5 if run else 1.15)*(.75+.3*cos(ctx.stride*2.))
 var hop=2.3 if aiming else (4.2 if run else 3.3)
 return hop*(.35+sin(PI*flight(ctx.stride)))

func eye(low):
 if legs(ctx.lost)==0: return CRAWL_EYE
 return 1.03 if low else 1.68

func jump_speed():
 return [0.,.72,1.][legs(ctx.lost)]*ctx.JUMP_SPEED

# Hop progress. Finish a hop that has already left the ground before resting.
func flight(stride):
 return clampf((fposmod(stride/TAU,1.)-.24)/.55,0.,1.)

func advance(dt):
 var moving=ctx.speed.length()
 var count=legs(ctx.lost)
 if count==2: return dt*ctx.appearance.stride_rate(moving)
 if count==0: return dt*5.7*minf(1.3,moving/1.15)
 var u=fposmod(ctx.stride/TAU,1.)
 var step=dt*TAU/HOP_TIME
 if moving>.3: return step
 return minf(step,(1.-u)*TAU) if u>.02 else 0.

# Footfall counter. Hops land once per cycle, a crawl makes no boot sound.
func beat(stride,lost):
 match legs(lost):
  2: return int(stride/PI)
  1: return floori(stride/TAU+.21)
 return 0

# Camera

func view_offset():
 var lift=0.
 var roll=0.
 match legs(ctx.lost):
  1:
   var f=flight(ctx.stride)
   lift=.8*f*(1.-f)-.07*maxf(0.,sin(ctx.stride+.5))
   roll=(1. if missing(ctx.lost,2) else -1.)*.03+.022*sin(ctx.stride)
  0:
   lift=.026*cos(ctx.stride*2.)
   roll=.04*cos(ctx.stride)
 var butt=sin(PI*clampf(ctx.swing/.43,0.,1.)) if arms(ctx.lost)==0 else 0.
 return Vector3(lift,roll,butt)

func apply_view(dt,smoothed=false):
 var v=view_offset() if ctx.lost else Vector3.ZERO
 if smoothed:
  # Snapshots arrive at 30 Hz. Ease the bob between them.
  smooth=smooth.lerp(v,1.-exp(-dt*28.))
  v=smooth
 if v.is_zero_approx(): return
 ctx.cam.position+=Vector3.UP*v.x+Vector3.FORWARD.rotated(Vector3.UP,ctx.yaw)*.3*v.z
 ctx.cam.rotation.x-=.34*v.z
 ctx.cam.rotation.z+=v.y

# First person arms

func mirror_gun():
 if missing(ctx.lost,1) and not missing(ctx.lost,0):
  ctx.weapon.position.x*=-1.
  ctx.weapon.rotation.y*=-1.
  ctx.weapon.rotation.z*=-1.

func gun_hands():
 if ctx.lost&3==0 and not ctx.weapon.get_meta("maimed",false): return
 ctx.weapon.set_meta("maimed",ctx.lost&3!=0)
 var left=not missing(ctx.lost,0)
 var right=not missing(ctx.lost,1)
 ctx.support.visible=left
 for tag in ["Sleeve0","Wrist0","Elbow"]: ctx.cam.get_node(tag).visible=left
 for tag in ["Sleeve1","Wrist1"]: ctx.cam.get_node(tag).visible=right
 ctx.weapon.get_node("GripHand").visible=right
 if not right: ctx.support.position=Vector3(-.023,-.1,.046)
 if not left and not right: ctx.weapon.hide()

# The knife is drawn in the right hand. Flip the whole model for a left-hander.
func tool_hands():
 if ctx.lost&3==0 and not ctx.weapon.get_meta("maimed",false): return
 ctx.weapon.set_meta("maimed",ctx.lost&3!=0)
 var single=arms(ctx.lost)<2
 var at=ctx.weapon.get_node("Grip0").get_index()
 for k in 3: ctx.weapon.get_child(at+k).visible=not single
 if missing(ctx.lost,1):
  ctx.weapon.position.x*=-1.
  ctx.weapon.rotation.y*=-1.
  ctx.weapon.rotation.z*=-1.
  ctx.weapon.scale=Vector3(-1,1,1)
 if arms(ctx.lost)==0: ctx.weapon.hide()

# World body

func show(rig,lost):
 for i in 5:
  for k in parts(i): rig.get_child(k).visible=not missing(lost,i)
 if rig.has_node("NightOptics"): rig.get_node("NightOptics").visible=not missing(lost,HEAD)

# Hips of a hunter on one or no legs. Shared by the model and the hit volumes.
func root(s):
 var phase=s.stride
 var facing=Basis(Vector3.UP,s.yaw)
 if legs(s.lost)==0:
  var body=Basis(Vector3.UP,s.yaw+.22*sin(phase))*Basis(Vector3.RIGHT,-1.4-.055*sin(phase))*Basis(Vector3.BACK,.145*cos(phase))
  return Transform3D(body,s.origin+facing*Vector3(0,.288+.032*cos(phase*2.),CRAWL_BACK))
 var f=flight(phase)
 var h=.914+.672*f*(1.-f)-.089*maxf(0.,sin(phase+.5))-(1.68-s.height)*.65
 var side=1. if missing(s.lost,2) else -1.
 var lean=.13+.085*cos(phase)
 if arms(s.lost)==0: lean+=.5*sin(PI*clampf(s.swing/.43,0.,1.))
 return Transform3D(facing*Basis(Vector3.RIGHT,-lean)*Basis(Vector3.BACK,side*.084+.049*sin(phase)),s.origin+Vector3.UP*h)

func head_tilt(lost):
 return 1.15 if legs(lost)==0 else 0.

func look(rig,angle):
 if angle==0. and not rig.has_meta("looking"): return
 var pivot=Vector3(0,.475,0)
 var turn=Basis(Vector3.RIGHT,angle)
 var pose=Transform3D(turn,pivot-turn*pivot)
 var nodes=[]
 for k in parts(HEAD): nodes.append(rig.get_child(k))
 if rig.has_node("NightOptics"): nodes.append(rig.get_node("NightOptics"))
 for node in nodes:
  if not node.has_meta("upright"): node.set_meta("upright",node.transform)
  node.transform=pose*node.get_meta("upright")
 if angle==0.: rig.remove_meta("looking")
 else: rig.set_meta("looking",true)

func stumps(rig,lost):
 var holder=rig.get_child(0).get_node_or_null("Stumps")
 if holder==null:
  if lost==0: return
  holder=Node3D.new()
  holder.name="Stumps"
  holder.top_level=true
  rig.get_child(0).add_child(holder)
  for i in 5:
   var cap=ctx.group(holder)
   ctx.shape(cap,Vector3.ZERO,Vector3.ONE*[.155,.155,.17,.17,.2][i],"852330",1)
   ctx.shape(cap,Vector3((i%2*2-1)*.05 if i<2 else 0.,.06 if i==HEAD else (-.05 if i>1 else 0.),0),Vector3.ONE*.075,"e6c494",1)
  ctx.lights.hunter_layer(holder,rig.get_child(0).layers)
 holder.global_transform=rig.global_transform
 for i in 5:
  holder.get_child(i).visible=missing(lost,i)
  holder.get_child(i).position=joint(rig,i)

# s needs lost, origin, yaw, pitch, height, stride, swing and speed.
# first is the local body seen from its own camera, so it sits further back.
func apply(rig,s,first=false,action=""):
 show(rig,s.lost)
 if s.lost==0:
  look(rig,0.)
  stumps(rig,0)
  return
 var facing=Basis(Vector3.UP,s.yaw)
 var grounded=legs(s.lost)
 if grounded<2:
  var body=root(s)
  if first: body.origin+=facing*Vector3.BACK*(.4 if grounded else .45)
  rig.global_transform=body
  if first:
   for k in [0,1,2,3,4,5,11,12,18,19]:
    if rig.get_child(k).has_meta("rest"): rig.get_child(k).transform=rig.get_child(k).get_meta("rest")
 elif arms(s.lost)==0 and s.swing>0. and not first:
  rig.basis=facing*Basis(Vector3.RIGHT,-.5*sin(PI*clampf(s.swing/.43,0.,1.)))
 if not first: look(rig,head_tilt(s.lost))
 var frame=rig.basis.inverse()*facing
 if grounded<2: leg_pose(rig,s,frame,rig.position.y-s.origin.y)
 arm_pose(rig,s,frame,first,action)
 stumps(rig,s.lost)

func leg_pose(rig,s,frame,h):
 var hopping=legs(s.lost)==1
 var phase=s.stride
 var f=flight(phase)
 var air=4.*f*(1.-f)
 for j in 2:
  var d=j*2-1
  var base=6+j*7
  var hip=Vector3(.125*d,-.1,0)
  var knee
  if missing(s.lost,2+j):
   # The unsupported thigh swings behind the planted leg.
   var angle=-.32+sin(phase-.83)*.32 if hopping else 1.14+.08*sin(phase)
   knee=hip+frame*Vector3(.068*d,-.33*cos(angle),.33*sin(angle))
   var low=frame.inverse()*knee
   low.y=maxf(.114-h,low.y)
   ctx.extraction.cin_limb(rig.get_child(base),hip,frame*low,.21)
   continue
  var foot=frame*Vector3(.11*d,.093-h+.25*air,.075+.105*air)
  var delta=(foot-hip).limit_length(.793)
  var ankle=hip+delta
  var pole=frame*Vector3(d*.29,-.35,-1.)
  knee=hip.lerp(ankle,.5)+pole.slide(delta.normalized()).normalized()*sqrt(maxf(.001,.16-.25*delta.length_squared()))
  ctx.extraction.cin_limb(rig.get_child(base),hip,knee,.21)
  ctx.appearance.align_boot(rig.get_child(20+j),rig.get_child(base+1),knee,ankle,frame*Basis(Vector3.RIGHT,-.29*air))

func arm_pose(rig,s,frame,first,action):
 var count=arms(s.lost)
 var crawling=legs(s.lost)==0
 var h=rig.position.y-s.origin.y
 var axis=frame*Basis(Vector3.RIGHT,s.pitch)
 var side=-1. if missing(s.lost,1) else 1.
 var hold=frame*Vector3(.14*side,.12,-.62)+axis*Vector3(0,0,-.2) if crawling else Vector3(.14*side,.35,0)+axis*Vector3(0,0,-.46)
 if not first:
  for j in 2:
   var gun=rig.get_child(22+j)
   gun.position=hold
   if not gun.get_child_count(): continue
   gun.basis=axis
   if count==0: gun.hide()
 var item=rig.get_node_or_null("Ordnance")
 if action!="":
  if not crawling or item==null: return
  item.position=frame*Vector3(.16*side,.2,-.72)
 for j in 2:
  if missing(s.lost,j): continue
  var d=j*2-1
  var shoulder=Vector3(.274*d,.356,0)
  var hand=hold+axis*(Vector3(0,-.062,.04) if j or count==1 else Vector3(-.035,-.062,-.16))
  if first:
   var node=ctx.weapon.get_node_or_null("Grip"+str(j)) if ctx.slot>=2 else (ctx.weapon.get_node("GripHand") if j else ctx.support)
   if node!=null and ctx.weapon.visible: hand=rig.to_local(node.global_position)
  if action!="": hand=item.position+frame*Vector3(.05*d,-.03,.04)
  elif crawling and count==2 and j==0:
   # Pull along with the off hand while the other keeps the gun up.
   hand=frame*Vector3(-.37,.105-h,-.6-.205*sin(s.stride))
  var arm=(hand-shoulder).limit_length(.679)
  var pole=frame*Vector3(d*.88,-.54,.42)
  var elbow=shoulder+arm*.51+pole.slide(arm.normalized()).normalized()*sqrt(maxf(.001,.116-.25*arm.length_squared()))
  var low=frame.inverse()*elbow
  low.y=maxf(.09-h,low.y)
  elbow=frame*low
  var base=6+j*7
  ctx.extraction.cin_limb(rig.get_child(base+2),shoulder,elbow,.155)
  ctx.extraction.cin_limb(rig.get_child(base+3),elbow,shoulder+arm,.12)
  rig.get_child(base+4).position=shoulder+arm

func own_state():
 return {"lost":ctx.lost,"origin":ctx.origin,"yaw":ctx.yaw,"pitch":ctx.pitch,"height":ctx.height,"stride":ctx.stride,"swing":ctx.swing}

# Snapshot layout from party.pack.
func packed_state(s):
 return {"lost":s[52],"origin":s[0],"yaw":s[1],"pitch":s[2],"height":s[3],"stride":s[12],"swing":s[17]}

func hud():
 if ctx.lost==0: return
 var y=606
 for i in 4:
  if not missing(ctx.lost,i): continue
  ctx.rect(25,y,224,24,ctx.INK)
  ctx.txt(41,y+17,NAMES[i]+" LOST",13,ctx.RED)
  y-=27
