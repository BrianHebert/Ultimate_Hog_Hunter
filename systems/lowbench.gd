extends "res://systems/system.gd"

# Taking a gun off the lodge wall, carrying it to the bench and changing its
# parts by hand. The clock runs forward on the way out and backward on the way
# home, so putting it back is the same walk the other way round.
const MAT=Vector3(5.4,1.5,-5.25)
const PLACE=Vector3(5.4,2.1,-4.05)
const LAY=.62
const NAMES=["LASER","GRIP","SUPPRESSOR","OPTIC","MAGAZINE","FLASHLIGHT"]
var id=-1
var gun
var u=0.
var keys=[]               # [time, camera]
var lift=0.               # when the gun is off its hooks
var walk=[0.,0.]
var ending=0.
var returning=false
var from_wall=true
var hooks:Transform3D     # where it hangs
var stand=[]              # where the hunter stood before
var box=AABB()
var spin=Vector2.ZERO
var goal=Vector2.ZERO
var turning=false
var slot=-1
var clock=0.
var fitted=false
var had=false
var gets=false
var moving=[]             # [node, its transform in the gun]
var touch=Vector3.ZERO    # where the fingers close, in the gun
var beat=0
var palms=[]              # where both hands are, for the others to see

func lodge(): return ctx.lowland.map
const TURN=Transform3D(Vector3(-1,0,0),Vector3(0,1,0),Vector3(0,0,-1),Vector3.ZERO)
func arms(): return ctx.lowland.arms
func on(): return id>=0
func ready_now(): return on() and u>=ending and not returning
func busy(): return slot>=0

func looking(at,to): return Transform3D(Basis.IDENTITY,at).looking_at(to)

func start(which,wall):
 if on(): drop()
 id=which
 from_wall=wall
 returning=false
 u=0.
 beat=0
 slot=-1
 view=null
 spin=Vector2.ZERO
 goal=Vector2.ZERO
 turning=false
 stand=[ctx.origin,ctx.yaw,ctx.pitch]
 ctx.selected=id
 ctx.edit_slot=int(id==ctx.data.secondary)
 hooks=TURN*lodge().wall_guns[id].transform
 lodge().wall_guns[id].hide()
 build(hooks)
 var from=TURN*ctx.cam.global_transform
 var last=close_up()
 if wall:
  var mid=hooks*box.get_center()
  var near=looking(Vector3(mid.x+.02,lerpf(mid.y+.1,2.1,.35),mid.z+.92),mid)
  var far=absf(PLACE.x-mid.x)
  var t=.95+maxf(.55,far/4.8)
  lift=.62
  walk=[.95,t]
  keys=[[0.,from],[.5,near],[.74,near],[.95,Transform3D(near.basis,Vector3(near.origin.x,2.1,-3.95))]]
  # Turn to face the bench, walk over, turn to it.
  if far>1.5:
   var way=Basis.from_euler(Vector3(-.2,-1.15,0))
   keys.append([lerpf(.95,t,.3),Transform3D(way,Vector3(lerpf(mid.x,PLACE.x,.22),2.1,-3.7))])
   keys.append([lerpf(.95,t,.75),Transform3D(way,Vector3(lerpf(mid.x,PLACE.x,.75),2.1,-3.75))])
  keys.append([t,Transform3D(Basis.from_euler(Vector3(-.45,-.1,0)),PLACE)])
  keys.append([t+LAY,last])
 else:
  lift=0.
  walk=[.1,.35]
  keys=[[0.,from],[.45,Transform3D(Basis.from_euler(Vector3(-.4,0,0)),PLACE)],[.45+LAY,last]]
 ending=keys[-1][0]+.3
 keys.append([ending,last])

func build(at):
 if gun and is_instance_valid(gun.root): gun.root.queue_free()
 var kit=ctx.data.kits[id].duplicate()
 while kit.size()<6: kit.append(0)
 gun=ctx.lowland.body.build_gun(ctx.world,id,kit)
 gun.flash.hide()
 gun.root.transform=TURN*at
 box=measure(gun.root)
 for n in gun.fitted[5]:
  for l in n.find_children("*","SpotLight3D",true,false): l.hide()

