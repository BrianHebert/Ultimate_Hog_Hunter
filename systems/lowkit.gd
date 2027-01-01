extends "res://systems/system.gd"

# What a hunter carries besides guns: knife, rocket launcher, grenades, mines
# and the map. Loadout rules live here too: two owned guns on 1 and 2.
const RPG_TIME=1.5
const FUSE=4.
const FRAG=[.36,.62,.95]       # pin out, arm back, let go
const FRAG_END=1.35
const MINE_END=1.3
const SAFE=1.                  # seconds before a mine is live
const BLAST={"rocket":[9.,690.],"mine":[6.,520.],"frag":[7.5,400.]}
var tool=""                    # "knife", "rpg" or "" for the gun
var raise=0.
var swing=0.
var stab=0
var load=0.                    # seconds left putting the next rocket in
var doing=""                   # "frag" or "mine" while it plays
var at=0.
var cooking=0.
var spot=Vector3.ZERO
var bombs=[]
var node
var shown=""
var item
var pin
var rocket
var map_open=false
var lift=0.
var chart
var own=[0,2]
var held=[Vector3.ZERO,Vector3.ZERO]

func land():
 return ctx.lowland

func arms():
 return ctx.lowland.arms

func start():
 tool=""
 doing=""
 shown=""
 raise=0.
 load=0.
 swing=0.
 map_open=false
 lift=0.
 chart=null
 bombs=[]
 node=null
 own=land().map.loadout()
 ctx.rockets=2
 ctx.grenades=3
 ctx.mines=2

func stop():
 bombs=[]
 node=null
 item=null
 pin=null
 rocket=null
 chart=null

# True while the hands are on something that is not a gun.
func busy():
 return tool!="" or doing!=""

func free_hands():
 return land().puppet==null and land().down<=0. and not land().trucks.riding() and land().trucks.carried==null and land().haul.hold==null and land().limbs.carry==null and land().trucks.climb<=0. and land().map.climbing<=0.

func press(k):
 if k==KEY_M and land().map.moving: return true
 if k==KEY_M:
  map_open=not map_open
  ctx.sound.own("page")
  return true
 if land().map.free_guns:
  if k in [KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8,KEY_9]: tool=""
 elif k in [KEY_1,KEY_2]:
  if doing!="": return true
  tool=""
  arms().pick(own[k-KEY_1])
  return true
 elif k in [KEY_3,KEY_4]:
  if not free_hands() or doing!="" or arms().loading>0.: return true
  take("knife" if k==KEY_3 else "rpg")
  return true
 elif k==KEY_TAB or (k>=KEY_5 and k<=KEY_9): return true
 if k==KEY_G:
  throw()
  return true
 if k==KEY_B:
  plant()
  return true
 return k==KEY_R and busy()

func take(next):
 if next==tool: return
 if ctx.limbs.arms(ctx.lost)<(2 if next=="rpg" else 1):
  ctx.say("THAT TAKES TWO HANDS" if next=="rpg" else "NO HANDS",1.4)
  return
 tool=next
 raise=1.
 ctx.sound.own({"knife":"knife_out"}.get(next,"draw"))

func throw():
 if doing!="" or not free_hands() or arms().loading>0. or ctx.limbs.arms(ctx.lost)<2: return
 if ctx.grenades<=0:
  ctx.say("NO GRENADES",1.2)
  return
 doing="frag"
 at=0.
 cooking=0.

func plant():
 if doing!="" or not free_hands() or arms().loading>0. or ctx.limbs.arms(ctx.lost)<2 or land().trucks.bed: return
 if ctx.mines<=0:
  ctx.say("NO MINES",1.2)
  return
 var ahead=-ctx.cam.global_basis.z
 spot=ctx.origin+Vector3(ahead.x,0,ahead.z).normalized()*1.25
 var clean=land().slide(spot,.25)
 if ctx.origin.y>land().height(ctx.origin)+.2 or Vector2(clean.x-spot.x,clean.z-spot.z).length()>.05 or land().map.wet(Vector3(spot.x,land().height(spot),spot.z))>0.:
  ctx.say("FIND OPEN GROUND",1.2)
  return
 spot.y=land().height(spot)
 doing="mine"
 at=0.

