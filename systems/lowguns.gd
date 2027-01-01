extends "res://systems/system.gd"

# Every gun and attachment for the low poly level: models, hands, firing cycles
# and reloads. Stats, recoil and sounds are the same tables the other maps use.
const DOWN=Vector3(0,-.94,.342)
# hip and eye place the gun. eye is [sight height, distance].
# right: "w" stock wrist, "p" pistol grip [top, distance down it]
# left: fore-end [bottom, z, width class], or null for two hands on a pistol
# act: travel of the slide or bolt. charge: [hand, handle]. grab: hand on the magazine
const SPEC=[
 {"hip":Vector3(.12,-.12,-.36),"eye":[.0557,-.4],"bore":.024,"tip":-.186,"right":["p",Vector3(0,-.004,.026),.074],"left":null,"optic":Vector3(0,.052,-.02),"laser":Vector3(-.0145,-.002,-.1),"lamp":Vector3(.0145,-.002,-.105),"port":Vector3(.018,.036,-.035),"kind":"mag","act":.036,"charge":["l",Vector3(-.035,.05,.03)],"grab":Vector3(-.004,-.158,.082),"brass":"small","lock":true},
 {"hip":Vector3(.12,-.128,-.36),"eye":[.07,-.4],"bore":.03,"tip":-.303,"right":["p",Vector3(0,-.02,.03),.074],"left":null,"optic":Vector3(0,.066,-.06),"laser":Vector3(-.0105,.008,-.2),"lamp":Vector3(.0105,.008,-.19),"port":Vector3.ZERO,"kind":"revolver","act":0.,"brass":"forty","lock":false},
 {"hip":Vector3(.14,-.165,-.36),"eye":[.0795,-.09],"bore":.012,"tip":-.592,"right":["p",Vector3(0,-.034,.062),.053],"left":[-.041,-.245,0],"optic":Vector3(0,.062,-.02),"laser":Vector3(-.0245,.004,-.322),"lamp":Vector3(.018,.036,-.25),"port":Vector3(.024,.03,-.05),"kind":"mag","act":.085,"charge":["r",Vector3(.08,.03,-.06)],"grab":Vector3(-.03,-.185,-.15),"brass":"brass","lock":false},
 {"hip":Vector3(.14,-.175,-.36),"eye":[.0995,-.25],"bore":.018,"tip":-.545,"right":["p",Vector3(0,-.036,.062),.054],"left":[-.036,-.25,0],"optic":Vector3(0,.0665,-.03),"laser":Vector3(-.0225,.03,-.285),"lamp":Vector3(.0225,.034,-.255),"port":Vector3(.026,.02,-.05),"kind":"mag","act":.075,"charge":["l",Vector3(-.08,.043,-.146)],"grab":Vector3(-.028,-.14,-.11),"brass":"brass","lock":true,"fore":Vector3(0,-.036,-.268)},
 {"hip":Vector3(.145,-.165,-.38),"eye":[.081,-.2],"bore":.014,"tip":-.735,"right":["w",Vector3(0,-.046,.112)],"left":[-.0445,-.27,1],"optic":Vector3(0,.058,-.03),"laser":Vector3(-.0205,.021,-.29),"lamp":Vector3(.0195,.025,-.25),"port":Vector3(.026,.036,-.07),"kind":"mag","act":.07,"charge":["r",Vector3(.084,.03,-.036)],"grab":Vector3(-.03,-.14,-.11),"brass":"brass","lock":true,"fore":Vector3(0,-.046,-.235)},
 {"hip":Vector3(.15,-.172,-.42),"eye":[.113,-.235],"bore":.012,"tip":-.863,"right":["w",Vector3(0,-.046,.108)],"left":[-.0545,-.3,2],"optic":Vector3(0,.066,-.09),"laser":Vector3(-.0165,.012,-.52),"lamp":Vector3(.0165,.012,-.5),"port":Vector3(.02,.045,-.05),"kind":"bolt","act":.105,"brass":"","lock":false},
 {"hip":Vector3(.145,-.15,-.38),"eye":[.0475,-.24],"bore":.012,"tip":-.76,"right":["w",Vector3(0,-.047,.112)],"left":[-.0425,-.19,1],"optic":Vector3(0,.051,-.0),"laser":Vector3(-.031,.012,-.44),"lamp":Vector3(.031,.012,-.42),"port":Vector3.ZERO,"kind":"break","act":0.,"brass":"hull","lock":false},
 {"hip":Vector3(.145,-.155,-.38),"eye":[.0585,-.235],"bore":.016,"tip":-.7,"right":["w",Vector3(0,-.046,.112)],"left":[-.046,-.33,1],"optic":Vector3(0,.053,-.04),"laser":Vector3(-.0125,.012,-.56),"lamp":Vector3(.0125,.012,-.54),"port":Vector3(.03,.016,-.05),"kind":"tube","act":.075,"brass":"hull","lock":false},
 {"hip":Vector3(.15,-.185,-.36),"eye":[.0995,-.26],"bore":.014,"tip":-.69,"right":["p",Vector3(0,-.038,.07),.054],"left":[-.0485,-.36,1],"optic":Vector3(0,.0655,-.06),"laser":Vector3(-.0295,.016,-.25),"lamp":Vector3(.0295,.014,-.2),"port":Vector3(.034,-.02,-.12),"kind":"belt","act":.085,"charge":["r",Vector3(.086,.0,-.056)],"grab":Vector3(-.067,-.15,-.145),"brass":"brass","lock":false,"fore":Vector3(0,-.05,-.362)}]
const AUTO=[2,3,8]
const TINTS=["","ff3621","6dff65"]
# Rounds hit a little softer here, matched to the health of these hogs.
const PUNCH=.7

const HELD=1<<18
var id=0
var kits=[]
var mags=[]
var root
var grips
var e
var parts={}
var view={}
var extra=[]
var optic
var muzzle
var lamp
var lens
var emitter
var beam
var dot
var spot=Vector3.ZERO
var links=[]
# What each hand is reaching for in gun space, for the body to copy.
var reach_l=[Vector3.ZERO,0.]
var reach_r=[Vector3.ZERO,0.]
var reach_shift=Vector3.ZERO
var glow
var chambers=[]
var fore_turn=Transform3D.IDENTITY   # swings the resting left hand with a broken barrel
var body_l=null
var turn=0
var spin=0.
var twin=[true,true]
var cycle=9.
# 0 walking hold, 1 running hold. Shooting waits for it to come back to 0.
var sprint=0.
var steady=0.
# How far something solid pushes the muzzle up, in radians.
var crowd=0.
var queued=false
var tossed=true
var clicked=true
var loading=0.
var total=0.
var count=0
var from=0
var was_empty=false
var swapping=false
var raise=0.
var flash=0.
var lamp_on=true
var panel=false
var hold_l=false
var hold_r=false
# Rounds left for each gun, magazine included. Null means they never run out.
var stock=null
var tag=""
var step=-1
var lid_up=false
var belt_over=false
var pulled=false
var heard_dry=0.
var was_aimed=false

func kit():
 return kits[id] if kits.size()>id else [0,0,0,0,0,0]

func cap(i=id):
 return int(ctx.guns[i][3]*(1.+.5*kits[i][4]))

# What a full magazine can hold right now, given what is left in the pockets.
func full(i=id):
 return cap(i) if stock==null else mini(cap(i),stock[i])

func ammo_ready():
 for i in 9: mags[i]=full(i)
 ctx.ammo=mags[id]

func fixed(i,slot):
 return (slot==1 and i in [0,1,2,5,6,7]) or (i==5 and slot==3) or (i in [1,6] and slot in [2,4])

