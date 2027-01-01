extends Node
# One authoritative host owns the simulation. Only input and lobby choices travel upstream.
const PORT=28744
const MAX_PLAYERS=4
var g
var peer:MultiplayerPeer
var hosting=false
var active=false
var panel=false
var local_id=1
var players={}
var message=""
var address=LineEdit.new()
const APP_ID="bristle-f78d0a24fce34404937c52a5f7d13ce4"
const VERSION="ridge-porch-56"
const EXTENSION="res://addons/webrtc_native/webrtc_native.gdextension"
# These only tell each player their own address. The game itself goes straight across.
const STUN=[{"urls":["stun:stun.l.google.com:19302"]},{"urls":["stun:stun1.l.google.com:19302"]},{"urls":["stun:stun.cloudflare.com:3478"]}]
var online=preload("res://addons/atyha/atyha_multiplayer.gd").new()
var internet=false
var room_code=""
var lan=[]
var lan_index=0
var secret=""
var timer=0.
var loading=false
var loaded={}
var sim_id=1            # older systems ask for this, always the local hunter
var overlay=false
var prompt=""
var leaving=false
var leave_deadline=0
var suppress_fire=false
var watching=false
var medical_camera=false
var local_rig
var wire
var avatars={}
var round_id=0
var input_age=0.
var waiting=0.
var pending={}

func _ready():
 g=get_parent()
 multiplayer.server_relay=false
 for field in [address]:
  g.ui.add_child(field)
  field.hide()
  field.add_theme_font_size_override("font_size",19)
  field.max_length=80
 address.position=Vector2(702,246)
 address.size=Vector2(300,48)
 address.placeholder_text="JOIN CODE"
 address.text_submitted.connect(func(_value): join())
 add_child(online)
 wire=preload("res://low_wire.gd").new()
 wire.name="Wire"
 add_child(wire)
 wire.setup(g,self)
 online.room_opened.connect(room_ready)
 online.join_failed.connect(join_problem)
 multiplayer.peer_connected.connect(peer_in)
 multiplayer.peer_disconnected.connect(peer_out)
 multiplayer.connected_to_server.connect(connected)
 multiplayer.connection_failed.connect(lost.bind("Connection failed. Check the invite or try another host."))
 multiplayer.server_disconnected.connect(lost.bind("Host disconnected."))

func profile():
 return [g.data.gun,g.data.secondary,g.data.kits.duplicate(true),g.data.look.duplicate(),g.has_goggles(),fit()]

func fit():
 var f=g.lowland.looks.fit()
 return [f.top,f.bottom,f.top_color,f.bottom_color]

func valid(p):
 if not p is Array or p.size()!=6 or not p[4] is bool: return false
 for v in [p[0],p[1]]:
  if not v is int or v<0 or v>=g.guns.size(): return false
 if p[0]==p[1] or not p[2] is Array or p[2].size()!=g.guns.size(): return false
 for row in p[2]:
  if not row is Array or row.size()!=g.mods.size(): return false
  for j in g.mods.size():
   if not row[j] is int or row[j]<0 or row[j]>=g.options[j].size(): return false
 if not p[3] is Array or p[3].size()!=8: return false
 var limits=[g.colors.size(),g.colors.size(),g.skins.size(),g.HAIR.size(),g.CUTS.size(),g.BEARDS.size(),g.GLOVES.size(),g.HAIR.size()]
 for j in limits.size():
  if not p[3][j] is int or p[3][j]<0 or p[3][j]>=limits[j]: return false
 if not p[5] is Array or p[5].size()!=4: return false
 var L=g.lowland.looks
 var most=[L.TOPS.size(),L.BOTTOMS.size(),L.palette().size(),L.palette().size()]
 for j in 4:
  if not p[5][j] is int or p[5][j]<0 or p[5][j]>=most[j]: return false
 return true

# The code box on the map table, there as long as you are on your own.
func show_panel(value):
 panel=false
 address.visible=value and peer==null
 if not address.visible: address.release_focus()
 g.dragging=false

func at_table(): show_panel(g.porch.sheet=="MAP TABLE")

func rtc_ready():
 if not GDExtensionManager.is_extension_loaded(EXTENSION):
  GDExtensionManager.load_extension(EXTENSION)
 if GDExtensionManager.is_extension_loaded(EXTENSION): return true
 message="Part of the game is missing. Unpack the whole folder again."
 return false

