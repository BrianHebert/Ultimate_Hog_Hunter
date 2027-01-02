extends "res://systems/system.gd"

# One place in the low poly world. The engine (lowland.gd) runs the player, hogs,
# guns, trucks and light the same way everywhere. A map only says how the ground
# lies, what stands on it, what lives there and what the job is.
var title="MAP"
var edge=54.             # radius of the playable circle
var start=Vector3(0,0,15)
var start_yaw=.18
var camp=Vector3(4.5,0,3.5)
var camp_size=4.2
var parked=[]            # [position, heading, armored]
var herd=[]
var stroll=[]
var board=null           # [position, facing] of the test board, if there is one
var free_guns=false      # every gun and part on keys 1 to 9, nothing bought
var respawns=true        # hogs come back and so do you
var switchable=false     # J turns day into night
var dark=false
var hauling=false        # dead hogs stay, and can be carried
var home=false           # the big world you load into: lodge and hunt in one
var own_ground=false     # draws its own land and trees
var hub=false            # the lodge: no guns, menus instead of a hunt
var grass_near=620
var grass=[Color("8fae58"),Color("86a552"),Color("98b45f")]
var dirt=Color("c6a26b")
var free_look=5.         # how long the opening tip stays up
var tip="1-9   GUNS     /     TAB   PARTS"
var deck_near={}         # the same by squares of 16 m
var decks=[]             # [inverse transform, half size, floor height] you can stand on
var ladders=[]           # [foot, top] and E goes up or down
var water=[]             # [middle, radius, surface height]
var smooth=.5            # how far apart the ground is felt for its slope
var high=null            # baked height of every 2 m corner
var track=null           # baked distance to the nearest track, same corners
var half=0

func land():
 return ctx.lowland

# Big maps describe the ground with ground(p) and path(p), and bake() turns that
# into tables. Looking a height up then costs the same however rich the shape is,
# and feet land exactly on the facets you see.
func ground(_p): return 0.
func path(_p): return 99.

func bake():
 half=int(ceilf((edge+62.)*.5))+2
 var row=half*2+1
 high=PackedFloat32Array()
 track=PackedFloat32Array()
 high.resize(row*row)
 track.resize(row*row)
 smooth=1.6
 for z in row:
  for x in row:
   var p=Vector3((x-half)*2.,0,(z-half)*2.)
   var i=z*row+x
   track[i]=path(p)
   high[i]=ground(p)

func height(p):
 if high==null: return 0.
 var fx=clampf(p.x*.5+half,0.,half*2.-.001)
 var fz=clampf(p.z*.5+half,0.,half*2.-.001)
 var x=int(fx)
 var z=int(fz)
 fx-=x
 fz-=z
 var row=half*2+1
 var i=z*row+x
 var a=high[i]
 var b=high[i+1]
 var c=high[i+row+1]
 var d=high[i+row]
 # Same diagonal the drawn ground uses.
 if (x+z)%2==0: return a+(b-a)*fx+(c-b)*fz if fx>=fz else a+(c-d)*fx+(d-a)*fz
 return a+(b-a)*fx+(d-a)*fz if fx+fz<=1. else c+(d-c)*(1.-fx)+(b-c)*(1.-fz)

# Metres from the middle of the nearest track, for paint and clear ground.
func trail(p):
 if track==null: return 99.
 var fx=clampf(p.x*.5+half,0.,half*2.-.001)
 var fz=clampf(p.z*.5+half,0.,half*2.-.001)
 var x=int(fx)
 var z=int(fz)
 var row=half*2+1
 var i=z*row+x
 return lerpf(lerpf(track[i],track[i+1],fx-x),lerpf(track[i+row],track[i+row+1],fx-x),fz-z)

# Distance from p to a line of points.
func along(p,line):
 var best=1e9
 var q=Vector2(p.x,p.z)
 for i in line.size()-1: best=minf(best,Geometry2D.get_closest_point_to_segment(q,line[i],line[i+1]).distance_squared_to(q))
 return sqrt(best)

