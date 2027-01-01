extends Node

var g
var w
var mag
var hand
var right
var id
var t
var last=1.
var loader
var cases=[]
var lid
var links
var rounds
var grip=Vector3(.023,-.1,.046)

func build(game):
 g=game
 w=g.weapon
 mag=g.clip
 hand=g.support
 right=w.get_node("GripHand")
 id=g.selected
 if id==1:
  rounds=g.group(w)
  rounds.hide()
  g.rod(rounds,Vector3.FORWARD*.012,Vector3.BACK*.038,.02,"efb755")
  g.rod(rounds,Vector3.FORWARD*.012,Vector3.FORWARD*.032,.018,"ba6334",3)
  g.rod(rounds,Vector3.BACK*.035,Vector3.BACK*.04,.024,"fae2a3")
  loader=g.group(w)
  loader.hide()
  g.rod(loader,Vector3.BACK*.041,Vector3.BACK*.066,.105,"343e48")
  g.rod(loader,Vector3.BACK*.066,Vector3.BACK*.104,.043,"151b20")
  for i in 6:
   var p=Vector3(sin(i*PI/3),cos(i*PI/3),0)*.036
   g.rod(mag,p+Vector3.BACK*.031,p+Vector3.BACK*.033,.024,"11171b")
   var shell=g.group(mag,p)
   cases.append(shell)
   g.rod(shell,Vector3.FORWARD*.012,Vector3.BACK*.038,.02,"e7b057")
   g.rod(shell,Vector3.BACK*.038,Vector3.BACK*.04,.009,"98764c")
 elif id==8:
  lid=w.get_node("Cover")
  links=mag.get_node("Links")
  for part in [w.get_node("Rail"),g.optic]:
   part.reparent(lid,false)
   part.position-=lid.position

 else:
  rounds=g.group(mag,Vector3(0,-.021,.002) if id==0 else Vector3(0,-.044,-.149))
  var size=.045 if id==0 else .079
  g.rod(rounds,Vector3.BACK*size*.5,Vector3.FORWARD*size*.37,.019,"d6a24d")
  g.rod(rounds,Vector3.FORWARD*size*.37,Vector3.FORWARD*size*.62,.016,"a65931",3)
  rounds.hide()

func ramp(a,b):
 return smoothstep(a,b,t)

func hold(a,b,c,d):
 return ramp(a,b)*(1.-ramp(c,d))

func cue(at,rate,tag="metal"):
 if last<at and t>=at and g.party.sim_id==1:
  g.play(tag,rate,-5.)

func pose(progress,old,action):
 t=clampf(progress,0.,1.)
 if t<last-.25: last=0.
 var home=hand.get_meta("rest_grip")
 hand.position=home
 hand.rotation=Vector3.ZERO
 right.position=grip
 right.rotation=Vector3(.23,0,0)
 g.slider.position.z=(.042 if id==0 else .093)*action
 if id==0 and g.ammo==0 and (old<=0 or t<.74): g.slider.position.z=.042
 if old<=0:
  if last==1.: return 0.
  last=1.
 var reach=0.
 var show_time=hold(0.,.17,.86 if id in [2,3,4] else .84,1.)
 var sway=sin(PI*t)
 var tilt=Vector3(-.11,.78,-.83)
 var anchor=Vector3(.077,.012,-.53)
 if id==0:
  tilt=Vector3(.12,.64,-.54)
  anchor=Vector3(.064,.016,-.436)
 elif id==1:
  tilt=Vector3(-.32,-.3,.24)
  anchor=Vector3(.105,-.073,-.45)
 elif id==8:
  tilt=Vector3(-.27,.78,-.39)
  anchor=Vector3(.09,-.052,-.59)
 elif id==4: tilt=Vector3(-.16,.73,-.81)
 w.position=w.position.lerp(anchor,show_time)+Vector3(-.027,.022,-.04)*sway
 w.position+=Vector3(0,.075,-.17)*show_time*smoothstep(.78,1.44,-g.pitch)
 w.rotation=w.rotation.lerp(tilt,show_time)
 w.rotation.z+=(.054*sin(t*TAU*2)-.029*sin(t*TAU*3))*sway
 w.position.y+=.012*sin(TAU*t-.28)*sway
 if id==1:
  rounds.hide()
  if g.magnum_missing>0 and g.magnum_missing<6: singles(home)
  else: cylinder(home)
 elif id==8: belt(home)
 else: reach=exchange(home)
 last=t
 return reach

