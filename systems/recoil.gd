extends "res://systems/system.gd"

# Recoil in three layers, tuned per gun:
#  view kick  moves the aim itself (ctx.kick up, ctx.kick_yaw sideways)
#  gun kick   springs the weapon model back, up and around. It never moves shots
#  heat       widens the spread while a gun is held on the trigger
# Each player runs view and gun kick for their own gun, and sends the aim that
# results. The host owns heat, because it owns the bullets.

const ROCKET=9
const MOUNTED=10
# Angles are in degrees for one shot from the hip.
#  up      climb per shot. left and right bound the random sideways kick
#  first   extra climb on the first round of a trigger pull
#  steady  climb multiplier reached after eight rounds of sustained fire
#  drift   scale on the PATTERN row, the learnable sideways path of an automatic
#  attack  seconds the kick takes to arrive
#  settle  how fast the sights come back, per second
#  keep    share of the climb that stays until the player corrects it
#  heat    spread added per shot and its ceiling, in radians
#  push, rise, roll, stiff, damp  spring motion of the weapon model
const TABLE=[
 # Beretta 92. Light, snappy, back on target almost at once.
 {"up":1.45,"first":1.,"steady":1.,"left":.3,"right":.55,"drift":0.,"attack":.022,"settle":10.,"keep":.04,"heat":[.0055,.03],"push":.024,"rise":.12,"roll":.03,"stiff":520.,"damp":.62},
 # Magnum .44. Rolls high in the hand and takes its time coming down.
 {"up":4.9,"first":1.,"steady":1.,"left":.6,"right":1.3,"drift":0.,"attack":.034,"settle":4.8,"keep":.1,"heat":[.016,.04],"push":.05,"rise":.34,"roll":.1,"stiff":170.,"damp":.55},
 # AK-47. Hard first round, then a wide right-to-left snake.
 {"up":.98,"first":1.75,"steady":.68,"left":.24,"right":.4,"drift":1.05,"attack":.03,"settle":6.,"keep":.3,"heat":[.0034,.028],"push":.036,"rise":.05,"roll":.045,"stiff":330.,"damp":.5},
 # SCAR-H. Heavy but honest: climbs almost straight, leaning left.
 {"up":1.28,"first":1.4,"steady":.8,"left":.2,"right":.12,"drift":.5,"attack":.034,"settle":7.2,"keep":.22,"heat":[.0038,.026],"push":.044,"rise":.042,"roll":.022,"stiff":300.,"damp":.7},
 # M14. A sharp vertical jolt per pull that rewards waiting a beat.
 {"up":2.5,"first":1.,"steady":1.15,"left":.55,"right":.3,"drift":0.,"attack":.026,"settle":7.6,"keep":.12,"heat":[.007,.03],"push":.052,"rise":.075,"roll":.03,"stiff":340.,"damp":.66},
 # Hunting Rifle. One huge shove, a slow heave back to where it was.
 {"up":6.6,"first":1.,"steady":1.,"left":.5,"right":1.2,"drift":0.,"attack":.048,"settle":3.1,"keep":0.,"heat":[0.,0.],"push":.12,"rise":.16,"roll":.07,"stiff":110.,"damp":.72},
 # Double Barrel. Each barrel twists the gun toward its own side.
 {"up":5.4,"first":1.,"steady":1.,"left":.4,"right":.4,"drift":1.5,"attack":.036,"settle":4.2,"keep":.16,"heat":[.01,.02],"push":.095,"rise":.2,"roll":.13,"stiff":150.,"damp":.5},
 # Pump Action. A thump straight into the shoulder, gone before the next shell.
 {"up":4.1,"first":1.,"steady":1.,"left":.7,"right":.5,"drift":0.,"attack":.04,"settle":5.4,"keep":.06,"heat":[.004,.01],"push":.085,"rise":.13,"roll":.05,"stiff":210.,"damp":.68},
 # Bison LMG. Bucks hard on the first rounds, then keeps climbing and wandering.
 {"up":1.3,"first":2.3,"steady":.72,"left":.65,"right":.65,"drift":.95,"attack":.04,"settle":3.6,"keep":.42,"heat":[.0022,.034],"push":.044,"rise":.042,"roll":.07,"stiff":240.,"damp":.42},
 # RPG. The tube jumps and the whole view rocks.
 {"up":5.8,"first":1.,"steady":1.,"left":1.4,"right":.3,"drift":0.,"attack":.06,"settle":2.7,"keep":.1,"heat":[0.,0.],"push":.15,"rise":.1,"roll":.09,"stiff":95.,"damp":.6},
 # Truck minigun. Constant shudder that slowly walks the barrels up.
 {"up":.085,"first":1.,"steady":1.,"left":.12,"right":.12,"drift":0.,"attack":.02,"settle":0.,"keep":1.,"heat":[0.,0.],"push":0.,"rise":0.,"roll":0.,"stiff":300.,"damp":.6}]
