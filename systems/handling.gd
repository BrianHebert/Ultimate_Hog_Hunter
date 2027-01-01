extends "res://systems/system.gd"

# Weapon switching, reload state, first-person arms and cycling.

func reset_twin():
 ctx.twin_live=3
 ctx.twin_spent=0
 ctx.twin_initial=3
 ctx.twin_hulls=0
 ctx.twin_stop=-1.
 ctx.twin_missing=0

func twin_start(i):
 return .285+i*.235 if ctx.twin_missing==2 else .36

func twin_span():
 return .235 if ctx.twin_missing==2 else .33

func twin_count():
 return (ctx.twin_live&1)+((ctx.twin_live>>1)&1)

func sync_twin():
 # Also handle fresh equipment and game modes that directly assign ammo.
 if ctx.ammo!=twin_count():
  ctx.twin_live=[0,2,3][clampi(ctx.ammo,0,2)]
  ctx.twin_spent=3^ctx.twin_live

func load_twin(t):
 if t>=.22: ctx.twin_spent=0
 for i in 2:
  if twin_count()<load_limit() and t>=twin_start(i)+twin_span()*.76: ctx.twin_live|=1<<i
 ctx.ammo=twin_count()

func magnum_angle(count,cooldown):
 var step=smoothstep(.035,.188,ctx.guns[1][4]-cooldown)
 return (6-count-(1.-step))*PI/3.

func magnum_eject_at(i):
 return ctx.guns[1][7]*(.252+i*.005) if ctx.magnum_missing==6 else .299+i*.013

func magnum_time():
 return ctx.MAGNUM_OPEN+ctx.MAGNUM_ROUND*ctx.magnum_missing+.38 if ctx.magnum_missing>0 and ctx.magnum_missing<6 else ctx.guns[1][7]

func load_limit():
 var capacity=ctx.profile.cap()
 if ctx.level_id==ctx.farm.LEVEL and ctx.slot<2:
  return mini(capacity,ctx.cartridges[ctx.slot])
 return capacity

func reload_start():
 if not ctx.limbs.can_reload(): return
 if ctx.charge_kind!="": return
 if ctx.puppet!=null: return
 if ctx.slot<2 and ctx.ammo<load_limit() and ctx.reload_time<=0 and not ctx.gps and ctx.switch_time<=0:
  if cycling_action():
   ctx.weapon.set_meta("reload_after_bolt",true)
   return
  ctx.reload_time=ctx.guns[ctx.selected][7]
  if ctx.selected==5:
   ctx.rifle_missing=load_limit()-ctx.ammo
   ctx.reload_time=1.15+.6*ctx.rifle_missing
  if ctx.selected==1:
   ctx.magnum_stop=-1.
   ctx.magnum_missing=load_limit()-ctx.ammo
   ctx.magnum_start_empty=ctx.magnum_empty[ctx.slot]
   ctx.reload_time=magnum_time()
  if ctx.selected==6:
   sync_twin()
   ctx.twin_missing=load_limit()-ctx.ammo
   ctx.twin_initial=ctx.twin_live
   ctx.twin_hulls=ctx.twin_spent
   ctx.twin_stop=-1.
  if ctx.selected==7:
   ctx.pump_missing=load_limit()-ctx.ammo
   ctx.reload_time=.8*ctx.pump_missing
  ctx.sound.play("metal",.86)

# Compress viewmodel depth around the eye, preserving its screen projection.
func clear_truck():
 if not is_instance_valid(ctx.truck) or ctx.cam.global_position.distance_squared_to(ctx.truck.position)>36.: return
 var local=ctx.truck.global_transform.affine_inverse()*ctx.cam.global_transform
 var factor=1.
 var gun=ctx.weapon.transform
 var length=.7 if ctx.slot==3 else ctx.barrel+.1
 var tips=[gun*Vector3(0,.01,-length),gun*Vector3(0,-.23,-.15),gun*Vector3(0,.14,-.075)]
 var panels=ctx.vehicles.truck_panels()
 if ctx.seat==-1 and not ctx.damage_rig.glass_lost:
  panels.append(AABB(Vector3(-1.59,1.37,-1.15),Vector3(.23,.76,2.3)))
 for panel in panels:
  var shell=panel.grow(.055)
  for tip in tips:
   var hit=shell.intersects_segment(local.origin,local*tip)
   if hit!=null:
    factor=minf(factor,local.origin.distance_to(hit)/maxf(.001,tip.length()))
 if factor<1.:
  factor=maxf(.1,factor)
  ctx.weapon.position*=factor
  ctx.weapon.scale=Vector3.ONE*factor

