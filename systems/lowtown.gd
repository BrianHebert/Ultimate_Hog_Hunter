extends "res://systems/system.gd"

# Dry Gulch: who lives there and what moves. Everybody walks a round that follows from
# the time of day alone, so friends see the same people in the same places without a
# word over the line. Only the bounty, the bell and the piano are told around.
# The other towns build on this one, see lowknot.gd.
const SPEED=1.25
const SEEN=150.
const JOBS=[["ONE-EYED EARL","titan",650],["MUD MABEL","pack",350],["BIG TUSK BILLY","titan",700],["THE DEACON","pack",400],["RUSTY KATE","titan",600],["LITTLE PETE","forager",250]]
var G
var key="gulch"
var mine="wt_"            # what its buildings are called in the file
var folk=[]
var center
var street               # along the main street
var bounty=[-1,0,0,0]    # which of JOBS, which lair, 0 none 1 alive 2 dead, its number on the line
var row=null             # the herd of one, host only
var beast=null
var poster
var bell
var bell_body
var ringing=0.
var wings=[]
var swing=[0.,0.]
var signs=[]
var weeds=[]
var piano
var tunes=[]
var tune_on=0.
var near=false
var walls
var walled=false         # near enough for its walls to hide things
var look_in=0.
var creak=8.

func land(): return ctx.lowland
func map(): return ctx.lowland.map
func wire(): return ctx.party.wire
func at(q): return Vector3(q[0]-1552.,G.level-28.+(q[1] if q.size()>3 else 0.),(q[2] if q.size()>3 else q[1])-2168.)

func start():
 G=map().info[key]
 center=Vector3(G.at[0]-1552.,G.level-28.,G.at[1]-2168.)
 street=Vector3(cos(G.at[2]),0,-sin(G.at[2]))
 folk=[]
 for f in G.folk:
  var nodes=[]
  for q in f[5]: nodes.append([Vector3(q[0]-1552.,center.y+q[1],q[2]-2168.),float(q[3]),q[4],q[5]])
  var times=[]
  var sum=0.
  for i in nodes.size():
   var gap=nodes[i][0].distance_to(nodes[(i+1)%nodes.size()][0])/SPEED
   times.append([nodes[i][1],gap])
   sum+=nodes[i][1]+gap
  # A whole number of rounds fits into one day.
  var day=map().DAY+map().DUSK*2.+map().NIGHT
  folk.append({"name":f[0],"look":f[1],"fit":f[2],"hat":f[3],"extra":f[4],"lines":f[6],"nodes":nodes,"times":times,"k":day/maxf(1.,roundf(day/sum))/sum,"long":sum,"lag":0.,"scare":0.,"says":0.,"line":randi(),"e":null,"side":Vector3.ZERO,"head":0.,"turn":0.,"beat":0.,"shout":""})
 poster=null
 bell=null
 piano=null
 beast=null
 row=null
 bounty=[-1,0,0,0]
 wings=[]
 signs=[]
 weeds=[]
 things()
 walls=hide_behind(func(id): return id.begins_with(mine))

func put(id,p,yaw=0.):
 var n=land().piece(id,ctx.world)
 n.position=p
 n.rotation.y=yaw
 n.set_meta("town",true)
 for m in [n]+n.find_children("*","GeometryInstance3D",true,false):
  if m is GeometryInstance3D: m.visibility_range_end=220.
 return n