func exchange(home):
 var pistol=id==0
 var rock=id in [2,4]
 var grab=Vector3(-.045,-.154,-.148)
 if pistol: grab=Vector3(-.029,-.147,.05)
 if id==2: grab.z=-.17
 var out=ramp(.19,.34)
 var gone=hold(.29,.435,.435,.56)
 var loose=out*(1.-ramp(.54,.695))
 var angle=(.51 if id==2 else .32) if rock else 0.
 mag.rotation.x=angle*hold(.155,.26,.615,.71)
 mag.rotation.z=-.34*gone
 var pivot=Vector3(0,-.045,-.2)
 mag.position=pivot-mag.basis*pivot
 mag.position+=(Vector3(0,-.167,.05) if pistol else Vector3(-.026,-.149,-.027))*loose
 mag.position+=Vector3(-.21,-.46,.08)*gone
 rounds.visible=t>.44 and t<.68
 var touch=hold(.028,.16,.72,.875)
 hand.position=home.lerp(mag.transform*grab,touch)
 hand.rotation=mag.rotation*touch
 hand.rotation.z-=.28*touch
 w.position.y+=.018*hold(.664,.71,.71,.76)-.011*hold(.17,.22,.22,.31)
 cue(.18,1.29,"latch")
 cue(.55,1.46)
 cue(.695,.95,"panel")
 cue(.71,1.22)
 if pistol:
  if g.ammo==0:
   g.slider.position.z=.042*(1.-ramp(.745,.785))
   cue(.78,1.08)
  w.rotation.x+=.065*hold(.74,.78,.78,.86)
  return 0.
 if id==3:
  hand.position=hand.position.lerp(Vector3(-.059,-.024,-.112),hold(.705,.775,.8,.885))
  if g.ammo==0:
   g.slider.position.z=.081*(1.-ramp(.78,.815))
   cue(.8,.88)
  return 0.
 # Keep a chambered rifle shouldered during a partial magazine change.
 if g.ammo>0: return 0.
 var reach=hold(.707,.794,.858,.972)
 var travel=hold(.794,.856,.856,.9)
 g.slider.position.z=.099*travel
 var knob=Vector3(.109,-.007,.005) if id==2 else Vector3(.095,.025,-.042)
 # After release the bolt runs forward independently of the wrist.
 var target=knob+Vector3.BACK*.099*ramp(.794,.856)
 right.position=grip.lerp(target,reach)
 right.position+=Vector3(.038,-.009,.012)*sin(PI*reach)
 right.rotation=Vector3(.23-.33*reach,.21*reach,-.52*reach)
 var settle=hold(.68,.81,.854,.966)
 w.rotation.z+=.29*settle
 w.rotation.x-=.18*settle
 w.position+=Vector3(-.029,-.019,.016)*settle
 cue(.844,.82)
 cue(.899,1.34)
 return reach

func swing_drum(angle):
 var hinge=w.get_node("CylinderHinge")
 hinge.rotation.z=angle
 # Rotate the hub around the frame pin independently of chamber indexing.
 mag.position=hinge.position-hinge.basis*hinge.position

func index_magnum():
 swing_drum(0.)
 mag.rotation.z=g.magnum_angle(g.ammo,g.cd)
 for i in 6: cases[i].visible=(g.magnum_empty[g.slot] & (1<<i))==0