# Sideways path by round, repeated from the ninth onward. Positive is right.
const PATTERN={
 2:[0.,.2,.5,.8,1.,.7,.1,-.5,-.9,-1.,-.7,-.2,.4,.8,.6,0.],
 3:[0.,-.3,-.6,-.8,-.9,-.7,-.4,0.,.3,.4,.2,-.2,-.5,-.6,-.4,0.],
 8:[.3,-.6,.9,-.4,-1.,.6,.2,-.8,1.,-.3,.7,-.9,.1,.8,-.6,-.2]}
const HIP=1.
const SIGHTS=.74
const CROUCH=.82
const ONE_HANDED=1.7
# Match grips tame sideways kick a little more than climb.
const GRIP_UP=.23
const GRIP_SIDE=.28

var pending=Vector2.ZERO
var quiet=9.
var string=0
var last=0
# Weapon springs: back, rise, roll, yaw.
var pose=Vector4.ZERO
var rate=Vector4.ZERO
var belt=-1

# True while ctx holds the hunter this machine is playing.
func mine():
 return not ctx.party.active or not ctx.party.hosting or ctx.party.sim_id==1

func hold():
 var factor=lerpf(HIP,SIGHTS,ctx.ads)
 # Magnified sights exaggerate every degree, so ease the angle with the zoom.
 factor*=lerpf(1.,lerpf(1.,ctx.cam.fov/76.,.5),ctx.ads)
 if ctx.height<1.3: factor*=CROUCH
 if ctx.limbs.arms(ctx.lost)==1: factor*=ONE_HANDED
 return factor

# One round left the gun. side is the barrel for the double, else 0.
func shot(id,side=0.):
 if not mine(): return
 var g=TABLE[id]
 if quiet>maxf(.24,(ctx.guns[id][4] if id<9 else .1)*1.8) or id!=last: string=0
 last=id
 quiet=0.
 var grip=ctx.profile.kit()[1] if id<9 else 0
 var up=g.up*randf_range(.9,1.)*(g.first if string==0 else lerpf(1.,g.steady,minf(1.,string/8.)))
 var across=randf_range(-g.left,g.right)
 if PATTERN.has(id):
  var path=PATTERN[id]
  across+=g.drift*path[string if string<path.size() else 8+(string-8)%(path.size()-8)]
 across+=g.drift*side
 string+=1
 up*=1.-GRIP_UP*grip
 across*=1.-GRIP_SIDE*grip
 if id==MOUNTED:
  ctx.elevation=clampf(ctx.elevation+deg_to_rad(up),-.57,.72)
  ctx.traverse=clampf(ctx.traverse+deg_to_rad(across),0.,PI)
  return
 # Positive yaw turns left.
 pending+=Vector2(-deg_to_rad(across),deg_to_rad(up))*hold()
 var speed=sqrt(g.stiff)*2.
 var lean=signf(across) if across!=0. else 1.
 rate+=Vector4(g.push,g.rise,-g.roll*lean,-g.rise*.22*lean)*speed*(1.-.15*grip)