# Left mouse while a tool is out.
func use():
 if doing!="" or raise>.2: return
 if tool=="knife":
  if swing>0.: return
  swing=.42
  stab=1-stab
  ctx.sound.own("swing")
  return
 if tool!="rpg" or load>0.: return
 if ctx.rockets<=0:
  ctx.say("NO ROCKETS LEFT",1.2)
  return
 ctx.rockets-=1
 load=RPG_TIME if ctx.rockets>0 else 0.
 var axes=ctx.cam.global_basis
 var out=land().body.source(-axes.z)
 launch("rocket",out[0]+out[1]*.7,out[1]*48.,4.)
 ctx.recoil.shot(ctx.recoil.ROCKET)
 land().shake=.7
 land().startle(56.)
 # Hot gas out of the back.
 for i in 9: land().trucks.puff(ctx.cam.global_position+axes.z*(.7+.15*i)+axes.x*.2,axes.z*randf_range(3.,8.)+land().random_unit(),Color("d8d0c2") if i%3 else Color("ffb45a"),.12,.8,.6,.6,i%3==0)

func launch(kind,p,v,fuse):
 var n=land().lights.fixed_part(land().piece("frag" if kind=="frag" else ("mine" if kind=="mine" else "rocket"),ctx.world))
 n.position=p
 if kind=="rocket": n.basis=Basis.looking_at(v.normalized(),Vector3.UP if absf(v.normalized().y)<.98 else Vector3.RIGHT)
 var b={"kind":kind,"n":n,"v":v,"fuse":fuse,"trail":0.,"live":false}
 bombs.append(b)
 if kind=="rocket":
  if p.distance_to(ctx.cam.global_position)<3.: ctx.sound.own("rocket_go",1.)
  else: ctx.sound.hear("rocket_go",p)
  ctx.sound.attach("rocket_fly",n,9.,160.,"Details",3.)
 ctx.party.wire.bomb(b)
 return b

func bang(b):
 if b not in bombs: return
 bombs.erase(b)
 var p=b.n.global_position
 b.n.queue_free()
 var row=BLAST[b.kind]
 ctx.party.wire.boom(b,p)
 land().trucks.explode(p,row[0],row[1])
 for o in bombs:
  if o.kind=="mine" and o.n.position.distance_to(p)<row[0]*.62: o.fuse=minf(o.fuse,.16) if o.live else .16

func fly(dt):
 for b in bombs.duplicate():
  if b not in bombs: continue
  b.fuse-=dt
  if b.kind=="mine":
   if not b.live:
    if b.fuse<=0.:
     b.live=true
     b.fuse=1e6
     b.lamp.mesh=land().lib.mine_on[0].mesh
     ctx.sound.hear("mine_arm",b.n.position)
    continue
   var hit=b.fuse<=0.
   for e in land().actors:
    if not e.dead and e.p.distance_to(b.n.position)<land().KIND[e.kind][5]+.35: hit=true
   for t in land().trucks.trucks:
    if land().trucks.near_box(t,b.n.position+Vector3.UP*.4,.1) and Vector2(t.speed,t.slip).length()>1.: hit=true
   if hit and not b.has("ghost"):
    # Two quick pips, then it goes.
    if b.get("trip",0.)<=0.:
     b.trip=.13
     ctx.sound.hear("mine_trip",b.n.position,3.)
    b.trip-=dt
    if b.trip<=0. or b.fuse<=0.: bang(b)
   elif b.has("trip") and not b.has("ghost"):
    b.trip-=dt
    if b.trip<=0.: bang(b)
   continue
  var from=b.n.position
  b.v.y-=(2.8 if b.kind=="rocket" else 14.)*dt
  var to=from+b.v*dt
  var wall=ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,land().SHOT))
  var steel=null
  for t in land().trucks.trucks:
   var h=land().trucks.trace(t,from,to)
   if h: steel=h
  if b.kind=="rocket":
   var hit=wall or steel or b.fuse<=0.
   if wall: to=wall.position+wall.normal*.15
   elif steel: to=steel.at
   for e in land().actors+(land().rivals() if not b.has("ghost") else []):
    if e.dead and e.age>3.: continue
    var h=land().trace_actor(e,from,to)
    if h:
     hit=true
     to=h.at
     if not e.dead: land().strike(h,{"power":260.},b.v.normalized())
     break
   b.n.position=to
   b.trail-=dt
   if b.trail<=0.:
    b.trail=.03
    land().trucks.puff(to-b.v.normalized()*.4,Vector3.UP*.6,Color("cfc8ba"),.1,.5,.8,.6)
   if hit and b.has("ghost"):
    b.v=Vector3.ZERO
    b.n.hide()
   elif hit: bang(b)
   continue
  if wall or steel:
   var normal=wall.normal if wall else steel.n
   to=(wall.position if wall else steel.at)+normal*.05
   b.v=b.v.bounce(normal)*Vector3(.6,.36,.6)
   if b.v.length()>1.2: ctx.sound.hear("frag_bounce",to)
   if b.v.length()<.7: b.v=Vector3.ZERO
  if to.y<land().height(to)+.045: to.y=land().height(to)+.045
  b.n.position=to
  b.n.rotate_x(b.v.length()*dt*2.)
  if b.fuse<=0. and not b.has("ghost"): bang(b)
  elif b.fuse<-3.:
   bombs.erase(b)
   b.n.queue_free()