func start():
 kits=[]
 mags=[]
 stock=null
 for i in 9:
  var row=ctx.data.kits[i].duplicate()
  while row.size()<6: row.append(0)
  for s in 6:
   if fixed(i,s): row[s]=2 if i==5 and s==3 else 0
  kits.append(row)
  mags.append(cap(i))
 chambers=[1,1,1,1,1,1]
 twin=[true,true]
 lamp_on=true
 panel=false
 flash=0.
 root=ctx.group(ctx.cam)
 # Follows the gun without belonging to it, so swapping guns keeps the hands.
 grips=ctx.group(root)
 view={}
 for row in ctx.lowland.lib.view:
  for side in (2 if row.name in ["fore","upper","elbow","fist"] else 1):
   var n=mesh(ctx.lowland.looks.tint(row.mesh),root if row.name in ["fore","upper","elbow"] else grips)
   view[row.name+(str(side) if row.name in ["fore","upper","elbow","fist"] else "")]=n
 repaint()
 beam=MeshInstance3D.new()
 beam.mesh=CylinderMesh.new()
 beam.mesh.radial_segments=6
 beam.mesh.rings=1
 beam.mesh.height=1.
 beam.mesh.top_radius=1.
 beam.mesh.bottom_radius=1.
 dot=MeshInstance3D.new()
 dot.mesh=SphereMesh.new()
 dot.mesh.radial_segments=8
 dot.mesh.rings=4
 for n in [beam,dot]:
  ctx.world.add_child(ctx.lowland.off(n))
  n.hide()
 glow=OmniLight3D.new()
 glow.light_color=Color("ffb45a")
 glow.omni_range=9.
 glow.light_energy=0.
 grips.add_child(glow)
 equip(ctx.lowland.map.loadout()[0])

func stop():
 root=null
 e=null
 view={}
 parts={}
 extra=[]
 beam=null
 dot=null
 lamp=null
 emitter=null
 kits=[]

# After work on the bench: the new parts on, every magazine full.
func refit():
 for i in 9:
  var row=ctx.data.kits[i].duplicate()
  while row.size()<6: row.append(0)
  for s in 6:
   if fixed(i,s): row[s]=2 if i==5 and s==3 else 0
  kits[i]=row
  mags[i]=cap(i)
 chambers=[1,1,1,1,1,1]
 twin=[true,true]
 var K=ctx.lowland.kit
 K.own=ctx.lowland.map.loadout()
 K.tool=""
 equip(id if id in K.own else K.own[0])

func mesh(m,parent):
 var n=MeshInstance3D.new()
 n.mesh=m
 n.material_override=ctx.lowland.near_skin
 n.layers=HELD
 parent.add_child(ctx.lowland.off(n))
 return n

func repaint():
 var looks=ctx.lowland.looks
 var kind=looks.SLEEVES[looks.fit().top]
 for row in ctx.lowland.lib.view:
  if row.name in ["fore","upper","elbow"]:
   # Short sleeves and bare chests show the arm itself.
   var m=looks.tint(row.mesh,kind=="bare")
   if row.name=="fore": m=looks.tint((ctx.lowland.lib.sleeves+ctx.lowland.lib.sleeve_black).filter(func(q): return q.name==kind)[0].mesh)
   for i in 2: view[row.name+str(i)].mesh=m
   continue
  for key in [row.name,row.name+"0",row.name+"1"]:
   if view.has(key) and not (row.name=="hand_l" ): view[key].mesh=ctx.lowland.looks.tint(row.mesh)

func gear(name):
 return ctx.lowland.lib.gear.filter(func(r): return r.name==name)[0].mesh

func equip(next,keep=false):
 id=next
 ctx.selected=id
 ctx.slot=0
 loading=0.
 queued=false
 cycle=9.
 tossed=true
 clicked=true
 spin=0.
 if not keep: raise=1.
 # A round in the hand goes with the gun it belongs to.
 extra=[]
 links=[]
 if e: e.root.queue_free()
 e=ctx.lowland.assemble("g%d"%id,root,ctx.lowland.near_skin)
 parts=e.parts
 for name in parts: ctx.lowland.off(parts[name].mesh)
 var s=SPEC[id]
 var k=kit()
 var body=parts.gun.node
 for name in ["mag","mag2"]:
  if parts.has(name): parts[name].node.visible=(name=="mag2")==(k[4]>0)
 if id==5: parts.mag2.node.visible=k[4]>0
 for name in ["iron","iron2"]:
  if parts.has(name): parts[name].node.visible=k[3]==0
 if id==5: parts.round.node.hide()
 # Optics ride the feed cover on the Bison, and the barrels carry the rest on the Double.
 var top=parts.cover.node if id==8 else body
 var side=parts.barrels.node if id==6 else body
 optic=null
 if k[3] and id!=5:
  if id not in [3,8]: fit("riser",top,s.optic)
  optic=fit("reflex" if k[3]==1 else "scope",top,s.optic)
 muzzle=s.tip
 if k[2]:
  fit("can",body,Vector3(0,s.bore,s.tip+.012))
  muzzle=s.tip-.125
 emitter=null
 if k[0]:
  emitter=fit("laser%d"%k[0],side,s.laser)
  var tint=StandardMaterial3D.new()
  tint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  tint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
  tint.disable_fog=true
  tint.disable_receive_shadows=true
  # Brighter than white paper, so it reads and blooms in full sun.
  var hot=Color(TINTS[k[0]]).srgb_to_linear()*2.6
  tint.albedo_color=Color(hot.r+.12,hot.g+.12,hot.b+.12,.62)
  beam.material_override=tint
  tint=tint.duplicate()
  tint.albedo_color.a=1.
  dot.material_override=tint
 beam.hide()
 dot.hide()
 lamp=null
 if k[5]:
  lens=fit("lamp%d"%k[5],side,s.lamp)
  lamp=SpotLight3D.new()
  lamp.light_color=Color("fff0cf")
  lamp.spot_angle=33. if k[5]==1 else 15.
  lamp.spot_range=42. if k[5]==1 else 95.
  lamp.light_energy=15. if k[5]==1 else 42.
  lamp.spot_angle_attenuation=.6
  lamp.light_size=.03
  lamp.light_volumetric_fog_energy=3.
  lamp.spot_attenuation=.8
  lamp.shadow_enabled=true
  # The torch does not light the gun it hangs on.
  lamp.light_cull_mask=0xfffff&~HELD
  lamp.position=Vector3(.02,0,-.06)
  lamp.visible=lamp_on
  lens.add_child(lamp)
 if k[1] and s.has("fore"): fit("grip%d"%k[1],body,s.fore)
 view.flash.transform=Transform3D(Basis.IDENTITY,Vector3(0,s.bore,muzzle))
 glow.position=Vector3(0,s.bore+.04,muzzle-.18)
 ctx.recoil.clear()
 ctx.ammo=mags[id]
 ctx.cd=0. if keep else .25
 ctx.lowland.carry(id)

# Attachment meshes sit at gun coordinates even when a moving part carries them.
func fit(name,parent,at):
 var n=mesh(gear(name),parent)
 n.position=at
 if parent==parts.gun.node: return n
 for key in ["cover","barrels"]:
  if parts.has(key) and parts[key].node==parent: n.position=at-parts[key].pivot
 return n

func busy():
 return loading>0. or raise>0. or (id==5 and cycle<.95)

func working():
 return id==5 and cycle>.1 and cycle<.85

func zoom():
 return [55.,43.,18.][kit()[3]]

func pick(next):
 if next==id: return
 mags[id]=ctx.ammo
 equip(next)
 ctx.sound.own("draw")

