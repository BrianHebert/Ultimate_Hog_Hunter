extends "res://systems/system.gd"

# Your own body against the world as it is drawn. On the big map nothing you bump into
# is made up: the same triangles you see are what you walk on, lean against and climb.
# The same body also feels for ledges, see vault() below.
const SOLID=1<<20        # everything drawn that is hard, for you alone
const WIDE=.29
const STEP=.46           # a stair this high is walked up without a thought
const WALK=.62           # steeper than this is a wall
var body
var shape
var tall=1.78
var params=PhysicsTestMotionParameters3D.new()
var result=PhysicsTestMotionResult3D.new()
var stand=true
var normal=Vector3.UP
var on=null              # what the feet are on

func land(): return ctx.lowland

func ready(): return land().map!=null and land().map.home and body!=null and is_instance_valid(body) and land().map.solid.has(land().map.chunk_of(ctx.origin))

func build():
 body=CharacterBody3D.new()
 var c=CollisionShape3D.new()
 shape=CapsuleShape3D.new()
 shape.radius=WIDE
 shape.height=tall
 c.shape=shape
 body.add_child(c)
 body.collision_layer=0
 body.collision_mask=SOLID|land().trucks.SOLID
 ctx.world.add_child(body)
 body.position=Vector3(0,-900,0)
 params.margin=.004
 params.max_collisions=4
 params.recovery_as_collision=true
 stand=true
 vault={}

func size(h):
 h=clampf(h,WIDE*2.+.02,1.82)
 if absf(h-tall)>.001:
  tall=h
  shape.height=h

func cast(p,motion):
 params.from=Transform3D(Basis.IDENTITY,p+Vector3.UP*(tall*.5+.004))
 params.motion=motion
 var hit=PhysicsServer3D.body_test_motion(body.get_rid(),params,result)
 var n=Vector3.ZERO
 if hit:
  # Of all that is touched the one that stands most in the way.
  var worst=INF
  for i in result.get_collision_count():
   var q=result.get_collision_normal(i)
   var d=q.dot(motion)
   if d<worst:
    worst=d
    n=q
 return [result.get_travel(),hit,n,result.get_remainder()]

# The same question without moving: is there room for a body this tall?
func room(p,h):
 var was=tall
 size(h)
 var r=cast(p,Vector3.UP*.002)
 size(was)
 return r[0].length()<.03

func go(p,flat,rise,h):
 size(h)
 var from=p
 var rest=flat
 var was_on=stand and rise<=0.
 var up_by=0.
 for i in 5:
  if rest.length_squared()<1e-8: break
  var r=cast(p,rest)
  p+=r[0]
  if not r[1]: break
  var n=r[2]
  rest=r[3]
  if rest.length_squared()<1e-8: break
  if n.y>WALK:
   var long=rest.length()
   rest=rest.slide(n)
   if rest.length()>.0001: rest=rest.normalized()*long
   continue
  if was_on and n.y>-.3:
   var s=step_up(p,rest)
   if s!=null:
    up_by+=s[0].y-p.y
    p=s[0]
    rest=s[1]
    continue
  var wall=Vector3(n.x,0,n.z)
  if wall.length()<.01: break
  rest=rest.slide(wall.normalized())
  rest.y=0.
  # In a corner both walls count.
  if rest.dot(flat)<0.: break
 var bump=false
 if rise>0.:
  var r=cast(p,Vector3.UP*rise)
  p+=r[0]
  bump=r[1] and r[2].y<-.1
  stand=false
 else:
  var r=cast(p,Vector3.DOWN*(-rise+(STEP if was_on else 0.)))
  if r[1] and flat_enough(p+r[0],r[2]):
   p+=r[0]
   stand=true
   normal=r[2]
  elif r[1]:
   # Too steep to stand on: slide off it.
   var d=cast(p,Vector3.DOWN*-rise)
   var start=p
   p+=d[0]
   if d[1]:
    var along=d[3].slide(d[2])
    p+=cast(p,along)[0]
   # Wedged in somewhere counts as standing, or there would be no way out.
   stand=d[1] and start.y-p.y<.0008 and -rise>.001
  else:
   p+=Vector3.DOWN*-rise
   stand=false
 return [p,bump]

# Round feet on the edge of a board touch it at a slant. What is under the middle decides.
func flat_enough(p,n):
 if n.y>WALK: return true
 if n.y<.05: return false
 var q=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.3,p+Vector3.DOWN*.16,body.collision_mask)
 q.hit_back_faces=true
 var hit=ctx.get_world_3d().direct_space_state.intersect_ray(q)
 return not hit.is_empty() and absf(hit.normal.y)>WALK