func close_magnum(rest,home):
 # Withdraw the loose round before snapping the cylinder home.
 var u=clampf(1.-g.reload_time/g.MAGNUM_CLOSE,0.,1.)
 var pull=smoothstep(0.,.38,u)
 var snap=smoothstep(.24,.73,u)
 var settle=smoothstep(.19,1.,u)
 var shift=Vector3(-.048,-.037,.105)*pull
 if rounds.visible:
  rounds.position+=shift
  rounds.visible=u<.35
 var brace=mag.position+Vector3(-.041,-.044,-.034)
 hand.position=(hand.position+shift).lerp(brace,smoothstep(.24,.54,u))
 hand.position=hand.position.lerp(home,smoothstep(.53,1.,u))
 hand.rotation.z*=1.-settle
 swing_drum(w.get_node("CylinderHinge").rotation.z*(1.-snap))
 mag.rotation.z=lerp_angle(mag.rotation.z,(6-g.ammo)*PI/3.,snap)
 w.transform=w.transform.interpolate_with(rest,settle)
 if u>=1.:
  last=1.
  for i in 6:
   cases[i].position=Vector3(sin(i*PI/3),cos(i*PI/3),0)*.036
   cases[i].rotation=Vector3.ZERO
   cases[i].visible=(g.magnum_empty[g.slot] & (1<<i))==0

func release_case(i,seconds):
 var shell=cases[i]
 var at=g.magnum_eject_at(i)
 if seconds<=at: return
 shell.hide()
 # Only the local view spawns brass. Repeated poses must not eject it twice.
 if g.party.sim_id!=1 or last*g.magnum_time()>at: return
 var brass=g.group(g.world)
 var axis=mag.global_basis.orthonormalized()
 brass.global_transform=Transform3D(axis,shell.global_position+axis.z*.024)
 var copy=shell.duplicate()
 brass.add_child(copy)
 copy.position=Vector3.FORWARD*.014
 copy.show()
 var velocity=axis.z*1.12+axis*shell.position*2.1+g.speed
 g.fx.append([brass,.62,velocity,Vector3(.26,.11,1.).normalized()])

func singles(home):
 var missing=g.magnum_missing
 var duration=g.magnum_time()
 var sec=t*duration
 var left=duration-sec
 var open=smoothstep(.06,.25,sec)*smoothstep(.09,.31,left)
 var steady=smoothstep(.38,.63,sec)*smoothstep(.12,.39,left)
 var vacant=missing+6-g.handling.load_limit()
 var eject=((1<<vacant)-1) & ~g.magnum_start_empty
 loader.hide()
 swing_drum(1.94*open)
 if eject: w.rotation.x+=.75*smoothstep(.18,.315,sec)*(1.-smoothstep(.34,.59,sec))
 w.rotation.x+=.29*steady
 w.rotation.y+=.17*steady
 w.position.y+=.029*steady
 # Index the next empty chamber up to the hand while it reaches for a round.
 var phase=(sec-g.MAGNUM_OPEN)/g.MAGNUM_ROUND
 var index=clampi(floori(phase),0,missing-1)
 var u=clampf(phase-index,0.,1.)
 var turn=float(index)+smoothstep(.76,.995,u)*float(index<missing-1)
 # Fill in reverse order so the next live chamber is aligned even if interrupted.
 mag.rotation.z=(vacant*PI/3.)*(1.-smoothstep(.06,.25,sec))+(.71+(vacant-1-turn)*PI/3.)*steady
 var socket=Vector3.ZERO
 for i in 6:
  var shell=cases[i]
  var p=Vector3(sin(i*PI/3),cos(i*PI/3),0)*.036
  shell.position=p
  shell.rotation=Vector3.ZERO
  shell.visible=true
  if i==vacant-1-index: socket=mag.transform*p
  if i>=vacant or (i>=vacant-missing and phase>=vacant-1-i+g.MAGNUM_SEAT): continue
  if not (eject & (1<<i)):
   shell.hide()
   continue
  release_case(i,sec)
 var low=w.transform.affine_inverse()*Vector3(-.26,-.426,-.39)
 var approach=smoothstep(0.,.44,u)
 var press=smoothstep(.45,g.MAGNUM_SEAT,u)
 var release=smoothstep(g.MAGNUM_SEAT,1.,u)
 var palm=Vector3(-.041,-.024,.075)
 rounds.position=low.lerp(socket+Vector3.BACK*.095,approach)-Vector3.BACK*.095*press
 rounds.rotation.x=.51*(1.-approach)
 rounds.visible=u>0. and u<g.MAGNUM_SEAT
 var target=(rounds.position+palm).lerp(low+palm,release)
 target.x-=.037*sin(PI*release)
 var latch=mag.position+Vector3(-.036,-.046,-.049)
 hand.position=home.lerp(latch,smoothstep(.025,.23,sec))
 hand.position=hand.position.lerp(target,smoothstep(.34,.64,sec))
 hand.position=hand.position.lerp(latch,1.-smoothstep(.24,.38,left))
 hand.position=hand.position.lerp(home,1.-smoothstep(.015,.23,left))
 hand.rotation.z=.39*steady+.17*steady*sin(TAU*u)
 cue(.218/duration,1.15)
 if eject: cue(.314/duration,1.66,"latch")
 for i in missing: cue((g.MAGNUM_OPEN+g.MAGNUM_ROUND*(i+g.MAGNUM_SEAT))/duration,1.31+.043*(i%3))
 cue(1.-.143/duration,.88)

