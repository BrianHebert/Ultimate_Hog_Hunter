extends Node

# High Porch between hunts. The place itself is maps/lodge.gd on the same engine
# as every hunt. This file opens the stations: maps, guns, clothes, trucks, the
# field guide and settings. Friends join at the map table.
const PLACES=[
 ["Basics Hog Hunting",8,"Flat ground and one hog of each kind. Carry what you kill to the selling zone."],
 ["Bristle Ridge",0,"Clear 10 foragers, 3 packs and 2 Titans, then ride out by helicopter."],
 ["Night Ridge",2,"The same reserve after dark. Bring a flashlight or night vision."],
 ["Harvest Flats",3,"Endless waves, seven jobs, gun racks and perks. Leave when you like."],
 ["City Run",5,"Fight through the streets to Boar Square. Gunmen shoot back."],
 ["Getaway",7,"One long drive to town with cars on your tail. Shoot out their tires, or just outrun them."],
 ["The Yard",4,"Alone you fight a crew that keeps coming. In a lobby it is hunter on hunter."],
 ["Training Range",1,"Every gun and part, steel at 10 to 45 m, dummies and the limb board."],
 ["Test Meadow",6,"The little field where new things get tried first."]]
var g
var net
var walking=false
var intro=0.
var sheet=""
var yard=null             # true once the lodge stands
var station=""
var welcome=0.
var mix=0.                # 0 your own eyes, 1 the camera of the open station
var from:Transform3D
var from_fov=74.
var spin=Vector2(.5,.12)
var picked=0
var working=false
var editing=false
var smith
var updater
var aimed=-1            # gun on the wall under the crosshair

func setup(game):
 g=game
 net=g.party
 smith=preload("res://systems/lowbench.gd").new(g)
 updater=preload("res://updater.gd").new()
 add_child(updater)
 updater.setup(g)

func lodge():
 return g.lowland.map

# Come home. Builds the lodge if it is not standing, closes whatever is open.
func start():
 if yard==null:
  g.nv_down=false
  g.nv_phase=1.
  if is_instance_valid(g.world): g.world.queue_free()
  g.world=g.group(g)
  g.field_menu.backdrop.hide()
  if is_instance_valid(g.display): g.display.queue_free()
  g.cam.far=420.
  g.mode="hunt"
  g.cam.far=7000.
  g.lowland.build_world("world")
  yard=true
  welcome=8.
  mix=0.
 shut()

func home(): return yard!=null and g.lowland.map!=null and g.lowland.map.home
# Busy at a station: the hands are not on the gun.
func away(): return home() and (intro>0. or sheet not in ["","SETTINGS"] or mix>0.)

func shut():
 if sheet=="GUN BENCH": smith.drop()
 if sheet=="FIELD GUIDE": lodge().clear_statue()
 sheet=""
 net.show_panel(false)
 g.dragging=false
 if intro<=0.: Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func open(name):
 if g.lowland.looks.open: return
 if name in ["WARDROBE","MIRROR"]:
  g.lowland.looks.glass=true
  g.lowland.looks.toggle()
  return
 var eye=mix<=0.
 sheet=name
 if eye:
  from=g.cam.global_transform
  from_fov=g.cam.fov
 g.sound.own("page" if name in ["MAP TABLE","FIELD GUIDE"] else "ui_open")
 g.dragging=false
 net.show_panel(name=="MAP TABLE")
 if name=="GUN BENCH":
  g.page=0
  mix=0.
  smith.start(g.selected if g.selected in g.data.owned else g.data.gun,aimed>=0)
 if name=="FIELD GUIDE": g.guide_type=0
 g.lowland.running=false
 g.speed=Vector3.ZERO
 Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

# Older menu code asks for pages by number.
func panel(tab,party_panel=false,gun=-1):
 if yard==null: start()
 if gun>=0: g.selected=gun
 open("MAP TABLE" if party_panel else ["GUN BENCH","WARDROBE","SETTINGS","FIELD GUIDE"][tab])

func leave_mirror(): start()

# On the way into a hunt. The lodge comes down.
func reset():
 if sheet=="GUN BENCH": smith.drop()
 sheet=""
 walking=false
 mix=0.
 if yard==null: return
 yard=null
 g.lowland.leave()
 if is_instance_valid(g.world): g.world.queue_free()

