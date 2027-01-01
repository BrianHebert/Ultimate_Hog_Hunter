extends "res://systems/system.gd"

# The player's own low poly hunter. Reads and edits the same saved look as the
# lodge, so an outfit picked in either place shows up in both.
const TOPS=["Work shirt","T-shirt","Tank top","Flannel","Hunting vest","Hoodie","Puffer jacket","Hawaiian shirt","Varsity jacket","Camo jacket","Shirtless","Tactical gear"]
const BOTTOMS=["Jeans","Cargo pants","Sweatpants","Camo pants","Overalls","Waders","Shorts","Cargo shorts","Jorts","Tactical pants"]
# What each top puts on the arms in first person.
const SLEEVES=["plain","bare","bare","flannel","vest","hoodie","puffer","bare","varsity","camo","bare","tactical"]
# The black military set comes in black. Its top brings a helmet and mask along.
const BLACK=[11,9]
const EXTRA=["a63a2e","2b2f36","ece5d3","d9a236","6d5590"]
const DRESSED=["body","arm_l","arm_r","fore_l","fore_r","leg_l","leg_r","shin_l","shin_r"]
var sewn={}
var tinted={}
var paint_key=""
var figure
var open=false
var orbit=0.
var zoom=false
var visor
var spin_from=0.
var pose_time=0.
var came=[]              # where the hunter stood before stepping up to the mirror
var mix=0.

# Kept beside the shared look, whose size the co-op handshake checks.
func fit():
 if not ctx.data.has("lowfit"): ctx.data.lowfit={"top":0,"bottom":0,"top_color":ctx.data.look[0],"bottom_color":ctx.data.look[1]}
 return ctx.data.lowfit

func palette():
 return ctx.colors+EXTRA

func colors():
 var l=ctx.data.look
 var f=fit()
 var skin=Color(ctx.skins[l[2]])
 var hair=Color(ctx.HAIR[l[3]])
 return [Color.WHITE,Color(palette()[f.top_color]),Color(palette()[f.bottom_color]),skin,hair,Color(ctx.appearance.hand_paint()) if f.top!=BLACK[0] else Color("26292d"),Color(ctx.HAIR[l[7]]),hair.lerp(skin,.45)]

# Copies a mesh with its paint slots filled. The slot is the red to green ratio.
func tint(mesh,bare=false):
 var id=str(mesh.get_instance_id())+("b" if bare else "")
 if tinted.has(id): return tinted[id]
 var arrays=mesh.surface_get_arrays(0)
 var hue=arrays[Mesh.ARRAY_COLOR]
 var fill=colors()
 if bare: fill[1]=fill[3]
 var any=false
 for i in hue.size():
  var c=hue[i]
  var sum=c.r+c.g
  if c.b>.012 or sum<.15 or c.a<.02: continue
  var slot=roundi(c.r/sum*10.)
  if slot<1 or slot>7: continue
  any=true
  var shade=sum/.5
  var p=fill[slot]
  hue[i]=Color(clampf(p.r*shade,0.,1.),clampf(p.g*shade,0.,1.),clampf(p.b*shade,0.,1.),c.a)
 if not any:
  tinted[id]=mesh
  return mesh
 arrays[Mesh.ARRAY_COLOR]=hue
 var out=ArrayMesh.new()
 out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
 tinted[id]=out
 return out

func refresh():
 var key=str(ctx.data.look)+str(ctx.has_goggles())+str(fit())
 if key!=paint_key:
  paint_key=key
  tinted.clear()
  sewn.clear()

func build(parent):
 refresh()
 var e=ctx.lowland.assemble("you",parent)
 dress(e)
 return e

# One body part with the chosen top and bottom sewn into a single mesh.
func sew(name):
 if sewn.has(name): return sewn[name]
 var points=PackedVector3Array()
 var normals=PackedVector3Array()
 var hue=PackedColorArray()
 for id in ["top%d"%fit().top,"bot%d"%fit().bottom]:
  for row in land_lib(id):
   if row.name!=name: continue
   var a=tint(row.mesh).surface_get_arrays(0)
   points.append_array(a[Mesh.ARRAY_VERTEX])
   normals.append_array(a[Mesh.ARRAY_NORMAL])
   hue.append_array(a[Mesh.ARRAY_COLOR])
 sewn[name]=[ctx.lowland.build(points,normals,hue),points]
 return sewn[name]

