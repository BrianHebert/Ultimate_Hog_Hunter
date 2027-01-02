extends RefCounted

# How every truck in the game drives: engine, brakes, steering, tire grip, slopes
# and suspension. These are the Harvest Flats rules. No map may override them, so a
# new map only has to say how high its ground is and what stands in the way.
# In this space the nose points down -x and +z is the left side.
const TOP_SPEED=22.
const REVERSE_SPEED=6.
const GRAVITY=12.
const DROOP=.10
const PULL=5.2           # two tons: first gear pulls this hard, and no hill steeper than it
const POWER=42.          # the faster it goes the less is left to speed up with
const CORNER=12.         # how hard it corners, in m/s2, before the tires let go
const SPRING=GRAVITY/(4.*(DROOP-.045))
const DAMPING=6.5
const PATCHES=[Vector3(-1.94,0,-1.087),Vector3(-1.94,0,1.087),Vector3(2.22,0,-1.087),Vector3(2.22,0,1.087)]
# Speed left with 0 to 4 wheels missing.
const LIMP=[1.,.27,.1,0.,0.]
var patches=PATCHES
var top_speed=TOP_SPEED
var limp=LIMP            # a map may let a truck roll on better without a wheel
var center=Vector3(.14,1.02,0)
var turn_input=0.
var spin_rate=0.
var drift=0.
var steering_yaw=0.
var wheel_mask=15
var crest_velocity=0.
var crest_air=false
var air_spin=Vector3.ZERO
var supported=4
# Where the ground is a real hillside (see springs_on) these come from the springs:
# how steep it lies under the tires, and how much of the truck's weight they carry.
var hills=false
var grade=Vector3.ZERO
var load=1.
var surface=1.           # 1 dry ground, less on snow, next to nothing on ice
var tidy=false            # holds the road: only the handbrake makes it slide
var spinning=0.          # the tires turn faster than the ground goes by
# What the last call to springs() ran into.
var strike=0.
var patch=Vector3.ZERO
var rolled_over=false

func reset():
 drift=0.
 steering_yaw=0.
 wheel_mask=15
 crest_velocity=0.
 crest_air=false
 air_spin=Vector3.ZERO
 supported=4
 grade=Vector3.ZERO
 load=1.
 spinning=0.

func limit(throttle,drag,lost):
 return (top_speed if throttle>0 else REVERSE_SPEED)*(1.-drag)*limp[lost]