# ---------------------------------------------------------------- in the hands

func show_model(kind):
 if shown==kind and is_instance_valid(node): return
 if is_instance_valid(node): node.queue_free()
 shown=kind
 node=null
 item=null
 pin=null
 rocket=null
 if kind=="": return
 node=ctx.group(arms().root)
 item=arms().mesh(land().lib[kind][0].mesh,node)
 if kind=="rpg": rocket=arms().mesh(land().lib.rocket[0].mesh,node)
 if kind=="frag": pin=arms().mesh(land().lib.pin[0].mesh,node)

func tick(dt):
 fly(dt)
 lift=move_toward(lift,float(map_open),dt*5.)
 if tool!="" and (not free_hands() and doing=="") : tool=""
 if tool!="" and ctx.limbs.arms(ctx.lost)<(2 if tool=="rpg" else 1): tool=""
 if doing!="" and not free_hands():
  # Knocked over with a live one in the hand: it drops at your feet.
  if doing=="frag" and at>FRAG[0] and at<FRAG[2]:
   ctx.grenades-=1
   launch("frag",ctx.origin+Vector3.UP*.6,Vector3.UP,FUSE-cooking)
  doing=""
 raise=maxf(0.,raise-dt*3.6)
 load=maxf(0.,load-dt)
 if load>0. and load<=1.45 and load+dt>1.45: ctx.sound.own("rpg_load")
 if load>0. and load<=.25 and load+dt>.25: ctx.sound.own("rpg_seat")
 if swing>0.:
  var before=swing
  swing=maxf(0.,swing-dt)
  if before>.26 and swing<=.26: cut()
 if doing=="frag": frag_step(dt)
 elif doing=="mine": mine_step(dt)

func frag_step(dt):
 var was=at
 at+=dt
 # Hold G to keep it cocked. The fuse does not wait.
 if was<=FRAG[1] and ctx.key(KEY_G): at=minf(at,FRAG[1])
 if at>FRAG[0]: cooking+=dt
 if was<FRAG[0]-.08 and at>=FRAG[0]-.08: ctx.sound.own("pin")
 if cooking>=FUSE:
  ctx.grenades-=1
  doing=""
  bang(launch("frag",ctx.cam.global_position-ctx.cam.global_basis.z*.4,Vector3.ZERO,0.))
  return
 if was<FRAG[2] and at>=FRAG[2]:
  ctx.grenades-=1
  var out=land().body.source(-ctx.cam.global_basis.z)
  launch("frag",out[0]+out[1]*.5+ctx.cam.global_basis.x*.1,out[1]*16.+Vector3.UP*4.+ctx.speed*.36,FUSE-cooking)
  ctx.sound.own("spoon")
  ctx.sound.own("toss")
 if at>=FRAG_END: doing=""

func mine_step(dt):
 var was=at
 at+=dt
 if was<MINE_END*.62 and at>=MINE_END*.62:
  ctx.mines-=1
  var b=launch("mine",spot,Vector3.ZERO,SAFE)
  b.n.basis=Basis(Vector3.UP,ctx.yaw).rotated(Vector3.UP.cross(land().slope(spot)).normalized() if land().slope(spot).y<.9999 else Vector3.RIGHT,acos(clampf(land().slope(spot).y,-1.,1.)))
  b.lamp=land().piece("mine_off",b.n)
  ctx.sound.own("mine_set")
  ctx.say("MINE PLACED   /   RED = LIVE",1.6)
 if at>=MINE_END: doing=""