func things():
 var b=G.bell
 bell=put("gu_bell",at([b[0],b[1],b[2],0.]),b[3])
 bell_body=StaticBody3D.new()
 var c=CollisionShape3D.new()
 c.shape=SphereShape3D.new()
 c.shape.radius=.62
 c.position.y=-.3
 bell_body.add_child(c)
 bell_body.collision_layer=land().SHOT
 bell_body.collision_mask=0
 ctx.world.add_child(bell_body)
 bell_body.position=bell.position
 var S=house(G.saloon)
 for s in [-1.,1.]:
  var n=put("gu_wing",S*Vector3(.97*s,1.25,-7.))
  wings.append([n,G.saloon[2]+(0. if s<0. else PI),s])
 for q in [[G.saloon,Vector3(-3.2,3.95,-9.)],[G.hotel,Vector3(3.4,3.8,-8.)]]: signs.append(put("gu_sign",house(q[0])*q[1],q[0][2]))
 for i in 7: weeds.append([put("gu_weed",center),fposmod(i*.381,1.),.75+.12*(i%4)])
 var p=G.board
 poster=Label3D.new()
 poster.font_size=64
 poster.pixel_size=.0021
 poster.outline_size=0
 poster.modulate=Color("3a2416")
 poster.shaded=true
 poster.visibility_range_end=45.
 ctx.world.add_child(poster)
 poster.position=house([p[0],p[2],p[3]])*Vector3(0,1.52,.02)
 poster.rotation.y=p[3]+PI
 var back=map().plank(house([p[0],p[2],p[3]])*Vector3(0,1.53,.055),Vector3(1.55,1.25,.03),Color("efe3c2"))
 if back is Node3D: back.rotation.y=p[3]
 piano=AudioStreamPlayer3D.new()
 piano.unit_size=9.
 piano.max_distance=110.
 piano.bus="Details"
 ctx.world.add_child(piano)
 piano.position=at(G.piano)+Vector3.UP
 if tunes.is_empty():
  var f=FileAccess.open("res://audio/piano.bin",FileAccess.READ)
  if f:
   for i in f.get_32():
    var full=f.get_32()
    var s=AudioStreamWAV.new()
    s.format=AudioStreamWAV.FORMAT_16_BITS
    s.mix_rate=22050
    s.data=f.get_buffer(f.get_32()).decompress(full,FileAccess.COMPRESSION_DEFLATE)
    tunes.append(s)
 notice()

func house(q): return Transform3D(Basis(Vector3.UP,q[2]),Vector3(q[0]-1552.,center.y,q[1]-2168.))

# ---------------------------------------------------------------- where everybody is

func spot(f,t):
 var u=fposmod(t/f.k,f.long)
 for i in f.nodes.size():
  var a=f.nodes[i]
  if u<f.times[i][0]: return [a[0],a[2],a[3],false]
  u-=f.times[i][0]
  if u<f.times[i][1]:
   var b=f.nodes[(i+1)%f.nodes.size()][0]
   var d=b-a[0]
   return [a[0].lerp(b,u/f.times[i][1]),atan2(-d.x,-d.z),"",true]
  u-=f.times[i][1]
 return [f.nodes[0][0],f.nodes[0][2],"",false]

func birth(f):
 var keep=[ctx.data.look,ctx.data.get("lowfit",{}),ctx.data.get("goggles",false),ctx.lost]
 var q=f.look.map(func(v): return int(v))
 var w=f.fit.map(func(v): return int(v))
 # top colour, trousers, skin, hair, cut, beard, gloves, beard colour
 var woman=f.extra=="bonnet" or f.name in ["RUBY","SIGRID","OLD UNNI","RUNA","TORA","ASTRID","YRSA"]
 ctx.data.look=[q[0],q[1],mini(q[2],3),q[3],q[4],1 if woman else q[5],0,q[3]]
 ctx.data.lowfit={"top":w[0],"bottom":w[1],"top_color":w[2],"bottom_color":w[3]}
 ctx.data.goggles=false
 ctx.lost=0
 land().looks.refresh()
 var e=land().looks.build(ctx.world)
 ctx.data.look=keep[0]
 ctx.data.lowfit=keep[1]
 ctx.data.goggles=keep[2]
 ctx.lost=keep[3]
 land().looks.refresh()
 e.merge({"kind":"mate","person":true,"peer":0,"dead":false,"marks":0,"gun_id":0,"kit":[0,0,0,0,0,0],"reload":0.,"flash":0.,"burst":0,"sees":false,"path":[0],"yaw":0.,"pitch":0.,"stride":0.,"height":1.68,"perch":null,"cycle":9.,"lost":0,"swing":0.,"speed":Vector3.ZERO,"p":center},true)
 var H=e.parts.head
 var crown=H.box.end.y
 var hat=""
 if f.extra=="bonnet": hat="gu_bonnet"
 elif f.extra=="fur": hat="fr_hood"
 elif f.hat!=null: hat="gu_hat%d"%int(f.hat)
 if hat!="":
  var n=land().piece(hat,H.node)
  n.position=Vector3(H.box.get_center().x,crown-(.13 if hat=="gu_bonnet" else (.12 if hat=="fr_hood" else .075)),H.box.get_center().z*.5)
  n.scale=Vector3.ONE*(1.12 if hat=="gu_bonnet" else 1.18)
 if f.extra=="star":
  var n=land().piece("gu_star",e.parts.body.node)
  var B=e.parts.body.box
  n.position=Vector3(-.13,B.end.y-.24,B.position.z-.012)
 if f.extra in ["hammer","rag"]:
  var n=land().piece("gu_"+f.extra,e.parts.fore_r.node)
  n.position=Vector3(.015,-.36,0)
 var l=Label3D.new()
 l.font_size=40
 l.pixel_size=.0042
 l.outline_size=10
 l.billboard=BaseMaterial3D.BILLBOARD_ENABLED
 l.width=620.
 l.autowrap_mode=TextServer.AUTOWRAP_WORD
 l.hide()
 ctx.world.add_child(l)
 f.tag=l
 f.e=e