func change(slot):
 if fixed(id,slot): return
 var k=kit()
 mags[id]=ctx.ammo
 k[slot]=(k[slot]+1)%ctx.options[slot].size()
 mags[id]=mini(mags[id],cap())
 if slot==4: mags[id]=cap()
 equip(id,true)
 ctx.sound.own("attach_on")

func press(k):
 if k==KEY_TAB: panel=not panel
 elif k>=KEY_1 and k<=KEY_9:
  var i=k-KEY_1
  if panel:
   if i<6: change(i)
  else: pick(i)
 elif k==KEY_R: reload()
 elif k==KEY_L:
  if lamp:
   lamp_on=not lamp_on
   lamp.visible=lamp_on
   ctx.sound.own("switch")
  else:
   # No light on this gun yet: clip the basic one on and switch it on.
   lamp_on=true
   change(5)

# ---------------------------------------------------------------- firing

func fire():
 if ctx.limbs.arms(ctx.lost)==0:
  ctx.lowland.limbs.headbutt()
  return
 # Caught mid run: drop to a walk, bring the gun round, and only then shoot.
 steady=.45
 if sprint>.03:
  if loading<=0.: queued=true
  return
 if raise>.25 or ctx.cd>0. or crowd>.4: return
 if loading>0.:
  # Guns that load one round at a time can be closed early and fired.
  if SPEC[id].kind in ["bolt","tube","revolver"] and ctx.ammo>0 and count>0 and not (id==1 and count==6) and loading>closing() and total-loading>opening()+.05:
   count=0
   loading=closing()
  return
 if ctx.ammo<=0:
  if ctx.elapsed>heard_dry: snd("dry")
  heard_dry=ctx.elapsed+.35
  reload()
  return
 if id==5 and cycle<1.: return
 var g=ctx.guns[id]
 var s=SPEC[id]
 var k=kit()
 var side=0.
 ctx.ammo-=1
 if stock!=null: stock[id]=maxi(0,stock[id]-1)
 if id==6:
  side=-1. if twin[0] else 1.
  twin[0 if side<0. else 1]=false
 elif id==1:
  for i in 6:
   var q=(turn+i)%6
   if chambers[q]==1:
    chambers[q]=2
    turn=q+1
    break
  spin+=PI/3.
 ctx.cd=g[4]
 cycle=0.
 tossed=s.kind in ["revolver","break"]
 clicked=false
 var base=.0015 if k[0] else lerpf(.015,.0012,smoothstep(.55,.9,ctx.ads))
 var spread=ctx.recoil.spread(base,ctx.ads)*(.71 if k[0] else 1.)+ctx.speed.length()*(.0004 if k[0] else .0012)*(1.-ctx.ads)
 ctx.recoil.warm(id)
 var axes=ctx.cam.global_basis
 # Held in one hand, the whole shot wanders.
 var stray=ctx.limbs.shot_offset()
 var round_type="9mm Subsonic" if id==0 and k[2] else g[9]
 # Elbows on the ground.
 if ctx.lowland.prone: spread*=.55
 var rays=[]
 var tip=ctx.cam.global_position
 for pellet in (8 if id in [6,7] else 1):
  var o=Vector2(randf_range(-spread,spread),randf_range(-spread,spread))
  o+=stray
  if pellet>0: o+=Vector2.from_angle(pellet*TAU/7.+randf_range(-.25,.25))*randf_range(.013,.041)
  var ahead=(spot-ctx.cam.global_position).normalized() if k[0] and spot!=Vector3.ZERO else -axes.z
  var dir=(ahead+axes.x*o.x+axes.y*o.y).normalized()
  var out=ctx.lowland.body.source(dir)
  tip=out[0]
  rays.append(out[1]*g[5])
  ctx.lowland.shots.append({"p":out[0],"v":out[1]*g[5],"age":0.,"power":g[2]*PUNCH,"mine":true,"row":ctx.PIERCE[round_type],"passed":0,"through":[],"skip":ctx.lowland.trucks.me})
 ctx.party.wire.shot(id,k[2]!=0,tip,rays)
 ctx.recoil.shot(id,side)
 if not k[2]:
  flash=.05
  view.flash.position.x=side*.016
  view.flash.rotation.z=randf()*TAU
 ctx.sound.report_layer(id,k[2]!=0,ctx.cam.global_position,true,90.)
 ctx.lowland.startle(13. if k[2] else 34.)

func opening():
 return {"bolt":.5,"tube":.32,"revolver":.72}.get(SPEC[id].kind,0.)

func closing():
 return {"bolt":.45,"tube":.62 if was_empty else .28,"revolver":.4}.get(SPEC[id].kind,0.)

func each():
 return {"bolt":.62,"tube":.6,"revolver":.51}.get(SPEC[id].kind,1.)

func reload():
 if ctx.limbs.arms(ctx.lost)<2:
  if ctx.ammo<cap(): ctx.say("CAN'T RELOAD ONE-HANDED   /   SWITCH GUNS",1.2)
  return
 if busy() or ctx.lowland.looks.reaching()>0. or ctx.ammo>=full() or ctx.lowland.down>0. or (id==7 and cycle<.6): return
 from=ctx.ammo
 was_empty=from==0
 count=full()-from
 step=-1
 swapping=false
 clicked=false
 match SPEC[id].kind:
  "revolver": total=2.55 if count==6 else opening()+each()*count+closing()
  "bolt","tube": total=opening()+each()*count+closing()
  "mag": total=ctx.guns[id][7]*(1.15 if was_empty else .92)
  "break": total=ctx.guns[id][7]*(1.12 if count>1 else .98)
  _: total=ctx.guns[id][7]
 loading=total
 ctx.recoil.release()

# In third person things leave the gun the body holds, not the one at the eye.
func outside(n):
 var shade=ctx.lowland.shade
 if ctx.lowland.body.back<=.1 or shade==null or not shade.has("gun"): return
 n.global_transform=shade.gun.root.global_transform.orthonormalized()*e.root.global_transform.orthonormalized().affine_inverse()*n.global_transform

func toss(name,from_at,velocity,shape=null):
 var n=MeshInstance3D.new()
 n.mesh=shape if shape else gear(name)
 n.material_override=ctx.lowland.skin
 ctx.world.add_child(ctx.lowland.off(n))
 n.global_transform=parts.gun.node.global_transform.orthonormalized()*Transform3D(Basis.IDENTITY,from_at)
 outside(n)
 n.set_meta("case",{"hull":"case_shell","small":"case_hard"}.get(name,"case_big"))
 ctx.lowland.drops.append([n,ctx.cam.global_basis*(velocity+Vector3(randf(),randf(),randf())*.4),false,1.5])

# A spent hull slides out along the open barrel it was in.
func spill(from_node,velocity):
 var n=MeshInstance3D.new()
 n.mesh=gear("hull")
 n.material_override=ctx.lowland.skin
 ctx.world.add_child(ctx.lowland.off(n))
 n.global_transform=from_node.global_transform.orthonormalized()*Transform3D(Basis.IDENTITY,Vector3(0,0,.004))
 outside(n)
 n.set_meta("case","case_shell")
 ctx.lowland.drops.append([n,n.global_basis*velocity,false,1.6,2.5])

func snd(name,db=0.,rate=1.): ctx.sound.own(name,db,rate)

# Plays once when a clock that runs from was to is_now goes past at.
func cue(was,is_now,at,name,db=0.,rate=1.):
 if was<at and is_now>=at: ctx.sound.own(name,db,rate)

# ---------------------------------------------------------------- hands