func host():
 if peer!=null or not rtc_ready(): return
 # The little test field is for one.
 if g.level_id==6: g.level_id=8
 room_code=""
 internet=true
 hosting=true
 local_id=1
 secret=""
 input_age=0.
 if online.host_game(APP_ID,{"max_players":MAX_PLAYERS,"protocol":VERSION,"ice":STUN})!=OK:
  hosting=false
  internet=false
  message="Could not open a lobby. Try again."
  return
 peer=online.peer
 players={1:[false,profile()]}
 message="Getting a join code…"
 open_home()
 at_table()

# ---------------------------------------------------------------- together in the big world

func at_home(): return g.lowland.map!=null and g.lowland.map.home

# The world you already play in opens up: friends come and go as they like.
func open_home():
 if not at_home(): return
 round_id+=1
 active=true
 loading=false
 clear_match()
 wire.open_up()

# Everybody back in the lodge, in the world of the host.
@rpc("authority","call_remote","reliable")
func come_home(reason:String,reward:int,serial:int,list:Dictionary,level:int,truck:bool,first:bool):
 if peer==null: return
 if active and not first: g.earned=reward
 round_id=serial
 players=list
 g.level_id=level
 g.armored=truck
 message="You are in. Walk around, the host picks the maps."
 move_in(reason)
 arrived.rpc_id(1,round_id)

func move_in(reason):
 active=false
 loading=false
 clear_match()
 g.porch.reset()
 g.menu(reason)
 active=true
 seed(4781+round_id)
 g.porch.start()
 wire.begin()
 show_panel(false)

func room_ready(code):
 if not hosting or not internet: return
 room_code=code
 message="Send this code to your friends."

func join_problem(error_name,reason):
 if not internet: return
 # Now and then a direct connection gets stuck half way. A fresh one usually works.
 if error_name in ["webrtc","timeout","no_answer"] and tries<3:
  var code=room_code
  peer=null
  join_room(code,tries+1)
  return
 var msg="Could not join. Check the code and try again."
 match error_name:
  "bad_code": msg="That is not a join code. It has eight letters and numbers."
  "no_room": msg="Nobody is hosting that code. Ask for a fresh one."
  "no_answer": msg="The host did not answer. Try again."
  "timeout","webrtc": msg="Your networks will not connect directly. Let another friend host."
  "no_relay": msg="Could not reach the lobby service. Check your internet."
  "rejected":
   msg="The host said no: "+reason.left(60)
   if "version" in reason: msg="You and the host have different versions. Update in the settings."
   elif "started" in reason: msg="They are in the middle of a hunt. Try again after it."
   elif "full" in reason: msg="That lobby is full."
 disconnect_session(msg)

var tries=0
func join_room(code,again=0):
 if not rtc_ready(): return
 tries=again
 online.connect_ms=20000 if again>=3 else 8000
 internet=true
 room_code=code
 secret=""
 input_age=0.
 if online.join_game(APP_ID,code,{"protocol":VERSION,"ice":STUN})!=OK:
  internet=false
  message="That is not a join code. It has eight letters and numbers."
  return
 peer=online.peer
 message="Joining "+code.left(4)+"-"+code.right(4)+"…"
 at_table()

func host_lan():
 if peer!=null: return
 var enet=ENetMultiplayerPeer.new()
 var err=enet.create_server(PORT,MAX_PLAYERS-1)
 if err!=OK:
  message="Could not open UDP 28744. Is another host running?"
  return
 peer=enet
 hosting=true
 local_id=1
 multiplayer.multiplayer_peer=peer
 secret=str(100000+Crypto.new().generate_random_bytes(4).decode_u32(0)%900000)
 players={1:[false,profile()]}
 lan.clear()
 lan_index=0
 for ip in IP.get_local_addresses():
  if ip.contains(".") and not ip.contains(":") and not ip.begins_with("127.") and not ip.begins_with("169.254."): lan.append(ip)
 message="Lobby for this local network only."
 open_home()
 at_table()

func join():
 if peer!=null: return
 var code=address.text.strip_edges().replace("-","").replace(" ","").to_upper()
 if code.length()==8:
  join_room(code)
  return
 var decoded=read_invite(address.text)
 if decoded.is_empty():
  message="Type or paste the code your friend sent you."
  return
 var ip=decoded[0]
 secret=decoded[1]
 var enet=ENetMultiplayerPeer.new()
 if enet.create_client(ip,PORT)!=OK:
  message="Could not connect."
  return
 peer=enet
 multiplayer.multiplayer_peer=peer
 message="Connecting…"
 input_age=0.
 at_table()