func people(dt):
 var eye=ctx.cam.global_position
 var t=map().clock
 var made=false
 for i in folk.size():
  var f=folk[i]
  f.scare=maxf(0.,f.scare-dt)
  f.says=maxf(0.,f.says-dt)
  # Time stands still for who is ducking, or talking to you. Later he catches up.
  if f.scare>0. or f.says>0.: f.lag+=dt
  else: f.lag=maxf(0.,f.lag-dt*.5)
  var q=spot(f,t-f.lag)
  var far=q[0].distance_to(eye)
  # Who is indoors can't be seen from the other end of the street.
  if far>SEEN or far>60. and map().deck(q[0]+Vector3.UP*.3)>-INF:
   if f.e: f.e.root.hide(); f.tag.hide()
   continue
  if f.e==null or not is_instance_valid(f.e.root):
   if made: continue
   made=true
   birth(f)
  var e=f.e
  # Nobody looks at him: he only keeps his place.
  var seen=far<5. or ctx.cam.is_position_in_frustum(q[0]+Vector3.UP) or ctx.cam.is_position_in_frustum(q[0]+Vector3.UP*2.3)
  e.root.show()
  f.beat+=dt
  if not seen:
   if f.tag.visible: f.tag.hide()
   if far>16.: e.root.hide()
   if (Engine.get_process_frames()+i)%20: continue
  var every=1 if far<22. else (2 if far<50. else 4)
  if (Engine.get_process_frames()+i)%every: continue
  show_one(f,q,far,f.beat)
  f.beat=0.