func hands(dt,walk):
 if is_instance_valid(ctx.weapon): ctx.weapon.scale=Vector3.ONE
 if ctx.charge_kind!="":
  ctx.utilities.charge_tick(dt)
  return
 if is_instance_valid(ctx.charge_view): ctx.utilities.clear_charge()
 if ctx.slot>=2:
  ctx.utilities.tool_pose(dt,walk)
  ctx.limbs.tool_hands()
  if ctx.slot==3: clear_truck()
  return
 var g=ctx.guns[ctx.selected]
 var long=ctx.selected>=2
 var bolt=ctx.selected==5
 ctx.lift=move_toward(ctx.lift,float(ctx.gps),dt*4)
 ctx.weapon.visible=ctx.lift<.99 and not (ctx.ads>.86 and ctx.profile.kit()[3]==2)
 var old=ctx.reload_time
 ctx.reload_time=maxf(0,ctx.reload_time-dt)
 var t=1-ctx.reload_time/g[7]
 if ctx.selected==7 and ctx.pump_missing>0: t=clampf(1.-ctx.reload_time/(.8*ctx.pump_missing),0.,1.)
 var closing_twin=ctx.selected==6 and ctx.twin_stop>=0. and old>0.
 if closing_twin:
  t=ctx.twin_stop
  if old>.053 and ctx.reload_time<=.053 and ctx.party.sim_id==1: ctx.sound.play("metal",.91,-2.)
 elif ctx.selected==6 and old>0.: load_twin(t)
 var closing_magnum=ctx.selected==1 and ctx.magnum_stop>=0. and old>0.
 if closing_magnum:
  t=ctx.magnum_stop
  if old>.074 and ctx.reload_time<=.074 and ctx.party.sim_id==1: ctx.sound.play("metal",.93,-3.)
 elif ctx.selected==1 and ctx.magnum_missing>0 and ctx.magnum_missing<6 and old>0:
  var seconds=magnum_time()-ctx.reload_time
  t=clampf(seconds/magnum_time(),0.,1.)
  var inserted=clampi(floori((seconds-ctx.MAGNUM_OPEN)/ctx.MAGNUM_ROUND+1.-ctx.MAGNUM_SEAT),0,ctx.magnum_missing)
  ctx.ammo=load_limit()-ctx.magnum_missing+inserted
 if old>0 and ctx.reload_time<=0 and not closing_magnum and not closing_twin: ctx.ammo=load_limit()
 if ctx.selected==1 and old>0 and not closing_magnum:
  var empty=ctx.magnum_start_empty
  for i in ctx.magnum_missing+6-load_limit():
   if t*magnum_time()>magnum_eject_at(i): empty|=1<<i
  ctx.magnum_empty[ctx.slot]=empty & ((1<<(6-ctx.ammo))-1)

 var cycle=1.-maxf(ctx.cd,0)/g[4]
 var action=1.-smoothstep(0.,.25,cycle)
 ctx.clip.transform=Transform3D.IDENTITY
 ctx.slider.transform=Transform3D.IDENTITY
 ctx.flash.visible=ctx.flash.visible and cycle<.19
 ctx.flash.rotation.z=ctx.clock*24
 var bob=Vector3(sin(ctx.stride-.12)*.014,(cos(ctx.stride*2.)-.17*cos(ctx.stride*4.))*.009,.003*sin(ctx.stride*2.))*walk
 var jolt=ctx.recoil.model()
 var base=Vector3(.194,-.18,-.42) if long else Vector3(.168,-.154,-.405)
 base.y+=.133*smoothstep(.87,1.44,-ctx.pitch)
 base.z+=(.205 if long else .07)*down_crouch()
 ctx.weapon.position=base.lerp(Vector3(0,-.113 if ctx.profile.kit()[3] else (-.059 if ctx.selected==0 else -.087),-.455),ctx.ads)+bob*(1-ctx.ads)+Vector3(0,-ctx.lift*.8-ctx.switch_time*1.7,jolt.x)
 var hip=1.-ctx.ads
 var elevation=atan2(-base.y-.01,22.+base.z) if ctx.profile.kit()[0] else 0.
 var inward=atan2(base.x,22.+base.z) if ctx.profile.kit()[0] else .105
 ctx.weapon.rotation=Vector3(jolt.y+elevation*hip-ctx.lift,inward*hip+jolt.w,-.033*walk*hip+jolt.z)
 # Keep laser geometry and shot axes coupled. Style the free view only.
 var draw=smoothstep(0.,.22,ctx.switch_time)
 var ease=smoothstep(0.,1.,ctx.ads)
 var free=1.-ease
 var weight=1. if long else .72
 if not ctx.profile.kit()[0]:
  var tuck=smoothstep(0.,.51,ctx.crossing)*(1.-ease)*float(ctx.cd<=0.)
  ctx.weapon.position+=Vector3(-.06,-.34,.045)*tuck
  ctx.weapon.rotation.z+=.42*tuck
  ctx.weapon.position.y-=.14*sin(PI*clampf(ctx.climb/.64,0.,1.))*free
  ctx.weapon.rotation.x-=.18*sin(PI*clampf(ctx.climb/.64,0.,1.))*free
  ctx.weapon.position+=(Vector3(0,-.113 if ctx.profile.kit()[3] else (-.059 if ctx.selected==0 else -.087),-.455)-base-bob)*(ease-ctx.ads)
  ctx.weapon.position+=Vector3(.006*sin(ctx.clock*1.68),.004*sin(ctx.clock*3.36),.012*cos(ctx.stride*2)*walk)*free*weight
  ctx.weapon.rotation.y+=inward*(ctx.ads-ease)
  ctx.weapon.rotation.x-=.32*draw
  ctx.weapon.rotation.z+=.25*draw+.017*sin(ctx.stride)*walk*free
  ctx.weapon.position.y+=ctx.switch_time*1.7-.41*draw
 elif ctx.switch_time>0:
  ctx.weapon.position.y+=ctx.switch_time*1.7-.41*draw
 ctx.optic.visible=true
 ctx.limbs.mirror_gun()
 if ctx.profile.kit()[0]: ctx.projectiles.aim_laser()
 var home=ctx.support.get_meta("rest_grip")
 if ctx.selected==8:
  var fresh=ctx.reload_time>0. and t>=.455
  ctx.models.bison_feed(ctx.clip.get_node("Links"),load_limit() if fresh else ctx.ammo,0. if fresh else ctx.cd)
 var reach_right=0.
 if bolt:
  ctx.support.position=home
  hunter_pose(cycle,old)
 elif ctx.selected in [6,7]:
  shotgun_pose(t,old,home)
  if ctx.selected==7 and ctx.weapon.get_meta("cycling",false): pump_cycle(cycle,home)
 else:
  var motion=ctx.weapon.get_node("ReloadMotion")
  var rest=ctx.weapon.transform
  reach_right=motion.pose(t,old,action)
  if closing_magnum: motion.close_magnum(rest,home)
  elif ctx.selected==1 and ctx.reload_time<=0.: motion.index_magnum()
  if ctx.selected==1 and old<=0.: ctx.magnum_stop=-1.
 clear_truck()
 if ctx.nv_phase<1. and ctx.reload_time<=0.:
  var grasp=ctx.nv.reach(ctx.nv_phase)
  var hinge=Basis(Vector3.RIGHT,(1.-ctx.nv.amount(ctx.nv_down,ctx.nv_phase))*1.98)
  var target=Vector3(-.028,.108,-.18)+hinge*Vector3(-.139,-.102,-.07)
  target+=Vector3(-.061,-.04,0)*sin(grasp*PI)
  ctx.support.position=ctx.support.position.lerp(ctx.weapon.transform.affine_inverse()*target,grasp)
 ctx.limbs.gun_hands()
 for i in 2:
  var a=Vector3(.276,-.345,.066)
  var b=ctx.weapon.transform*(Vector3(.033,-.112,.058) if i else ctx.support.position)
  if i and bolt: b=ctx.weapon.transform*ctx.weapon.get_node("GripHand").position
  if i and reach_right>0.: b=ctx.weapon.transform*(ctx.weapon.get_node("GripHand").position+Vector3(.01,-.012,.012))
  var mid=a.lerp(b,.47)
  if i and reach_right>0.:
   var outside=a.lerp(b,.49)+Vector3(.104,-.092,.018)
   mid=mid.lerp(outside,reach_right)
  if i and bolt:
   # Route the forearm outside the stock in the tilted rifle's own frame.
   var reach=smoothstep(0.,.13,1.15+.6*ctx.rifle_missing-ctx.reload_time)*smoothstep(0.,.15,ctx.reload_time)
   if cycling_action(): reach=smoothstep(.1,.23,cycle)*(1.-smoothstep(.86,.98,cycle))
   var local=ctx.weapon.transform.affine_inverse()*mid
   local.x=maxf(local.x,.235)
   local.y=maxf(local.y,-.155)
   mid=mid.lerp(ctx.weapon.transform*local,reach)
   b+=ctx.weapon.basis*Vector3(.051,-.006,.008)*reach
  if i==0:
   var pose=support_arm(b)
   a=pose[0]
   mid=pose[1]
  ctx.limb(ctx.cam.get_node("Sleeve"+str(i)),a,mid,.142)
  if not i: ctx.cam.get_node("Elbow").position=mid
  ctx.limb(ctx.cam.get_node("Wrist"+str(i)),mid,b,.092)
 if (closing_magnum or closing_twin) and ctx.reload_time<=0.:
  if closing_twin: ctx.twin_stop=-1.
  else: ctx.magnum_stop=-1.
  if not ctx.party.active or ctx.party.hosting: ctx.projectiles.fire()