func grip_frame(right,at):
 # Local z runs down the grip and the open side of the mitt faces the other hand.
 var y=Vector3.LEFT if right else Vector3.RIGHT
 return Transform3D(Basis(y.cross(DOWN).normalized(),y,DOWN),at)

func rest_right():
 var r=SPEC[id].right
 if r[0]=="w": return [view.hand_r,Transform3D(Basis.IDENTITY,r[1]),r[1]+Vector3(.05,-.034,.03)]
 var at=r[1]+DOWN*r[2]
 return [view.hand_p,grip_frame(true,at),at+Vector3(.034,-.012,.05)]

func rest_left():
 var s=SPEC[id]
 if s.left==null:
  var hold=s.right[1]+DOWN*s.right[2]+Vector3(-.0425,-.006,-.004)
  return [view.palm,Transform3D(Basis(Vector3.RIGHT,.34).rotated(Vector3.UP,-.12),hold),hold+Vector3(-.018,-.026,.03)]
 if kit()[1] and s.has("fore"):
  var at=s.fore+Vector3.DOWN*.06
  return [view.hand_v,Transform3D(Basis(Vector3.RIGHT.cross(Vector3.DOWN),Vector3.RIGHT,Vector3.DOWN),at),at+Vector3(-.036,-.02,.034)]
 var f=Vector3(0,s.left[0]+.0325,s.left[1])
 return [view["hand_l%d"%s.left[2]],Transform3D(Basis.IDENTITY,f),f+Vector3(-.036,-.078,.02)]

# Shows a mitt at rest or a fist at a point, and returns the wrist.
func place(right,to,mix,shift=Vector3.ZERO):
 var rest=rest_right() if right else rest_left()
 if not right:
  rest[1]=fore_turn*rest[1]
  rest[2]=fore_turn*rest[2]
 for key in (["hand_r","hand_p"] if right else ["hand_l0","hand_l1","hand_l2","palm","hand_v"]): view[key].hide()
 var fist=view["fist0" if right else "fist1"]
 if mix<=.02:
  fist.hide()
  rest[0].show()
  rest[0].transform=Transform3D(rest[1].basis,rest[1].origin+shift)
  return rest[2]+shift
 var out=Vector3(.085 if right else -.085,-.055,.02)
 var start=rest[1].origin+shift+out
 if not right and SPEC[id].left==null: start=rest[1].origin+Vector3(-.065,-.035,.01)
 fist.show()
 fist.transform=Transform3D(Basis(Vector3.UP,0. if right else .2).scaled(Vector3(1. if right else -1.,1,1)),start.lerp(to,mix))
 return fist.position+Vector3(.014 if right else -.014,-.014,.034)

func limb(i,shoulder,wrist,pole):
 var a=.31
 var b=.29
 var to=wrist-shoulder
 var d=minf(to.length(),a+b-.004)
 var along=to.normalized()
 var x=(a*a-b*b+d*d)/(2.*d)
 var side=(pole-along*pole.dot(along)).normalized()
 var elbow=shoulder+along*x+side*sqrt(maxf(0.,a*a-x*x))
 for q in [["fore",elbow,wrist],["upper",shoulder,elbow]]:
  var way=q[2]-q[1]
  view[q[0]+str(i)].transform=Transform3D(ctx.lowland.aim(way.normalized()).scaled_local(Vector3(.105,way.length(),.105)),(q[1]+q[2])*.5)
 view["elbow"+str(i)].transform=Transform3D(Basis().scaled(Vector3.ONE*.105),elbow)

# ---------------------------------------------------------------- every frame

func ramp(a,b,x):
 return smoothstep(a,b,x)

func bump(a,b,c,d,x):
 return smoothstep(a,b,x)*(1.-smoothstep(c,d,x))