func show_one(f,q,far,dt):
 var e=f.e
 var p=q[0]
 var walking=q[3] and f.scare<=0. and f.says<=0.
 if q[2]!="sit":
  # Make room for whoever stands in the way.
  var gap=(p+f.side-ctx.origin)*Vector3(1,0,1)
  var want=Vector3.ZERO
  if gap.length()<.85 and absf(p.y-ctx.origin.y)<1.5: want=f.side+gap.normalized()*(.85-gap.length()) if gap.length()>.01 else Vector3(.5,0,0)
  f.side=f.side.lerp(want,1.-exp(-dt*(10. if want!=Vector3.ZERO else 1.5)))
  p+=f.side
  p.y=maxf(map().soil(p),map().deck(Vector3(p.x,p.y+.35,p.z)))
 var yaw=q[1] if q[1]!=null else e.yaw
 var to=ctx.origin+Vector3.UP*ctx.height-(p+Vector3.UP*1.6)
 var close=Vector2(to.x,to.z).length()
 if f.says>0. and q[2]!="sit" and close<5.: yaw=atan2(-to.x,-to.z)
 e.yaw=lerp_angle(e.yaw,yaw,1.-exp(-dt*7.)) if e.p.distance_to(p)<3. else yaw
 var moved=(p-e.p)*Vector3(1,0,1)
 e.p=p
 e.motion=moved.limit_length(3.*dt)/maxf(dt,.001) if walking else Vector3.ZERO
 e.stride+=e.motion.length()*dt*1.9
 # Heads turn to you when you come near.
 var look=wrapf(atan2(-to.x,-to.z)-e.yaw,-PI,PI)
 var sees=close<5.5 and absf(look)<1.5 and f.scare<=0.
 f.turn=lerpf(f.turn,clampf(look,-1.2,1.2) if sees else .25*sin(ctx.elapsed*.4+f.long),1.-exp(-dt*5.))
 e.pitch=lerpf(e.pitch,clampf(atan2(to.y,maxf(close,.5)),-.5,.5) if sees else 0.,1.-exp(-dt*5.))
 e.height=lerpf(e.height,1.02 if f.scare>0. and q[2]!="sit" else 1.68,1.-exp(-dt*9.))
 var s=land().foes.state(e)
 s.flat=true
 s.run=false
 s.calm=true
 s.grip=0.
 s.ads=0.
 s.turn=f.turn
 var T=ctx.elapsed+f.long
 var xf=Transform3D(Basis(Vector3.UP,e.yaw),p)
 var w=clampf(e.motion.length()/5.,0.,1.)
 s.grab=[]
 for d in [1.,-1.]: s.grab.append(xf*Vector3(.4*d,e.height-.84+.05*w+.008*sin(T*1.7),-.07-d*sin(e.stride)*.34*minf(1.,w*3.)))
 if q[2]=="sit":
  s.doing="drive"
  s.seat=Transform3D(Basis(Vector3.UP,yaw),p-Vector3.UP*.36)
  s.grab=[xf*Vector3(.2,.86+.03*maxf(0.,sin(T*.9)),-.44),xf*Vector3(-.2,.86,-.42)]
 elif f.scare>0.: s.grab=[xf*Vector3(.17,1.16,-.12),xf*Vector3(-.17,1.16,-.12)]
 elif f.says>0.: s.grab[0]=xf*Vector3(.34,1.22+.1*sin(T*5.),-.42)
 elif q[2]=="wipe": s.grab=[xf*Vector3(.18+.16*sin(T*3.1),1.13,-.46-.07*cos(T*3.1)),xf*Vector3(-.3,1.12,-.36)]
 elif q[2]=="hammer":
  var u=fposmod(T*.9,1.)
  var up=smoothstep(0.,.62,u)*(1.-smoothstep(.72,.84,u))
  s.grab=[xf*Vector3(.14,1.08+.62*up,-.46+.2*up),xf*Vector3(-.22,1.,-.42)]
  if f.name=="IRON BILL" and u>=.84 and f.head<.84: ctx.sound.hear("hit_metal",p+Vector3.UP,-7.,1.25)
  f.head=u
 elif tune_on>0. and not q[3] and p.distance_to(at(G.piano))<13.:
  # A good tune goes into the legs.
  s.yaw+=.35*sin(T*3.9)
  s.height-=.07+.07*sin(T*7.8)
  for i in 2: s.grab[i]+=Vector3.UP*(.22+.16*sin(T*7.8+i*PI))
 land().body.pose(e,s,dt)
 follow(f,far)
 var tag=f.tag
 tag.visible=close<7. and f.scare<=0. or f.says>0.
 if tag.visible:
  tag.position=p+Vector3.UP*((2.12 if q[2]!="sit" else 1.75)+(.16 if f.says>0. else 0.))
  if f.says<=0.: f.shout=""
  tag.text=f.name if f.says<=0. else (f.shout if f.shout!="" else f.lines[f.line%f.lines.size()])
  tag.modulate=Color("ffe2a0") if f.says<=0. else Color.WHITE

# A body is two dozen loose parts. Sewn into one skin, with a bone for every part, the
# graphics card gets it in a single piece.
func sew(f):
 var e=f.e
 var by={}
 for n in e.root.find_children("*","MeshInstance3D",true,false):
  if not n.is_visible_in_tree() or n.mesh==null or e.has("gun") and is_instance_valid(e.gun.root) and e.gun.root.is_ancestor_of(n): continue
  var m=n.material_override
  if not by.has(m): by[m]=[]
  by[m].append(n)
 var skel=Skeleton3D.new()
 var skin=Skin.new()
 f.bones=[]
 var mesh=ArrayMesh.new()
 var mats=[]
 for m in by:
  var v=PackedVector3Array()
  var normals=PackedVector3Array()
  var hue=PackedColorArray()
  var bones=PackedInt32Array()
  var weights=PackedFloat32Array()
  for n in by[m]:
   var b=skel.add_bone("b%d"%f.bones.size())
   skin.add_bind(b,Transform3D.IDENTITY)
   f.bones.append(n)
   for k in n.mesh.get_surface_count():
    var a=n.mesh.surface_get_arrays(k)
    var list=a[Mesh.ARRAY_VERTEX]
    var order=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null and a[Mesh.ARRAY_INDEX].size() else range(list.size())
    for i in order:
     v.append(list[i])
     normals.append(a[Mesh.ARRAY_NORMAL][i])
     hue.append(a[Mesh.ARRAY_COLOR][i])
     bones.append_array([b,0,0,0])
     weights.append_array([1.,0.,0.,0.])
  var arr=[]
  arr.resize(Mesh.ARRAY_MAX)
  arr[Mesh.ARRAY_VERTEX]=v
  arr[Mesh.ARRAY_NORMAL]=normals
  arr[Mesh.ARRAY_COLOR]=hue
  arr[Mesh.ARRAY_BONES]=bones
  arr[Mesh.ARRAY_WEIGHTS]=weights
  mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
  mats.append(m)
 for n in f.bones: n.visible=false
 e.root.add_child(skel)
 var one=MeshInstance3D.new()
 one.mesh=mesh
 one.skin=skin
 for i in mats.size(): one.set_surface_override_material(i,mats[i])
 one.custom_aabb=AABB(Vector3(-1.2,-1,-1.2),Vector3(2.4,4.2,2.4))
 skel.add_child(one)
 one.skeleton=NodePath("..")
 f.skel=skel
 f.one=one