# A smooth closed or open curve through a few points.
func curve(points,closed=false):
 var out=PackedVector2Array()
 var n=points.size()
 for i in (n if closed else n-1):
  var p=[]
  for k in 4: p.append(points[posmod(i+k-1,n)] if closed else points[clampi(i+k-1,0,n-1)])
  for k in 6: out.append(p[1].cubic_interpolate(p[2],p[0],p[3],k/6.))
 out.append(points[0] if closed else points[-1])
 return out

# Shape of the drawn soil, where paving or planks lie on top of it.
func bed(p): return height(p)

func deck(p):
 var y=-INF
 for d in deck_near.get(Vector2i(floori(p.x/16.),floori(p.z/16.)),[]):
  var l=d[0]*Vector3(p.x,0,p.z)
  if absf(l.x)<d[1].x and absf(l.z)<d[1].y and p.y>deck_y(d,l)-.45: y=maxf(y,deck_y(d,l))
 return y

# A flight of stairs is a floor whose two ends, along z, lie at different heights.
func deck_y(d,l): return d[2] if d.size()<4 else lerpf(d[2],d[3],clampf(l.z/d[1].y*.5+.5,0.,1.))
func add_ramp(at,yaw,half_size,y0,y1):
 add_deck(at,yaw,half_size,y0)
 decks.back().append(y1)

func add_deck(at,yaw,half_size,y):
 var d=[Transform3D(Basis(Vector3.UP,yaw),Vector3(at.x,0,at.z)).affine_inverse(),half_size,y]
 decks.append(d)
 var far=half_size.length()
 for x in range(floori((at.x-far)/16.),floori((at.x+far)/16.)+1):
  for z in range(floori((at.z-far)/16.),floori((at.z+far)/16.)+1):
   var k=Vector2i(x,z)
   if not deck_near.has(k): deck_near[k]=[]
   deck_near[k].append(d)

# Still water with flat facets that catch the sky.
func pool(middle,radius,y):
 water.append([middle,radius,y])
 var list=[]
 var deep=Color("3f7f8c",.62)
 var pale=Color("5f9fa2",.62)
 for ring in 5:
  for i in 28:
   var q=[]
   for c in [[ring,i],[ring,i+1],[ring+1,i+1],[ring+1,i]]:
    var a=TAU*(c[1]%28)/28.+.11*(c[0]%2)
    q.append(Vector3(sin(a),0,cos(a))*radius*c[0]/5.)
   var hue=deep.lerp(pale,ring/4.+.12*sin(i*2.7+ring*4.))
   if ring>0: list.append([q[0],q[1],q[2],hue])
   list.append([q[0],q[2],q[3],hue.lightened(.03)])
 wave(list,Vector3(middle.x,y,middle.z))

# Facets on the move, for ponds and canals.
func wave(list,at):
 var n=MeshInstance3D.new()
 n.mesh=land().faces(list)
 var m=ShaderMaterial.new()
 m.shader=Shader.new()
 m.shader.code="""shader_type spatial;
render_mode cull_disabled;
varying vec3 at;
vec3 lin(vec3 c){return mix(pow((c+.055)/1.055,vec3(2.4)),c/12.92,lessThan(c,vec3(.04045)));}
void vertex(){VERTEX.y+=.03*sin(VERTEX.x*1.1+TIME*1.1)+.025*sin(VERTEX.z*1.4-TIME*.9);at=VERTEX;}
void fragment(){vec3 n=normalize(cross(dFdy(at),dFdx(at)));NORMAL=normalize((VIEW_MATRIX*vec4(n.y<0.?-n:n,0.)).xyz);
 ALBEDO=lin(COLOR.rgb);ROUGHNESS=.12;METALLIC=.15;SPECULAR=.7;
 ALPHA=mix(.8,.97,pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.));}"""
 n.material_override=m
 ctx.world.add_child(land().off(n))
 land().lights.fixed_part(n)
 n.position=at