func measure(node):
 var out=AABB()
 var inv=gun.root.global_transform.affine_inverse()
 var first=true
 for m in node.find_children("*","MeshInstance3D",true,false)+([node] if node is MeshInstance3D else []):
  if not m.is_visible_in_tree() or m.mesh==null: continue
  var b=(inv*m.global_transform)*m.get_aabb()
  out=b if first else out.merge(b)
  first=false
 return out

func size(): return hooks.basis.get_scale().x

# The eye over the mat, near enough to work and far enough to see the whole gun.
# The panel covers the right side, so the gun sits left of the middle.
func close_up():
 var wide=box.size.z*size()
 var d=clampf(wide*.9+.24,.76,1.5)
 var tilt=Basis(Vector3.RIGHT,-1.12)
 return Transform3D(tilt,MAT+Vector3.UP*.05+tilt.z*d+Vector3.RIGHT*d*.13)

# Flat on its side with the muzzle to the left, turned by the mouse.
func lying():
 var eye=close_up().basis
 var turn=Basis(eye.x,spin.y)*Basis(eye.y,spin.x)*Basis(Vector3.RIGHT,-PI*.5)*Basis(Vector3.UP,PI*.5)
 var b=turn.scaled(Vector3.ONE*size())
 b=turn*Basis().scaled(Vector3.ONE*size())
 var room=(Transform3D(b,Vector3.ZERO)*box).size.y*.5
 return Transform3D(b,MAT+Vector3.UP*(room+.004)-b*box.get_center())

func camera_at(t):
 for i in range(1,keys.size()):
  if t<=keys[i][0]: return keys[i-1][1].interpolate_with(keys[i][1],clampf((t-keys[i-1][0])/(keys[i][0]-keys[i-1][0]),0.,1.))
 return keys[-1][1]

# Averaging a short stretch of the way rounds off every corner of it.
func eye():
 var p=Vector3.ZERO
 var q=camera_at(u).basis.get_rotation_quaternion()
 var span=minf(.14,minf(u,maxf(0.,ending-u)))
 for i in 7:
  var c=camera_at(u+span*(i-3)/3.)
  p+=c.origin/7.
  q=q.slerp(c.basis.get_rotation_quaternion(),1./(i+2.))
 var stride=smoothstep(walk[0],walk[0]+.2,u)*(1.-smoothstep(walk[1]-.15,walk[1]+.1,u))
 p.y+=.026*sin((u-walk[0])*19.)*stride
 return Transform3D(Basis(q),p)

# Held across the body on the way over.
func held():
 var b=Basis.from_euler(Vector3(.12,PI*.5-.22,.16))*Basis().scaled(Vector3.ONE*size())
 return TURN*ctx.cam.global_transform*Transform3D(b,Vector3(-.02,-.34,-.78)-b*box.get_center())

func ease_in(a,b,x): return smoothstep(a,b,x)

func camera(dt):
 if not on(): return
 if slot>=0 or ready_now(): settle(dt)
 else:
  var before=u
  u=clampf(u+(-1.25 if returning else 1.)*dt,0.,ending)
  if from_wall and (before<lift)!=(u<lift): ctx.sound.own("hang")
  var down=ending-.42
  if (before<down)!=(u<down): ctx.sound.own("mat")
  var steps=int((u-walk[0])/.33) if u>walk[0] and u<walk[1] else -1
  if steps>=0 and steps!=beat: ctx.footstep(false,false)
  beat=steps
  if returning and u<=0.:
   ctx.porch.start()
   return
 var at=eye()
 # A longer barrel or a turned gun moves the eye back a little.
 if u>=ending: view=close_up() if view==null else view.interpolate_with(close_up(),1.-exp(-6.*dt))
 elif view!=null and u<walk[1]: view=null
 if view!=null: at=at.interpolate_with(view,smoothstep(walk[1],ending,u))
 ctx.cam.global_transform=TURN*at
 ctx.cam.fov=lerpf(74.,50.,ease_in(walk[1],ending-.25,u)) if u>walk[1] else 74.
 # Friends in the lobby see where the hunter really is.
 var feet=ctx.cam.global_position
 ctx.origin=Vector3(feet.x,lodge().FLOOR,minf(feet.z,3.9))
 ctx.yaw=ctx.cam.global_basis.get_euler().y
 place()