func connected():
 steady(1)
 local_id=multiplayer.get_unique_id()
 register_player.rpc_id(1,secret,profile())

# A long map load looks like a bad connection to ENet, which then throws away
# most position updates for a while. Keep sending them.
func steady(id):
 if peer is ENetMultiplayerPeer:
  var p=peer.get_peer(id)
  if p: p.throttle_configure(5000,32,0)

func peer_in(id):
 steady(id)
 if hosting: pending[id]=Time.get_ticks_msec()+12000

func peer_out(id):
 pending.erase(id)
 if not hosting or not players.has(id): return
 if not active and not at_home():
  players.erase(id)
  call_deferred("publish")
  return
 remove_hunter(id)
 for other in players:
  if other!=1 and other in multiplayer.get_peers(): departed.rpc_id(other,round_id,id)
 check_loaded()

@rpc("authority","call_remote","reliable")
func departed(serial,id):
 if receiving(serial): remove_hunter(id)

@rpc("any_peer","call_remote","reliable")
func request_leave(serial:int):
 var id=multiplayer.get_remote_sender_id()
 if hosting and active and serial==round_id and players.has(id) and id!=1:
  peer_out(id)
  peer.disconnect_peer(id)

func lost(reason):
 if peer==null: return
 disconnect_session("Left the match." if leaving else reason)

func disconnect_session(reason=""):
 var mine=active and hosting and at_home()
 if active and not mine: g.porch.reset()
 var was_online=internet
 internet=false
 room_code=""
 var playing=active and not mine
 active=false
 loading=false
 hosting=false
 players.clear()
 pending.clear()
 clear_match()
 if was_online: online.close()
 elif peer!=null: peer.close()
 multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()
 peer=null
 local_id=1
 message=reason
 if mine: wire.close_up()
 if playing:
  g.menu(reason)
  show_panel(false)
  g.porch.start()
 else: at_table()
 if reason!="": g.say(reason,4.)

@rpc("any_peer","call_remote","reliable")
func register_player(code:String,p:Array):
 var id=multiplayer.get_remote_sender_id()
 if not hosting or not pending.has(id): return
 pending.erase(id)
 if not at_home() or code!=secret or players.size()>=MAX_PLAYERS or not valid(p):
  peer.disconnect_peer(id)
  return
 players[id]=[false,p]
 publish()
 come_home.rpc_id(id,"",0,round_id,players,g.level_id,g.armored,true)
 g.say("A FRIEND IS JOINING",2.5)

# Clothes can change at home and out on a job, only not while a map loads.
func sharing(): return at_home() or (active and not loading)

func publish():
 if not hosting or not sharing(): return
 for id in players:
  if id!=1 and id in multiplayer.get_peers() and (internet or peer.get_peer(id).get_state()==ENetPacketPeer.STATE_CONNECTED): roster.rpc_id(id,players,g.level_id,g.armored)

@rpc("authority","call_remote","reliable")
func roster(list:Dictionary,level:int,truck:bool):
 players=list
 g.level_id=level
 g.armored=truck


func ready_up(flag):
 if not players.has(local_id) or not at_home(): return
 players[local_id]=[flag,profile()]
 if hosting: publish()
 else: set_ready.rpc_id(1,flag,profile())

@rpc("any_peer","call_remote","reliable")
func set_ready(flag:bool,p:Array):
 var id=multiplayer.get_remote_sender_id()
 if not hosting or not sharing() or not players.has(id) or not valid(p): return
 players[id]=[flag,p]
 publish()

func can_launch(): return hosting and at_home() and pending.is_empty()

# Clothes and guns changed in the lodge reach the others before the hunt.
func keep_up(dt):
 profile_in-=dt
 if profile_in>0. or not sharing() or not players.has(local_id): return
 profile_in=1.
 var p=profile()
 if p==players[local_id][1]: return
 players[local_id][1]=p
 if hosting: publish()
 else: set_ready.rpc_id(1,true,p)
var profile_in=0.