func tick(dt):
 var s=SPEC[id]
 var k=kit()
 var P=parts
 e.root.visible=true
 ctx.cd-=dt
 raise=maxf(0.,raise-dt*3.6)
 steady=maxf(0.,steady-dt)
 sprint=move_toward(sprint,float(ctx.lowland.running and loading<=0. and steady<=0.),dt/(.19 if steady>0. else .3))
 if queued and sprint<=.03:
  queued=false
  if loading<=0. and ctx.lowland.trucks.can_shoot() and ctx.lowland.down<=0.: fire()
 cycle+=dt/maxf(.01,{"bolt":.95,"tube":.62}.get(s.kind,ctx.guns[id][4]*.85))
 if ctx.lowland.down<=0. and id in AUTO and ctx.lowland.trucks.can_shoot() and ctx.party.mouse_down(MOUSE_BUTTON_LEFT) and ctx.mode=="hunt" and not ctx.party.overlay: fire()
 # Resting place of the gun: hip, sights, sprint, sway and recoil.
 var a=smoothstep(0.,1.,ctx.ads)
 crowd=squeeze(crowd,-s.tip+(.125 if k[2] else 0.),s.hip.lerp(Vector3(0,-.07,s.hip.z),a),dt)
 var near=smoothstep(0.,1.1,crowd)
 a*=1.-near
 if ctx.ads>.02 and not was_aimed: snd("aim")
 was_aimed=ctx.ads>.02
 var bob=clampf(ctx.speed.length()/6.,0.,1.)
 var t=ctx.elapsed
 var line=s.optic.y+.047 if k[3] and id!=5 else s.eye[0]
 var back=(-.33-s.optic.z if k[3]==1 else -.25-s.optic.z) if k[3] and id!=5 else s.eye[1]
 if s.left==null: back=minf(back,-.4)
 var at=s.hip.lerp(Vector3(0,-line,back),a)
 at+=Vector3(.012*sin(ctx.stride),-.011*absf(cos(ctx.stride)),0)*bob*(1.-a*.88)
 at+=Vector3(.0015*sin(t*1.1),.0022*sin(t*1.7),0)*(1.-a*.8)
 var tilt=Vector3(0,.035*(1.-a),0)
 # A laser gun points where it shoots: the rail is zeroed at 25 m and stays rigid.
 if k[0]:
  var rail=s.hip.lerp(Vector3(0,-line,back),a)+s.laser+Vector3(-.017,0,0)
  tilt=Vector3(atan2(-rail.y,25.),atan2(rail.x,25.),0)
 if sprint>0.:
  # Dips a little on the way so it swings through an arc, not a straight line.
  var u=smoothstep(0.,1.,sprint)
  var dip=sin(PI*u)
  at+=Vector3(-.02,-.03,.03)*u+Vector3(0,-.012,.008)*dip
  tilt+=(Vector3(-.14,.4,.08) if s.left!=null else Vector3(-.3,.18,.05))*u+Vector3(-.03,0,.05)*dip
 # Too close to a wall: muzzle up, gun in against the shoulder.
 at+=Vector3(.02 if s.left!=null else 0.,-.13 if s.left!=null else -.03,.2 if s.left!=null else .1)*near
 tilt=tilt.lerp(Vector3(crowd,.05,-.1*near),near)
 at+=Vector3(0,-.34,.1)*raise*raise
 tilt.x-=.7*raise*raise
 var spring=ctx.recoil.model()
 at.z+=spring.x
 tilt+=Vector3(spring.y,spring.w,spring.z)
 # Moving parts and hand targets start from rest each frame.
 var L=[Vector3.ZERO,0.]
 var Rh=[Vector3.ZERO,0.]
 var shift=Vector3.ZERO
 var bolt=0.
 var pole_l=Vector3(-.7,-1.,.1)
 var pole_r=Vector3(1.,-.7,.1)
 if P.has("act") and s.kind in ["mag","belt"]:
  bolt=bump(0.,.3,.4,1.,cycle)
  if s.lock and ctx.ammo<=0: bolt=maxf(bolt,ramp(0.,.3,cycle))
 if not tossed and cycle>(.5 if s.kind in ["bolt","tube"] else .12):
  tossed=true
  if s.kind=="bolt": toss("",Vector3(.02,.045,-.05),Vector3(1.5,1.6,.2),ctx.lowland.lib.g5.filter(func(r): return r.name=="round")[0].mesh)
  else: toss(s.brass,s.port,Vector3(1.5,1.3,.1))
 if P.has("hammer"): P.hammer.node.rotation.x=-.75*(1.-ramp(0.,.05,cycle)) if s.kind=="revolver" else -.35*bolt
 var gone=total-loading
 if loading>0.:
  loading-=dt
  gone=total-loading
 fore_turn=Transform3D.IDENTITY
 if s.kind=="break" and loading>0.:
  var lean=break_lean(gone/total)
  at+=lean[0]
  tilt+=lean[1]
 match s.kind:
  "mag","belt":
   if loading>0.:
    var u=gone/total
    var pose=bump(0.,.12,.86,1.,u)
    if s.kind=="belt":
     at+=Vector3(-.05,.035,-.1)*pose
     tilt+=Vector3(-.12,.16,-.12)*pose
    elif s.left==null:
     at+=Vector3(-.03,.05,-.02)*pose
     tilt+=Vector3(.22,.1,-.3)*pose
    else:
     at+=Vector3(-.045,.07,-.08)*pose
     tilt+=Vector3(.12,.2,-.36)*pose
    bolt=swap(u,L,Rh,bolt)
   else:
    if P.has("cover"): P.cover.node.rotation.x=0.
    settle_mag()
  "bolt":
   var lift=0.
   var pull=0.
   var knob_grip=0.
   if cycle<1. and loading<=0.:
    knob_grip=bump(.12,.25,.86,1.,cycle)
    lift=bump(.24,.36,.76,.87,cycle)
    pull=bump(.36,.52,.6,.76,cycle)
    var before=cycle-dt/.95
    cue(before,cycle,.24,"bolt_up")
    cue(before,cycle,.37,"bolt_back")
    cue(before,cycle,.6,"bolt_shut")
    cue(before,cycle,.77,"bolt_down")
   P.round.node.hide()
   var feeding=false
   if loading>0.:
    knob_grip=ramp(0.,.14,gone)*ramp(0.,.12,loading)
    lift=ramp(.12,.26,gone)*ramp(.1,.24,loading)
    pull=ramp(.26,.45,gone)*ramp(.2,.4,loading)
    if count and gone>.5 and loading>.45:
     feeding=true
     feed(gone-.5,P.round.node,Vector3(.014,.062,-.115),Vector3(-.012,-.035,0),Rh,true)
     pole_r=Vector3(1.,.35,.1)
    cue(gone-dt,gone,.12,"bolt_up")
    cue(gone-dt,gone,.28,"bolt_back")
    cue(-loading-dt,-loading,-.4,"bolt_shut")
    cue(-loading-dt,-loading,-.23,"bolt_down")
   var turned=maxf(knob_grip,float(feeding))
   at+=Vector3(-.075,.06,-.17)*turned
   tilt+=Vector3(.02,.34,-.3)*turned
   var b=P.bolt.node
   b.basis=Basis(Vector3.BACK,lift*1.05)
   var axis=Vector3(0,.025,0)
   b.position=axis-b.basis*axis+Vector3.BACK*.105*pull
   if not feeding:
    Rh[0]=b.transform*Vector3(.091,-.034,.058)+Vector3(.024,-.012,.006)
    Rh[1]=knob_grip
  "tube":
   var rack=bump(.12,.42,.5,.86,cycle) if loading<=0. else 0.
   var tip=bump(0.,.2,.75,1.,cycle) if loading<=0. else 0.
   if loading<=0. and cycle<1.2:
    var before=cycle-dt/.62
    cue(before,cycle,.14,"pump_back")
    cue(before,cycle,.52,"pump_shut")
   tilt+=Vector3(.05,-.06,.16)*tip
   if loading>0.:
    var up=ramp(0.,.26,gone)*ramp(0.,.26,loading)
    if count and gone>.32 and loading>closing():
     if extra.is_empty(): extra=[mesh(gear("shell"),P.gun.node)]
     feed(gone-.32,extra[0],Vector3(0,-.075,.012),Vector3(0,.03,-.07),L,false)
    elif was_empty and loading<=closing():
     rack=bump(.05,.24,.28,.5,closing()-loading)
     up*=1.-ramp(0.,.1,closing()-loading)
     var into=closing()-loading
     cue(into-dt,into,.06,"pump_back")
     cue(into-dt,into,.29,"pump_shut")
    at+=Vector3(-.04,.085,-.1)*up
    tilt+=Vector3(.22,.22,-.62)*up
    if up>.02: pole_r=Vector3(1.,-.7+up,.1)
   shift=Vector3.BACK*.1*rack
   P.pump.node.position=P.pump.rest+shift
   bolt=rack
  "revolver":
   var q=P.drum.node
   var open=0.
   var eject=0.
   if loading>0.:
    open=ramp(.12,.4,gone)*ramp(.08,.3,loading)
    eject=bump(.42,.52,.58,.68,gone)
    var up=ramp(0.,.25,gone)*ramp(0.,.25,loading)
    at+=Vector3(-.05,.075,-.05)*up
    tilt+=Vector3(.42,-.12,.3)*up
    if gone>=.54 and gone-dt<.54:
     snd("hulls_out")
     snd("brass_drop",-3.)
     for i in 6:
      if chambers[i]==2:
       chambers[i]=0
       var hole=P.gun.node.global_transform.affine_inverse()*P["c%d"%i].node.global_position
       toss("forty",hole,Vector3(-.6,.2,.9))
    # Thumb on the rod, then one round at a time into the empty holes.
    if gone>.3 and gone<.72:
     L[0]=P.gun.node.global_transform.affine_inverse()*(q.global_transform*Vector3(-.012,0,-.14+.03*eject))
     L[1]=bump(.3,.42,.62,.74,gone)
    elif count==6: speedload(gone,L)
    elif count and gone>.72 and loading>.4:
     if extra.is_empty(): extra=[mesh(gear("forty"),P.gun.node)]
     var hole=0
     for i in 6:
      if chambers[i]==0:
       hole=i
       break
     var mouth=P.gun.node.global_transform.affine_inverse()*(P["c%d"%hole].node.global_position)
     feed(gone-.72,extra[0],mouth+Vector3(0,0,.05),Vector3(0,0,-.075),L,false)
     q.rotation.z=lerp_angle(q.rotation.z,-hole*PI/3.,.3)
    cue(gone-dt,gone,.14,"drum_out")
    if loading<.12 and loading+dt>=.12: snd("drum_shut")
   else: q.rotation.z=lerp_angle(q.rotation.z,-spin,1.-exp(-dt*40.))
   P.crane.node.rotation.z=1.75*open
   P.star.node.position=P.star.rest+Vector3.BACK*.032*eject
   for i in 6:
    P["c%d"%i].node.visible=chambers[i]>0
    P["c%d"%i].node.position=P["c%d"%i].rest+Vector3.BACK*.032*eject*float(chambers[i]>0)
   if loading<=0.: spin=fposmod(spin,TAU)
  "break":
   break_open(gone,L,dt)
   if loading>0.:
    # Elbows out of the way of the stock while it is tipped up.
    var open=bump(0.,.14,.86,1.,gone/total)
    pole_r=pole_r.lerp(Vector3(1.5,-.25,.0),open)
    pole_l=pole_l.lerp(Vector3(-1.4,-.5,.1),open)
 if loading<=0. or not s.kind in ["bolt","tube","revolver"]:
  for n in extra: n.queue_free()
  extra=[]
 if loading<0.: loading=0.
 if P.has("act"):
  P.act.node.position=P.act.rest+Vector3.BACK*s.act*bolt
 e.root.position=at
 e.root.rotation=tilt
 var g=e.root.transform
 grips.transform=g
 # Seen from outside the left hand also has to follow the barrels down.
 reach_l=[body_l,1.] if s.kind=="break" and loading>0. and body_l!=null else L
 reach_r=Rh
 reach_shift=shift
 var wr=place(true,Rh[0],Rh[1])
 var up=ctx.lowland.looks.reaching() if loading<=0. and ctx.limbs.arms(ctx.lost)==2 else 0.
 if up>0.: L=[g.affine_inverse()*ctx.lowland.looks.handle(),up]
 var wl=place(false,L[0],L[1],shift)
 if Rh[1]>.5 and pole_r.y>0.: wr+=Vector3(.024,.018,-.008)
 if s.kind=="tube": wr+=Vector3(.05,.02,.0)*clampf(pole_r.y+.7,0.,1.)
 limb(0,Vector3(.36,-.42,.06).lerp(Vector3(.5,-.34,.06),clampf(pole_r.y+.7,0.,1.) if s.kind=="tube" else 0.),g*wr,pole_r)
 limb(1,Vector3(-.24,-.4+.22*up,-.02-.1*up),g*wl,pole_l)
 var hands_left=ctx.limbs.arms(ctx.lost)
 root.visible=(ctx.ads<.9 or k[3]!=2) and ctx.lowland.down<=0. and hands_left>0
 show_arm(0,hands_left>0)
 show_arm(1,hands_left==2)
 # With only the left hand the whole hold is mirrored.
 root.scale.x=-1. if hands_left==1 and ctx.limbs.missing(ctx.lost,1) else 1.
 flash=maxf(0.,flash-dt)
 view.flash.visible=flash>0.
 view.flash.scale=Vector3.ONE*(.17 if s.left==null else .24)
 glow.light_energy=flash*70.
 aim_beam()
 mags[id]=ctx.ammo