func land_lib(id):
 return ctx.lowland.lib[id]

func dress(e):
 refresh()
 var l=ctx.data.look
 var on=ctx.has_goggles()
 var helmet=fit().top==BLACK[0]
 for row in ctx.lowland.lib.you:
  var part=e.parts[row.name]
  if row.name in DRESSED:
   var made=sew(row.name)
   part.mesh.mesh=made[0]
   part.tris=made[1]
   part.box=made[0].get_aabb()
   continue
  part.mesh.mesh=tint(row.mesh)
  # With goggles on, the hair is the copy pressed down under its own strap.
  if row.name.begins_with("cut"): part.node.visible=not helmet and not on and row.name=="cut%d"%l[4]
  elif row.name.begins_with("flat"): part.node.visible=not helmet and on and row.name=="flat%d"%l[4]
  elif row.name.begins_with("strap"): part.node.visible=not helmet and on and row.name=="strap%d"%l[4]
  elif row.name.begins_with("beard"): part.node.visible=not helmet and row.name=="beard%d"%l[5]
  elif row.name=="helmet": part.node.visible=helmet
  elif row.name=="nvg": part.node.visible=on
 # Thicker hair holds the hinge further off the forehead.
 e.parts.nvg.node.position=e.parts.helmet.rest if helmet else e.parts["strap%d"%l[4]].rest
 e.parts.nvg.rest=e.parts.nvg.node.position
 ctx.lowland.limbs.show(e)

const RAISED=2.
func hinge(e,f):
 e.parts.nvg.node.rotation.x=(1.-f)*RAISED

func start():
 open=false
 visor=ctx.lowland.mesh_in(ctx.cam,ctx.lowland.lib.visor[0].mesh)
 visor.hide()

func stop():
 open=false
 figure=null
 visor=null
 tinted.clear()
 sewn.clear()
 paint_key=""

var glass=false         # in front of the mirror in the lodge
func at_glass(): return ctx.lowland.map.hub or glass

func toggle():
 open=not open
 if at_glass():
  dress_up()
  return
 if open:
  figure=build(ctx.lowland.world_root())
  figure.root.position=ctx.origin
  figure.root.rotation.y=ctx.yaw
  # Look from whichever side has room for the camera.
  var best=-1.
  for i in 12:
   var a=ctx.yaw+PI*(i/6.)
   var way=Vector3(-sin(a),0,-cos(a))
   var from=ctx.origin+Vector3.UP*1.2
   var hit=ctx.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+way*5.,1))
   var room=from.distance_to(hit.position) if hit else 5.
   # Sunlit faces first when several sides are clear.
   var score=minf(room,3.6)+.35*way.dot(ctx.sun.global_basis.z)
   if score>best:
    best=score
    spin_from=a
  figure.root.rotation.y=spin_from
  orbit=0.
  zoom=false
  ctx.preview_zoom=false
  ctx.preview_down=false
  ctx.preview_flip=0.
  Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
 else:
  if figure: figure.root.queue_free()
  figure=null
  ctx.dragging=false
  Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
  # Everything the player wears or casts picks up the new outfit.
  ctx.lowland.wear()
 ctx.lowland.arms.root.visible=not open
 ctx.lowland.shade.root.visible=not open

# In the lodge you do this in front of the mirror.
func dress_up():
 var M=ctx.lowland.map.mirror
 if open:
  came=[ctx.cam.global_transform,ctx.cam.fov]
  mix=0.
  orbit=0.
  M.close=0.
  M.dress()
  figure=M.twin
  ctx.preview_zoom=false
  ctx.preview_down=false
  ctx.preview_flip=0.
  Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
 else:
  figure=null
  M.ragged=true
  M.twin.erase("mem")
  # Back where you were, only turned toward the glass.
  ctx.dragging=false
  Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
  ctx.lowland.wear()
 ctx.lowland.arms.root.visible=ctx.lowland.map.home and not open
 ctx.lowland.shade.root.visible=not open
 if not open: glass=false