# The corner of the map table where friends come in.
func draw():
 var ui=g.field_menu
 if peer==null:
  ui.panel(680,84,560,290,"PLAY WITH FRIENDS")
  ui.button(702,140,516,56,"MAKE A LOBBY",["party","host"],false,true,20)
  ui.label(702,230,"GOT A CODE FROM A FRIEND?",14,ui.MUTED)
  ui.button(1014,246,204,48,"JOIN",["party","join"],false,false,18)
  ui.label(702,344,message,16,ui.SAGE)
  return
 var sent=hosting or players.has(local_id)
 ui.panel(680,84,560,290,"YOUR LOBBY   /   %d OF 4"%maxi(1,players.size()) if sent else "JOINING")
 if hosting and internet:
  ui.label(702,182,room_code if room_code!="" else "· · ·",38,ui.ACCENT,-1,0,true)
  if room_code!="": ui.button(1014,142,204,48,"COPY CODE",["party","internet"],false,true,17)
 elif hosting and lan.size(): ui.button(702,142,300,48,"COPY INVITE",["party","lan"],false,true,17)
 var i=0
 for id in players:
  var x=702+(i%2)*262
  var y=208+(i/2)*44
  g.rect(x,y,254,36,ui.SOFT)
  g.rect(x,y,5,36,Color(wire.tint(id)))
  ui.label(x+18,y+25,("HOST" if id==1 else "HUNTER %d"%(i+1))+("   (YOU)" if id==local_id else ""),16,ui.PAPER)
  i+=1
 ui.label(702,344,message,16,ui.SAGE,340)
 ui.button(1064,316,154,42,"LEAVE" if sent else "CANCEL",["party","leave"],false,false,15)

func click(action):
 match action:
  "host": host()
  "join": join()
  "internet":
   if hosting and internet and room_code!="":
    DisplayServer.clipboard_set(room_code)
    message="Copied. Send it to your friends."
  "lan": if lan.size(): copy_invite(lan[lan_index])
  "leave": disconnect_session()
  "start": if can_launch(): start()

func start():
 if not can_launch(): return
 round_id+=1
 peer.refuse_new_connections=true
 g.sound.own("radio")
 for id in players:
  if id!=1: begin_match.rpc_id(id,round_id,players,g.level_id,g.armored)
 setup_match()

@rpc("authority","call_remote","reliable")
func begin_match(serial:int,list:Dictionary,level:int,truck:bool):
 round_id=serial
 players=list
 g.level_id=level
 g.armored=truck
 setup_match()
 arrived.rpc_id(1,round_id)

@rpc("any_peer","call_remote","reliable")
func arrived(serial:int):
 var id=multiplayer.get_remote_sender_id()
 if not hosting or not active or serial!=round_id or not players.has(id): return
 if at_home():
  wire.welcome(id)
  return
 if not loading: return
 loaded[id]=true
 check_loaded()

func check_loaded():
 if loading and loaded.size()==players.size():
  loading=false
  for other in players:
   if other!=1: resume_match.rpc_id(other,round_id)

@rpc("authority","call_remote","reliable")
func resume_match(serial:int):
 if round_id==serial: loading=false

func finish(reason):
 if not active or not hosting or at_home(): return
 round_id+=1
 for id in players:
  players[id][0]=false
 for id in players:
  if id!=1 and id in multiplayer.get_peers(): come_home.rpc_id(id,reason,g.earned,round_id,players,g.level_id,g.armored,false)
 peer.refuse_new_connections=false
 message=reason
 move_in(reason)
 publish()

# ---------------------------------------------------------------- the match

func setup_match():
 clear_match()
 show_panel(false)
 active=true
 loading=true
 loaded={1:true}
 seed(4781+round_id)
 g.launch()
 wire.begin()
 check_loaded()

func clear_match():
 overlay=false
 leaving=false
 prompt=""
 suppress_fire=false
 waiting=0.
 loaded.clear()
 if wire: wire.clear()

func remove_hunter(id):
 wire.forget(id)
 players.erase(id)
 loaded.erase(id)
 g.say("A HUNTER LEFT",2.)
 if hosting and not at_home() and players.size()<2: finish("Everyone else left.")

func receiving(serial):
 return active and serial==round_id and multiplayer.get_remote_sender_id()==1