func change_slot(next,replace=false):
 if ctx.limbs.blocks_slot(next): return
 if ctx.charge_kind!="": return
 if ctx.puppet!=null: return
 if next==ctx.slot and not ctx.gps and not replace: return
 if ctx.slot<2: ctx.magazines[ctx.slot]=ctx.ammo
 for n in ctx.cam.get_children():
  ctx.cam.remove_child(n)
  n.queue_free()
 ctx.slot=next
 ctx.gps=false
 ctx.reload_time=0
 ctx.swing=0
 ctx.ads=0
 ctx.recoil.release()
 ctx.lift=0
 ctx.switch_time=.22
 if ctx.slot<2:
  ctx.selected=ctx.run_guns[ctx.slot] if ctx.level_id==ctx.farm.LEVEL else (ctx.data.gun if not ctx.slot else ctx.data.secondary)
  ctx.ammo=ctx.magazines[ctx.slot]
  ctx.models.make_gun(ctx.cam,true)
 else: ctx.utilities.make_tool()
 hands(0.,0.)
 ctx.sound.play("metal",1.36,-6)

func down_crouch():
 return (1.-smoothstep(1.03,1.58,ctx.height))*smoothstep(.8,1.36,-ctx.pitch) if not ctx.seat else 0.

# Analytic two-bone IK in camera space. The grip owns the hand target,
# including all motion from the magazine, charging handle and recoil.
func support_arm(grip):
 var torso=Basis(Vector3.RIGHT,-ctx.pitch)
 var down=smoothstep(.55,1.44,-ctx.pitch)
 var root=torso*Vector3(-.273,-.35,.105+.19*down)
 var delta=grip-root
 var axis=delta.normalized() if delta.length_squared()>.000001 else Vector3.FORWARD
 # Roll the shoulder toward distant grips, keeping a slight bend at full reach.
 var reach=clampf(delta.length(),.19,ctx.UPPER_ARM+ctx.FOREARM-.035)
 root=grip-axis*reach
 var pole=(torso*Vector3(-.88,-1.,0.)).lerp(Vector3(-1.,.86,.18),down)
 var bend=pole.slide(axis)
 if bend.length_squared()<.0001: bend=Vector3.UP.slide(axis)
 var along=(ctx.UPPER_ARM*ctx.UPPER_ARM-ctx.FOREARM*ctx.FOREARM+reach*reach)/(2.*reach)
 var radius=sqrt(maxf(0.,ctx.UPPER_ARM*ctx.UPPER_ARM-along*along))
 return [root,root+axis*along+bend.normalized()*radius]