func follow(f,far):
 if not f.has("skel"): sew(f)
 var back=f.e.root.global_transform.affine_inverse()
 for i in f.bones.size(): f.skel.set_bone_pose(i,back*f.bones[i].global_transform)
 f.one.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if far<26. else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Walls and roofs hide what lies behind them from the graphics card.
func hide_behind(ids):
 var v=PackedVector3Array()
 for key in map().around_here:
  for q in map().around_here[key]:
   if not ids.call(q[0]): continue
   for part in land().lib[q[0]]:
    if part.name!="body": continue
    for i in range(0,part.tris.size(),3):
     var a=part.tris[i]
     var b=part.tris[i+1]
     var c=part.tris[i+2]
     if (b-a).cross(c-a).length()>1.1: v.append_array([q[1]*a,q[1]*b,q[1]*c])
 if v.is_empty(): return null
 var shape=ArrayOccluder3D.new()
 shape.set_arrays(v,PackedInt32Array(range(v.size())))
 var n=OccluderInstance3D.new()
 n.occluder=shape
 ctx.world.add_child(n)
 return n

# ---------------------------------------------------------------- what you can do

func at_ease():
 var T=land().trucks
 return near and not(T.riding() or T.carried or T.bed or land().haul.hold or land().limbs.carry or land().puppet or land().down>0. or land().looks.open)

func within(p,r): return Vector2(ctx.origin.x-p.x,ctx.origin.z-p.z).length()<r and absf(ctx.origin.y-p.y)<1.6

func facing():
 var best=null
 var score=.55
 for f in folk:
  if f.e==null or not is_instance_valid(f.e.root) or not f.e.root.visible or f.says>0. or f.scare>0.: continue
  if not within(f.e.p,2.6): continue
  var d=(f.e.p+Vector3.UP*1.4-ctx.cam.global_position).normalized().dot(-ctx.cam.global_basis.z)
  if d>score:
   score=d
   best=f
 return best

func offer():
 if not at_ease(): return ""
 if within(at(G.board),1.9): return "board"
 if within(at(G.piano),1.5): return "piano"
 return "talk" if facing() else ""

func press(k):
 if k!=KEY_F: return false
 match offer():
  "board":
   if bounty[2]==0: wire().ask("map",["job",[]])
   else: ctx.say("%s IS STILL OUT THERE   /   FOLLOW THE MARKER"%JOBS[bounty[0]][0] if bounty[2]==1 else "BRING %s TO THE PLATFORM NEXT DOOR"%JOBS[bounty[0]][0],3.)
   ctx.sound.own("page")
  "piano": wire().ask("map",["piano",[]])
  "talk":
   var f=facing()
   f.line+=1
   f.says=4.2
   ctx.sound.hear("man_notice",f.e.p+Vector3.UP*1.6,-13.,1.35 if f.extra=="bonnet" or f.name=="RUBY" else .95+.02*fposmod(f.long,7.))
  _: return false
 return true