func at_mirror(dt):
 var M=ctx.lowland.map.mirror
 mix=move_toward(mix,1.,dt*2.4)
 var u=smoothstep(0.,1.,mix)
 var spot=Transform3D(Basis(Vector3.UP,-PI*.5),M.CENTER+Vector3(-M.DEEP,.02,0))
 ctx.cam.global_transform=came[0].interpolate_with(spot,u)
 ctx.cam.fov=lerpf(came[1],70.,u)
 M.pose(orbit,pose_time)
 figure=M.twin
 ctx.preview_flip=move_toward(ctx.preview_flip,float(ctx.preview_down),dt*2.9)
 hinge(figure,smoothstep(0.,1.,ctx.preview_flip))
 M.tick(dt,true)

func click(a):
 match a[0]:
  "style": ctx.data.look[a[1]]=a[2]
  "fit": fit()[a[1]]=a[2]
  "dye":
   fit()[a[1]]=a[2]
   # The other maps know the first five colours, so keep them in step.
   if a[2]<ctx.colors.size(): ctx.data.look[0 if a[1]=="top_color" else 1]=a[2]
  "shuffle":
   var f=fit()
   f.top=randi()%TOPS.size()
   f.bottom=randi()%BOTTOMS.size()
   f.top_color=randi()%palette().size()
   f.bottom_color=randi()%palette().size()
  "military":
   var f=fit()
   f.top=BLACK[0]
   f.bottom=BLACK[1]
   orbit=0.
  "goggles":
   ctx.data.goggles=a[1]
   ctx.preview_down=false
   ctx.nv_down=false
   ctx.nv_phase=1.
  "visor_preview": ctx.preview_down=a[1]
  "zoom_hunter":
   ctx.preview_zoom=not ctx.preview_zoom
   return
  "wear":
   toggle()
   return
  _: return
 ctx.sound.own("cloth",5.)
 ctx.sound.own("ui_switch",-6.)
 if at_glass():
  ctx.lowland.map.mirror.dress()
  figure=ctx.lowland.map.mirror.twin
 else: dress(figure)
 ctx.profile.save()

# Returns true when the mouse event was used here.
func input(event):
 if not open: return false
 if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
  ctx.dragging=false
  if event.pressed:
   for b in ctx.buttons:
    if b[0].has_point(event.position):
     click(b[1])
     return true
   ctx.dragging=true
  return true
 if event is InputEventMouseMotion:
  if ctx.dragging: orbit+=event.relative.x*.011
  return true
 return event is InputEventMouseButton

func tick(dt):
 pose_time+=dt
 if at_glass():
  at_mirror(dt)
  return
 figure.root.rotation.y=spin_from+orbit
 var P=figure.parts
 var t=pose_time
 P.body.node.position=P.body.rest+Vector3(0,.006*sin(t*1.9),0)
 for s in ["l","r"]:
  var side=1. if s=="l" else -1.
  P["arm_"+s].node.rotation=Vector3(.05+.025*sin(t*1.4+side),0,side*.1)
  P["fore_"+s].node.rotation=Vector3(.2,0,0)
 P.head.node.rotation=Vector3(.02*sin(t*.8),.1*sin(t*.5),0)
 ctx.preview_flip=move_toward(ctx.preview_flip,float(ctx.preview_down),dt*2.9)
 hinge(figure,smoothstep(0.,1.,ctx.preview_flip))
 var close=ctx.preview_zoom
 var way=Vector3(-sin(spin_from),0,-cos(spin_from))
 var aim=ctx.origin+Vector3.UP*(1.68 if close else 1.02)
 ctx.cam.global_position=aim+way*(1.25 if close else 3.3)+Vector3.UP*(.04 if close else .22)
 ctx.cam.look_at(aim)
 ctx.cam.fov=42.

# Night vision keeps the shared green view, with this level's own goggles swinging in.
func night(dt):
 ctx.nv_phase=minf(1.,ctx.nv_phase+dt/ctx.nv.DURATION)
 ctx.nv.update(ctx,dt)
 visor.hide()
 if is_instance_valid(ctx.nv.view) and ctx.nv.view.visible:
  ctx.nv.view.hide()
  visor.show()
 var f=ctx.nv.amount(ctx.nv_down,ctx.nv_phase)
 visor.position=Vector3(0,.13+.06*(1.-f),-.2+.07*f)
 visor.rotation.x=(1.-f)*RAISED