func wet(p):
 for w in water:
  if Vector2(p.x-w[0].x,p.z-w[0].z).length()<w[1] and p.y<w[2]-.12: return w[2]-p.y
 return 0.

func track_width(): return 1.5

# Anything besides grass and track: water beds, rock, worn ground.
func tint(_m,color): return color

func open_ground(_p,_gap): return true

# ---------------------------------------------------------------- ladders

var climbing=0.          # seconds left on the way up or down
var climb_time=1.
var climb_a=Vector3.ZERO
var climb_b=Vector3.ZERO
var riding=false         # the map has the camera, like in the helicopter

func ladder():
 if climbing>0. or land().down>0. or land().puppet or land().trucks.riding() or land().trucks.bed or land().trucks.carried: return []
 for l in ladders:
  if ctx.origin.distance_to(l[0])<1.35: return [l[0],l[1]]
  if ctx.origin.distance_to(l[1])<.95: return [l[1],l[0]]
 return []

func use_ladder():
 var l=ladder()
 if l.is_empty(): return false
 if ctx.limbs.arms(ctx.lost)==0 or land().limbs.legs()==0:
  ctx.say("YOU CAN'T CLIMB LIKE THIS",1.4)
  return true
 climb_a=ctx.origin
 climb_b=l[1]
 climb_time=.5+absf(l[1].y-l[0].y)*.34
 climbing=climb_time
 land().kit.tool=""
 land().arms.loading=0.
 ctx.ads=0.
 return true

func climb(dt):
 var was=climbing
 climbing=maxf(0.,climbing-dt)
 var u=1.-climbing/climb_time
 # Up beside the rungs first, over the lip at the end. Down is the same backwards.
 var rise=climb_b.y>climb_a.y
 var side=smoothstep(.86,1.,u) if rise else smoothstep(0.,.14,u)
 var tall=smoothstep(.04,.93,u) if rise else smoothstep(.07,.97,u)
 ctx.origin=Vector3(lerpf(climb_a.x,climb_b.x,side),lerpf(climb_a.y,climb_b.y,tall),lerpf(climb_a.z,climb_b.z,side))
 ctx.speed=Vector3.ZERO
 ctx.vertical=0.
 ctx.height=lerpf(ctx.height,1.68,1.-exp(-dt*10.))
 var step=absf(climb_b.y-climb_a.y)/.42
 if int(was/climb_time*step*.5)!=int(climbing/climb_time*step*.5): ctx.sound.own("ladder")
 var in_to=((climb_b-climb_a) if rise else (climb_a-climb_b))*Vector3(1,0,1)
 if in_to.length()>.1: ctx.yaw=lerp_angle(ctx.yaw,atan2(-in_to.x,-in_to.z),1.-exp(-dt*7.))
 ctx.cam.position=ctx.origin+Vector3.UP*(ctx.height+.03*sin(tall*step*PI))+Vector3(sin(ctx.yaw),0,cos(ctx.yaw))*.1
 ctx.cam.rotation=Vector3(ctx.pitch,ctx.yaw,.025*sin(tall*step*PI*.5))
 if climbing<=0.:
  ctx.origin=climb_b
  if not rise: ctx.origin.y=maxf(climb_b.y,height(ctx.origin))

# Both mitts take turns on the rungs.
func rungs_at():
 var u=1.-climbing/climb_time
 var ahead=Vector3(-sin(ctx.yaw),0,-cos(ctx.yaw))
 var right=Vector3(cos(ctx.yaw),0,-sin(ctx.yaw))
 var step=absf(climb_b.y-climb_a.y)/.42*u
 var out=[]
 for i in 2:
  var beat=fposmod(step*.5+.5*i,1.)
  out.append(ctx.origin+ahead*.42+right*(.24 if i==0 else -.24)+Vector3.UP*(1.72-.42*beat+.1*sin(beat*PI)))
 return out