# One small step along the ground. Returns the new velocity and heading.
# slope is how far the nose points downhill (back axis height), cap an outside limit.
func steer(velocity,angle,throttle,turn,brake,limit_speed,whole,slope,sub,cap=INF):
 var drive_basis=Basis(Vector3.UP,angle)
 var forward=-drive_basis.x
 var speed=velocity.dot(forward)
 var steering=absf(turn)>.1
 var handbrake=brake and steering and speed>4. and whole
 var lateral=velocity.dot(drive_basis.z)
 var catching=turn*lateral< -1.5
 var counter=turn*turn_input<0. or catching
 turn_input=move_toward(turn_input,turn,sub*(10.5 if counter else ((5. if tidy else 3.5) if not steering else (4.2 if tidy else 6.3))))
 if not crest_air:
  drift=move_toward(drift,1. if handbrake else 0.,sub*(6.5 if handbrake else ((3.9 if catching else 1.55) if not tidy else 4.5)))
  var goal=clampf(throttle*limit_speed,-cap,cap)
  var decel=17.
  if handbrake:
   goal=limit_speed*.94 if throttle>0. else 0.
   decel=5.8
  elif brake: goal=0.
  elif throttle==0.: decel=1.75
  elif speed*goal>=0.: decel=8.6
  # Count lateral momentum toward the speed cap while power sliding.
  if goal*speed>0.:
   goal=signf(goal)*sqrt(maxf(0.,goal*goal-pow(velocity.dot(drive_basis.z),2)))
  var traction=minf(1.,supported*.4)
  spinning=0.
  if hills:
   # An engine only has so much power: it pulls hard from a stop and less the
   # faster you go. The tires pass on no more than the weight on them allows.
   var way=signf(goal-speed)
   var steep=grade.dot(forward)*way
   var stretch=1.+grade.length_squared()
   if throttle!=0. and not brake:
    if speed*goal>=0. and absf(speed)>absf(goal): decel=2.2
    elif speed*goal>=0.: decel=minf(PULL,POWER/maxf(absf(speed),1.))*sqrt(stretch)
    else: decel=9.5
   elif brake and not handbrake: decel=10.5
   elif throttle==0.: decel=1.1
   var hold=(1.42 if brake or speed*goal<0. else .86)*surface*GRAVITY*load*stretch/maxf(.35,1.+.86*steep)
   if decel>hold:
    if throttle!=0. and not brake: spinning=clampf((decel-hold)/decel*1.6,0.,1.)
    decel=hold
   traction=1.
  elif not brake and absf(speed)>.4:
   # Gravity resists uphill acceleration and carries a coasting truck downhill.
   var grade=slope*GRAVITY*sub*traction
   if throttle==0. or (grade*speed<0. and absf(speed)<absf(goal)):
    velocity+=forward*grade
  velocity+=forward*(move_toward(speed,goal,sub*decel*traction)-speed)
  speed=velocity.dot(forward)
 # Let the body keep rotating briefly on release, but catch countersteer quickly.
 var desired_yaw=-turn_input*clampf(speed*.235,-1.32,1.5+drift*.52)
 # No sharper than the tires can follow, or the nose turns and the truck does not.
 if tidy: desired_yaw=clampf(desired_yaw,-1.,1.)*1. if absf(speed)<.01 else clampf(desired_yaw,-CORNER*maxf(.3,surface)*lerpf(1.,1.9,drift)/maxf(absf(speed),4.),CORNER*maxf(.3,surface)*lerpf(1.,1.9,drift)/maxf(absf(speed),4.))
 # Ease off to tighten the line, or steer against the slide to catch it.
 var response=21. if catching else (11. if steering else 6.8)
 if steering and not handbrake:
  response+=3.
  if catching: desired_yaw*=.94
 if catching: desired_yaw*=.87
 if absf(speed)<.5: steering_yaw=0.
 elif not crest_air: steering_yaw=lerpf(steering_yaw,desired_yaw,1.-exp(-response*sub))
 angle+=(steering_yaw+spin_rate)*sub
 if not crest_air:
  # The chassis yaws ahead of the tyres. Grip bends momentum back into line.
  var side=Vector3.BACK.rotated(Vector3.UP,angle)
  var slip=velocity.dot(side)
  # Firm at parking speeds, loose on fast bends even without the handbrake.
  var fast=smoothstep(4.,12.,velocity.length())
  var corner=fast*absf(turn_input)
  var power=clampf(throttle,0.,1.)
  var road_grip=lerpf(7.2,5.1,fast)
  road_grip=lerpf(road_grip,3.72-power*.95,corner)
  var grip=lerpf(road_grip,1.64,drift)
  if catching: grip=maxf(grip,4.6)
  if not steering: grip+=2.*(1.-drift)
  if tidy: grip=lerpf(13.,grip,drift)
  # Stop a deep power slide from winding up into a spin.
  grip+=smoothstep(.77,.96,absf(slip)/maxf(.01,velocity.length()))*1.7
  if brake and not handbrake: grip=10.
  grip*=minf(1.,supported*.4)
  var before=velocity.length()
  var correction=slip*(1.-exp(-sub*grip))
  # Slide instead of transmitting unlimited lateral force through the tires.
  var grip_limit=GRAVITY*sub*(.70 if handbrake else .86)
  if tidy: grip_limit*=lerpf(1.95,1.,drift)
  if hills: grip_limit*=surface*clampf(load,0.,1.6)*(1.-.45*spinning)
  correction=clampf(correction,-grip_limit,grip_limit)
  velocity-=side*correction
  if absf(speed)>3. and not (brake and not handbrake) and surface>.5:
   var retained=lerpf(.94,.84,drift)*smoothstep(.35,.8,absf(speed)/maxf(.01,before))
   velocity=velocity.normalized()*lerpf(velocity.length(),before,retained)
 return [velocity,angle]

