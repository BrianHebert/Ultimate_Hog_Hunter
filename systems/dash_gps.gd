extends Node2D

# The viewport belongs to this truck, including when repairs rebuild the cab.
const SIZE=Vector2(480,280)
const CENTER=Vector2(240,150)
const INK=Color("102322")
var ctx
var truck
var panel
var display
var wait=0.
var heading=0.
var zoom=2.
var origin=Vector2.ZERO

func mount(game):
 ctx=game
 truck=ctx.truck
 ctx.shape(truck,Vector3(-1.439,1.46,0),Vector3(.138,.048,.32),"1c2425")
 var unit=ctx.group(truck,Vector3(-1.424,1.64,0))
 unit.name="TrailGPS"
 unit.basis=Basis(Vector3.BACK,.29)*Basis(Vector3.UP,PI*.5)
 ctx.shape(unit,Vector3.ZERO,Vector3(.546,.329,.068),"162124")
 ctx.shape(unit,Vector3(0,0,.035),Vector3(.5,.298,.009),"090f12")
 for side in [-1,1]:
  for i in 3:
   ctx.shape(unit,Vector3(.259*side,.054*(i-1),.036),Vector3(.015,.033,.013),"dc993c" if side==1 and i==2 else "465052")
 panel=SubViewport.new()
 panel.size=Vector2i(SIZE)
 panel.disable_3d=true
 panel.render_target_update_mode=SubViewport.UPDATE_DISABLED
 unit.add_child(panel)
 panel.add_child(self)
 display=MeshInstance3D.new()
 display.mesh=QuadMesh.new()
 display.mesh.size=SIZE*.001
 display.position.z=.041
 display.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 var mat=StandardMaterial3D.new()
 mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 mat.albedo_texture=panel.get_texture()
 display.material_override=mat
 unit.add_child(display)
 display.hide()

func _process(dt):
 if not is_instance_valid(truck) or not is_instance_valid(ctx.cam): return
 wait-=dt
 if wait>0.: return
 wait=.083
 display.visible=ctx.mode=="hunt" and not ctx.wrecked and ctx.cam.global_position.distance_squared_to(truck.global_position)<20.
 if not display.visible: return
 panel.render_target_update_mode=SubViewport.UPDATE_ONCE
 queue_redraw()

func flat(p):
 return Vector2(p.x,p.z)

func screen(p):
 return CENTER+(flat(p)-origin).rotated(heading)*zoom

func caption(at,text,color):
 draw_string(ThemeDB.fallback_font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,22,color)

func _draw():
 if not is_instance_valid(truck): return
 var farm=ctx.level_id==ctx.farm.LEVEL
 origin=flat(truck.global_position)
 heading=-PI*.5-flat(-truck.global_basis.x).angle()
 zoom=2.05 if farm else 2.8
 draw_rect(Rect2(Vector2.ZERO,SIZE),INK)
 draw_set_transform(CENTER-origin.rotated(heading)*zoom,heading,Vector2.ONE*zoom)
 if farm:
  var extent=Vector2(ctx.farm.SIDE,ctx.farm.EDGE)
  draw_texture_rect(ctx.farm.chart_texture(),Rect2(-extent,extent*2.),false)
  ctx.farm.roads.chart(self,Vector2.ZERO,1.)
 else:
  draw_rect(Rect2(-90,-90,180,180),Color("355348"))
  for tree in ctx.trees: draw_circle(flat(tree),1.25,Color("203d36"))
 for i in range(-320,321,40):
  draw_line(Vector2(-320,i),Vector2(320,i),Color(1,1,1,.09),.65)
  draw_line(Vector2(i,-320),Vector2(i,320),Color(1,1,1,.09),.65)
 draw_set_transform(Vector2.ZERO)
 var goal=Vector3.ZERO
 var title="RIDGE"
 if farm:
  title="FLATS"
  for p in ctx.stations.crates:
   draw_rect(Rect2(screen(p)-Vector2.ONE*6.,Vector2.ONE*12.),ctx.GOLD)
  if ctx.horde.unlocked():
   goal=ctx.horde.destination
   title="HELI LZ"
  elif ctx.crossings.needed():
   goal=ctx.crossings.target()
   title=ctx.stations.SITES[ctx.crossings.site][0].to_upper()
 for h in ctx.hogs:
  var p=screen(h.n.position)
  var color=[ctx.MINT,ctx.GOLD,ctx.RED][h.t]
  draw_circle(p,8.+h.t,INK)
  draw_circle(p,6.+h.t,color)
 for avatar in ctx.party.avatars.values():
  if avatar.visible: draw_circle(screen(avatar.global_position),7.,Color("65bcff"))
 if goal!=Vector3.ZERO:
  var v=screen(goal)-CENTER
  var limit=maxf(1.,maxf(absf(v.x)/222.,absf(v.y)/(94. if v.y<0. else 110.)))
  var pin=CENTER+v/limit
  draw_circle(pin,13.,INK)
  draw_arc(pin,9.,0.,TAU,20,ctx.MINT,5.,true)
  title+="   %dm"%roundi(flat(goal).distance_to(origin))
 draw_circle(CENTER,20.,INK)
 draw_colored_polygon(PackedVector2Array([CENTER+Vector2(0,-17),CENTER+Vector2(13,12),CENTER+Vector2(0,7),CENTER+Vector2(-13,12)]),Color.WHITE)
 draw_rect(Rect2(0,0,480,37),INK)
 caption(Vector2(13,27),title,ctx.MINT)
 caption(Vector2(272,27),"%d KM/H"%roundi(absf(ctx.cruising)*3.6),Color.WHITE)
 var north=Vector2.UP.rotated(heading)
 draw_line(Vector2(416,19),Vector2(416,19)+north*14.,ctx.GOLD,5.)
 caption(Vector2(440,27),"N",ctx.GOLD)