func hands():
 var inv=ctx.cam.global_transform.affine_inverse()
 var r=rungs_at()
 land().arms.grab(inv*r[0],inv*r[1],Vector3(.3,-.45,.1))
 if land().body.back>0.: land().arms.root.visible=false

# True while the map moves the camera itself.
func carry(dt):
 if climbing>0.:
  climb(dt)
  return true
 return false

func press_ladder(k):
 return k==KEY_F and use_ladder()

func hint_ladder():
 var l=ladder()
 if l: land().trucks.hint("F   CLIMB "+("UP" if l[1].y>l[0].y else "DOWN"))

# Names and spots for the field map.
func places(): return []
func left():
 var n=0
 for e in land().actors: n+=int(not e.dead and not e.person)
 return n

# ---------------------------------------------------------------- company

var versus=false         # hunter on hunter, for points
var rescue=false         # down until a friend brings you back, even where you would respawn
var pvp=false            # your rounds hit other hunters
var helping=false        # standing over somebody who is down

func wire(): return ctx.party.wire

# Where hunter number i sets out from, and which way they look.
func spawn_point(i):
 var side=Vector3(cos(start_yaw),0,-sin(start_yaw))
 return [land().slide(start+side*[0.,1.7,-1.7,3.4][i%4],.4),start_yaw]

func snapshot(): return []
func receive(_state): pass
func asked(_from,_what,_a): pass
func paid(_amount): pass
func scored(_id,_points): pass
func lost_all():
 ctx.sound.own("fail")
 ctx.menu("NOBODY LEFT STANDING    /    $%d BANKED"%ctx.earned)

func build(): pass
func stop(): pass
func porch(): return hub or home
func indoors(_p): return false
func hog_floor(p): return height(p)
func clear_air(): return 1.
func sheltered(_p): return false     # hogs leave you alone here
func pads_at(_p): return []
func trunks(_p,_far): return []
func begin(): pass
func tick(_dt): pass
func hud(): hint_ladder()
func press(k): return press_ladder(k)
func killed(_e): pass

# A map may think for its own animals, and have its own things to hit.
func mind(_e,_dt): return false
func ping(_body,_at,_s): return false

# House rules a map can bend.
func loadout(): return [ctx.data.gun,ctx.data.secondary]
func sky(): return float(dark)      # 0 day, 1 night, sunset in between
func force(_h,_s): return 1.        # how much harder the player's shots hit
func haste(): return 1.             # pack speed
func stride(): return 1.            # player's sprint
func hide(): return 1.              # share of a bite that hurts
func heat(): return 1.              # minigun heat
func mending(): return 1.           # truck repair speed
func guard(_p): return false        # a padded tire takes the bite
func notes(_o,_size): pass          # extra pages beside the field map

# Where the playable ground stops: [point just inside, way out], or nothing.
func rim(p,gap):
 var out=Vector2(p.x,p.z)
 if out.length()<=edge-gap: return []
 out=out.normalized()
 return [Vector3(out.x*(edge-gap),p.y,out.y*(edge-gap)),Vector3(out.x,0,out.y)]

# Cars that hunt you, on the one map that has them.
var moving=false         # everybody is on the road: crashes count by difference in speed
func steer_car(_t,_dt): return [0.,0.,false]
func plate(_t,_part): return 1.
func paved_at(_p): return false
func wheel_knock(_t): return 0.
func wheel_gone(_t,_i): pass
func car_gone(_t): pass
func bumped(_t,_b,_closing,_at): pass
func seated(_e,_dt): pass
func unseat(_e): return null
func gun_at_wheel(): return false
func settle(): pass            # after the cars moved, before the bullets do
func woken(_t): pass
func clear_crew(_t): pass

# What happens a few seconds after you go down. True once the map has dealt with it.
func died(): return false