func step_up(p,rest):
 var u=cast(p,Vector3.UP*STEP)[0].y
 if u<.03: return null
 var way=rest.normalized()
 var long=rest.length()
 var f=cast(p+Vector3.UP*u,way*(long+.06))
 if Vector2(f[0].x,f[0].z).length()<.02: return null
 var q=p+Vector3.UP*u+f[0]
 var d=cast(q,Vector3.DOWN*(u+.02))
 if not d[1]: return null
 q+=d[0]
 if q.y<p.y+.004 or not flat_enough(q,d[2]): return null
 return [q,way*maxf(0.,long-Vector2(f[0].x,f[0].z).length())]

# ---------------------------------------------------------------- walking, called from lowland.walk

# Takes where the legs want to go and answers where the body ends up.
func walk(next,dt):
 var M=land().map
 var flat=(next-ctx.origin)*Vector3(1,0,1)
 var h=ctx.height+.11
 var r=go(ctx.origin,flat,ctx.vertical*dt,h)
 var p=r[0]
 if r[1]: ctx.vertical=minf(0.,ctx.vertical)
 var reach=M.rim(p,.36)
 if reach: p=reach[0]
 # Whatever happens, never under the ground, and afloat where the water is deep.
 var low=M.soil(p)
 var w=M.water_level(p)
 if low<w-M.SWIM and p.y<w+1.: low=maxf(low,w-M.SWIM)
 if p.y<=low+.002:
  p.y=low
  stand=true
  normal=Vector3.UP
 if stand: ctx.vertical=0.
 return p

# How high the head may be here. Under a low ceiling you stay down.
func headroom(eye):
 if eye<=ctx.height+.01: return eye
 size(ctx.height+.11)
 var want=eye-ctx.height
 var r=cast(ctx.origin+Vector3.UP*.01,Vector3.UP*want)
 return ctx.height+(r[0].y if r[1] else want)

# ---------------------------------------------------------------- over and onto things

const HIGHEST=1.86       # just about as tall as you are
const LOWEST=.5
var vault={}             # under way: path, time, hands
var tried=0.

func fit():
 var L=land()
 return ready() and vault.is_empty() and L.down<=0. and L.puppet==null and L.haul.hold==null and not L.limbs.carry and not L.trucks.riding() and not L.trucks.bed and L.trucks.carried==null and not L.prone and L.limbs.legs()>0 and L.limbs.arms()>0 and wire().helping<=0. and L.map.climbing<=0. and (L.map.knot==null or L.map.knot.ride==null) and (L.map.frost==null or L.map.frost.ride==null)

func wire(): return ctx.party.wire

# Feels for a ledge ahead with the body itself: up, forward, down. The first height that
# lets it pass is the one you climb.
func feel():
 var way=Vector3(-sin(ctx.yaw),0,-cos(ctx.yaw))
 var was=tall
 size(ctx.height+.11)
 var p=ctx.origin+Vector3.UP*.02
 var r=cast(p,way*.72)
 if not r[1] or r[2].y>WALK:
  # Nothing at the hips, perhaps something low in front of the shins.
  size(was)
  return {}
 # Straight at it, or no more than half turned away.
 var face=Vector3(r[2].x,0,r[2].z)
 if face.length()>.05 and face.normalized().dot(way)>-.5:
  size(was)
  return {}
 var base=p+r[0]
 var out={}
 size(1.12)
 var lift=LOWEST-.06
 var top=cast(base,Vector3.UP*HIGHEST)[0].y
 while lift<=top+.001:
  var f=cast(base+Vector3.UP*lift,way*.66)
  if f[0].length()>.60 or (f[0].length()>.42 and not f[1]):
   var q=base+Vector3.UP*lift+f[0]
   var d=cast(q,Vector3.DOWN*(lift+3.2))
   var rest=q+d[0]
   var h=rest.y-ctx.origin.y
   if d[1] and h>=LOWEST-.12 and flat_enough(rest,d[2]):
    out={"kind":"onto","h":h,"lift":maxf(h+.03,minf(lift,h+.22)),"base":base,"end":rest,"way":way}
   else:
    # Too thin to stand on: a rail, a fence, a window sill. Clear it and come down behind it.
    for far in [.36,.56,.8]:
     var g=cast(q,way*far)
     var q2=q+g[0]
     d=cast(q2,Vector3.DOWN*(lift+3.2))
     var gone=not d[1] or d[0].y<-lift-.9
     if d[1] and not flat_enough(q2+d[0],d[2]):
      if g[1]: break
      continue
     if d[1] and q2.y+d[0].y-ctx.origin.y>lift-.02 and g[0].length()<.05: break
     out={"kind":"over","h":lift,"lift":lift+.02,"base":base,"end":q2+(Vector3.DOWN*lift*.5 if gone else d[0]),"way":way,"drop":gone}
     break
   break
  lift+=.10
 size(was)
 return out