func tick(dt):
 if g.mode=="menu" and not net.active and yard==null: start()
 if not home(): return
 intro=maxf(0.,intro-dt)
 welcome=maxf(0.,welcome-dt)
 mix=move_toward(mix,float(sheet!="" and sheet not in ["SETTINGS","GUN BENCH"]),dt*2.6)
 # Thrown about by something while you were reading.
 if sheet!="" and (g.lowland.puppet!=null or g.lowland.down>0.): shut()
 station="" if sheet!="" or intro>0. or g.lowland.looks.open else lodge().station()
 aimed=lodge().wall_pick() if sheet=="" and intro<=0. and not g.lowland.looks.open else (aimed if sheet!="" else -1)
 if aimed>=0 and sheet=="" and not lodge().hands_full(): station="GUN WALL"
 if sheet=="FIELD GUIDE":
  var L=lodge()
  L.show_statue(g.guide_type)
  L.statue.v=1.2 if g.guide_walk else 0.
  L.statue.beat+=L.statue.v*dt*[3.9,3.3,1.75][g.guide_type]
  g.lowland.animate(L.statue,dt)
  L.statue.root.rotation=Vector3(0,-.3+spin.x*2.,0)
  L.statue.root.position=Vector3(7.4,L.FLOOR+.93,4.4)

# The lodge asks this every frame. True while a station, not you, has the camera.
func camera(_dt):
 var L=lodge()
 if intro>0.:
  var t=1.-intro/3.8
  g.cam.position=Vector3(t*7.-9.,3.2+t*.5,4.*t-27.)
  g.cam.look_at(Vector3(0,3.1-.3*t,-2))
  g.cam.fov=58.-t*4.
  return true
 if sheet=="GUN BENCH":
  smith.camera(_dt)
  return true
 if mix<=0.: return sheet not in ["","SETTINGS"]
 var to:Transform3D
 var fov=46.
 match sheet:
  "MAP TABLE": to=L.TURN*Transform3D(Basis.IDENTITY,Vector3(0,3.4,1.5)).looking_at(Vector3(0,1.2,-1.05))
  "TRUCKS":
   to=L.TURN*Transform3D(Basis.IDENTITY,Vector3(18,2.7,15.5)).looking_at(Vector3(18,1.2,3.))
   fov=52.
  "FIELD GUIDE": to=L.TURN*Transform3D(Basis.IDENTITY,Vector3(-5.6,2.35,-2.7)).looking_at(Vector3(-7.4,1.72,-4.4))
  _: to=last
 last=to
 var u=smoothstep(0.,1.,mix)
 g.cam.global_transform=from.interpolate_with(to,u)
 g.cam.fov=lerpf(from_fov,fov,u)
 return true
var last:Transform3D

# ---------------------------------------------------------------- input

func input(e):
 if not home(): return false
 if e is InputEventKey and e.keycode in [KEY_F3,KEY_F11]: return false
 if intro>0.:
  if (e is InputEventKey or e is InputEventMouseButton) and e.pressed:
   intro=0.
   Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
  return true
 if g.lowland.looks.open:
  if e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_O,KEY_ESCAPE,KEY_F]: g.lowland.looks.toggle()
  return true
 if sheet!="": return sheet_input(e)
 var kit=g.lowland.kit
 if kit.map_open:
  if e is InputEventMouseButton:
   if e.pressed and e.button_index==MOUSE_BUTTON_LEFT: lodge().travel(e.position)
   elif e.pressed and e.button_index==MOUSE_BUTTON_WHEEL_UP: lodge().zoom_map(e.position,1.25)
   elif e.pressed and e.button_index==MOUSE_BUTTON_WHEEL_DOWN: lodge().zoom_map(e.position,.8)
   return true
  if e is InputEventMouseMotion:
   if e.button_mask&(MOUSE_BUTTON_MASK_RIGHT|MOUSE_BUTTON_MASK_MIDDLE): lodge().drag_map(e.relative)
   return true
  if e is InputEventKey and e.pressed and e.keycode in [KEY_EQUAL,KEY_KP_ADD,KEY_MINUS,KEY_KP_SUBTRACT]:
   lodge().zoom_map(Vector2(640,320),1.25 if e.keycode in [KEY_EQUAL,KEY_KP_ADD] else .8)
   return true
  if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ESCAPE:
   kit.map_open=false
   return true
 if e is InputEventKey and e.pressed and not e.echo:
  match e.keycode:
   KEY_ESCAPE:
    open("SETTINGS")
    return true
   KEY_F:
    if station=="": return false
    if station=="GUN WALL": reach_for(aimed)
    elif station.begins_with("SKIP TO"):
     g.sound.own("ui_switch",-2.)
     net.wire.ask("skip_time",[])
    else:
     if station=="GUN BENCH": g.selected=g.data.gun
     open(station)
    return true
   KEY_I:
    if net.peer==null or not net.hosting: return false
    if (net.internet and net.room_code!="") or (not net.internet and net.lan.size()>0):
     net.click("internet" if net.internet else "lan")
     g.say("JOIN CODE COPIED",2.)
    return true
 return false