func place():
 var off=ease_in(lift,lift+.33,u) if from_wall else 1.
 var laid=ease_in(walk[1]+.05,ending-.4,u)
 var hold=held()
 if not from_wall: hold.origin-=ctx.cam.global_basis.y*.75*(1.-ease_in(.05,.4,u))
 var at=hooks
 if off<1.:
  # Up off the hooks first, then toward you.
  at=blend(hooks.translated(Vector3(0,.07*ease_in(0.,.35,off),.12*off)),hold,ease_in(.25,1.,off))
 else: at=blend(hold,lying(),laid)
 gun.root.global_transform=TURN*at

func blend(a,b,k):
 var c=a*box.get_center()
 var d=b*box.get_center()
 var s=size()
 var q=Quaternion(a.basis.orthonormalized()).slerp(Quaternion(b.basis.orthonormalized()),k)
 var m=Basis(q)*Basis().scaled(Vector3.ONE*s)
 return Transform3D(m,c.lerp(d,k)-m*box.get_center())

# ---------------------------------------------------------------- parts

func settle(dt):
 var rest=Vector2(PI,0.) if slot==5 else Vector2.ZERO
 if slot<0:
  spin=spin.lerp(goal,1.-exp(-22.*dt))
  return
 goal=rest
 var gap=Vector2(wrapf(rest.x-spin.x,-PI,PI),rest.y-spin.y)
 if gap.length()>.002 and clock<=0.:
  spin=rest-gap+gap.limit_length((3.+gap.length()*9.)*dt)
  return
 if clock<=0.:
  spin=rest
  place()
  gather()
 change(dt)

func swap(which,before):
 slot=which
 clock=0.
 away=1.
 fitted=false
 turning=false
 had=before[slot]!=0 or slot in [3,4]
 gets=ctx.profile.kit()[slot]!=0 or slot in [3,4]
 gather()

func gather():
 moving=[]
 var all=AABB()
 var first=true
 apart=[]
 for n in gun.fitted[slot]:
  if not n.visible: continue
  moving.append([n,n.transform])
  var b=measure(n)
  apart.append(b.get_center())
  all=b if first else all.merge(b)
  first=false
 # Front and rear sight sit too far apart for one hand.
 if apart.size()!=2 or apart[0].distance_to(apart[1])<.13: apart=[]
 touch=all.get_center()
 # The nearer hand does it, seen from the hunter's side.
 var inv=ctx.cam.global_transform.affine_inverse()
 var g=gun.root.global_transform
 var off=(inv*(g*touch)).x-(inv*(g*box.get_center())).x
 if moving:
  hand=-1. if slot in [0,1,2] else 1.
  if off*hand<-.1: hand=-hand

const OFF=.8
const ON=.86
func change(dt):
 var old=clock
 clock+=dt
 var split=OFF if had else .15
 var end=split+(ON if gets else .25)
 if old<split*.36 and clock>=split*.36 and had: ctx.sound.own("magout_"+ctx.sound.HANDS[ctx.selected] if slot==4 else "attach_off")
 if old<end-ON*.36 and clock>=end-ON*.36 and gets: ctx.sound.own("magin_"+ctx.sound.HANDS[ctx.selected] if slot==4 else "attach_on")
 if not fitted and clock>=split:
  fitted=true
  build(gun.root.transform)
  gather()
 var t=1.
 if not fitted: t=clock/split if had else 0.
 elif gets: t=(end-clock)/ON
 for row in moving:
  row[0].transform=row[1]
 if clock>=end:
  slot=-1
  clock=0.
  moving=[]
  return
 carry_part(clampf(t,0.,1.))