func cut():
 var from=land().body.standing_eye() if land().body.back>0. else ctx.cam.global_position
 var best={}
 for i in 5:
  var dir=(-ctx.cam.global_basis.z).rotated(ctx.cam.global_basis.y,(i-2)*.12)
  for e in land().actors+land().rivals():
   var h=land().trace_actor(e,from,from+dir*2.35)
   if h and (best.is_empty() or h.d<best.d):
    best=h
    best.dir=dir
 if best.is_empty(): return
 land().strike(best,{"power":55.},best.dir)
 ctx.sound.own("stab")

# Places the tool and both mitts for the first person view, in camera space.
func hands():
 var kind=doing if doing!="" else tool
 show_model(kind)
 if kind=="": return
 var A=arms()
 var bob=clampf(ctx.speed.length()/6.,0.,1.)
 var sway=Vector3(.012*sin(ctx.stride),-.011*absf(cos(ctx.stride)),0)*bob
 var drop=Vector3(0,-.4,.1)*raise*raise
 var right=Vector3(.3,-.62,-.3)
 var left=Vector3(-.3,-.62,-.3)
 match kind:
  "knife":
   var u=1.-swing/.42 if swing>0. else 0.
   var hit=sin(PI*smoothstep(0.,1.,u)) if swing>0. else 0.
   var over=smoothstep(.0,.3,u)*(1.-smoothstep(.3,.6,u)) if swing>0. else 0.
   var side=1. if stab else -1.
   right=Vector3(.22,-.19,-.42)+sway+drop+Vector3(-.2*hit+.09*over,.08*hit+.1*over,-.24*hit+.1*over)
   node.transform=Transform3D(Basis.from_euler(Vector3(.45-.35*hit+.5*over,.5+.9*hit-.4*over,(.35+.8*hit)*side*.6)),right+Vector3(0,.0,-.01))
   left=Vector3(-.27,-.33,-.36)+sway*.6+drop
  "rpg":
   var u=1.-load/RPG_TIME if load>0. else 1.
   var turn=smoothstep(.05,.25,u)*(1.-smoothstep(.8,1.,u)) if load>0. else 0.
   var spring=ctx.recoil.model()
   A.crowd=A.squeeze(A.crowd,.62,Vector3(.19,-.135,-.27),ctx.get_process_delta_time())
   var near=smoothstep(0.,1.1,A.crowd)
   node.position=Vector3(.19,-.135,-.27).lerp(Vector3(.16,-.13,-.5),turn)+sway+drop+Vector3(0,-.1*near,spring.x+.1*near)
   node.rotation=Vector3(spring.y+.02+A.crowd,.03+spring.w,0).lerp(Vector3(-.12,.7,-.2),turn)
   right=node.transform*Vector3(0,-.12,-.2)
   left=node.transform*Vector3(0,-.075,-.4)
   rocket.visible=ctx.rockets>0 and (load<=0. or u>.25)
   rocket.position=Vector3(0,0,-.53)
   rocket.rotation=Vector3.ZERO
   if load>0.:
    # The next one comes up from the hip and slides into the front.
    var up=smoothstep(.22,.52,u)
    var seat=smoothstep(.55,.74,u)
    var low=node.transform.affine_inverse()*Vector3(-.3,-.6,-.4)
    rocket.position=low.lerp(Vector3(0,0,-.85),up).lerp(Vector3(0,0,-.53),seat)
    rocket.rotation=Vector3(.5,.3,0)*(1.-up)
    var with=node.transform*(rocket.transform*Vector3(0,-.06,-.1))
    left=left.lerp(Vector3(-.3,-.6,-.4),smoothstep(.06,.22,u)).lerp(with,smoothstep(.22,.3,u)).lerp(node.transform*Vector3(0,-.075,-.4),smoothstep(.76,.92,u))
  "frag":
   var up=smoothstep(0.,.2,at)
   var pull=smoothstep(FRAG[0]-.1,FRAG[0]+.02,at)
   var wind=smoothstep(FRAG[0],FRAG[1],at)*(1.-smoothstep(FRAG[2]-.14,FRAG[2],at))
   var go=smoothstep(FRAG[2]-.16,FRAG[2],at)
   var away=smoothstep(FRAG[2]+.06,FRAG_END,at)
   right=Vector3(.24,-.6,-.3).lerp(Vector3(.09,-.14,-.44),up)
   right=right.lerp(Vector3(.33,.05,-.42),wind)
   right=right.lerp(Vector3(.06,.0,-.7),go).lerp(Vector3(.26,-.62,-.3),away)
   node.transform=Transform3D(Basis.from_euler(Vector3(-.5*wind+.7*go,0,-.2)),right+Vector3(-.012,.045,-.02))
   item.visible=at<FRAG[2]
   var hook=Vector3(-.075,.115,-.46)
   left=Vector3(-.3,-.6,-.3).lerp(hook+Vector3(-.045,-.02,.02),smoothstep(.08,.26,at)).lerp(Vector3(-.34,-.02,-.4),pull).lerp(Vector3(-.3,-.62,-.3),smoothstep(FRAG[0]+.06,FRAG[1],at))
   pin.visible=at<FRAG[0]+.2
   var home=Transform3D(Basis(Vector3.UP,0.),Vector3(-.055,.068,0.))
   pin.transform=home if pull<=0. else node.transform.affine_inverse()*Transform3D(Basis(Vector3.BACK,-pull),left+Vector3(.045,.03,-.02))
  "mine":
   var u=at/MINE_END
   var lean=smoothstep(.05,.55,u)*(1.-smoothstep(.7,1.,u))
   var inv=ctx.cam.global_transform.affine_inverse()
   var home=inv*Transform3D(Basis(Vector3.UP,ctx.yaw),spot)
   var hold=Transform3D(Basis(Vector3.RIGHT,.5),Vector3(0,lerpf(-.7,-.27,smoothstep(0.,.25,u)),-.55))
   node.transform=hold.interpolate_with(home,smoothstep(.28,.62,u))
   item.visible=u<.62
   var gone=smoothstep(.66,.95,u)
   right=(node.transform*Vector3(.235,.05,0)).lerp(Vector3(.3,-.6,-.3),gone)
   left=(node.transform*Vector3(-.235,.05,0)).lerp(Vector3(-.3,-.6,-.3),gone)
   ctx.set_meta("lean",lean)
 held=[right,left]
 var near=minf(-.05,maxf(right.z,left.z)+.4)
 A.grab(right,left,Vector3(.32,-.44,near))
 A.beam.hide()
 A.dot.hide()
 if ctx.limbs.arms(ctx.lost)==1 and ctx.limbs.missing(ctx.lost,1): A.root.scale.x=-1.
 node.visible=land().body.back<=0.
 if land().body.back>0.: A.root.visible=false

