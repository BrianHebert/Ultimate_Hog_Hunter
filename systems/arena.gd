extends "res://systems/system.gd"

# Small fenced hunter versus hunter map. Runs in practice mode, so there is no
# truck or wildlife. BOXES drives the visuals, collision and movement alike.
const LEVEL=4
const HALF=16.
const FENCE=3.
const LOW=1.2
const TALL=2.2
# A hunter whose feet are within this distance of a lid climbs onto it.
const STEP=.42
const HUNTER=.42
const CLOSE_DELAY=3.
# x, z, width, depth, height. Every box but the first is mirrored through the center.
const BOXES=[
 [0.,0.,3.,3.,TALL],
 [2.15,0.,1.3,1.3,LOW],
 [-10.,-9.8,2.6,1.3,LOW],
 [-5.,-9.8,1.3,3.,LOW],
 [-10.6,-3.8,1.3,2.6,TALL],
 [-6.,-3.,3.,1.3,LOW],
 [0.,-6.2,2.4,1.3,TALL],
 [1.85,-6.2,1.3,1.3,LOW],
 [5.4,-10.4,2.,2.,TALL],
 [10.,-9.,2.6,1.3,LOW],
 [10.6,-3.4,1.3,2.6,LOW],
 [6.,-3.2,1.3,3.,TALL]]
const SPAWNS=[Vector3(-13.5,0,-13.5),Vector3(13.5,0,13.5),Vector3(13.5,0,-13.5),Vector3(-13.5,0,13.5)]
# Limb switches on the north and south fences. Set to false for serious matches.
const TEST_BUTTONS=true
const BUTTON_X=[-2.7,-.9,.9,2.7]
const BUTTON_REACH=.9
var solids=[]
var closing=-1.
var verdict=""

func active():
 return ctx.level_id==LEVEL

func facing(p):
 return atan2(p.x,p.z)

func layout():
 solids.clear()
 for i in BOXES.size():
  var b=BOXES[i]
  solids.append([Rect2(b[0]-b[2]*.5,b[1]-b[3]*.5,b[2],b[3]),b[4]])
  if i: solids.append([Rect2(-b[0]-b[2]*.5,-b[1]-b[3]*.5,b[2],b[3]),b[4]])

func build():
 closing=-1.
 verdict=""
 layout()
 ctx.truck=null
 ctx.cruising=0.
 var sky=Sky.new()
 sky.sky_material=ProceduralSkyMaterial.new()
 sky.sky_material.sky_top_color=Color("4685ad")
 sky.sky_material.sky_horizon_color=Color("ffdfab")
 sky.sky_material.ground_horizon_color=Color("ffdfab")
 ctx.env.sky=sky
 ctx.env.background_mode=Environment.BG_SKY
 ctx.env.fog_enabled=false
 solid(Vector3(0,-.5,0),Vector3(HALF*2.+4.,1.,HALF*2.+4.),1)
 lawn()
 for b in solids: crate(b[0],b[1])
 for i in 4: fence(Basis(Vector3.UP,i*PI*.5))
 if TEST_BUTTONS:
  for turn in 2: switches(Basis(Vector3.UP,turn*PI))

# Layer 1 holds ragdolls and debris. Layer 19 stops bullets and lasers.
func solid(at,size,layer):
 var body=StaticBody3D.new()
 body.collision_layer=layer
 var col=CollisionShape3D.new()
 col.shape=BoxShape3D.new()
 col.shape.size=size
 body.add_child(col)
 ctx.world.add_child(body)
 body.position=at
 return body

func lawn():
 var random=RandomNumberGenerator.new()
 random.seed=417
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 for x in range(-24,24,2):
  for z in range(-24,24,2):
   var a=Vector3(x,0,z)
   var tint=["6f8f55","7b9a5c","84a463"][random.randi_range(0,2)]
   ctx.terrain.tri(st,a,a+Vector3.RIGHT*2,a+Vector3.BACK*2,tint)
   ctx.terrain.tri(st,a+Vector3.RIGHT*2,a+Vector3(2,0,2),a+Vector3.BACK*2,tint)
 for i in 3200:
  var p=Vector3(random.randf_range(-HALF,HALF),-.02,random.randf_range(-HALF,HALF))
  if box_at(p,.1)>=0: continue
  for j in 3:
   var a=p+Vector3.RIGHT*.1*j
   var tip=a+Vector3(.04+(j-1)*.11,random.randf_range(.1,.27),.05)
   ctx.terrain.tri(st,a,a+Vector3.RIGHT*.09,tip,["6d9150","8fae62","7da058"][j])
 var grass=MeshInstance3D.new()
 grass.mesh=st.commit()
 var mat=StandardMaterial3D.new()
 mat.vertex_color_use_as_albedo=true
 mat.vertex_color_is_srgb=true
 mat.roughness=.96
 mat.metallic_specular=.22
 mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 grass.material_override=mat
 grass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 ctx.world.add_child(grass)

func crate(r,h):
 var mid=r.get_center()
 var at=Vector3(mid.x,h*.5,mid.y)
 var size=Vector3(r.size.x,h,r.size.y)
 solid(at,size,1|(1<<18))
 var body="b08a57" if h==LOW else "8f6a43"
 var trim="7a5836" if h==LOW else "5f4630"
 ctx.shape(ctx.world,at,size-Vector3.ONE*.06,body)
 for x in [-1,1]:
  for z in [-1,1]:
   ctx.shape(ctx.world,at+Vector3(x*(size.x*.5-.08),0,z*(size.z*.5-.08)),Vector3(.16,h,.16),trim)
 for y in [.08,h-.08]:
  for d in [-1,1]:
   ctx.shape(ctx.world,Vector3(at.x,y,at.z+d*(size.z*.5-.08)),Vector3(size.x-.3,.16,.16),trim)
   ctx.shape(ctx.world,Vector3(at.x+d*(size.x*.5-.08),y,at.z),Vector3(.16,.16,size.z-.3),trim)