# Spread for the next shot, then what it costs the one after.
func spread(base,sights):
 return base+ctx.gun_heat*lerpf(1.,.28,sights)

func warm(id):
 var heat=TABLE[id].heat
 ctx.gun_heat=minf(heat[1],ctx.gun_heat+heat[0])

# Cools only once the gun could have fired again and did not.
func cool(dt):
 if ctx.cd<-.03: ctx.gun_heat=move_toward(ctx.gun_heat,0.,dt*.085)

# Once per frame for the local hunter, before the camera is placed.
func tick(dt):
 if not mine(): return
 var g=TABLE[last]
 quiet+=dt
 var step=pending*(1.-exp(-dt*2.6/g.attack))
 pending-=step
 ctx.kick_yaw+=step.x
 ctx.kick=minf(ctx.kick+step.y,maxf(ctx.kick,1.44-ctx.pitch))
 # Barely recenter while the trigger is down, then ease home.
 var wait=(ctx.guns[last][4]*1.25 if last in [2,3,8] else g.attack*2.)
 var back=1.-exp(-dt*g.settle*(1. if quiet>wait else .05))
 var drop=Vector2(ctx.kick_yaw,ctx.kick)*back
 ctx.kick_yaw-=drop.x
 ctx.kick-=drop.y
 ctx.yaw+=drop.x*g.keep
 ctx.pitch=clampf(ctx.pitch+drop.y*g.keep,-1.44,1.44)
 spring(dt,g)

func spring(dt,g):
 var left=minf(dt,.1)
 var drag=2.*g.damp*sqrt(g.stiff)
 while left>0.:
  var step=minf(left,.008)
  rate+=(-g.stiff*pose-drag*rate)*step
  pose+=rate*step
  left-=step

# Pulling against the kick spends it first, so the sights do not dip below the
# target when the gun settles. Takes and returns a yaw, pitch change.
func counter(turn):
 for axis in 2:
  var have=ctx.kick_yaw if axis==0 else ctx.kick
  if have*turn[axis]>=0.: continue
  var spent=signf(turn[axis])*minf(absf(turn[axis]),absf(have))
  if axis==0: ctx.kick_yaw+=spent
  else: ctx.kick+=spent
  turn[axis]-=spent
 return turn

# Weapon model offsets. Laser guns shoot along the model, so those only slide.
func model():
 if not mine(): return Vector4.ZERO
 var ease=lerpf(1.,.34,ctx.ads)
 if ctx.slot<2 and ctx.profile.kit()[0]: return Vector4(maxf(-.01,pose.x),0.,0.,0.)
 return Vector4(maxf(-.01,pose.x)*lerpf(1.,.7,ctx.ads),pose.y*ease,pose.z*ease,pose.w*ease)

# Keep looking where the kick left the view when the gun is put away.
func release():
 ctx.pitch=clampf(ctx.pitch+ctx.kick,-1.44,1.44)
 ctx.yaw+=ctx.kick_yaw
 clear()

func clear():
 ctx.kick=0.
 ctx.kick_yaw=0.
 ctx.gun_heat=0.
 if not mine(): return
 pending=Vector2.ZERO
 pose=Vector4.ZERO
 rate=Vector4.ZERO
 string=0
 quiet=9.

# Guests learn of their own shots from the snapshot, before it is applied.
func watch(s):
 if s[5]==ctx.slot and s[5]<2 and ctx.run_guns[s[5]]==s[49][s[5]]:
  for i in mini(3,ctx.ammo-s[7]):
   var side=0.
   if ctx.selected==6: side=-1. if (ctx.twin_live&~s[35])&1 else 1.
   shot(ctx.selected,side)
 if s[5]==3 and ctx.slot==3 and s[16]<ctx.rockets: shot(ROCKET)
 var now=ctx.mounts[ctx.gun_side].belt if ctx.gun_side and not ctx.practice else -1
 if belt>now and now>=0:
  for i in mini(3,belt-now): shot(MOUNTED)
 belt=now