func cycling_action():
 return ctx.slot<2 and ctx.selected in [5,7] and ctx.cd>0. and ctx.weapon.get_meta("cycling",false)

func eject_brass():
 var casing=ctx.group(ctx.world)
 casing.global_transform=ctx.weapon.global_transform*Transform3D(Basis.IDENTITY,Vector3(0,.047,-.045))
 ctx.rod(casing,Vector3.BACK*.038,Vector3.FORWARD*.03,.021,"d59c42")
 ctx.rod(casing,Vector3.BACK*.041,Vector3.BACK*.036,.024,"ffe096")
 ctx.rod(casing,Vector3.FORWARD*.03,Vector3.FORWARD*.041,.015,"e7b659")
 ctx.rod(casing,Vector3.FORWARD*.041,Vector3.FORWARD*.042,.011,"372913")
 ctx.fx.append([casing,.68,ctx.cam.global_basis*Vector3(1.22,1.51,-.31),Vector3(.4,.9,.2).normalized()])
 ctx.sound.play("metal",1.32,-4)

func hunter_pose(cycle,old):
 var hand=ctx.weapon.get_node("GripHand")
 var loading=ctx.reload_time>0.
 var cycling=ctx.weapon.get_meta("cycling",false)
 var phase_bolt=cycle if cycling else 1.
 var elapsed_load=1.15+.6*ctx.rifle_missing-ctx.reload_time
 var turn=smoothstep(0.,.35,elapsed_load)*smoothstep(0.,.35,ctx.reload_time) if loading else smoothstep(.11,.37,phase_bolt)*(1.-smoothstep(.76,1.,phase_bolt))
 ctx.weapon.position=ctx.weapon.position.lerp(Vector3(.036,-.182,-.448),turn)
 ctx.weapon.rotation=ctx.weapon.rotation.lerp(Vector3(.065,.38,-.18),turn)
 var lift_bolt=smoothstep(.1,.29,elapsed_load)*smoothstep(.15,.31,ctx.reload_time) if loading else smoothstep(.22,.36,phase_bolt)*(1.-smoothstep(.75,.87,phase_bolt))
 var travel=smoothstep(.28,.52,elapsed_load)*smoothstep(.3,.52,ctx.reload_time) if loading else smoothstep(.35,.53,phase_bolt)*(1.-smoothstep(.6,.76,phase_bolt))
 ctx.slider.rotation.z=lift_bolt*1.03
 ctx.slider.position=Vector3.UP*.025-ctx.slider.basis.y*.025+Vector3.BACK*.147*travel
 var handle=ctx.slider.transform*Vector3(.089,-.031,.058)
 var grip=Vector3(.023,-.1,.046)
 var grasp=smoothstep(0.,.12,elapsed_load)*smoothstep(0.,.15,ctx.reload_time) if loading else smoothstep(.1,.23,phase_bolt)*(1.-smoothstep(.86,.98,phase_bolt))
 hand.position=grip.lerp(handle,grasp)
 ctx.clip.hide()
 if cycling:
  if phase_bolt>=.49 and ctx.weapon.get_meta("spent",false):
   ctx.weapon.set_meta("spent",false)
   eject_brass()
  if phase_bolt>=.79 and not ctx.weapon.get_meta("locked",false):
   ctx.sound.play("metal",.81,-3)
   ctx.weapon.set_meta("locked",true)
  if ctx.ammo>0 and phase_bolt>=.51 and phase_bolt<.75:
   ctx.clip.show()
   ctx.clip.rotation.x=.08
   ctx.clip.position=Vector3(0,.018,-.064-.13*(1.-travel))
  if phase_bolt>=1.:
   ctx.weapon.set_meta("cycling",false)
   ctx.weapon.set_meta("locked",false)
   if ctx.weapon.get_meta("reload_after_bolt",false):
    ctx.weapon.set_meta("reload_after_bolt",false)
    reload_start()
 if not loading: return
 if old>.41 and ctx.reload_time<=.41: ctx.sound.play("metal",.82)
 var progress=clampf((elapsed_load-.55)/.6,0.,float(ctx.rifle_missing))
 var inserted=load_limit()-ctx.rifle_missing+floori(progress+.22)
 if inserted>ctx.ammo:
  ctx.ammo=inserted
  ctx.sound.play("metal",1.42)
 if progress<=0. or progress>=ctx.rifle_missing: return
 var phase=fposmod(progress,1.)
 var reach=smoothstep(.05,.5,phase)
 var press=smoothstep(.5,.78,phase)
 var pocket=ctx.weapon.transform.affine_inverse()*Vector3(.42,-.38,-.32)
 ctx.clip.position=pocket.lerp(Vector3(0,.099,-.068),reach)+Vector3.UP*(.125*sin(PI*reach)-.089*press)
 ctx.clip.rotation.x=.29*(1.-reach)
 ctx.clip.visible=phase<.78 and progress>.16
 var palm=ctx.clip.position+Vector3(.052,.04,.012)
 var start=handle if progress<1. else pocket
 var finish=handle if progress>=ctx.rifle_missing-1 else pocket
 hand.position=start.lerp(palm,smoothstep(0.,.2,phase)).lerp(finish,smoothstep(.78,1.,phase))

