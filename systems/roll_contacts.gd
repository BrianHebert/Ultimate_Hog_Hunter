extends RigidBody3D

# Read contacts on the physics step, deform meshes later on the host game tick.
var impacts=[]
var cooldown={}
var prior_linear=Vector3.ZERO
var prior_spin=Vector3.ZERO
var elapsed=0.
var samples=[]
var center=Vector3.ZERO

func _integrate_forces(state):
 elapsed+=state.step
 # Continuous collision detection can slow a body several physics steps
 # before Godot reports the manifold. Keep the incoming patch velocity.
 samples.append([elapsed,prior_linear,prior_spin])
 while samples[0][0]<elapsed-.12: samples.pop_front()
 var frame=state.transform
 var inverse=frame.basis.transposed()
 var strongest={}
 for i in state.get_contact_count():
  if not state.get_contact_collider_object(i) is StaticBody3D: continue
  var arm=state.get_contact_local_position(i)-frame.origin
  var normal=state.get_contact_local_normal(i)
  var point=center+inverse*arm
  var inward=inverse*normal
  var speed=-(prior_linear+prior_spin.cross(arm)).dot(normal)
  for sample in samples:
   speed=maxf(speed,-(sample[1]+sample[2].cross(arm)).dot(normal))
  speed=maxf(speed,state.get_contact_impulse(i).length()/mass)
  if speed<2.6: continue
  var zone=Vector2i(inward.abs().max_axis_index(),0)
  zone.y=signi(roundi(inward[zone.x]))
  if cooldown.get(zone,0.)>elapsed: continue
  if strongest.has(zone) and strongest[zone][2]>=speed: continue
  strongest[zone]=[point,inward,speed]
 for zone in strongest:
  cooldown[zone]=elapsed+.24
  impacts.append(strongest[zone])
 prior_linear=state.linear_velocity
 prior_spin=state.angular_velocity