# Putting a mine down means getting down to it.
func crouched():
 return smoothstep(.05,.5,at/MINE_END)*(1.-smoothstep(.7,1.,at/MINE_END)) if doing=="mine" else 0.

# ---------------------------------------------------------------- screen

func hud():
 if land().map.free_guns and not busy() and lift<=0.: return
 if tool!="" or doing!="":
  var name={"knife":"Hunting Knife","rpg":"Rocket Launcher","frag":"Grenade","mine":"Land Mine"}[doing if doing!="" else tool]
  ctx.rect(1010,637,245,58,ctx.INK)
  ctx.txt(1026,662,("3" if tool=="knife" else "4")+"   "+name if doing=="" else name,16)
  ctx.txt(1026,683,{"knife":"LEFT CLICK   SLASH","rpg":"%d ROCKETS"%ctx.rockets,"frag":"HOLD G TO COOK","mine":"KEEP CLEAR"}[doing if doing!="" else tool],13,ctx.MINT)
  if tool=="rpg" and doing=="" and load<=0.:
   for d in [Vector2.LEFT,Vector2.RIGHT,Vector2.DOWN]: ctx.ui.draw_line(Vector2(640,360)+d*12,Vector2(640,360)+d*22,ctx.WHITE,2)
  elif tool=="knife" and doing=="": ctx.ui.draw_circle(Vector2(640,360),2.5,ctx.WHITE)
 if not land().map.free_guns and not land().map.riding:
  ctx.rect(1010,601,245,29,ctx.INK)
  ctx.txt(1026,621,"G  FRAG %d"%ctx.grenades,13,ctx.WHITE if ctx.grenades else ctx.DIM)
  ctx.txt(1110,621,"B  MINE %d"%ctx.mines,13,ctx.WHITE if ctx.mines else ctx.DIM)
  ctx.txt(1192,621,"4  RPG %d"%ctx.rockets,13,ctx.WHITE if ctx.rockets else ctx.DIM)
 if lift>0.: draw_map()

