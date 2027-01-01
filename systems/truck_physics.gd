extends RefCounted

# How every truck in the game drives: engine, brakes, steering, tire grip, slopes
# and suspension. These are the Harvest Flats rules. No map may override them, so a
# new map only has to say how high its ground is and what stands in the way.
# In this space the nose points down -x and +z is the left side.
const TOP_SPEED=22.
const REVERSE_SPEED=6.
const GRAVITY=12.
const DROOP=.10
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
 turn_input=move_toward(turn_input,turn,sub*(10.5 if counter else (3.5 if not steering else 6.3)))
 if not crest_air:
  drift=move_toward(drift,1. if handbrake else 0.,sub*(6.5 if handbrake else (3.9 if catching else 1.55)))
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
  if not brake and absf(speed)>.4:
   # Gravity resists uphill acceleration and carries a coasting truck downhill.
   var grade=slope*GRAVITY*sub*traction
   if throttle==0. or (grade*speed<0. and absf(speed)<absf(goal)):
    velocity+=forward*grade
  velocity+=forward*(move_toward(speed,goal,sub*decel*traction)-speed)
  speed=velocity.dot(forward)
 # Let the body keep rotating briefly on release, but catch countersteer quickly.
 var desired_yaw=-turn_input*clampf(speed*.235,-1.32,1.5+drift*.52)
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
  # Stop a deep power slide from winding up into a spin.
  grip+=smoothstep(.77,.96,absf(slip)/maxf(.01,velocity.length()))*1.7
  if brake and not handbrake: grip=10.
  grip*=minf(1.,supported*.4)
  var before=velocity.length()
  var correction=slip*(1.-exp(-sub*grip))
  # Slide instead of transmitting unlimited lateral force through the tires.
  var grip_limit=GRAVITY*sub*(.70 if handbrake else .86)
  correction=clampf(correction,-grip_limit,grip_limit)
  velocity-=side*correction
  if absf(speed)>3. and not (brake and not handbrake):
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

# Second half of a spring step, after the map has dealt with anything hard.
func settle(made,dt):
 var basis=made[0].basis
 crest_air=supported==0
 crest_velocity+=made[1]*dt
 air_spin+=(made[3]*made[2].x+made[4]*made[2].z)*dt
 # The load has passed the outside tire line: the caller should let it roll.
 var bank=basis.z.y
 rolled_over=absf(bank)>.68 and bank*air_spin.dot(made[3])<0. and supported<=2 and basis.y.y<.75
 if rolled_over: return
 air_spin.y=0.
 # Angular drag dissipates spin without steering the chassis toward level.
 air_spin*=exp(-dt*(.72 if supported==0 else 1.1))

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
