extends Node3D

# Shared fields remain on Ridge for save, RPC and per-player state compatibility.
# Entry radius and maximum overlapping wound radius, in the model's coordinates.
const CARTRIDGES={
 "9mm":[0.029,0.047],
 "9mm Subsonic":[0.026,0.043],
 ".44 Magnum":[0.159,0.204],
 "5.56 NATO":[0.112,0.15],
 "7.62×39":[0.138,0.18],
 ".308 Win":[0.279,0.339],
 ".338 Lapua":[0.343,0.403],
 "7.62 NATO":[0.208,0.25],
 "12 ga Buckshot":[0.049,0.086],
 ".22 LR":[0.043,0.067]
}
# Collaterals: share of damage left after a round goes through one person, and how
# many bodies it can pass before it stops.
const PIERCE={
 "9mm":[.4,1],
 "9mm Subsonic":[.3,1],
 ".44 Magnum":[.6,2],
 "5.56 NATO":[.55,2],
 "7.62×39":[.6,2],
 ".308 Win":[.72,3],
 ".338 Lapua":[.82,5],
 "7.62 NATO":[.68,3],
 "12 ga Buckshot":[.35,1],
 ".22 LR":[.25,1]
}
const guns=[
 ["Beretta 92",0,38,15,.18,125,.042,1.45,"30383e","9mm"],
 ["Magnum .44",420,98,6,.39,155,.085,2.25,"9ba3a5",".44 Magnum"],
 ["AK-47",720,62,30,.113,235,.055,2.12,"9d522a","7.62×39"],
 ["SCAR-H",1320,79,20,.118,260,.063,2.18,"b19765","7.62 NATO"],
 ["M14",1150,115,20,.265,271,.059,2.1,"85502f","7.62 NATO"],
 ["Hunting Rifle",1680,215,5,.88,350,.098,4.15,"70432d",".338 Lapua"],
 ["Double Barrel",0,23,2,.24,142,.112,2.25,"94512b","12 ga Buckshot"],
 ["Pump Action",940,26,6,.64,156,.093,4.8,"40484a","12 ga Buckshot"],
 ["Bison LMG",1840,86,75,.097,265,.061,3.65,"66734d",".308 Win"]]
const ACTIONS=["SEMI-AUTO PISTOL","REVOLVER","AUTOMATIC","AUTOMATIC","SEMI-AUTO","BOLT ACTION","BREAK ACTION","PUMP ACTION","BELT-FED LMG"]
const mods=["Laser rail","Grip","Muzzle can","Optic","Magazine","Flashlight   /   L"]
const options=[["Bare","Red","Green"],["Stock","Rubber","Match"],["Open","Quiet"],["Iron","Reflex","4x"],["Stock","+50%"],["Bare","Flood","Spot"]]
const prices=[[0,80,150],[0,120,230],[0,240],[0,140,340],[0,210],[0,0,110]]
const colors=["587765","bf7049","60849b","cfb689","414854"]
const skins=["efb792","c68661","87533e","583529"]

# Profile, loadout and consumables
var data={"arsenal":2,"cash":0,"gun":0,"secondary":6,"owned":[0,6],"parts":[],"kits":[],"look":[0,4,1,0],"sens":1.0}
var page=0
var edit_slot=0
var slot=0
var magazines=[0,0]
var grenades=3
var mines=2
var rockets=2
var rpg_loading=false
var ordnance=[]
var switch_time=0.
var swing=0.
var utility_cd=0.

# Damage, bodies and physics
var tissue_shader=Shader.new()
var wound_shader=Shader.new()
var bruise_shader=Shader.new()
var interior_shader=Shader.new()
var bodies=[]
var debris=[]
var tree_cells={}
var puppet=null
var segments=[]
var chest=null
var airborne=0.
var saved_motion=[]
var mine_count=0
var blood_pools=[]
var extraction_delay=0.
const CENTER=Vector3(0,.58,0)
const CRANIUM=Vector3(0,.666,-.622)

# View and equipment nodes
var selected=0
var mode="menu"
var cam=Camera3D.new()
var nv=preload("res://night_vision.gd").new()
var nv_down=false
var nv_phase=1.
var field_menu=preload("res://field_menu.gd").new()
var ui=Control.new()
var world
var display
var weapon
var slider
var clip
var support
var laser
var beam
var spot
var flash
var barrel
var optic
var rotor

# Player movement and action timers
var origin=Vector3.ZERO
var clock=0.0
var elapsed=0.0
var pitch=0.0
var yaw=0.0
var speed=Vector3.ZERO
var vertical=0.0
var height=1.68
var stride=0.0
var ads=0.0
# View recoil on top of pitch and yaw, and spread built up by firing. See recoil.gd.
var kick=0.0
var kick_yaw=0.
var gun_heat=0.
var cd=0.0
var reload_time=0.0
var ammo=0
var cartridges=[0,0]
var run_guns=[0,6]
var spent_points=0
var refills={}
var hp=100.0
var hurt=0.0
# Lost limb bitmask, damage per limb and one-handed aim spread. See limbs.gd.
var lost=0
var wear=[0.,0.,0.,0.,0.]
var bloom=0.
var gps=false
var lift=0.0
var mark=0.0
var note=""
var ttl=0.0
var earned=0

