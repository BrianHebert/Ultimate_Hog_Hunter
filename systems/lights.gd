extends "res://systems/system.gd"

# Day/night environment, sky, flashlights, muzzle light and bloom.

var halo_shader:Shader

func set_light_cycle(night,studio):
 ctx.sun.light_specular=1.
 var volume=not studio and RenderingServer.get_current_rendering_method()=="forward_plus"
 ctx.env.volumetric_fog_enabled=volume
 ctx.env.ssao_enabled=volume
 if volume:
  ctx.env.ssao_radius=.72
  ctx.env.ssao_intensity=1.45
  ctx.env.ssao_light_affect=.18
  ctx.env.volumetric_fog_density=.0023 if night else .00135
  ctx.env.volumetric_fog_length=66.
  ctx.env.volumetric_fog_detail_spread=2.
  ctx.env.volumetric_fog_sky_affect=0.
  ctx.env.volumetric_fog_ambient_inject=.08
  ctx.env.volumetric_fog_anisotropy=.32
  ctx.env.volumetric_fog_temporal_reprojection_enabled=false
  ctx.env.volumetric_fog_albedo=Color("bacedc" if night else "eee6d8")
  ctx.sun.light_volumetric_fog_energy=.7
  ctx.sun.light_angular_distance=.32
  ctx.sun.shadow_blur=1.15
 # Blend moon cascades and fade silhouettes before distant trees alias.
 ctx.sun.directional_shadow_blend_splits=night
 ctx.sun.directional_shadow_max_distance=48. if night else 65.
 ctx.sun.directional_shadow_fade_start=.54 if night else .8
 ctx.sun.shadow_opacity=.75 if night else 1.
 ctx.sun.shadow_normal_bias=1.8 if night else 2.
 ctx.sun.shadow_bias=.16 if night else .1
 ctx.sun.rotation_degrees=Vector3(-29,-150,0) if night else Vector3(-48,-34,0)
 ctx.sun.light_color=Color("b8d3ef") if night else Color("ffe5be")
 ctx.sun.light_energy=.009 if night else (1.04 if studio else 1.16)
 ctx.env.ambient_light_color=Color("8196b1") if night else Color("d8e5f0")
 ctx.env.ambient_light_energy=.004 if night else (.54 if studio else .46)
 ctx.env.tonemap_mode=Environment.TONE_MAPPER_LINEAR if studio else Environment.TONE_MAPPER_FILMIC
 ctx.env.tonemap_exposure=1. if studio else (1.06 if night else 1.18)
 ctx.env.tonemap_white=3.

func moon_sky():
 var mat=ShaderMaterial.new()
 mat.shader=Shader.new()
 mat.shader.code="""
shader_type sky;
uniform float dusk=1.;
void sky(){
 vec3 d=EYEDIR;
 float h=max(d.y,0.);
 vec3 sky=mix(vec3(.045,.064,.102),vec3(.003,.006,.015),smoothstep(0.,.72,h));
 vec3 p=d*220.;
 vec3 id=floor(p);
 float r=fract(sin(dot(id,vec3(42.13,89.57,13.53)))*4321.7);
 sky=pow(sky,vec3(2.2));
 float star=(1.-smoothstep(.08,.36,length(fract(p)-.5)))*step(.965,r)*smoothstep(.05,.35,h);
 float m=length(d-normalize(vec3(-.47,.51,-.81)));
 vec3 night=sky+vec3(.59,.77,1.)*(star*.36+.026*exp(-m*14.)+.18*exp(-m*52.))+vec3(.68)*(1.-smoothstep(.024,.026,m));
 float sunset=smoothstep(.24,.67,dusk);
 vec3 horizon=mix(vec3(.716,.745,.604),vec3(1.,.272,.069),sunset);
 vec3 blue=mix(vec3(.122,.323,.565),vec3(.104,.081,.224),sunset);
 vec3 day=mix(horizon,blue,smoothstep(0.,.62,h));
 if(d.y<0.) day*=1.-.9*smoothstep(0.,.18,-d.y);
 float fade=1.-smoothstep(.53,1.,dusk);
 COLOR=mix(night,day,fade*fade);
}
"""
 return mat

var last_dusk=-1.
var farm_levels=Vector3.ZERO