func cylinder(home):
 var open=hold(.085,.205,.803,.89)
 swing_drum(1.94*open)
 mag.rotation.z=.43*hold(.25,.44,.44,.61)
 w.rotation.x+=.94*hold(.16,.282,.295,.46)
 var seat=1.-ramp(.516,.673)
 var withdraw=ramp(.7,.82)
 loader.visible=t>.404 and t<.84
 loader.position=mag.position+Vector3(-.037*seat,-.47*(1.-ramp(.41,.547))-.49*withdraw,.164*seat+.14*withdraw)
 loader.rotation.z=.62*ramp(.66,.73)
 for i in 6:
  var shell=cases[i]
  var p=Vector3(sin(i*PI/3),cos(i*PI/3),0)*.036
  shell.position=p
  shell.rotation=Vector3.ZERO
  shell.visible=true
  if t<.42:
   if g.magnum_start_empty & (1<<i):
    shell.hide()
    continue
   release_case(i,t*g.magnum_time())
  elif t<.68:
   shell.position+=loader.position-mag.position
 var eject=hold(.055,.21,.29,.41)
 hand.position=home.lerp(mag.position+Vector3(-.034,-.048,-.057+.046*ramp(.22,.26)),eject)
 hand.position=hand.position.lerp(loader.position+Vector3(-.031,-.02,.101),hold(.315,.416,.8,.94))
 hand.rotation.z=.47*hold(.52,.7,.71,.84)
 cue(.19,1.15)
 cue(.26,1.6,"latch")
 cue(.315,1.82)
 cue(.664,1.33)
 cue(.715,1.57,"latch")
 cue(.884,.88)

func belt(home):
 var open=hold(.109,.227,.732,.823)
 lid.rotation.x=-1.26*open
 var take=hold(.308,.386,.52,.591)
 var low=hold(.358,.455,.455,.549)
 mag.position=Vector3(-.065,-.149,.023)*take+Vector3(-.19,-.54,.04)*low
 mag.rotation.z=-.23*low
 links.rotation.z=1.12*hold(.245,.314,.621,.704)
 var latch=lid.transform*Vector3(-.086,.016,.233)
 var box=mag.transform*Vector3(-.154,-.174,-.131)
 var feed=mag.transform*(links.transform*Vector3(.083,.12,-.031))
 hand.position=home.lerp(latch,ramp(.012,.107))
 if g.ammo==0 and t<.455:
  hand.position=hand.position.lerp(box,ramp(.211,.312))
  hand.position.x-=.108*hold(.211,.258,.258,.312)
 else:
  hand.position=hand.position.lerp(feed,ramp(.181,.247)).lerp(box,ramp(.301,.355))
 hand.position=hand.position.lerp(feed,ramp(.59,.623))
 hand.position=hand.position.lerp(latch,ramp(.698,.753))
 if g.ammo>0: hand.position.x-=.095*hold(.294,.337,.337,.381)
 hand.position.x-=.095*hold(.574,.607,.607,.637)
 hand.position=hand.position.lerp(home,ramp(.835,.976))
 hand.rotation.x=-.71*open+.47*take
 w.position.y+=.022*hold(.566,.59,.59,.645)-.031*hold(.784,.823,.823,.875)
 cue(.106,.81,"latch")
 cue(.218,.72)
 cue(.316,1.05)
 cue(.586,.93,"panel")
 cue(.603,.84)
 cue(.65,1.6,"latch")
 cue(.69,1.42)
 cue(.819,1.13,"panel")
 cue(.827,.85)