# Resolve the suspension at the same substep rate as horizontal movement.
# Each corner can push the chassis up but never pull it down onto the road.
# floor_at takes a point and gives the ground height, lost is the missing wheels.
func springs(previous,at,yaw_delta,accel,dt,floor_at,lost):
 var basis=(Basis(Vector3.UP,yaw_delta)*previous.basis).orthonormalized()
 var spin=air_spin.length()
 if spin>.0001: basis=Basis(air_spin/spin,spin*dt)*basis
 at.y=previous.origin.y+crest_velocity*dt-.5*GRAVITY*dt*dt
 var pose=Transform3D(basis,at)
 var lift=0.
 var torque=Vector3.ZERO
 strike=0.
 patch=Vector3.ZERO
 rolled_over=false
 supported=0
 wheel_mask=0
 var forward_axis=Vector3(basis.x.x,0.,basis.x.z).normalized()
 var side_axis=forward_axis.cross(Vector3.UP)
 var roll_arm=0.
 for i in 4:
  var foot=patches[i]
  # A missing wheel leaves the lower frame supporting this corner.
  if lost.has(i): foot.y=.345
  var world=pose*foot
  var gap=world.y-floor_at.call(world)
  if gap>=DROOP: continue
  var old=previous*foot
  var closing=(old.y-floor_at.call(old)-gap)/dt
  var compression=DROOP-gap
  # Progressive bump stops absorb big hits without a second launch.
  var bump=maxf(0.,-gap-.04)
  var damping=DAMPING+16.*smoothstep(0.,.08,bump)
  var force=maxf(0.,SPRING*compression+damping*closing+bump*280.)
  if force<=0.: continue
  supported+=1
  wheel_mask|=1<<i
  lift+=force
  # Use the horizontal distance to the center of mass. On a side slope
  # the downhill wheels have less leverage to keep the truck upright.
  var lever=basis*(foot-center)
  torque.x-=lever.dot(side_axis)*force/2.4
  torque.z+=lever.dot(forward_axis)*force/5.8
  roll_arm+=maxf(0.,-lever.y)*force
  if closing>strike:
   strike=closing
   patch=foot
 crest_velocity-=GRAVITY*dt
 if supported:
  # Tire force acts at the road, below the center of mass. Bound it by
  # the available grip so a skid cannot create unlimited roll torque.
  var force_height=roll_arm/lift
  var tire_accel=accel.limit_length(lift*1.28)
  torque.x-=force_height*tire_accel.dot(side_axis)/2.4
  torque.z+=force_height*tire_accel.dot(forward_axis)/5.8
 return [pose,lift,torque,forward_axis,side_axis]