func farm_light(t):
 if t==last_dusk: return
 last_dusk=t
 var warm=smoothstep(.15,.62,t)
 var moon=smoothstep(.6,.97,t)
 var daylight=1.-smoothstep(.03,1.,t)
 var brightness=daylight*daylight
 ctx.env.sky.sky_material.set_shader_parameter("dusk",t)
 ctx.sun.rotation_degrees=Vector3(lerpf(-48.,-12.,warm)-17.*moon,-34.-116.*t,0.)
 ctx.sun.light_color=Color("ffe5be").lerp(Color("ff9657"),warm).lerp(Color("b8d3ef"),moon)
 ctx.env.ambient_light_color=Color("d8e5f0").lerp(Color("8196b1"),t)
 farm_levels=Vector3(lerpf(1.18,1.06,t),lerpf(.004,.46,brightness),lerpf(.009,1.16,brightness))
 ctx.env.tonemap_exposure=farm_levels.x
 ctx.env.ambient_light_energy=farm_levels.y
 ctx.sun.light_energy=farm_levels.z
 ctx.sun.directional_shadow_max_distance=lerpf(65.,48.,moon)
 ctx.sun.shadow_opacity=lerpf(1.,.75,moon)
 ctx.env.fog_enabled=moon>0.
 ctx.env.fog_density=.004*moon
 ctx.env.fog_height=1.2
 ctx.env.fog_height_density=.026
 ctx.env.fog_light_color=Color("203455")
 ctx.env.fog_light_energy=.055
 ctx.env.fog_sky_affect=0.
 ctx.env.volumetric_fog_density=.0023*moon
 ctx.env.volumetric_fog_albedo=Color("bacedc")
 ctx.env.volumetric_fog_enabled=moon>0. and RenderingServer.get_current_rendering_method()=="forward_plus"

func mount_lamp(length,kind):
 var p=Vector3(.057,-.024,-minf(length-.024,.51))
 var rear=p+Vector3.BACK*(.095 if ctx.selected<2 else .137)
 ctx.shape(ctx.weapon,rear+Vector3(-.026,.009,-.038),Vector3(.059,.027,.059),"35424a")
 ctx.rod(ctx.weapon,rear,p,.046,"16222b")
 ctx.rod(ctx.weapon,p+Vector3.BACK*.037,p,.061,"46525b")
 ctx.rod(ctx.weapon,p+Vector3.BACK*.013,p,.063,"182129")
 ctx.rod(ctx.weapon,p,p+Vector3.FORWARD*.003,.048,"ffe9b2" if kind==1 else "bddfff")
 ctx.weapon.set_meta("lamp",kind)
 ctx.weapon.set_meta("lens",p)

func hunter_layer(root,layer):
 for part in root.find_children("*","GeometryInstance3D",true,false):
  part.layers=layer

func flashlight_shadows(light,layer):
 light.shadow_caster_mask=0xfffff & ~layer
 light.shadow_enabled=true
 light.shadow_bias=.18
 light.shadow_blur=1.25
 light.shadow_normal_bias=1.65
 light.shadow_opacity=1.

func light_beam(light,kind):
 if light.get_meta("kind",0)==kind: return
 light.set_meta("kind",kind)
 var flood=kind==1
 light.light_color=Color("fff4e2" if flood else "f4f9ff")
 light.spot_range=54. if flood else 96.
 light.spot_angle=19. if flood else 9.
 light.spot_angle_attenuation=2.2
 light.spot_attenuation=1.35 if flood else 1.25
 light.light_energy=32. if flood else 62.
 light.light_specular=.14
 light.light_volumetric_fog_energy=.5 if flood else .32
 var spill=light.get_node_or_null("Spill")
 if spill==null:
  spill=SpotLight3D.new()
  spill.name="Spill"
  light.add_child(spill)
  flashlight_shadows(spill,0xfffff & ~light.shadow_caster_mask)
 spill.light_color=light.light_color
 spill.spot_range=34. if flood else 29.
 spill.spot_angle=43. if flood else 28.
 spill.spot_angle_attenuation=2.7
 spill.spot_attenuation=1.38
 spill.light_energy=6. if flood else 3.6
 spill.light_specular=.04
 spill.light_volumetric_fog_energy=0.

func muzzle_light(point,gun):
 if not is_instance_valid(ctx.world): return
 if ctx.level_id!=2 and not (ctx.level_id==ctx.farm.LEVEL and ctx.horde.dusk>.55): return
 var view=ctx.get_viewport().get_camera_3d()
 if not view or view.global_position.distance_squared_to(point)>6400.: return
 var pulse=OmniLight3D.new()
 ctx.world.add_child(pulse)
 pulse.global_position=point
 pulse.light_color=Color("ffbd72")
 pulse.light_specular=.24
 pulse.omni_range=3.4 if gun==0 else (7. if gun in [5,6,7,-2] else 5.)
 pulse.omni_attenuation=2.
 pulse.light_energy=1.45 if gun==0 else 2.8
 var fade=pulse.create_tween()
 fade.tween_property(pulse,"light_energy",0.,.075).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
 fade.tween_callback(pulse.queue_free)