func pump_cycle(cycle,home):
 var pull=smoothstep(.19,.5,cycle)*(1.-smoothstep(.59,.88,cycle))
 var turn=smoothstep(.06,.34,cycle)*(1.-smoothstep(.77,1.,cycle))
 ctx.weapon.position=ctx.weapon.position.lerp(Vector3(.055,-.195,-.4),turn)
 ctx.weapon.rotation=ctx.weapon.rotation.lerp(Vector3(.11,-.18,.56),turn)
 ctx.slider.position.z=.124*pull
 ctx.support.position=home+Vector3.BACK*ctx.slider.position.z
 var shell=ctx.clip.get_node("Round")
 if cycle>=.45 and ctx.weapon.get_meta("spent",false):
  ctx.weapon.set_meta("spent",false)
  var hull=ctx.models.shell_model(ctx.world,true)
  hull.global_transform=ctx.weapon.global_transform*Transform3D(Basis.IDENTITY,Vector3(.064,.012,-.073))
  ctx.fx.append([hull,.75,ctx.cam.global_basis*Vector3(1.14,1.49,-.28),Vector3(.7,.9,.2).normalized()])
  ctx.sound.play("metal",.78,-3)
 if ctx.ammo>0 and cycle>=.48 and cycle<.83:
  var feed=smoothstep(.48,.62,cycle)
  shell.show()
  shell.position=Vector3(.048,-.032+.043*feed,-.075-.147*(1.-pull))
  shell.rotation.x=.23*(1.-feed)
  shell.scale=Vector3.ONE*.78
 else: shell.scale=Vector3.ONE
 if cycle>=.85 and not ctx.weapon.get_meta("locked",false):
  ctx.sound.play("metal",1.05,-3)
  ctx.weapon.set_meta("locked",true)
 if cycle>=1.:
  ctx.weapon.set_meta("cycling",false)
  ctx.weapon.set_meta("locked",false)
  if ctx.weapon.get_meta("reload_after_bolt",false):
   ctx.weapon.set_meta("reload_after_bolt",false)
   reload_start()

