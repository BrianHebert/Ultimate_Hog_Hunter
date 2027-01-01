extends Resource

# One complete lighting look for the low poly level. Open looks/low_day.tres or
# looks/low_night.tres in Godot and change anything here in the Inspector.
@export_group("Sun or moon")
@export var angle:=Vector2(-31,-50)
@export var color:=Color("ffd9a0")
@export_range(0,8,.01) var energy:=2.6
@export_range(0,4,.05) var softness:=.6
@export_range(0,4,.05) var bounce:=1.2
@export_range(0,8,.05) var shafts:=1.6
@export_range(0,1,.01) var shadow_opacity:=1.
@export_group("Sky")
@export var zenith:=Color("3f7fae")
@export var horizon:=Color("ffd49a")
@export var halo:=Color("ff9d4a")
@export_range(0,3,.01) var sky_fill:=.55
@export_range(0,1,.01) var stars:=0.
@export var cloud_lit:=Color("fff1dc")
@export var cloud_shade:=Color("b9b6cf")
@export_group("Bounce without global illumination")
@export var ground_color:=Color("b7c46a")
@export_range(0,2,.01) var ground_energy:=.3
@export_group("Air")
@export var air_color:=Color("f2cf9f")
@export_range(0,.02,.0001) var distance_haze:=.0022
@export_range(0,1,.01) var sky_in_haze:=.45
@export_range(0,.06,.0005) var volume_haze:=.006
@export var volume_color:=Color("ffe6c4")
@export_range(0,.3,.005) var ground_mist:=0.
@export_group("Lens")
@export_range(0,4,.01) var exposure:=1.
@export_range(.5,2,.01) var contrast:=1.
@export_range(0,2,.01) var saturation:=1.1
@export_range(0,2,.01) var glow:=.45
@export_group("Lamps")
@export_range(0,4,.01) var lamps:=0.
@export_range(0,4,.01) var fire:=1.
@export_range(0,8,.01) var headlights:=1.
@export_group("Night vision")
@export var tube_exposure:=1.5
@export var tube_sky:=1.
@export var tube_sun:=1.