func hud():
 match offer():
  "board":
   if bounty[2]==0:
    var j=JOBS[next_job()]
    land().trucks.hint("F   TAKE THE BOUNTY   /   %s   $%d"%[j[0],j[2]])
   else: land().trucks.hint("F   ABOUT THE BOUNTY")
  "piano": land().trucks.hint("F   PLAY THE PIANO" if tune_on<=0. else "F   PLAY SOMETHING ELSE")
  "talk": land().trucks.hint("F   TALK TO "+facing().name)
 if bounty[2]==1:
  var p=beast.p+Vector3.UP*2.4 if beast and is_instance_valid(beast.root) else lair()
  map().point_at(p,JOBS[bounty[0]][0],ctx.RED)
 elif bounty[2]==2:
  var hold=land().haul.hold
  if hold and hold.e.has("bounty"): map().point_at(platform()+Vector3.UP,"BOUNTY PAID HERE")
  elif beast and land().haul.carcass(beast): map().point_at(land().haul.middle(beast)+Vector3.UP,JOBS[bounty[0]][0])

func lair():
 var q=G.lairs[bounty[1]]
 var p=Vector3(q[0]-1552.,0,q[1]-2168.)
 return Vector3(p.x,map().soil(p)+1.5,p.z)

func platform(): return at(G.plat)

func bang(p,radius):
 if p.distance_to(center)>radius+110.: return
 for f in folk:
  if f.e==null or not is_instance_valid(f.e.root): continue
  if f.e.p.distance_to(p)<minf(radius,38.) and f.scare<1.5:
   f.scare=3.+fposmod(f.long,2.)
   f.says=0.

func ping(body):
 if body!=bell_body: return false
 wire().ask("map",["bell",[]])
 return true

# ---------------------------------------------------------------- told around

func next_job(): return (int(bounty[0])+1+int(map().clock/97.))%JOBS.size()

# The host hears what somebody did.
func asked(what):
 match what:
  "bell","piano":
   var a=randi()%maxi(1,tunes.size())
   wire().spread("town",[what,a])
   heard(what,a)
  "job":
   if bounty[2]!=0: return
   var n=next_job()
   bounty=[n,randi()%G.lairs.size(),1,-1]
   row=[lair()*Vector3(1,0,1),JOBS[n][1],1,1,[]]
   map().places_of.append(row)
   beast=null
   notice()
   wire().spread("map",[map().snapshot(),ctx.earned])
   wire().tell("BOUNTY   /   BRING BACK %s, WHOLE"%JOBS[n][0],4.)

func heard(what,a):
 if what=="bell":
  ringing=1.
  ctx.sound.hear("church",bell.position,7.,1.,5.)
  for f in folk: if f.e and f.name=="PREACHER AMOS" and f.scare<=0.: f.says=3.
 elif what=="piano" and a<tunes.size():
  piano.stream=tunes[a]
  piano.play()
  tune_on=tunes[a].get_length()

func marked(e):
 # Called where the animal wakes up, on the host.
 row[2]=0
 e.hp*=1.4
 e.max=e.hp
 bounty[3]=e.get("nid",-1)
 dress(e)

func dress(e):
 beast=e
 e.bounty=bounty[0]
 var H=e.parts.head
 var n=land().piece("gu_hat%d"%(bounty[0]%4),H.node)
 var big=H.box.size.x/.30*1.25
 n.scale=Vector3.ONE*big
 n.position=Vector3(H.box.get_center().x,H.box.end.y-.30*H.box.size.y,H.box.get_center().z+H.box.size.z*.16)
 n.rotation.x=.12

func state(): return bounty.duplicate()
func receive(s):
 if s[0]!=bounty[0] or s[2]!=bounty[2]:
  bounty=s.duplicate()
  notice()
 bounty=s.duplicate()
 if bounty[2]==0: beast=null
 if bounty[2]>0 and bounty[3]>=0 and (beast==null or not is_instance_valid(beast.root)):
  var e=wire().by_id.get(bounty[3])
  if e and not e.has("bounty"): dress(e)
  elif e: beast=e

func over():
 if row: map().places_of.erase(row)
 row=null
 beast=null
 bounty=[bounty[0],0,0,-1]
 notice()
 wire().spread("map",[map().snapshot(),ctx.earned])

func notice():
 if poster==null or not is_instance_valid(poster): return
 if bounty[2]==0:
  var j=JOBS[next_job()]
  poster.text="WANTED\n%s\n%s\n$%d"%[j[0],{"titan":"A TITAN AND A THIEF","pack":"PACK HOG, MEAN","forager":"SMALL. FAST. RUDE."}[j[1]],j[2]]
 else: poster.text="%s\n\n%s\n$%d"%[JOBS[bounty[0]][0],"HUNTER ON THE JOB" if bounty[2]==1 else "BRING THE BODY",JOBS[bounty[0]][2]]