func try():
 if not fit(): return false
 var v=feel()
 if v.is_empty(): return false
 # Over a railing high up only when you walk at it, not by accident.
 if v.get("drop",false) and not ctx.key(KEY_W): return false
 var low=v.h<1.
 v.t=0.
 v.long=(.34+.22*v.h if v.kind=="over" else .36+.36*v.h)*(1.35 if land().limbs.arms()<2 else 1.)
 v.from=ctx.origin
 v.speed=ctx.speed.length()
 v.yaw=ctx.yaw
 v.low=low
 v.landed=false
 vault=v
 ctx.speed=Vector3.ZERO
 ctx.vertical=0.
 ctx.ads=0.
 land().arms.loading=0.
 land().kit.tool=""
 ctx.sound.own("cloth",3.)
 if not low: ctx.sound.own("gear",0.)
 return true

func busy(): return not vault.is_empty()

# Both hands on the edge, then pushing down as the body comes over.
func palms():
 var v=vault
 var u=clampf(v.t/v.long,0.,1.)
 var side=v.way.cross(Vector3.UP)
 var edge=v.base+v.way*(WIDE+.07)
 edge.y=v.from.y+(v.h if v.kind=="onto" else v.lift)-.02
 var free=smoothstep(.72,1.,u)
 var rest=ctx.origin+v.way*.35+Vector3.UP*(ctx.height-.45)
 var reach=smoothstep(0.,.16,u)
 var a=edge+side*.24
 var b=edge-side*.24
 if v.kind=="over": a=edge+side*.34
 var start=ctx.origin+v.way*.4+Vector3.UP*(ctx.height-.35)
 a=(start+side*.22).lerp(a,reach).lerp(rest+side*.26,free)
 b=(start-side*.22).lerp(b,reach).lerp(rest-side*.26,free)
 return [a,b]

func hands():
 var inv=ctx.cam.global_transform.affine_inverse()
 var r=palms()
 # The ledge is often right under the chin: bring the hands up to where you can see them.
 var seen=[]
 for q in r:
  var l=inv*q
  l.z=minf(l.z,-.5)
  l.y=maxf(l.y,l.z*.52)
  seen.append(l)
 land().arms.grab(seen[0],seen[1],Vector3(.3,-.45,.1))
 if land().body.back>0.: land().arms.root.visible=false

# True while the body is on its way over something.
func climb(dt):
 if vault.is_empty(): return false
 var v=vault
 if land().down>0. or land().puppet:
  vault={}
  return false
 v.t+=dt
 var u=clampf(v.t/v.long,0.,1.)
 var up=smoothstep(.06,.62,u) if v.kind=="onto" else smoothstep(0.,.45,u)
 var ahead=smoothstep(.46,1.,u) if v.kind=="onto" else smoothstep(.22,.95,u)
 var near=smoothstep(0.,.3,u)
 var p=Vector3(lerpf(v.from.x,v.base.x,near),0,lerpf(v.from.z,v.base.z,near)).lerp(Vector3(v.end.x,0,v.end.z),ahead)
 var crest=v.from.y+v.lift
 var y=lerpf(v.from.y,crest,up)
 var down=smoothstep(.80,1.,u) if v.kind=="onto" else smoothstep(.62,1.,u)
 p.y=lerpf(y,v.end.y,down)
 ctx.origin=p
 # Knees up on the way over.
 var squat=sin(PI*clampf(u*1.08,0.,1.))
 var eye=lerpf(1.68,1.02 if v.kind=="onto" else .92,squat)
 if u>.5: eye=minf(eye,1.02)
 ctx.height=lerpf(ctx.height,eye,1.-exp(-dt*12.))
 ctx.speed=v.way*.01
 ctx.vertical=0.
 stand=false
 if not v.landed and u>.55:
  v.landed=true
  ctx.sound.own("step_wood",-1.)
 var heave=sin(PI*smoothstep(0.,.55,u))
 ctx.cam.position=ctx.origin+Vector3.UP*ctx.height+v.way*.05*heave
 var roll=(.075 if v.kind=="over" else .03)*sin(PI*u)
 ctx.cam.rotation=Vector3(ctx.pitch-.24*heave*(1. if not v.low else .5)+.05*sin(PI*smoothstep(.7,1.,u)),ctx.yaw,roll)
 if u>=1.:
  ctx.origin=v.end
  vault={}
  stand=v.kind=="onto" or not v.drop
  ctx.speed=v.way*(minf(v.speed,4.6)*.8 if ctx.key(KEY_W) else .6)
  land().shake=maxf(land().shake,.12)
  ctx.sound.own("land",-4.)
 return true

# Jumped at something a little too high: hang on to the edge if you still push forward.
func catch(dt):
 tried-=dt
 if stand or tried>0. or ctx.vertical>1.6 or not ctx.key(KEY_W) or not ctx.key(KEY_SPACE): return false
 tried=.08
 return try()