# A gun that is yours comes off the wall. One that is not can be bought.
func reach_for(i):
 g.selected=i
 var shop=lodge().shops if lodge().shops!=null and lodge().shops.at_wall() else null
 if i in g.data.owned:
  if shop: shop.take(i)
  else: open("GUN BENCH")
 else:
  g.click(["buy_gun"],Vector2.ZERO)
  if i in g.data.owned:
   if shop: shop.take(i)
   g.say(g.guns[i][0].to_upper()+"   IS YOURS",2.)

func sheet_input(e):
 if sheet=="GUN BENCH": return smith.input(e)
 if e is InputEventKey:
  # Typing a code goes to the text box, the letter E included.
  var typing=sheet=="MAP TABLE" and net.address.visible and net.address.has_focus()
  if e.pressed and not e.echo and (e.keycode==KEY_ESCAPE or (e.keycode==KEY_F and not typing)): start()
  return not typing
 if e is InputEventMouseMotion:
  if g.dragging:
   if sheet=="SETTINGS":
    g.screens.slide(g.volume_drag if g.volume_drag is String else "sens",e.position.x)
   else:
    spin.x+=e.relative.x*.008
    spin.y=clampf(spin.y+e.relative.y*.006,-.9,.9)
   return true
  return false
 if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
  g.dragging=false
  if not e.pressed: return true
  for b in g.buttons:
   if b[0].has_point(e.position):
    act(b[1],e.position)
    return true
  if sheet=="FIELD GUIDE": g.dragging=true
  return not (sheet=="MAP TABLE" and net.address.visible)
 return false

func act(a,p):
 if a[0]=="walk_out":
  if net.peer!=null: net.click("start")
  else: g.launch()
  return
 g.click(a,p)

# ---------------------------------------------------------------- screen

func hud():
 var ui=g.field_menu
 if intro>0.:
  g.rect(0,0,1280,82,ui.DARK)
  g.rect(0,638,1280,82,ui.DARK)
  ui.mark(613,151)
  ui.label(0,263,"U L T I M A T E",30,ui.ACCENT,1280,1,true)
  ui.label(0,369,"HOG HUNTER",114,ui.PAPER,1280,1,true)
  ui.label(0,427,"H I G H    P O R C H",18,ui.PAPER,1280,1)
  ui.label(0,685,"PRESS ANY KEY TO SKIP",15,ui.MUTED,1280,1)
  g.rect(0,636,1280*(1.-intro/3.8),3,ui.ACCENT)
  g.rect(0,0,1280,720,Color(0,0,0,1.-smoothstep(0.,.42,minf(intro,3.8-intro))))
  return

# What the lodge adds to the screen while you are out in the world.
func home_hud():
 if net.peer!=null and net.hosting:
  g.rect(20,88,274,32,g.INK)
  g.txt(35,110,("JOIN CODE   %s     I   COPY"%net.room_code) if net.room_code!="" else net.message,14,g.WHITE)
 if updater.on and updater.state=="ready" and g.lowland.map.sheltered(g.origin):
  g.rect(300,20,300,34,g.INK)
  g.txt(315,43,"NEW VERSION READY   /   ESC",15,g.GOLD)
 if welcome>0.:
  g.rect(245,590,790,36,g.INK)
  g.center(614,"MAP TABLE INSIDE   /   TRUCKS IN THE GARAGE   /   SELL HOGS OUT FRONT   /   M   MAP",15,g.WHITE)
 if station=="GUN WALL": wall_hint()
 elif station!="":
  g.rect(469,527,342,48,g.INK)
  g.center(559,"F    "+(station if station!="GUN BENCH" else "PUT YOUR GUN ON THE BENCH"),20 if station!="GUN BENCH" else 17,g.GOLD)