# Break action, told as one movement: the left hand pulls the barrels open, the
# empties jump out, two fresh shells come up from the pouch between the fingers,
# go in together, and the same hand swings the barrels shut again.
const BREAK={"open":[.07,.2],"kick":.2,"leave":[.23,.3],"rise":[.36,.52],"push":[.54,.62],"back":[.66,.75],"shut":[.76,.85]}

func swell(t,speed,fade): return sin(t*speed)*exp(-t*fade) if t>0. else 0.

func break_lean(u):
 var T=total
 var up=ramp(0.,.14,u)*(1.-ramp(.86,1.,u))
 var load_in=ramp(.24,.4,u)*(1.-ramp(.66,.78,u))
 var stop=swell((u-BREAK.kick)*T,17.,8.)
 var snap=swell((u-BREAK.shut[1])*T,22.,9.)
 var press=bump(.53,.6,.62,.68,u)
 # Drawn in and tipped so both chambers face you while they are empty.
 var at=Vector3(-.085,.03,.02)*up+Vector3(-.02,.02,-.1)*load_in+Vector3(0,-.022,0)*stop+Vector3(0,.02,-.012)*snap+Vector3(0,-.006,-.008)*press
 var tilt=Vector3(.2,.16,-.2)*up+Vector3(.24,.1,-.1)*load_in+Vector3(-.09,0,.02)*stop+Vector3(.07,0,-.03)*snap+Vector3(-.03,0,0)*press
 return [at,tilt]

func break_open(gone,L,_dt):
 var P=parts
 var hinge=P.barrels.node
 body_l=null
 if loading<=0.:
  hinge.rotation=Vector3.ZERO
  P.lever.node.rotation.y=0.
  for i in 2:
   var row=P["s%d"%i]
   row.node.show()
   row.node.transform=Transform3D(Basis.IDENTITY,row.rest)
  return
 var u=gone/total
 var was=(gone-_dt)/total
 var fall=ramp(BREAK.open[0],BREAK.open[1],u)*(1.-ramp(BREAK.shut[0],BREAK.shut[1],u))
 # It drops the last bit by its own weight and settles.
 fall+=.05*swell((u-BREAK.kick)*total,20.,7.)*float(u<BREAK.shut[0])
 hinge.rotation.x=-1.*fall
 P.lever.node.rotation.y=-.5*ramp(.02,.07,u)*(1.-ramp(BREAK.shut[1]-.01,BREAK.shut[1]+.02,u))
 var pivot=hinge.position
 fore_turn=Transform3D(hinge.basis,pivot)*Transform3D(Basis.IDENTITY,-pivot)
 var fresh=[]
 for i in 2:
  if not twin[i]: fresh.append(i)
 # The empties: lifted by the extractor, then thrown clear over the shoulder.
 var gun_inv=P.gun.node.global_transform.affine_inverse()
 for i in fresh:
  var row=P["s%d"%i]
  if u<BREAK.kick: row.node.transform=Transform3D(Basis.IDENTITY,row.rest+Vector3.BACK*.012*ramp(.1,.19,u))
 if u>=BREAK.kick and was<BREAK.kick:
  snd("hulls_out")
  for i in fresh: spill(P["s%d"%i].node,Vector3(-.3+.6*i,.5+.1*i,1.9))
 # The fresh pair stays together in the fingers all the way in.
 var middle=Vector3.ZERO
 for i in fresh: middle+=P["s%d"%i].rest/maxf(1.,fresh.size())
 var pouch=hinge.global_transform.affine_inverse()*ctx.cam.to_global(Vector3(-.28,-.5,-.36))
 var up=ramp(BREAK.rise[0],BREAK.rise[1],u)
 var push=ramp(BREAK.push[0],BREAK.push[1],u)
 var mouth=middle+Vector3(0,.004*(1.-push),.082)
 var pair=pouch.lerp(mouth,up)+Vector3(-.12,-.01,.03)*sin(PI*up)+Vector3(0,0,-.082)*push
 var turn=Basis.from_euler(Vector3(-.9,.5,.35)*(1.-up))
 if u>=BREAK.kick:
  for i in fresh:
   var row=P["s%d"%i]
   row.node.visible=u>BREAK.rise[0]
   row.node.transform=Transform3D(turn,pair+turn*(row.rest-middle))
 if u>=BREAK.push[1] and was<BREAK.push[1]:
  ctx.ammo=mini(2,full())
  snd("shell_in")
  if fresh.size()>1: ctx.sound.later(.05,func(): snd("shell_in",-2.))
 cue(was,u,.045,"break_open")
 cue(was,u,BREAK.rise[0],"cloth")
 cue(was,u,BREAK.shut[1]-.035,"break_shut")
 # Left hand: fore-end, pouch, chambers, fore-end.
 var off=ramp(BREAK.push[1],BREAK.back[0]+.03,u)
 # Held from the left and below, so the brass shows all the way in.
 var side=ctx.cam.global_basis*(Vector3(-.062,-.05,.012)+Vector3(-.05,-.05,0.)*off)
 L[0]=gun_inv*(hinge.global_transform*(pair+Vector3(0,0,-.02))+side)
 L[1]=ramp(BREAK.leave[0],BREAK.leave[1],u)*(1.-ramp(BREAK.back[0],BREAK.back[1],u))
 var fore=SPEC[id].left
 body_l=(fore_turn*Vector3(0,fore[0]-.02,fore[1])).lerp(L[0],L[1])
 if loading<=_dt: twin=[true,true]