# Where the left hand holds the goggles while they swing, in camera space.
func handle():
 return visor.transform*Vector3(-.165,-.125,-.03)

func reaching():
 return ctx.nv.reach(ctx.nv_phase) if ctx.has_goggles() and ctx.nv_phase<1. else 0.

# Label, arrows to flip through the styles, then a row of colours for it.
func picker(x,y,title,names,now,action,colors_list=[],shade=-1,dye=[]):
 var menu=ctx.field_menu
 menu.label(x,y,title,13,menu.MUTED)
 menu.label(x,y,"%d / %d"%[now+1,names.size()],12,menu.MUTED,244,2)
 for side in [-1,1]:
  menu.button(x if side<0 else x+204,y+8,40,37,"<" if side<0 else ">",action+[posmod(now+side,names.size())],false,false,18)
 menu.label(x+42,y+33,names[now],17,menu.PAPER,160,1)
 swatches(x,y+54,colors_list,shade,dye)

func swatches(x,y,list,now,action):
 var menu=ctx.field_menu
 for j in list.size():
  var r=Rect2(x+(j%5)*50,y+(j/5)*37,44,31)
  var c=Color(list[j])
  menu.patch(r,c,7,c.lightened(.18))
  if j==now or r.has_point(ctx.ui.get_local_mouse_position()): ctx.ui.draw_rect(r.grow(3),menu.PAPER if j==now else menu.SAGE,false,2)
  ctx.buttons.append([r,action+[j]])

func hud():
 var menu=ctx.field_menu
 var l=ctx.data.look
 var f=fit()
 menu.panel(22,84,284,540,"OUTFIT")
 menu.panel(974,84,284,540,"HUNTER")
 picker(42,154,"TOP",TOPS,f.top,["fit","top"],palette() if f.top!=BLACK[0] else [],f.top_color,["dye","top_color"])
 picker(42,310,"BOTTOM",BOTTOMS,f.bottom,["fit","bottom"],palette() if f.bottom!=BLACK[1] else [],f.bottom_color,["dye","bottom_color"])
 picker(42,466,"GLOVES",ctx.GLOVES,l[6],["style",6])
 menu.label(42,540,"SKIN",13,menu.MUTED)
 swatches(42,552,ctx.skins,l[2],["style",2])
 picker(994,154,"HAIRSTYLE",ctx.CUTS,l[4],["style",4],ctx.HAIR,l[3],["style",3])
 picker(994,276,"FACIAL HAIR",ctx.BEARDS,l[5],["style",5],ctx.HAIR,l[7],["style",7])
 menu.label(994,398,"NIGHT VISION",13,menu.MUTED)
 var worn=ctx.has_goggles()
 for i in 2: menu.button(994+i*124,406,120,37,["None","Equipped"][i],["goggles",bool(i)],worn==bool(i))
 if worn:
  menu.label(994,468,"PREVIEW    /    N IN GAME",13,menu.MUTED)
  for i in 2: menu.button(994+i*124,476,120,37,["Raised","Lowered"][i],["visor_preview",bool(i)],ctx.preview_down==bool(i))
 menu.button(994,560,244,42,"Full body" if ctx.preview_zoom else "Inspect head",["zoom_hunter"],ctx.preview_zoom,false,15)
 if f.top==BLACK[0]: menu.label(42,218,"BLACK ONLY   /   WITH HELMET",13,menu.SAGE)
 if f.bottom==BLACK[1]: menu.label(42,374,"BLACK ONLY",13,menu.SAGE)
 menu.button(330,650,190,46,"RANDOM FIT",["shuffle"])
 menu.button(535,650,210,46,"MILITARY GEAR",["military"],f.top==BLACK[0] and f.bottom==BLACK[1],false,17)
 menu.button(760,650,190,46,"DONE   /   "+("ESC" if at_glass() else "O"),["wear"],false,true,17)
 ctx.center(713,"DRAG TO ROTATE",13,ctx.MINT)