# A picture of the ground, two metres to a dot, painted the first time it opens.
func survey():
 var M=land().map
 var n=int(M.edge)+4
 var image=Image.create(n,n,false,Image.FORMAT_RGBA8)
 for y in n:
  for x in n:
   var p=Vector3((x-n*.5+.5)*2.,0,(y-n*.5+.5)*2.)
   var far=Vector2(p.x,p.z).length()
   if far>M.edge+2.: continue
   p.y=land().height(p)
   var c=M.tint(p,M.grass[1])
   if land().trail(p)<M.track_width(): c=M.dirt
   for w in M.water:
    if Vector2(p.x-w[0].x,p.z-w[0].z).length()<w[1] and p.y<w[2]: c=Color("5fa3ad")
   c=c.darkened(clampf((land().height(p+Vector3(2,0,2))-land().height(p-Vector3(2,0,2)))*.11,-.25,.35)) if far<M.edge else Color("2f3b2c")
   image.set_pixel(x,y,c)
 chart=ImageTexture.create_from_image(image)

func draw_map():
 var M=land().map
 if M.home: chart=M.chart()
 if chart==null: survey()
 var u=smoothstep(0.,1.,lift)
 var size=430.
 var o=Vector2(640.-size*.5,790.-u*685.)
 var ui=ctx.ui
 # A chunky orange field unit around the picture.
 ui.draw_rect(Rect2(o-Vector2(26,44),Vector2(size+52,size+116)),Color("d79a2e"))
 ui.draw_rect(Rect2(o-Vector2(14,32),Vector2(size+28,size+92)),Color("22282a"))
 if M.home:
  var v=M.view_of_map()
  var wide=Vector2(chart.get_size())
  ui.draw_texture_rect_region(chart,Rect2(o,Vector2(size,size)),Rect2(v.position*wide,v.size*wide))
 else: ui.draw_texture_rect(chart,Rect2(o,Vector2(size,size)),false)
 # Zoomed in, much of it lies outside the frame.
 var shown=func(q): return not M.home or Rect2(o,Vector2(size,size)).has_point(q)
 var where=func(p): return o+M.on_chart(p)*size if M.home else o+Vector2(size,size)*.5+Vector2(p.x,p.z)*size/(int(M.edge)+4.)*.5
 for row in M.places():
  var q=where.call(row[1])
  if not shown.call(q): continue
  ui.draw_circle(q,3.,ctx.WHITE)
  if M.home and q.x>o.x+size-60.: ctx.txt(q.x-87,q.y+5,row[0],12,ctx.WHITE,80,HORIZONTAL_ALIGNMENT_RIGHT)
  else: ctx.txt(q.x+7,q.y+5,row[0],12,ctx.WHITE)
 for t in land().trucks.trucks:
  if not t.wrecked and shown.call(where.call(t.root.position)): ui.draw_rect(Rect2(where.call(t.root.position)-Vector2(4,4),Vector2(8,8)),Color("c8443a"))
 if fmod(ctx.elapsed,1.6)<1.25:
  for e in land().actors:
   if e.dead or e.person or not shown.call(where.call(e.p)): continue
   ui.draw_circle(where.call(e.p),{"forager":2.6,"pack":3.4,"titan":5.5}[e.kind],{"forager":Color("ffe3a3"),"pack":Color("ff9a3d"),"titan":Color("ff3b28")}[e.kind])
 if ctx.party.active:
  for id in ctx.party.wire.mates:
   var m=ctx.party.wire.mates[id]
   if m.has("view") and shown.call(where.call(m.view.origin)): ui.draw_circle(where.call(m.view.origin),4.5,Color(ctx.party.wire.tint(id)))
 var me=where.call(ctx.origin)
 var f=Vector2(-sin(ctx.yaw),-cos(ctx.yaw))
 var s=Vector2(-f.y,f.x)
 if shown.call(me): ui.draw_colored_polygon(PackedVector2Array([me+f*11,me-f*7+s*7,me-f*3,me-f*7-s*7]),ctx.MINT)
 land().map.notes(o,size)
 var left=land().map.left()
 ctx.txt(o.x,o.y-10,M.title,15,ctx.GOLD)
 ctx.txt(o.x,o.y+size+24,"YOU",13,ctx.MINT)
 ctx.txt(o.x+60,o.y+size+24,"TRUCK",13,Color("e0665c"))
 ctx.txt(o.x+140,o.y+size+24,"HOGS %d"%left,13,Color("ffb060"))
 ctx.txt(o.x+size-70,o.y+size+24,"M   CLOSE",13,ctx.WHITE)
 if M.home: ctx.txt(o.x,o.y+size+46,"CLICK   GO THERE      WHEEL   ZOOM      RIGHT DRAG   MOVE THE MAP",13,ctx.GOLD)
