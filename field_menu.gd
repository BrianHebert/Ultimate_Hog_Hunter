extends RefCounted

const DARK=Color("192421")
const PANEL=Color("20302df9")
const SOFT=Color("2e413b")
const RULE=Color("516456")
const ACCENT=Color("f8b96c")
const PAPER=Color("fff1d7")
const MUTED=Color("c6c9b6")
const SAGE=Color("c5e4af")
var g
var backdrop
var heavy=SystemFont.new()
var medium=SystemFont.new()

func setup(game):
 g=weakref(game)
 heavy.font_names=PackedStringArray(["Impact","Bahnschrift","Arial"])
 heavy.font_weight=800
 medium.font_names=PackedStringArray(["Bahnschrift","Segoe UI","Arial"])
 medium.font_weight=600
 backdrop=MeshInstance3D.new()
 backdrop.mesh=QuadMesh.new()
 backdrop.mesh.size=Vector2(13.67,7.68)
 backdrop.position.z=-8.58
 backdrop.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 var img=Image.new()
 img.load_svg_from_string(FileAccess.get_file_as_string("res://menu_ridge.svg"))
 var mat=StandardMaterial3D.new()
 mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 mat.albedo_texture=ImageTexture.create_from_image(img)
 backdrop.material_override=mat
 game.add_child(backdrop)
func label(x,y,s,size=15,c=PAPER,w=-1,align=0,bold=false):
 var ui=g.get_ref().ui
 ui.draw_string(heavy if bold else medium,Vector2(x,y),str(s),align,w,size,c)

func mark(x,y):
 var game=g.get_ref()
 var pts=PackedVector2Array()
 for p in [Vector2(0,12),Vector2(14,16),Vector2(26,10),Vector2(40,16),Vector2(54,12),Vector2(45,25),Vector2(47,34),Vector2(35,47),Vector2(31,39),Vector2(36,29),Vector2(29,31),Vector2(27,36),Vector2(25,31),Vector2(17,29),Vector2(22,39),Vector2(18,47),Vector2(7,34),Vector2(9,25)]:
  pts.append(Vector2(x,y)+p)
 game.ui.draw_colored_polygon(pts,ACCENT)
 for d in [-1,1]:
  var a=Vector2(x+27,y)
  game.ui.draw_colored_polygon(PackedVector2Array([a+Vector2(10*d,23),a+Vector2(17*d,21),a+Vector2(13*d,26)]),DARK)
  game.ui.draw_colored_polygon(PackedVector2Array([a+Vector2(5*d,49),a+Vector2(19*d,44),a+Vector2(25*d,34),a+Vector2(22*d,46),a+Vector2(9*d,54)]),PAPER)
 game.rect(x+21,y+41,12,6,ACCENT)
 for k in [23,29]: game.rect(x+k,y+42,2,3,DARK)

func brand(x,y):
 mark(x,y)
 label(x+65,y+21,"U L T I M A T E",13,ACCENT)
 label(x+64,y+50,"HOG HUNTER",29,PAPER,-1,0,true)

var patches={}
func patch(r,fill,rounding,edge):
 var key=[fill,rounding,edge]
 if not patches.has(key):
  var style=StyleBoxFlat.new()
  style.bg_color=fill
  style.set_corner_radius_all(rounding)
  style.corner_detail=3
  style.border_color=edge
  style.set_border_width_all(1)
  patches[key]=style
 g.get_ref().ui.draw_style_box(patches[key],r)

func button(x,y,w,h,s,a,on=false,hot=false,size=16):
 var game=g.get_ref()
 var r=Rect2(x,y,w,h)
 game.buttons.append([r,a])
 var over=r.has_point(game.ui.get_local_mouse_position())
 if a[0]=="page":
  if over: game.rect(x,y,w,h,SOFT)
  if on: game.rect(x+10,y+h-4,w-20,4,ACCENT)
  label(x,y+h*.5+6,s,size,ACCENT if on else (PAPER if over else MUTED),w,1)
  return
 var fill=Color("ffc47a") if hot and over else (ACCENT if hot else (Color("3c5145") if over else (Color("405d47") if on else SOFT)))
 patch(r,fill,6,PAPER if over else (SAGE if on and not hot else fill.lightened(.065)))
 label(x,y+h*.5+size*.34,s,size,DARK if hot else (SAGE if on else PAPER),w,1,hot and size>=19)

func panel(x,y,w,h,title):
 var game=g.get_ref()
 patch(Rect2(x,y,w,h),PANEL,12,RULE)
 game.ui.draw_line(Vector2(x+14,y+43),Vector2(x+59,y+43),ACCENT,3.)
 for j in 3:
  game.ui.draw_line(Vector2(x+w-44+8*j,y+25),Vector2(x+w-39+8*j,y+17),ACCENT,3.)
 label(x+18,y+27,title,16)
 game.rect(x+16,y+43,w-32,1,RULE)