# t 0 seated on the gun, 1 out of sight below the bench.
var away=0.
func carry_part(t):
 away=t
 var free=ease_in(.3,.6,t)
 var gone=ease_in(.55,1.,t)
 var axis=[Vector3.LEFT,Vector3.DOWN,Vector3.FORWARD,Vector3.UP,Vector3.DOWN,Vector3.RIGHT][slot]
 var g=gun.root.global_transform
 var shift=(g.basis*axis).normalized()*(.1 if slot!=4 else .16)*free+Vector3.UP*.05*free
 shift=shift.lerp(pocket()-g*touch,gone)
 for row in moving:
  var n=row[0]
  n.transform=row[1]
  if slot==2: n.rotate_object_local(Vector3.BACK,-5.*ease_in(.24,.55,t))
  n.global_position+=shift
 part_at=g*touch+shift
 shifted=shift
var part_at=Vector3.ZERO
var shifted=Vector3.ZERO
var apart=[]
var view=null

var hand=1.
func hand_side(): return hand
func pocket():
 var d=ctx.cam.global_position.distance_to(MAT)
 return ctx.cam.global_transform*Vector3(hand_side()*.34*d,-.66*d,-.72*d)

# ---------------------------------------------------------------- hands

func low(side,d): return Vector3(side*.3*d,-.74*d,-.6*d)

func grips():
 var s=arms().SPEC[id]
 var g=gun.root.global_transform
 var rear=g*(s.right[1]+Vector3(0,-.02,.02))
 var front=g*(Vector3(0,s.left[0],s.left[1]) if s.left!=null else Vector3(0,s.bore-.02,s.tip*.62))
 return [rear,front]

func hands():
 var A=arms()
 if not on(): return
 var inv=ctx.cam.global_transform.affine_inverse()
 var g=grips()
 # Screen right goes to the right hand, whichever end of the gun that is.
 var a=inv*g[0]
 var b=inv*g[1]
 if a.x<b.x:
  var c=a
  a=b
  b=c
 var d=absf((a.z+b.z)*.5)
 var right=low(1.,d)
 var left=low(-1.,d)
 if slot>=0 and clock>0.:
  var side=hand_side()
  var touchy=inv*part_at+Vector3(side*.03,-.035,.03)
  var reach=ease_in(0.,.26,away) if away<1. else 1.
  if fitted and not gets: reach=1.
  if (not fitted and not had) or (fitted and not gets): touchy=low(side,d)
  var free=touchy if side>0. else left
  var steady=ease_in(0.,.2,clock)*(1.-ease_in(maxf(.2,total()-.2),total(),clock))
  if apart and touchy!=low(side,d):
   var p=inv*(gun.root.global_transform*apart[0]+shifted)
   var q=inv*(gun.root.global_transform*apart[1]+shifted)
   if p.x<q.x:
    var c=p
    p=q
    q=c
   right=low(1.,d).lerp(p+Vector3(.02,-.03,.03),reach)
   left=low(-1.,d).lerp(q+Vector3(-.02,-.03,.03),reach)
  elif side>0.:
   right=low(1.,d).lerp(touchy,reach)
   left=low(-1.,d).lerp(b,steady)
  else:
   left=low(-1.,d).lerp(touchy,reach)
   right=low(1.,d).lerp(a,steady)
 elif u<ending:
  var k=(ease_in(.12,lift-.08,u) if from_wall else 1.)*(1.-ease_in(ending-.36,ending-.02,u))
  right=right.lerp(a,k)
  left=left.lerp(b,k)
 else:
  A.holster()
  palms=[]
  return
 var near=minf(-.05,maxf(right.z,left.z)+.36)
 palms=[ctx.cam.global_transform*right,ctx.cam.global_transform*left]
 A.grab(right,left,Vector3(.27,minf(-.44,-.5*d),near))
 A.beam.hide()
 A.dot.hide()