# The update button, between the others at the bottom of the settings.
func update_box():
 var ui=g.field_menu
 var u=updater
 if u.state=="loading":
  g.rect(294,618,192,54,ui.SOFT)
  g.rect(294,618,192*clampf(u.share,0.,1.),54,Color("3f6b4a"))
  ui.label(294,651,"UPDATING  %d%%"%int(u.share*100),15,ui.PAPER,192,1)
 else: ui.button(294,618,192,54,{"ready":"UPDATE NOW","looking":"LOOKING…","done":"RESTARTING"}.get(u.state,"CHECK FOR UPDATES"),["update"],false,u.state=="ready",15)
 ui.label(0,702,u.text if u.state!="ready" or u.text!="" else "A NEW VERSION IS READY",15,ui.ACCENT if u.state in ["ready","done"] else ui.SAGE,1280,1)

func wall_hint():
 var ui=g.field_menu
 var gun=g.guns[aimed]
 var name=gun[0].to_upper()
 if aimed in g.data.owned:
  var tag="   (1)" if aimed==g.data.gun else ("   (2)" if aimed==g.data.secondary else "")
  g.rect(469,577,342,48,g.INK)
  g.center(609,"F    TAKE  "+name+tag,20,g.GOLD)
  return
 var rich=g.data.cash>=gun[1]
 ui.patch(Rect2(408,537,464,89),ui.PANEL,10,ui.RULE)
 ui.label(430,572,name,22,ui.PAPER)
 ui.label(704,572,"$%d"%gun[1],23,ui.ACCENT,145,2)
 ui.label(430,606,"F   BUY" if rich else "NEED $%d MORE"%(gun[1]-g.data.cash),17,ui.SAGE if rich else ui.MUTED)
 ui.label(655,606,"BALANCE   $%d"%g.data.cash,16,ui.MUTED,194,2)

func draw_sheet():
 match sheet:
  "MAP TABLE": map_sheet()
  "GUN BENCH": smith.hud()
  "TRUCKS": truck_sheet()
  "FIELD GUIDE": guide_sheet()
  "SETTINGS": settings_sheet()

func map_sheet():
 var ui=g.field_menu
 var edit=net.peer==null or net.hosting
 ui.panel(40,84,560,560,"CHOOSE A HUNT")
 for i in PLACES.size():
  var p=PLACES[i]
  var y=126+i*53
  if p[1]==6 and net.peer!=null: continue
  ui.button(60,y,520,47,"",["level",p[1]] if edit else ["none"],g.level_id==p[1])
  ui.label(80,y+31,p[0],19,ui.ACCENT if g.level_id==p[1] else ui.PAPER,-1,0,true)
 var now=PLACES[0]
 for p in PLACES: if p[1]==g.level_id: now=p
 ui.panel(680,390,560,254,now[0].to_upper())
 g.ui.draw_multiline_string(ui.medium,Vector2(702,466),now[2],HORIZONTAL_ALIGNMENT_LEFT,516,19,3,ui.PAPER)
 if now[1] in [0,2,3,7]:
  for j in 2: ui.button(702+j*150,516,142,40,["Classic truck","Armored truck"][j],["parked",j],int(g.armored)==j,false,15)
 net.draw()
 ui.button(702,576,150,52,"BACK   /   ESC",["porch"],false,false,15)
 if net.peer==null or net.can_launch(): ui.button(864,576,358,52,"DEPLOY" if net.peer==null or net.players.size()<2 else "START WITH %d HUNTERS"%net.players.size(),["walk_out"],false,true,20)
 else: ui.button(864,576,358,52,"A FRIEND IS JOINING" if net.hosting else "THE HOST STARTS THE HUNT",["none"],false,false,16)

func truck_sheet():
 var ui=g.field_menu
 var edit=net.peer==null or net.hosting
 ui.label(0,70,"CHOOSE YOUR TRUCK",30,ui.PAPER,1280,1,true)
 for j in 2:
  var x=170+j*500
  ui.panel(x,470,440,150,["CLASSIC","ARMORED"][j])
  ui.label(x+20,540,["Open bed and tailgate. Light and quick.","Two miniguns, plates and a ram bumper."][j],16,ui.PAPER)
  ui.button(x+20,560,400,46,"CHOSEN" if int(g.armored)==j else ("TAKE THIS ONE" if edit else "THE HOST CHOOSES"),["parked",j],int(g.armored)==j,int(g.armored)!=j and edit)
 ui.button(430,648,200,48,"BACK   /   ESC",["porch"],false,false,15)
 ui.button(650,648,260,48,"BRING MY TRUCKS HOME",["trucks_home"],false,true,15)