func header(game):
 game.rect(0,0,1280,79,DARK)
 brand(22,7)
 label(300,49,["GUN WALL","HUNTER","SETTINGS","FIELD GUIDE"][game.page],24,PAPER,680,1,true)
 button(1040,16,214,47,"BACK TO LODGE    /    ESC",["porch"],false,true,15)
 game.rect(0,617,1280,103,DARK)
 if game.page==2:
  button(25,637,225,60,"PLAY WITH FRIENDS",["open_coop"])
  button(1030,637,225,60,"QUIT GAME",["quit"])
  label(260,675,"High Porch     /     E to interact with lodge stations",17,MUTED,760,1)
  return
 if game.page==3:
  label(0,672,"HIGH PORCH     /     WILDLIFE COLLECTION",17,SAGE,1280,1)
  return
 label(34,667,"LOADOUT",14,MUTED)
 label(34,692,"Select a slot, then equip this weapon.",16,PAPER)
 for i in 2:
  var x=365+i*184
  button(x,636,176,64,"PRIMARY" if i==0 else "SECONDARY",["wall_slot",i],game.edit_slot==i)
 label(738,675,"$"+str(game.data.cash),21,ACCENT,208,1)
 if game.selected not in game.data.owned:
  button(961,636,294,64,"BUY & EQUIP    $%d"%game.guns[game.selected][1],["buy"],false,true,21)
 elif game.selected!=[game.data.gun,game.data.secondary][game.edit_slot]:
  button(961,636,294,64,"EQUIP",["gun",game.selected],false,true,21)
 else: button(961,636,294,64,"DONE",["porch"],false,true,21)


func bench(game):
 if game.party.panel:
  game.party.draw()
  return
 header(game)
 if game.page==2:
  controls(game)
  return
 panel(22,100,276,496,["LOADOUT","HUNTER","","SPECIES"][game.page])
 panel(982,100,276,496,["ATTACHMENTS","FIELD KIT","","FIELD NOTES"][game.page])
 if game.page==1:
  hunter(game)
  return
 if game.page==3:
  guide(game)
  return
 var gun=game.guns[game.selected]
 for i in 2:
  var id=[game.data.gun,game.data.secondary][i]
  var y=186+i*100
  label(42,y,"PRIMARY" if i==0 else "SECONDARY",14,SAGE)
  label(42,y+32,game.guns[id][0],19,PAPER)
 label(42,400,"SELECTED WEAPON",14,SAGE)
 label(42,433,gun[0],19,ACCENT)
 label(42,466,"Owned" if game.selected in game.data.owned else "Purchase to customize",16,MUTED)
 attachments(game)
 weapon_info(game,gun)

func attachments(game):
 var y=91
 for i in game.mods.size():
  if i==1 and game.fixed_part(i): continue
  y+=72
  label(998,y,["LASER","GRIP","SUPPRESSOR","OPTIC","MAGAZINE","FLASHLIGHT    [ L ]"][i],13,MUTED)
  if game.fixed_part(i):
   label(999,y+29,"Built in    /    "+game.options[i][game.kit()[i]] if game.kit()[i] else "Unavailable",15,MUTED)
   continue
  var width=248./game.options[i].size()
  for j in game.options[i].size():
   var own=j==0 or "%d-%d-%d"%[game.selected,i,j] in game.data.parts
   var x=998+j*width
   button(x,y+8,width-4,42,"",["part",i,j],game.kit()[i]==j)
   label(x,y+(35 if own else 26),game.options[i][j],14,SAGE if game.kit()[i]==j else PAPER,width-4,1)
   if not own: label(x,y+43,"$"+str(game.prices[i][j]) if game.prices[i][j] else "FREE",12,ACCENT,width-4,1)
 
func weapon_info(game,gun):
 label(315,147,gun[0].to_upper(),40,PAPER,650,1,true)
 label(315,175,game.ACTIONS[game.selected]+"     /     "+game.cartridge_name().to_upper(),15,PAPER,650,1)
 game.rect(546,481,188,27,Color("192421ca"))
 label(546,500,"‹    DRAG TO ROTATE    ›",13,PAPER,188,1)
 patch(Rect2(318,513,644,83),PANEL,10,RULE)
 var values=[("8 × " if game.selected in [6,7] else "")+str(gun[2]),str(gun[5])+" m/s",str(game.cap()),"%.1f°"%(game.recoil.TABLE[game.selected].up*(1.-game.recoil.GRIP_UP*game.kit()[1]))]
 for j in 4:
  var x=318+j*161
  if j: game.rect(x,530,1,49,RULE)
  label(x,540,["DAMAGE","VELOCITY","CAPACITY","RECOIL"][j],13,MUTED,161,1)
  label(x,576,values[j],25,PAPER,161,1,true)