# The same on a real hillside. Every tire pushes off at a right angle to the ground it
# stands on, so a slope takes speed away instead of throwing the truck into the air.
# normal_at gives that angle. Also returns what the slopes do to the speed.
func springs_on(previous,at,yaw_delta,accel,dt,floor_at,normal_at,lost,speed_now):
 var basis=(Basis(Vector3.UP,yaw_delta)*previous.basis).orthonormalized()
 var spin=air_spin.length()
 if spin>.0001: basis=Basis(air_spin/spin,spin*dt)*basis
 at.y=previous.origin.y+crest_velocity*dt-.5*GRAVITY*dt*dt
 var pose=Transform3D(basis,at)
 var lift=0.
 var torque=Vector3.ZERO
 var push=Vector3.ZERO
 var lean=Vector3.ZERO
 strike=0.
 patch=Vector3.ZERO
 rolled_over=false
 supported=0
 wheel_mask=0
 var forward_axis=Vector3(basis.x.x,0.,basis.x.z).normalized()
 var side_axis=forward_axis.cross(Vector3.UP)
 var roll_arm=0.
 var motion=speed_now+Vector3.UP*crest_velocity
 var turn=air_spin+Vector3.UP*(yaw_delta/maxf(dt,.0001))
 for i in 4:
  var foot=patches[i]
  if lost.has(i): foot.y=.345
  var world=pose*foot
  var n=normal_at.call(world)
  var gap=(world.y-floor_at.call(world))*n.y
  if gap>=DROOP: continue
  var arm=basis*(foot-center)
  var closing=-(motion+turn.cross(arm)).dot(n)
  var compression=minf(DROOP-gap,.5)
  var bump=clampf(-gap-.04,0.,.4)
  var damping=DAMPING+16.*smoothstep(0.,.08,bump)
  # The stops take the blow. They do not give it back.
  var force=maxf(0.,SPRING*compression+damping*closing+bump*280.*smoothstep(-1.1,-.3,closing))
  if force<=0.: continue
  supported+=1
  wheel_mask|=1<<i
  var up=force*n.y
  lift+=up
  push+=Vector3(n.x,0.,n.z)*force
  lean-=Vector3(n.x,0.,n.z)/maxf(n.y,.3)
  torque.x-=arm.dot(side_axis)*up/2.4
  torque.z+=arm.dot(forward_axis)*up/5.8
  roll_arm+=maxf(0.,-arm.y)*up
  if closing>strike:
   strike=closing
   patch=foot
 # Heavy in the air, so a hilltop is a hop and not a flight.
 crest_velocity-=(GRAVITY if supported else GRAVITY+8.)*dt
 # Eased, so one bad stone does not count as a cliff.
 var ease_=1.-exp(-dt*18.)
 grade=grade.lerp(lean/maxi(1,supported),ease_)
 load=lerpf(load,clampf(lift/GRAVITY,0.,1.8),ease_)
 if supported:
  var force_height=roll_arm/lift
  var tire_accel=(accel+push).limit_length(lift*1.28)
  torque.x-=force_height*tire_accel.dot(side_axis)/2.4
  torque.z+=force_height*tire_accel.dot(forward_axis)/5.8
 return [pose,lift,torque,forward_axis,side_axis,push*dt]

# Second half of a spring step, after the map has dealt with anything hard.
func settle(made,dt):
 var basis=made[0].basis
 crest_air=supported==0
 crest_velocity+=made[1]*dt
 air_spin+=(made[3]*made[2].x+made[4]*made[2].z)*dt
 # The load has passed the outside tire line: the caller should let it roll.
 var bank=basis.z.y
 if hills and basis.y.y<.16:
  # On its tail, its nose or its roof: that is no longer driving.
  rolled_over=true
  return
 rolled_over=absf(bank)>.68 and bank*air_spin.dot(made[3])<0. and supported<=2 and basis.y.y<.75
 if rolled_over: return
 air_spin.y=0.
 # Angular drag dissipates spin without steering the chassis toward level.
 if not hills: air_spin*=exp(-dt*(.72 if supported==0 else 1.1))
 else:
  # Weight, tires and springs settle it onto the hill. What would tip it further
  # away from the ground dies off much quicker than what brings it back.
  var flat=Vector3(-grade.x,1.,-grade.z).normalized()
  var off=basis.y.cross(flat)
  var away=air_spin.dot(off)<0. and supported>0
  air_spin*=exp(-dt*((3.+30.*off.length()) if away else (1.2 if supported==0 else 2.4)))
  if supported and supported<4: air_spin+=off*dt*9.

# Upright, slow to spin and on its tires again after a tumble? Counts the tires down.
func standing(pose,spin,floor_at,lost):
 var count=0
 wheel_mask=0
 if pose.basis.y.y<=.69 or spin.length()>=2.5: return 0
 for i in 4:
  if lost.has(i): continue
  var wheel=pose*patches[i]
  var gap=wheel.y-floor_at.call(wheel)
  if gap>=-.19 and gap<=DROOP+.065:
   count+=1
   wheel_mask|=1<<i
 return count

# How far a wheel rides up into its arch or hangs down.
func stroke(pose,i,floor_at):
 var p=pose*patches[i]
 return clampf(floor_at.call(p)-p.y+.045,.045-DROOP,.14)