func fence(turn):
 var length=HALF*2.
 var wall=solid(turn*Vector3(0,FENCE*.5,-HALF-.25),Vector3(length+1.,FENCE,.5),1<<18)
 wall.basis=turn
 # Taller than the planks so a blast cannot throw a hunter out.
 wall=solid(turn*Vector3(0,10.,-HALF-.25),Vector3(length+1.,20.,.5),1)
 wall.basis=turn
 var side=ctx.group(ctx.world)
 side.basis=turn
 for i in 32: ctx.shape(side,Vector3(i-HALF+.5,FENCE*.5-.04+.04*(i%2),-HALF-.06),Vector3(.95,FENCE-.08,.09),"a27c50" if i%2 else "967147")
 for i in 9: ctx.shape(side,Vector3(i*4.-HALF,FENCE*.5+.08,-HALF+.05),Vector3(.2,FENCE+.16,.2),"5f4630")
 for y in [.6,2.4]:
  for i in 8: ctx.shape(side,Vector3(i*4.-HALF+2.,y,-HALF+.03),Vector3(3.8,.16,.1),"6e5236")

func switches(turn):
 var panel=ctx.group(ctx.world)
 panel.basis=turn
 ctx.shape(panel,Vector3(0,1.2,-HALF+.09),Vector3(7.4,1.5,.1),"26343a")
 for i in 4:
  var x=BUTTON_X[i]
  ctx.shape(panel,Vector3(x,.93,-HALF+.17),Vector3(.52,.52,.09),"4a5a60")
  ctx.shape(panel,Vector3(x,.93,-HALF+.24),Vector3(.34,.34,.12),"c8392e",1)
  var label=ctx.targets.range_text(turn*Vector3(x,1.45,-HALF+.16),"REMOVE\n"+ctx.limbs.NAMES[i],.2,"ffe9c4")
  label.basis=turn

# Closest switch in reach of a pair of feet, or -1.
func switch_at(p):
 if not TEST_BUTTONS or HALF-absf(p.z)>1.7: return -1
 for i in 4:
  if absf(p.x*(-1. if p.z>0. else 1.)-BUTTON_X[i])<BUTTON_REACH: return i
 return -1

# Host side, for whichever hunter is swapped in. Pressing again restores the limb.
func press():
 var i=switch_at(ctx.origin)
 if i<0 or ctx.hp<=0: return
 if ctx.limbs.missing(ctx.lost,i):
  ctx.lost&=~(1<<i)
  ctx.wear[i]=0.
 else: ctx.limbs.sever(ctx.party.sim_id,i,Vector3.RIGHT.rotated(Vector3.UP,ctx.yaw)*(i%2*2-1))
 if ctx.limbs.finished(ctx.lost): ctx.hp=0
 ctx.sound.location_sound("panel",ctx.origin+Vector3.UP,1.3,-8.,20.)

func prompt():
 var i=switch_at(ctx.origin)
 if i<0 or ctx.hp<=0: return
 ctx.rect(441,584,398,42,ctx.INK)
 ctx.center(611,"F    "+("RESTORE " if ctx.limbs.missing(ctx.lost,i) else "REMOVE ")+ctx.limbs.NAMES[i],18,ctx.GOLD)

func box_at(p,pad=0.):
 for i in solids.size():
  if solids[i][0].grow(pad).has_point(Vector2(p.x,p.z)): return i
 return -1

# Height under a point. Below the lid of a box this is the lawn.
func height(p):
 var i=box_at(p)
 return solids[i][1] if i>=0 and p.y>=solids[i][1]-STEP else 0.

func obstruct(p,r):
 if maxf(absf(p.x),absf(p.z))>HALF-r: return true
 var q=Vector2(p.x,p.z)
 for b in solids:
  if p.y<b[1]-STEP and q.distance_squared_to(q.clamp(b[0].position,b[0].end))<maxf(r*r,.0001): return true
 return false

# Push a walking hunter out of boxes instead of halting, so corners slide and
# dropping off a lid never leaves anyone wedged against the side.
func slide(from,p,dt):
 for pass_id in 2:
  for b in solids:
   if from.y>=b[1]-STEP: continue
   var q=Vector2(p.x,p.z)
   var near=q.clamp(b[0].position,b[0].end)
   var gap=q-near
   if gap.length_squared()>=HUNTER*HUNTER: continue
   var out
   if gap.length_squared()>.000001: out=gap.normalized()*(HUNTER-gap.length())
   else:
    var c=q-b[0].get_center()
    var depth=b[0].size*.5-c.abs()
    out=Vector2((1. if c.x>=0. else -1.)*(depth.x+HUNTER),0.) if depth.x<depth.y else Vector2(0.,(1. if c.y>=0. else -1.)*(depth.y+HUNTER))
   out=out.limit_length(dt*18.)
   p.x+=out.x
   p.z+=out.y
 var edge=HALF-HUNTER-.1
 p.x=clampf(p.x,-edge,edge)
 p.z=clampf(p.z,-edge,edge)
 return p

# Host only. Hold the last frame briefly, then everyone returns to the lobby.
func settle(alive,survivor):
 if alive>1:
  closing=-1.
  return
 if closing<0.:
  closing=ctx.elapsed+CLOSE_DELAY
  verdict=ctx.pvp.title(survivor)+" WINS THE ARENA" if alive else "DRAW    /    EVERYONE IS DOWN"
  ctx.party.relay("arena_result",[verdict])
  ctx.say(verdict,CLOSE_DELAY)
 elif ctx.elapsed>=closing: ctx.party.finish(verdict)