# Empty gun: all six at once from a speedloader, turn the knob, pull it away.
func speedload(gone,hand):
 var q=parts.drum.node
 if gone<.72: return
 if extra.is_empty(): extra=[mesh(gear("loader"),q),mesh(gear("six"),q)]
 var pocket=q.global_transform.affine_inverse()*ctx.cam.to_global(Vector3(-.36,-.46,-.2))
 var reach_in=ramp(.74,1.2,gone)
 var seat=ramp(1.2,1.38,gone)
 var knob=ramp(1.42,1.56,gone)
 var leave=ramp(1.6,1.95,gone)
 var home=Vector3(0,0,.0185)
 var mouth=home+Vector3(0,0,.075)
 var at=pocket.lerp(mouth,reach_in)+Vector3(-.03,.02,0)*sin(PI*reach_in)
 at=at.lerp(home,seat)
 var away=home.lerp(mouth,minf(1.,leave*2.)).lerp(pocket,ramp(.4,1.,leave))
 extra[0].position=away if gone>1.58 else at
 extra[0].rotation=Vector3(.35*(1.-reach_in),0,-.9*knob)
 extra[0].visible=gone<1.93
 extra[1].position=at
 extra[1].rotation=Vector3(.35*(1.-reach_in),0,0)
 extra[1].visible=chambers[0]!=1
 var palm=q.global_transform*(extra[0].position+Vector3(0,0,.074))
 hand[0]=parts.gun.node.global_transform.affine_inverse()*palm+Vector3(-.02,-.004,.0)
 hand[1]=ramp(.72,.76,gone)*(1.-ramp(2.05,2.3,gone))
 if gone>1.93: hand[0]=parts.gun.node.global_transform.affine_inverse()*ctx.cam.to_global(Vector3(-.36,-.46,-.2))
 if gone>1.5 and chambers[0]!=1:
  chambers=[1,1,1,1,1,1]
  ctx.ammo=mini(6,full())
  snd("shell_in",2.)
  snd("switch",3.)

# The belt climbs out of the box, over the tray lip and across to the middle of
# the open chamber, where round 6 waits in front of the bolt.
func path(q):
 const LIP=.026
 const PITCH=.0166
 var run=(6.-q)*PITCH
 var flat=.032
 var arc=LIP*PI*.5
 if run<=flat: return [Vector3(-.003-run,.0412,-.15),0.]
 if run<flat+arc:
  var a=(run-flat)/LIP
  return [Vector3(-.003-flat-LIP*sin(a),.0412-LIP*(1.-cos(a)),-.15),a]
 return [Vector3(-.003-flat-LIP,.0412-LIP-(run-flat-arc),-.15),PI*.5]

func run_belt(visible_now):
 if links.is_empty():
  for i in 11: links.append(mesh(gear("link"),parts.belt.node))
 var idle=loading>0.
 # The bolt slams the round home first, then the belt steps over by one.
 var slam=1. if idle else ramp(0.,.3,cycle)
 var pull=1. if idle else ramp(.42,.85,cycle)
 parts.ram.node.position.z=parts.ram.rest.z-(0. if idle else .07*slam*(1.-ramp(.38,.7,cycle)))
 for i in 11:
  var k=i-1
  var n=links[i]
  n.visible=visible_now and k<ctx.ammo and (k>=0 or slam<1.)
  if not n.visible: continue
  var at=path(5.-k+pull) if k>=0 else [Vector3(-.003,.0412,-.15-.075*slam),0.]
  n.position=at[0]-parts.belt.pivot
  n.rotation.z=at[1]

func settle_mag():
 for name in ["mag","mag2"]:
  if parts.has(name):
   parts[name].node.position=parts[name].rest
   parts[name].node.rotation=Vector3.ZERO
 if parts.has("belt"): run_belt(true)

# One loose round travels from the pocket to the gun and is pushed home.
func feed(since,node,port,press_in,hand,right):
 var n=since/each()
 var phase=fposmod(n,1.)
 var index=int(n)
 var pocket=parts.gun.node.global_transform.affine_inverse()*ctx.cam.to_global(Vector3(.47,-.45,-.24) if right else Vector3(-.36,-.46,-.2))
 var reach=ramp(.1,.55,phase)
 var home=ramp(.56,.78,phase)
 var side=1. if right else -1.
 node.position=pocket.lerp(port,reach)+Vector3(side*.05*sin(PI*reach),.05*sin(PI*reach)*(1. if right else .3),0)+press_in*home
 node.rotation.x=.4*(1.-reach)
 node.visible=phase<.8 and phase>.08
 var hold=Vector3(.05,.012,.03) if right else {"tube":Vector3(-.028,-.05,.02),"revolver":Vector3(-.036,.012,.058)}[SPEC[id].kind]
 hand[0]=(node.position+hold-press_in*home*(.6 if right else .25)).lerp(pocket,ramp(.82,1.,phase))
 hand[1]=1. if right else ramp(0.,.12,since)*ramp(0.,.15,loading-closing()+.1)
 if index!=step and phase>.72:
  step=index
  ctx.ammo=mini(full(),from+index+1)
  if id==1:
   for i in 6:
    if chambers[i]==0:
     chambers[i]=1
     break
  snd("round_in" if id in [1,5] else "shell_in")

# Box magazines and the belt box share one timeline: out, pocket, in, charge.
func swap(u,L,Rh,bolt):
 var s=SPEC[id]
 var P=parts
 var belt=s.kind=="belt"
 var name="mag2" if kit()[4] else "mag"
 var m=P[name]
 var open=0.
 var out_a=.3 if belt else .12
 var out_b=.44 if belt else .34
 var in_a=.46 if belt else .36
 var in_b=.62 if belt else .6
 var pocket=m.node.get_parent().global_transform.affine_inverse()*ctx.cam.to_global(Vector3(-.32,-.62,-.16))
 var way=DOWN if s.left==null else (Vector3(-.5,-.8,0) if belt else Vector3(0,-1,.05))
 var leave=ramp(out_a,out_b,u)
 var come=ramp(in_a,in_b,u)
 var gone=leave if u<in_a else 1.-come
 # First straight out of the well, then away to the pocket.
 var near=way*.13*minf(1.,gone*2.5)
 var far=ramp(.35,1.,gone)
 m.node.position=m.rest+near.lerp(pocket-m.pivot,far)
 m.node.rotation.x=(-.5 if id==2 else 0.)*bump(0.,.35,.6,1.,gone)
 L[0]=s.grab+(m.node.position-m.rest)
 L[1]=bump(out_a-.1,out_a,in_b+.02,in_b+.12,u)
 if not swapping and u>=in_b:
  swapping=true
  ctx.ammo=full()
  snd("box_in" if belt else "magin_"+ctx.sound.HANDS[id])
 if u>=out_a and step<0:
  step=0
  snd("box_out" if belt else "magout_"+ctx.sound.HANDS[id])
  if not belt: ctx.sound.later(.22,func(): snd("cloth"))
 if belt:
  open=ramp(.1,.2,u)*(1.-ramp(.74,.84,u))
  if u>.1 and u<.2 and not lid_up: snd("cover_open")
  lid_up=u>.1 and u<.8
  if u>.67 and u<.75 and not belt_over: snd("belt")
  belt_over=u>.67
  P.cover.node.rotation.x=-1.25*open
  run_belt((u<.28 and from>0) or u>.66)
  var lid=P.cover.node.transform*Vector3(-.03,.03,.25)+Vector3(-.03,.02,0)
  if u<.3:
   var down=ramp(.19,.29,u)
   L[0]=lid.lerp(s.grab,down)+Vector3.LEFT*.07*sin(PI*down)
   L[1]=ramp(.02,.1,u)
  elif u>.62:
   L[0]=(Vector3(-.075,.06,-.12)).lerp(lid,ramp(.68,.75,u))
   L[1]=bump(.62,.66,.85,.93,u)
  if u>.84 and step==0:
   step=1
   snd("cover_shut")
 # An empty gun needs its first round chambered.
 if was_empty or belt:
  var a=.7 if not belt else .84
  var c=bump(a,a+.09,a+.1,a+.13,u)
  bolt=c if not s.lock else 1.-ramp(a+.08,a+.11,u)
  var where=s.charge[1]+Vector3.BACK*s.act*(bolt if not s.lock else 1.-ramp(a+.08,a+.11,u))
  var hold=bump(a-.09,a,a+.12,a+.2,u) if not belt else bump(a-.05,a,a+.1,a+.16,u)
  if s.charge[0]=="r":
   Rh[0]=where
   Rh[1]=hold
  elif u>in_b+.02:
   var over=ramp(in_b+.02,a,u)
   L[0]=L[0].lerp(where,over)+Vector3.LEFT*.08*sin(PI*over)
   L[1]=1.-ramp(a+.12,a+.22,u)
  if u>a and u<a+.08 and not pulled and not s.lock: snd("back_"+ctx.sound.HANDS[id])
  pulled=u>a
  if u>a+.1 and not clicked:
   clicked=true
   snd("home_"+ctx.sound.HANDS[id])
 return bolt

