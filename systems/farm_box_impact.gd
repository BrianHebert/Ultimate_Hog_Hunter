extends "res://systems/system.gd"

# Pure presentation. Never invoke ordnance damage or the ragdoll path.
func play(at):
 ctx.sound.location_sound("rocket",at,.72,-4.,600.,38.)
 ctx.sound.location_sound("blast",at,.68,-8.,450.,28.)
 var plume=ctx.group(ctx.world,at)
 var flash=OmniLight3D.new()
 plume.add_child(flash)
 flash.position.y=5.
 flash.light_color=Color("ffae46")
 flash.omni_range=36.
 flash.light_energy=24.
 flash.create_tween().tween_property(flash,"light_energy",0.,.68)
 var fire=StandardMaterial3D.new()
 fire.albedo_color=Color("ff972e")
 fire.emission_enabled=true
 fire.emission=Color("ff6718")
 fire.emission_energy_multiplier=3.
 var ember=fire.duplicate()
 ember.albedo_color=Color("e54c1c")
 ember.emission=Color("ff3508")
 ember.emission_energy_multiplier=1.7
 var rng=RandomNumberGenerator.new()
 rng.seed=hash(at)
 for i in 36:
  var dir=Vector3.RIGHT.rotated(Vector3.UP,i*2.4)
  var smoke=i>=14
  var spread=dir*rng.randf_range(1.,6.)
  var size=rng.randf_range(6.,12.)
  var height=lerpf(6.,42.,float(i-14)/21.) if smoke else rng.randf_range(5.,16.)
  var life=rng.randf_range(5.,7.) if smoke else rng.randf_range(.55,1.15)
  var puff=ctx.shape(plume,Vector3.UP*1.6,Vector3.ONE*.1,["4b4241","685951","857164"][i%3],1)
  puff.cast_shadow=0
  if not smoke: puff.material_override=ember if i%3 else fire
  var tw=puff.create_tween().set_parallel(true)
  tw.tween_property(puff,"position",spread+Vector3.UP*height+Vector3.RIGHT*height*.19,life).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
  tw.tween_property(puff,"scale",Vector3.ONE*size,life*.35)
  tw.tween_property(puff,"scale",Vector3.ONE*.001,life*.65).set_delay(life*.35)
 for i in 18:
  var ray=Vector3(rng.randf_range(-1.,1.),rng.randf_range(.6,2.),rng.randf_range(-1.,1.)).normalized()
  var spark=ctx.rod(plume,Vector3.ZERO,ray*3.,.2,"ffcf66")
  spark.material_override=fire
  spark.cast_shadow=0
  var tw=spark.create_tween().set_parallel(true)
  tw.tween_property(spark,"position",ray*rng.randf_range(14.,29.),1.).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
  tw.tween_property(spark,"scale",Vector3.ONE*.001,.7).set_delay(.3)
 plume.create_tween().tween_interval(7.1).finished.connect(plume.queue_free)