func toggle_lamp():
 if ctx.seat==1:
  ctx.vehicles.floods_enabled=not ctx.vehicles.floods_enabled
  ctx.sound.field_cue("latch",1.2,-16.)
  return
 if ctx.slot<2 and ctx.weapon.has_meta("lamp"):
  ctx.lamp_on=not ctx.lamp_on
  ctx.sound.field_cue("latch",1.6,-20.)
 elif ctx.party.sim_id==ctx.party.local_id: ctx.say("EQUIP A FLASHLIGHT AT THE BENCH",1.4)

func update_lamp():
 if not is_instance_valid(ctx.field_lamp): return
 ctx.field_lamp.visible=not ctx.repairs.working() and ctx.mode in ["hunt","pause"] and ctx.lamp_on and ctx.slot<2 and not ctx.party.watching and not ctx.gps and not ctx.gun_side and not ctx.feeding and ctx.seat!=1 and not ctx.crossing and ctx.charge_kind=="" and ctx.carried<0 and ctx.puppet==null and ctx.hp>0 and is_instance_valid(ctx.weapon) and ctx.weapon.has_meta("lamp")
 if not ctx.field_lamp.visible: return
 light_beam(ctx.field_lamp,ctx.weapon.get_meta("lamp"))
 # Reconstruct the rail rest pose without cosmetic step sway. Track the
 # actual lens while the player manipulates or lowers the weapon.
 var lens=ctx.weapon.get_meta("lens")+Vector3.FORWARD*.055
 var hip=Vector3(.168,-.154,-.405) if ctx.selected<2 else Vector3(.194,-.18,-.42)
 hip.y+=.133*smoothstep(.87,1.44,-ctx.pitch)
 hip.z+=(.07 if ctx.selected<2 else .205)*ctx.handling.down_crouch()
 var sight=Vector3(0,-.113 if ctx.profile.kit()[3] else (-.059 if ctx.selected==0 else -.087),-.455)
 var rest=hip.lerp(sight,ctx.ads)+lens
 var follow=smoothstep(.025,.24,ctx.cam.global_basis.z.angle_to(ctx.weapon.global_basis.z)) if ctx.reload_time>0. or ctx.switch_time>0. else 0.
 ctx.field_lamp.global_position=ctx.cam.to_global(rest).lerp(ctx.weapon.to_global(lens),follow)
 var aim=(ctx.cam.to_global(Vector3(0,0,-32))-ctx.field_lamp.global_position).normalized()
 ctx.field_lamp.global_basis=ctx.cam.global_basis.looking_at(aim,ctx.cam.global_basis.y).slerp(ctx.weapon.global_basis.orthonormalized(),follow)

# Additive depth-tested halos also work on the Compatibility renderer.
func bloom_card(node,smoke):
 if halo_shader==null:
  halo_shader=Shader.new()
  halo_shader.code="""
shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,cull_disabled,shadows_disabled,skip_vertex_transform;
uniform bool smoke;
uniform float fade=1.;
void vertex(){
 vec3 center=MODELVIEW_MATRIX[3].xyz;
 vec3 axis=MODELVIEW_MATRIX[2].xyz;
 if(smoke){
  VERTEX=center+vec3(VERTEX.xy*length(axis)*3.2,0.);
 }else{
  vec3 side=cross(axis,center);
  float width=clamp(-center.z*.011,.19,.85);
  VERTEX=center+axis*VERTEX.x+side/max(length(side),.0001)*VERTEX.y*width;
 }
}
void fragment(){
 vec2 q=abs(UV*2.-1.);
 float dist=smoke?length(q):q.y;
 ALBEDO=smoke?vec3(1.,.057,.008):vec3(.16,1.,.13);
 ALPHA=pow(max(0.,1.-dist),2.4)*fade*(smoke?.68:.63);
}
"""
 var card=MeshInstance3D.new()
 card.mesh=QuadMesh.new()
 card.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 card.extra_cull_margin=2.
 var mat=ShaderMaterial.new()
 mat.shader=halo_shader
 mat.set_shader_parameter("smoke",smoke)
 card.material_override=mat
 node.add_child(card)
