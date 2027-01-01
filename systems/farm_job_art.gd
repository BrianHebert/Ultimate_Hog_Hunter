extends "res://systems/system.gd"

# All props use farm-local anchors. Collectibles have no permanent obstacle.
func build(at,kind):
 var rig=ctx.group(ctx.world,at)
 var anim=ctx.group(rig,Vector3.UP*1.18)
 var lamp=StandardMaterial3D.new()
 lamp.emission_enabled=true
 var part=null
 if kind=="hay":
  ctx.rod(rig,Vector3(-1,.88,0),Vector3(1,.88,0),1.82,"dbab52")
  for x in [-.63,.63]:
   ctx.rod(rig,Vector3(x,.88,0),Vector3(x+.1,.88,0),1.86,"8b6136")
 elif kind=="fruit":
  ctx.shape(rig,Vector3.UP*.52,Vector3(1.45,1.05,1.12),"996139")
  for y in [.16,.84]: ctx.shape(rig,Vector3.UP*y,Vector3(1.53,.14,1.19),"c58e54")
  for j in 12:
   var p=Vector3((j%4-1.5)*.33,1.09+.07*sin(j),(floori(j/4.)-1)*.34)
   ctx.shape(rig,p,Vector3.ONE*.39,"bc3928" if j%3 else "d68f32",1)
 else:
  ctx.farm.block(at+Vector3.UP*.56,Vector3(1.64,1.16,.93))
  ctx.shape(rig,Vector3.UP*.54,Vector3(1.64,1.14,.93),"465453")
  ctx.shape(rig,Vector3.UP*1.12,Vector3(1.78,.12,1.05),"e19d43")
  for j in 4: ctx.shape(rig,Vector3(-.35,.27+.16*j,.48),Vector3(.61,.055,.04),"24312f")
  ctx.shape(rig,Vector3(.5,.84,.48),Vector3(.31,.15,.07),"ffcf66").material_override=lamp
  if kind in ["fuel","tools"]:
   part=ctx.group(ctx.world,at+Vector3.UP*1.18)
   var wide=kind=="tools"
   ctx.shape(part,Vector3.UP*.24,Vector3(.76 if wide else .46,.48,.35),"a54531" if wide else "d35a31")
   ctx.shape(part,Vector3.UP*.31,Vector3(.77 if wide else .47,.09,.36),"453833")
   for x in [-.13,.13]: ctx.shape(part,Vector3(x,.54,0),Vector3(.07,.13,.08),"473e33")
   ctx.shape(part,Vector3.UP*.61,Vector3(.33,.06,.08),"473e33")
   if not wide: ctx.shape(part,Vector3(-.18,.5,.1),Vector3(.12,.1,.12),"443f36")
  elif kind in ["valve","brake"]:
   anim.position=Vector3(0,1.48,.65)
   ctx.rod(rig,Vector3(0,1,0),Vector3(0,1.48,.65),.31,"6d7571")
   for j in 8:
    var r=Vector3.UP.rotated(Vector3.BACK,j*PI*.25)*.58
    ctx.rod(anim,r,r.rotated(Vector3.BACK,PI*.25),.11,"ce4f34")
    if j%2==0: ctx.rod(anim,Vector3.ZERO,r,.09,"514434")
   if kind=="valve":
    ctx.rod(rig,Vector3.UP*.84,Vector3.UP*3.7,.47,"8a917c")
    ctx.rod(rig,Vector3.UP*3.56,Vector3(0,5.,-5.),.47,"8a917c")
    ctx.shape(anim,Vector3.UP*.52,Vector3(.25,.16,.17),"ffcf66").material_override=lamp
  elif kind=="hopper":
   ctx.rod(rig,Vector3.UP*1.16,Vector3.UP*1.76,1.27,"77522f")
   for x in [-.42,0.,.42]: ctx.shape(anim,Vector3(x,.67,0),Vector3(.58,.44,.75),"d7ae60",1)
  elif kind=="generator":
   ctx.rod(rig,Vector3(-.57,1,-.22),Vector3(-.57,2.06,-.22),.21,"322d2b")
   ctx.shape(rig,Vector3(.52,1.34,-.22),Vector3(.26,.32,.26),"ffcf66",1).material_override=lamp
  elif kind=="press":
   for x in [-.64,.64]: ctx.rod(rig,Vector3(x,1.,0),Vector3(x,2.24,0),.15,"746754")
   ctx.shape(rig,Vector3.UP*2.2,Vector3(1.55,.19,.43),"b65137")
   ctx.shape(anim,Vector3.UP*.48,Vector3(1.01,.23,.48),"485657")
   ctx.shape(rig,Vector3.UP*1.37,Vector3(.72,.34,.4),"a54531")
  elif kind=="antenna":
   ctx.rod(anim,Vector3.ZERO,Vector3.UP*5.4,.14,"dcd7bb")
   for y in [4.2,4.8,5.4]: ctx.shape(anim,Vector3.UP*y,Vector3(2,.09,.1),"dbd7be")
   ctx.shape(anim,Vector3.UP*5.5,Vector3.ONE*.22,"ffcf66",1).material_override=lamp
  elif kind=="radio":
   ctx.shape(rig,Vector3.UP*1.47,Vector3(1.38,.54,.75),"262e31")
   ctx.shape(anim,Vector3(0,.29,.39),Vector3(1.1,.27,.06),"ffcf66").material_override=lamp
  if kind in ["radio","hopper"]:
   for k in 16:
    var q=at+Vector3.RIGHT.rotated(Vector3.UP,k*PI/8.)*5.
    ctx.shape(rig,ctx.farm.anchor(q.x,q.z)-at+Vector3.UP*.09,Vector3(.26,.19,.26),"ffcf66").material_override=lamp
 return {"rig":rig,"anim":anim,"lamp":lamp,"part":part,"kind":kind}

func pose(prop,t,current):
 var tint=Color("5ee4ac") if t>=1. else Color("ffb83e") if current else Color("453b32")
 if prop.lamp.emission!=tint:
  prop.lamp.emission=tint
  prop.lamp.albedo_color=tint
 match prop.kind:
  "fruit","hay": prop.rig.visible=t<1.
  "antenna": prop.anim.rotation.z=(1.-t)*1.25
  "valve","brake": prop.anim.rotation.z=t*TAU*1.85
  "press": prop.anim.position.y=1.18+.42*absf(cos(t*PI*4.))
  "hopper": prop.anim.position.y=1.18-t*.55