# The host looks after the job: dead, brought back, or gone for good.
func watch():
 if bounty[2]==0 or row==null: return
 if beast==null or not is_instance_valid(beast.root) or not beast in land().actors:
  if beast!=null and row[3]<=0:
   over()
   wire().tell("THE BOUNTY IS OFF   /   NOTHING LEFT TO BRING IN",3.)
  elif beast!=null: beast=null
  return
 if beast.dead and bounty[2]==1:
  bounty[2]=2
  notice()
  wire().tell("GOT %s   /   NOW CARRY IT TO THE SHERIFF"%JOBS[bounty[0]][0],4.)
  wire().spread("map",[map().snapshot(),ctx.earned])
 if not beast.dead or not land().haul.carcass(beast): return
 var p=land().haul.middle(beast)
 if Vector2(p.x-platform().x,p.z-platform().z).length()>3.1: return
 var j=JOBS[bounty[0]]
 var e=beast
 if e.has("nid"): wire().spread("sold",[e.nid])
 over()
 map().vanish(e)
 wire().pay(j[2],"%s BROUGHT IN   /   +$%d"%[j[0],j[2]])
 for f in folk: if f.name=="SHERIFF BOONE": f.says=4.

# ---------------------------------------------------------------- every frame

func tick(dt):
 if G==null: return
 var far=Vector2(ctx.origin.x-center.x,ctx.origin.z-center.z).length()
 look_in-=dt
 if look_in<=0. and wire().boss():
  look_in=.3
  watch()
 near=far<260.
 walled=far<140.
 always(dt)
 if near: people(dt)
 if near: moves(dt)

func always(dt):
 tune_on=maxf(0.,tune_on-dt)
 for w in weeds+wings: w[0].visible=near

func moves(dt):
 if fmod(ctx.elapsed,5.)<dt and bounty[2]==0: notice()
 var T=map().clock
 ringing=maxf(0.,ringing-dt*.16)
 bell.rotation=Vector3(.75*ringing*sin((1.-ringing)*36.),G.bell[3],0)
 # Weeds cross town with the wind, hopping.
 for w in weeds:
  var u=fposmod(w[1]+T*.017*w[2],1.)
  var a=lerpf(-98.,58.,u)
  var p=center+street*a+street.cross(Vector3.UP)*(sin(u*9.+w[1]*40.)*3.4+(w[1]-.5)*3.)
  var hop=absf(sin(a*.42*w[2]+w[1]*9.))
  p.y=map().soil(p)+.45*w[2]+.55*hop
  w[0].position=p
  w[0].basis=Basis(street.cross(Vector3.UP),a*-1.9/w[2])*Basis.from_scale(Vector3.ONE*w[2]*clampf(minf(u,1.-u)*22.,.02,1.))
 for i in signs.size(): signs[i].rotation=Vector3(0,signs[i].rotation.y,.13*sin(ctx.elapsed*1.7+i*2.)+.05*sin(ctx.elapsed*4.1+i))
 # Saloon doors swing away from whoever pushes through.
 var S=house(G.saloon)
 var inv=S.affine_inverse()
 var push=0.
 var who=wire().hunters().map(func(h): return h.p)+folk.filter(func(f): return f.e!=null and is_instance_valid(f.e.root) and f.e.root.visible).map(func(f): return f.e.p)
 for p in who:
  var l=inv*p
  if absf(l.x)<1.1 and absf(l.z+7.)<1.05 and absf(l.y)<2.: push=signf(l.z+7.+.001)*-1.35*(1.-absf(l.z+7.)*.35)
 var old=swing[0]
 swing[1]+=((push-swing[0])*(70. if push!=0. else 34.)-swing[1]*(9. if push!=0. else 2.6))*dt
 swing[0]+=swing[1]*dt
 if absf(old)<.12 and absf(swing[0])>=.12: ctx.sound.hear("creak",S*Vector3(0,1.2,-7.),-6.,1.3)
 for w in wings:
  w[0].rotation.y=w[1]+swing[0]*w[2]
 creak-=dt
 if creak<0.:
  creak=randf_range(9.,20.)
  ctx.sound.hear("creak",signs[randi()%signs.size()].position,-12.,.8)