func hunter(game):
 for i in 5:
  var key=7 if i==4 else i
  var y=169+i*87
  label(42,y,["SHIRT","JEANS","SKIN","HAIR COLOR","FACIAL HAIR COLOR"][i],14,MUTED)
  var pal=game.skins if i==2 else (game.HAIR if i>=3 else game.colors)
  for j in pal.size():
   var r=Rect2(42+j*49,y+12,39,39)
   patch(r,Color(pal[j]),7,Color(pal[j]).lightened(.18))
   if j==game.data.look[key] or r.has_point(game.ui.get_local_mouse_position()):
    game.ui.draw_rect(r.grow(3),PAPER,false,2)
   game.buttons.append([r,["style",key,j]])
 for j in 3:
  var items=[game.CUTS,game.BEARDS,game.GLOVES][j]
  var idx=game.data.look[4+j]
  var y=171+j*76
  label(1000,y,["HAIRSTYLE","FACIAL HAIR","GLOVES"][j],13,MUTED)
  for side in [-1,1]:
   button(1000 if side<0 else 1198,y+8,40,37,"<" if side<0 else ">",["style",4+j,posmod(idx+side,items.size())],false,false,18)
  label(1042,y+33,items[idx],16,PAPER,154,1)
  if j==2: game.rect(1052,y+42,136,4,Color(game.hand_paint()))
 label(1000,400,"NIGHT VISION",13,MUTED)
 var worn=game.has_goggles()
 for i in 2:
  button(1000+i*122,408,116,37,["None","Equipped"][i],["goggles",bool(i)],worn==bool(i))
 if worn:
  label(1000,469,"PREVIEW    /    N IN GAME",13,MUTED)
  for i in 2:
   button(1000+i*122,477,116,37,["Raised","Lowered"][i],["visor_preview",bool(i)],game.preview_down==bool(i))

 else:
  label(1000,475,"Night vision is unavailable",15,MUTED)
  label(1000,498,"without goggles equipped.",15,MUTED)
 button(1000,537,238,40,"Full body" if game.preview_zoom else "Inspect head",["zoom_hunter"],game.preview_zoom,false,15)


func guide(game):
 var k=game.guide_type
 for i in 3:
  button(38,164+i*65,244,56,game.TYPES[i],["species",i],k==i)
 button(38,530,244,48,"STOP WALK" if game.guide_walk else "WALK CYCLE",["stride"],false,true)
 label(1002,206,game.TYPES[k].to_upper(),29,PAPER,-1,0,true)
 label(1002,266,"HEALTH",14,MUTED)
 label(1002,301,[70,210,game.TITAN_HP][k],26)
 label(1002,360,"BOUNTY",14,MUTED)
 label(1002,395,"$"+str(game.payout[k]),26,ACCENT)
 label(1002,470,["Scatters at loud sounds.","Charges within 19 m.","Hunts within 52 m."][k],16)
 label(1002,548,"Drag to rotate the model.",15,SAGE)

func controls(game):
 panel(80,100,538,496,"FIELD CONTROLS")
 var keys=["W A S D","SHIFT","C / CTRL","SPACE","LMB / RMB","R","1 / 2","3 / 4","G / B","M","N / L","E","SPACE / V","F / Q","ESC","F3 / F11"]
 var acts=["Move","Sprint","Crouch for silent steps","Jump","Fire / aim","Reload","Primary / secondary","Knife / RPG","Hold to cook grenade / plant mine","Wildlife GPS","Night vision / flashlight","Seat, tailgate, pick up or refit a wheel","Vault, brake or drift / camera","Take driver seat / drop wheel","Open pause menu","FPS counter / fullscreen"]
 for i in keys.size():
  label(104,170+i*27,keys[i],15,SAGE)
  label(260,170+i*27,acts[i],16)
 panel(654,100,546,229,"SETTINGS")
 for i in 4:
  var y=184+i*42
  var row=[["LOOK SENSITIVITY","sens"],["VOLUME","loud"],["SURROUNDINGS","nature"],["FOOTSTEPS","volume"]][i]
  var value=[game.data.sens,game.data.loud,game.data.nature,game.data.steps][i]
  var t=value if i else (value-.2)/2.8
  label(708,y-12,row[0],13,MUTED)
  label(1088,y+7,"%d%%"%roundi(value*100) if i else "%.2f"%value,16,PAPER,78,2)
  game.rect(708,y,370,5,RULE)
  game.rect(708,y,370*t,5,ACCENT)
  game.rect(702+370*t,y-8,12,21,PAPER)
  game.buttons.append([Rect2(688,y-17,410,38),[row[1]]])
 panel(654,349,546,247,"HUNTING TIPS")
 for i in 3:
  label(682+i*171,426,game.TYPES[i],16,MUTED)
  label(682+i*171,456,"+$"+str(game.payout[i]),21,ACCENT)
 label(682,498,"Crouch and suppress shots to avoid scattering foragers.",16)
 label(682,524,"Lead moving targets and aim high at range.",16)
 label(682,550,"Headshots deal 1.8× damage or 1.32× against Titans.",16)
 label(682,576,"A red light means a mine is armed. Shoot it to detonate.",16,SAGE)