# World collections, UI and resources
var hogs=[]
var trees=[]
var rounds=[]
var fx=[]
var buttons=[]
var sounds={}
var mats={}
var dragging=false
var hunter_angle=0.0
var angle=0.0
var sun=DirectionalLight3D.new()
var env=Environment.new()
var rng=RandomNumberGenerator.new()
const GOLD=Color("ffb447")
const INK=Color("101b20")
const DIM=Color("a5b9ba")
const WHITE=Color("f4f3e9")
const MINT=Color("82dfbe")
const RED=Color("ff6953")

# Wildlife tuning
const TYPES=["Forager","Pack Hunter","Titan"]
const TITAN_HP=5600
const TITAN_STUN=2.3
const TITAN_SPEED=19.
const payout=[55,105,275]

# Connected systems and customization
var porch=preload("res://porch_session.gd").new()
var party=preload("res://party.gd").new()
const Craft=preload("res://craft.gd")
var primitive_cache=[{},{},{},{}]
const HAIR=["dfcdaa","754733","3a2828","b96339","706969"]
var tumble=preload("res://tumble_rig.gd").new()
const CUTS=["Classic","Crew cut","Long","Mohawk","Bald","French crop","Side part","Quiff","Curl fade","Loose curls","Afro","Tapered Afro","High top","Brush back"]
const BEARDS=["Horseshoe","Clean shave","Mustache","Goatee","Full beard"]
const GLOVES=["Bare","Black","Olive","Coyote","Slate","Orange"]
var preview_down=false
var preview_zoom=false
var preview_flip=0.
var boar_factory=preload("res://boars.gd").new()
var tracer_segments=[]

# Reload state
var pump_missing=0
var rifle_missing=0
var twin_missing=0
# Bit 0 is the left barrel, bit 1 the right. Neither bit set means empty.
var twin_live=3
var twin_spent=0
var twin_initial=3
var twin_hulls=0
var twin_stop=-1.
const TWIN_CLOSE=.215
# Low (6-ammo) chambers are either spent or empty. Reload fills highest first.
var magnum_empty=[0,0]
var magnum_start_empty=0
var magnum_missing=0
var magnum_stop=-1.
const MAGNUM_CLOSE=.235
const MAGNUM_OPEN=.64
const MAGNUM_ROUND=.51
const MAGNUM_SEAT=.72
var pickup

# Audio, frame counter and guide
var last_step=[-1,-1,-1]
var volume_drag=false
var foley_rng=RandomNumberGenerator.new()
var show_fps=false
var frame_start=0
var frame_window=0
var frame_count=0
var fps_value=0
var peak_us=0
var peak_until=0
var guide_type=0
var guide_walk=false

# Vehicle motion and seats
# Classic uses local -X forward, +Z on the driver's side.
var truck
var truck_body
var gate
var gate_open=false
var wheels=[]
var steering
var engine
var seat=0
var damage_rig
var cruising=0.
var slide_speed=0.
var spin_rate=0.
var truck_air=false
var overturned=false
var tumble_truck:RigidBody3D
const TRUCK_CENTER=Vector3(.14,1.02,0.)
var impact_spring=Vector2.ZERO
var impact_rate=Vector2.ZERO
var impact_cd=0.
var turn_input=0.
var heading=0.
var chase=false
var in_bed=false
var climb=0.
var climb_start
var climb_end
var going_up=false
const DECK=1.016
const SPAN=1.28
# Wheel assemblies are persistent world objects, outside the timed debris pool.
var loose_wheels={}
var carried=-1
var hubs=[]
var bullet_marks=[]
const CARCASS_TIME=4.0

# Level and lighting
var level_id=0
var lamp_on=false
var field_lamp:SpotLight3D
# Surface lighting only. A broad near field surrounds the central hotspot.
# Layer 1 is scenery. Each viewport reserves layers 2–5 for its four hunters.
const LOCAL_HUNTER_LAYER=2

# Range actors
var practice=false
var dummy
var range_actors=[]
var target_zones=[]
var range_hits=0

# Ambience and avatar animation
var breeze=AudioStreamPlayer.new()
var field_duck=0.
var last_report=-5.
var field_rng=RandomNumberGenerator.new()
var avatar
var reach
var crossing=0.
var cab_side=1
var gait=Vector3.ZERO
var landing=0.
var view_state=-1
const SEAT_TOP=.994
const SEATED_Y=SEAT_TOP+.206
const ENTRY_DURATION=1.94
var exiting=false
var exit_length=0.
var bailing=false
var closing_side=0
var closing_time=0.
var entry_time=0.
var entry_start=Vector3.ZERO
var hinges={}
var handles={}
var hinge_wear={}
var open_entry=false
const BODY_LIMIT=3.06
var settle=0.
var wrecked=false
var repair_time=0.
var exhaust_cloud=[]
var puff_wait=0.

# Armored truck and mounted guns
var armored=true
var mounts={}
var gun_side=0
var traverse=0.
var elevation=0.
const BELT=150
const FEED_SECONDS=2.4
var rotary_wait=0.
var guard_plate
var feeding=0
var mounting=0.
var approach=Transform3D.IDENTITY
var rail_arms
var palms=[]
var fresh_belt
const UPPER_ARM=.365
const FOREARM=.355

# Movement and throwable timing
const JUMP_SPEED=6.1
const PLAYER_GRAVITY=18.
const FRAG_DURATION=1.05
const FRAG_PIN=.448*FRAG_DURATION
const FRAG_HOLD=.57*FRAG_DURATION
var frag_age=0.
const MINE_DURATION=1.34
var charge_kind=""
var charge_time=0.
var charge_target=Vector3.ZERO
var charge_released=false
var charge_view