func tick(dt):
 keep_up(dt)
 if peer!=null and not hosting and not players.has(local_id):
  input_age+=dt
  if input_age>(55. if internet else 14.):
   disconnect_session("Could not get into that lobby. It may be full.")
   return
 if hosting and internet and room_code=="":
  input_age+=dt
  if input_age>45.:
   disconnect_session("Could not reach the lobby service. Check your internet.")
   return
 if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): suppress_fire=false
 var now=Time.get_ticks_msec()
 for id in pending.keys():
  if now>pending[id]:
   pending.erase(id)
   if peer!=null and hosting: peer.disconnect_peer(id)
 if leaving and now>leave_deadline: disconnect_session("Left the match.")
 if active and loading and hosting:
  waiting+=dt
  if waiting>60.:
   # Go without whoever never arrived.
   for id in players.keys():
    if not loaded.has(id) and id!=1: peer.disconnect_peer(id)
   waiting=0.
 wire.tick(dt)

func intercept(e):
 if overlay:
  if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ESCAPE:
   if prompt!="": prompt=""
   else: set_overlay(false)
  if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
   for b in g.buttons:
    if b[0].has_point(e.position):
     live_action(b[1][1])
     break
  return not (e is InputEventKey and e.keycode in [KEY_F3,KEY_F11])
 if at_home(): return loading
 if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ESCAPE and not g.lowland.looks.open:
  set_overlay(true)
  return true
 return loading

func busy(_id): return false
func held(_key): return false
func occupied(_kind,_side): return false
func relay(_kind,_args=[]): pass

func mouse_down(button):
 return g.porch.sheet=="" and not (at_home() and g.lowland.kit.map_open) and not overlay and not suppress_fire and not (active and loading) and Input.is_mouse_button_pressed(button)

func set_overlay(value):
 overlay=value
 prompt=""
 suppress_fire=true
 g.buttons.clear()
 Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if value else Input.MOUSE_MODE_CAPTURED

func live_button(y,label,action,accent=false):
 g.btn(446,y,388,48,label,["live",action],false,accent,17)

func draw_overlay():
 g.buttons.clear()
 g.rect(0,0,1280,720,Color("06141a88"))
 g.rect(396,176,488,369,g.INK)
 g.rect(396,176,488,4,g.MINT)
 g.center(229,"CO-OP    /    "+str(players.size())+" HUNTERS",17,g.MINT)
 if leaving:
  g.center(345,"LEAVING MATCH…",22)
  return
 if prompt!="":
  var end=prompt=="end"
  g.center(282,"END THE ROUND?" if end else "LEAVE THE MATCH?",24)
  g.center(319,"Everyone goes back to the lodge." if end else "The others will keep playing.",17)
  live_button(361,"CANCEL","cancel",true)
  live_button(426,"END FOR EVERYONE" if end else "LEAVE MATCH","confirm")
  return
 g.center(276,"MATCH IN PROGRESS",25)
 g.center(309,"The game keeps running while this menu is open.",16)
 live_button(340,"RESUME    /    ESC","resume",true)
 live_button(410,"END ROUND FOR ALL…" if hosting else "LEAVE MATCH…","end" if hosting else "leave")

func live_action(action):
 g.buttons.clear()
 match action:
  "resume": set_overlay(false)
  "cancel": prompt=""
  "leave","end": prompt=action
  "confirm":
   if hosting and prompt=="end": finish("Round ended by host.")
   elif not hosting and prompt=="leave":
    leaving=true
    leave_deadline=Time.get_ticks_msec()+1500
    request_leave.rpc_id(1,round_id)

func team_hud(): wire.hud()
func medical_hud(): pass

func make_invite(ip,code):
 var bytes=PackedByteArray([1])
 for part in ip.split("."): bytes.append(int(part))
 bytes.append_array(code.to_ascii_buffer())
 var check=0
 for b in bytes: check=(check*31+b)%251
 bytes.append(check)
 return "BR-"+Marshalls.raw_to_base64(bytes).replace("+","-").replace("/","_")

func read_invite(value):
 var text=value.strip_edges()
 if text.length()!=19 or not text.begins_with("BR-"): return []
 var raw=Marshalls.base64_to_raw(text.substr(3).replace("-","+").replace("_","/"))
 if raw.size()!=12 or raw[0]!=1: return []
 var ip="%d.%d.%d.%d"%[raw[1],raw[2],raw[3],raw[4]]
 var code=raw.slice(5,11).get_string_from_ascii()
 if not code.is_valid_int() or make_invite(ip,code)!=text: return []
 return [ip,code]

func copy_invite(ip):
 if not hosting or active: return
 var token=make_invite(ip,secret)
 DisplayServer.clipboard_set(token)
 message="Copied "+token+"   /   Share privately. The invite contains your address."