func guide_sheet():
 var ui=g.field_menu
 var k=g.guide_type
 ui.panel(22,100,276,330,"FIELD GUIDE")
 for i in 3: ui.button(38,160+i*60,244,52,g.TYPES[i],["kind",i],k==i)
 ui.button(38,356,244,48,"STAND STILL" if g.guide_walk else "WALK",["stride"],false,true)
 ui.panel(940,100,318,420,g.TYPES[k].to_upper())
 var row=[g.lowland.KIND.forager,g.lowland.KIND.pack,g.lowland.KIND.titan][k]
 ui.label(962,186,"HEALTH",14,ui.MUTED)
 ui.label(962,218,str(int(row[0])),26)
 ui.label(1100,186,"BOUNTY",14,ui.MUTED)
 ui.label(1100,218,"$"+str(g.payout[k]),26,ui.ACCENT)
 var notes=[["Grazes in the open and bolts","from loud noise. Suppress your","shots or get close first.","","Curious if you stand still."],["Hunts in threes. Circles, dashes","in for a bite, then breaks away.","","Take legs off to slow it down.","The head is the quick way."],["Snorts red smoke, then charges","flat out in a straight line.","Step aside and let it hit a tree:","it stands there seeing stars.","","Do not stand between it and","your truck."]][k]
 for i in notes.size(): ui.label(962,268+i*26,notes[i],16)
 ui.button(540,648,200,48,"BACK   /   ESC",["porch"],false,false,15)
 ui.label(0,630,"DRAG TO TURN",13,ui.SAGE,1280,1)

func settings_sheet():
 var ui=g.field_menu
 g.rect(0,0,1280,720,Color("0b1514c8"))
 ui.label(0,64,"SETTINGS",30,ui.PAPER,1280,1,true)
 ui.panel(80,92,538,500,"CONTROLS")
 var rows=[["W A S D","Move"],["SHIFT","Sprint"],["CTRL / C","Crouch"],["Z","Lie down, crawl"],["SPACE","Jump, vault, climb in the truck bed"],["LMB / RMB","Fire / aim"],["R","Reload"],["1 / 2","Primary / secondary"],["3 / 4","Knife / rocket launcher"],["G / B","Grenade (hold to cook) / land mine"],["M","Field map"],["N / L","Night vision / flashlight"],["F","Use, board, climb a ladder"],["Q / E","Lean left / right"],["ALT","Hold to look around"],["V","Third person"],["O","Outfit"],["H","Hold to repair the truck"],["F3 / F11","FPS counter / fullscreen"]]
 for i in rows.size():
  ui.label(104,155+i*23,rows[i][0],15,ui.SAGE)
  ui.label(240,155+i*23,rows[i][1],16)
 ui.panel(654,92,546,229,"SENSITIVITY AND SOUND")
 for i in 4:
  var y=178+i*42
  var row=[["LOOK SENSITIVITY","sens"],["VOLUME","loud"],["SURROUNDINGS","nature"],["FOOTSTEPS","volume"]][i]
  var value=[g.data.sens,g.data.loud,g.data.nature,g.data.steps][i]
  var t=value if i else (value-.2)/2.8
  ui.label(708,y-12,row[0],13,ui.MUTED)
  ui.label(1088,y+7,"%d%%"%roundi(value*100) if i else "%.2f"%value,16,ui.PAPER,78,2)
  g.rect(708,y,370,5,ui.RULE)
  g.rect(708,y,370*t,5,ui.ACCENT)
  g.rect(702+370*t,y-8,12,21,ui.PAPER)
  g.buttons.append([Rect2(688,y-17,410,38),[row[1]]])
 ui.panel(654,341,546,251,"GRAPHICS AND LEANING")
 var lights=g.lowland.lights
 for i in 5: ui.button(676+i*102,404,96,46,(lights.NAMES+["AUTO"])[i],["low_gfx",i],lights.choice()==i,false,14)
 ui.label(676,488,"Running %s at %d FPS"%[lights.NAMES[lights.step],int(Engine.get_frames_per_second())],16)
 ui.label(676,516,"AUTO lowers the light quality by itself when the game gets slow.",15,ui.MUTED)
 ui.label(676,563,"LEAN WITH Q / E",15)
 for i in 2: ui.button(880+i*154,540,144,38,["HOLD","TOGGLE"][i],["lean",i==1],bool(g.data.get("lean_toggle",false))==(i==1),false,14)
 ui.button(80,618,200,54,"PLAY WITH FRIENDS",["open_coop"])
 if updater.on: update_box()
 ui.button(1000,618,200,54,"QUIT GAME",["quit"])
 ui.button(500,618,280,54,"BACK   /   ESC",["porch"],false,true)