func show_arm(i,on):
 for key in ["fore","upper","elbow"]: view[key+str(i)].visible=on
 if on: return
 for key in (["hand_r","hand_p","fist0"] if i==0 else ["hand_l0","hand_l1","hand_l2","palm","hand_v","fist1"]): view[key].hide()

func aim_beam():
 var on=root.visible and emitter!=null and raise<=.05 and ctx.lowland.down<=0.
 beam.visible=on and root.visible
 dot.visible=on
 spot=Vector3.ZERO
 if not on: return
 var start=emitter.global_transform*Vector3(-.017,0,-.038)
 var dir=-emitter.global_basis.z.normalized()
 var length=reach(start,dir,120.)
 var end=start+dir*length
 # Thin at the gun and only just wider at the far end, whatever the distance.
 beam.mesh.bottom_radius=.0016
 beam.mesh.top_radius=.0016+length*.00085
 beam.global_transform=Transform3D(ctx.lowland.aim(dir).scaled_local(Vector3(1.,length,1.)),(start+end)*.5)
 var size=(.014+ctx.cam.global_position.distance_to(end)*.0045)*ctx.cam.fov/74.
 dot.global_transform=Transform3D(Basis().scaled(Vector3.ONE*size*2.),end)
 dot.visible=length<119.
 # Mid reload or mid run the beam goes wherever the gun does, shots do not.
 if sprint<=.03 and crowd<.1 and loading<=0. and not working(): spot=end

# The angle a gun of this length needs to stand clear of what is in front of it.
func squeeze(now,long,at,dt):
 var want=0.
 if ctx.lowland.down<=0. and not ctx.lowland.trucks.riding():
  var eye=ctx.lowland.body.standing_eye()
  var b=ctx.cam.global_basis
  var ahead=-b.z
  var from=eye+b*Vector3(at.x*.5,at.y,0.)
  var whole=-at.z+long+.17
  var room=whole
  var space=ctx.get_world_3d().direct_space_state
  for q in [Vector3(at.x-.05,at.y+.03,0),Vector3(at.x+.05,at.y+.03,0),Vector3(at.x,at.y*.3,0)]:
   var hit=space.intersect_ray(PhysicsRayQueryParameters3D.create(eye+b*q,eye+b*q+ahead*whole,ctx.lowland.SHOT))
   if hit: room=minf(room,(hit.position-eye).dot(ahead))
  if room>.3:
   for t in ctx.lowland.trucks.trucks:
    if ctx.lowland.trucks.bed and t==ctx.lowland.trucks.me: continue
    var h=ctx.lowland.trucks.trace(t,from,from+ahead*whole)
    if h: room=minf(room,h.d)
  if room<whole: want=acos(clampf((room+at.z+.02)/long,.04,1.))
 # Up at once, down again without snapping.
 return move_toward(now,want,dt*(9. if want>now else 6.)*maxf(.25,minf(1.,absf(want-now)*3.)))

# Bare mitts on something else, given in camera space.
func grab(right,left,shoulder):
 root.visible=true
 e.root.visible=false
 root.scale.x=1.
 grips.transform=Transform3D.IDENTITY
 for key in ["hand_r","hand_p","hand_l0","hand_l1","hand_l2","palm","hand_v","flash"]: view[key].hide()
 for i in 2:
  var at=right if i==0 else left
  var side=1. if i==0 else -1.
  var fist=view["fist%d"%i]
  fist.show()
  fist.transform=Transform3D(Basis().scaled(Vector3(side,1,1)*1.25),at)
  limb(i,shoulder*Vector3(side,1,1),at+Vector3(side*.012,-.012,.04),Vector3(side,-.8,.2))
  show_arm(i,not ctx.limbs.missing(ctx.lost,1-i))

# Hands off the gun: driving, on a minigun or carrying a wheel.
func holster():
 root.visible=false
 beam.hide()
 dot.hide()

func reach(a,dir,far):
 var b=a+dir*far
 var hit=ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,ctx.lowland.SHOT))
 var d=a.distance_to(hit.position) if hit else far
 for q in ctx.lowland.actors:
  var h=ctx.lowland.trace_actor(q,a,b)
  if h: d=minf(d,h.d)
 for t in ctx.lowland.trucks.trucks:
  if t==ctx.lowland.trucks.me: continue
  var h=ctx.lowland.trucks.trace(t,a,b)
  if h: d=minf(d,h.d)
 return d

func hud():
 var k=kit()
 ctx.rect(1010,637,245,58,ctx.INK)
 ctx.txt(1026,662,str(id+1 if ctx.lowland.map.free_guns else ctx.lowland.kit.own.find(id)+1)+"   "+ctx.guns[id][0],16)
 ctx.txt(1026,683,ctx.guns[id][9],13,ctx.MINT)
 ctx.txt(1160,674,"%02d / %02d"%[ctx.ammo,cap() if stock==null else maxi(0,stock[id]-ctx.ammo)],19,ctx.GOLD)
 if not ctx.lowland.map.free_guns:
  if loading>0.: ctx.center(563,"RELOADING",17)
  elif ctx.ammo<=0: ctx.center(500 if stock!=null else 563,"FIND AN AMMO CRATE" if full()<=0 else "R   /   RELOAD",18,ctx.GOLD)
  return
 ctx.rect(985,81,270,(214 if panel else 40),ctx.INK)
 ctx.txt(1001,107,"TAB   CLOSE PARTS" if panel else "1-9   GUNS      TAB   PARTS",16,ctx.GOLD)
 if panel:
  for i in 6:
   var none=fixed(id,i)
   ctx.txt(1001,137+i*26,"%d   %s"%[i+1,["Laser","Grip","Suppressor","Optic","Magazine","Flashlight"][i]],15,ctx.DIM if none else ctx.WHITE)
   ctx.txt(1160,137+i*26,("4x" if id==5 and i==3 else "Fixed") if none else ctx.options[i][k[i]],15,ctx.DIM if none else ctx.MINT)
 if loading>0.: ctx.center(563,"RELOADING",17)
 elif ctx.ammo<=0: ctx.center(563,"R   /   RELOAD",18,ctx.GOLD)