func total(): return (OFF if had else .15)+(ON if gets else .25)

# ---------------------------------------------------------------- ending

func put_back():
 if not on() or returning or slot>=0: return
 returning=true
 turning=false
 goal=Vector2.ZERO
 spin=Vector2(wrapf(spin.x,-PI,PI),spin.y)
 # Unwind the turn during the pick up instead of snapping.
 var t=ctx.create_tween()
 t.tween_property(self,"spin",Vector2.ZERO,.3)

func drop():
 if not on(): return
 if gun and is_instance_valid(gun.root): gun.root.queue_free()
 gun=null
 palms=[]
 id=-1
 slot=-1
 moving=[]
 returning=false
 if stand:
  ctx.origin=stand[0]
  ctx.yaw=stand[1]
  ctx.pitch=stand[2]
 if ctx.lowland.map and ctx.lowland.map.porch():
  ctx.lowland.map.hang_guns()
  if ctx.lowland.map.home: arms().refit()
  arms().holster()

func input(e):
 if e is InputEventKey:
  if e.pressed and not e.echo and e.keycode in [KEY_ESCAPE,KEY_F]:
   if ready_now(): put_back()
  return true
 if not ready_now() or slot>=0: return true
 if e is InputEventMouseMotion:
  if turning:
   goal.x+=e.relative.x*.0075
   goal.y=clampf(goal.y+e.relative.y*.006,-1.25,1.25)
  return true
 if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
  turning=false
  if not e.pressed: return true
  for b in ctx.buttons:
   if not b[0].has_point(e.position): continue
   if b[1][0]=="porch": put_back()
   else: act(b[1],e.position)
   return true
  turning=e.position.x<974.
 return true

func act(a,p):
 var before=ctx.profile.kit().duplicate()
 while before.size()<6: before.append(0)
 ctx.click(a,p)
 if a[0]=="part" and before!=ctx.profile.kit(): swap(a[1],before)

func hud():
 var ui=ctx.field_menu
 if not ready_now() and slot<0: return
 var row=ctx.guns[id]
 ui.panel(982,84,276,540,"ATTACHMENTS")
 ui.attachments(ctx)
 ui.patch(Rect2(24,24,336,82),ui.PANEL,10,ui.RULE)
 ui.label(43,61,row[0].to_upper(),29,ui.PAPER,300,0,true)
 ui.label(43,88,row[9].to_upper()+"     /     $%d"%ctx.data.cash,16,ui.ACCENT)
 var values=[["DAMAGE",("8 × " if id in [6,7] else "")+str(row[2])],["VELOCITY",str(row[5])+" m/s"],["CAPACITY",str(ctx.cap())],["RECOIL","%.1f°"%(ctx.recoil.TABLE[id].up*(1.-ctx.recoil.GRIP_UP*ctx.kit()[1]))]]
 for i in 4:
  ui.patch(Rect2(374+i*148,24,142,44),ui.PANEL,8,ui.RULE)
  ui.label(384+i*148,51,values[i][0],11,ui.MUTED)
  ui.label(434+i*148,52,values[i][1],16,ui.PAPER,74,2)
 ui.patch(Rect2(24,592,292,36),ui.PANEL,7,ui.RULE)
 ui.label(37,616,"DRAG TO TURN THE GUN" if slot<0 else "CHANGING "+NAMES[slot],15,ui.SAGE)
 ctx.rect(0,640,1280,80,ui.DARK)
 ui.button(24,654,290,50,"HANG IT BACK UP   /   ESC",["porch"],false,false,15)
 for j in 2:
  var mine=id==[ctx.data.gun,ctx.data.secondary][j]
  ui.button(820+j*222,654,216,50,("CARRIED AS " if mine else "CARRY AS ")+["PRIMARY","SECONDARY"][j],["carry",j],mine,not mine,15)