func shotgun_pose(t,old,home):
 var twin=ctx.selected==6
 var loading=ctx.reload_time>0.
 var shell=ctx.clip.get_node("Round")
 shell.hide()
 ctx.support.rotation=Vector3.ZERO
 ctx.support.position=home+Vector3.BACK*ctx.slider.position.z if not twin else home
 var turn=smoothstep(0.,.17,t)*(1.-smoothstep(.81,1.,t)) if twin else smoothstep(0.,.135,t)*(1.-smoothstep(.87,1.,t))
 var snapping=twin and ctx.twin_stop>=0. and old>0.
 var close=clampf(1.-ctx.reload_time/ctx.TWIN_CLOSE,0.,1.) if snapping else 0.
 turn*=1.-smoothstep(.24,1.,close)
 var carry=Vector3(.147,-.192,-.344) if twin else Vector3(.137,-.096,-.482)
 carry.y+=.091*smoothstep(.83,1.44,-ctx.pitch)
 ctx.weapon.position=ctx.weapon.position.lerp(carry,turn)
 ctx.weapon.rotation=ctx.weapon.rotation.lerp(Vector3(.18,.53,-.08) if twin else Vector3(.06,1.04,-1.92),turn)
 var low=ctx.weapon.transform.affine_inverse()*Vector3(-.235,-.44,-.35)
 if twin:
  var open=smoothstep(.065,.235,t)*(1.-smoothstep(.79,.935,t))
  open*=1.-smoothstep(.28,.77,close)
  var hinge=Vector3(0,-.045,-.339)
  ctx.slider.rotation.x=-1.08*open
  ctx.slider.position=hinge+ctx.slider.basis*Vector3(0,.02,.116)
  var previous=1.-old/ctx.guns[6][7]
  if old>0. and not snapping:
   if ctx.twin_hulls and previous<.22 and t>=.22: ctx.sound.play("metal",1.59)
   if previous<.915 and t>=.915: ctx.sound.play("metal",.78)
  var hold=ctx.slider.transform*Vector3(-.036,-.038,-.118)
  ctx.support.position=hold.lerp(low,smoothstep(.13,.3,t)*(1.-smoothstep(.735,.84,t)))
  for i in 2:
   var live=ctx.slider.get_node("Chamber"+str(i))
   var spent=ctx.clip.get_node("Spent"+str(i))
   var socket=ctx.slider.transform*live.position
   var needs=loading and not (ctx.twin_initial & (1<<i))
   var start=twin_start(i)
   var duration=twin_span()
   var u=clampf((t-start)/duration,0.,1.)
   live.visible=bool(ctx.twin_live & (1<<i))
   spent.visible=needs and bool(ctx.twin_hulls & (1<<i)) and t<.345
   if not needs: continue
   var flight=maxf(0.,t-.22)*ctx.guns[6][7]
   if snapping and t>=.22:
    flight+=close*ctx.TWIN_CLOSE
    spent.visible=spent.visible and flight<.28
   spent.position=socket+ctx.slider.basis.z*(.033*smoothstep(.177,.22,t)+1.48*flight)+Vector3((i*2.-1.)*.64*flight,1.19*flight-3.2*flight*flight,0.)
   spent.rotation=Vector3(ctx.slider.rotation.x+flight*9.,flight*(i*2-1)*6.,0.)
   if i==1 and load_limit()==1: continue
   if not snapping and previous<start+duration*.76 and u>=.76: ctx.sound.play("metal",1.25)
   if u<=0. or u>=1.: continue
   var lift=smoothstep(0.,.46,u)
   var push=smoothstep(.46,.76,u)
   var base=socket+ctx.slider.basis.z*(.137*(1.-push))+Vector3(-.079,.004,0)*(1.-smoothstep(.27,.54,u))
   shell.basis=Basis(Vector3.UP,-.87*(1.-smoothstep(.3,.53,u)))*ctx.slider.basis
   shell.position=low.lerp(base,lift)
   shell.visible=u<.76
   var palm=shell.position+ctx.weapon.basis.inverse()*Vector3(-.051,-.048,.012)
   ctx.support.position=palm.lerp(low,smoothstep(.76,1.,u))
   ctx.support.rotation.x=-1.16*sin(PI*u)
  if snapping:
   var withdraw=Vector3(-.084,-.06,.094)*smoothstep(0.,.32,close)
   if shell.visible:
    shell.position+=withdraw
    shell.visible=close<.33
   ctx.support.position=(ctx.support.position+withdraw).lerp(hold,smoothstep(.18,.51,close))
   ctx.support.position=ctx.support.position.lerp(home,smoothstep(.65,1.,close))
   ctx.support.rotation.x*=1.-smoothstep(.04,.46,close)
 else:
  if not loading: return
  var count=maxi(1,ctx.pump_missing)
  var progress=clampf((t-.1)/.8,0.,1.)*count
  var phase=fposmod(progress,1.)
  var loaded=load_limit()-count+floori(progress+.19)
  if loaded>ctx.ammo and ctx.pump_missing>0:
   ctx.ammo=loaded
   ctx.sound.play("metal",1.24)
  var lift=smoothstep(.0,.41,phase)
  var push=smoothstep(.41,.81,phase)
  var base=Vector3(0,-.103,-.072).lerp(Vector3(0,-.041,-.212),push)
  shell.position=low.lerp(base,lift)
  shell.rotation.x=-.19*(1.-push)
  shell.visible=progress>0. and progress<count and phase<.81
  var palm=shell.position+Vector3(.049,-.037,.044)
  palm=palm.lerp(low,smoothstep(.81,1.,phase))
  ctx.support.position=home.lerp(palm,smoothstep(0.,.1,t)*(1.-smoothstep(.9,1.,t)))
  ctx.support.rotation.z=1.83*turn
