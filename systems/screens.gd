extends "res://systems/system.gd"

# Menu actions, previews, field guide, settings and HUD.

var guide_model

func preview():
 # The lodge shows real guns and hogs, so there is nothing to build here.
 if ctx.porch.yard!=null or not ctx.party.active: return
 if is_instance_valid(ctx.display): ctx.display.queue_free()
 ctx.display=ctx.group(ctx)
 ctx.angle=ctx.hunter_angle if ctx.page==1 else 0.
 if ctx.page==0:
  ctx.models.make_gun(ctx.display,false)
  var scale_factor=minf(1.16 if ctx.selected<2 else .75,.83/(ctx.barrel+(.39 if ctx.selected>=2 else .07)))
  if ctx.selected<2 and (ctx.profile.kit()[3] or ctx.profile.kit()[4]): scale_factor=minf(1.06,scale_factor)
  ctx.weapon.scale=Vector3.ONE*scale_factor
  ctx.weapon.position.z=(ctx.barrel-(.39 if ctx.selected>=2 else .07))*.5*scale_factor
  ctx.weapon.position.y=.063 if ctx.selected<2 else .023
 elif ctx.page==3:
  guide_model=ctx.boar_factory.build(ctx.display,ctx.guide_type)
  ctx.display.scale=Vector3.ONE*.39
  ctx.display.position=Vector3(0,-.214,0)
  ctx.angle=0.
 elif ctx.page==1:
  ctx.display.rotation=Vector3(.045,PI+ctx.angle,0.)
  ctx.appearance.hunter()
  if ctx.appearance.has_goggles(): ctx.nv.build(ctx,ctx.display,false)
  ctx.appearance.hunter_preview()

func set_steps(x):
 ctx.data.steps=clampf((x-708)/370.,0.,1.)
 ctx.profile.save()

# The four sliders of the settings page, by name.
func slide(name,x):
 var u=clampf((x-708)/370.,0.,1.)
 match name:
  "sens": sensitivity(x)
  "volume": set_steps(x)
  _:
   ctx.data[name]=u
   ctx.profile.save()
   ctx.sound.volumes()

func sensitivity(x):
 ctx.data.sens=clampf(.2+2.8*(x-708)/370,.2,3)
 ctx.profile.save()

func set_rigid_pause(value):
 if is_instance_valid(ctx.tumble_truck): ctx.tumble_truck.freeze=value
 for actor in ctx.range_actors:
  for zone in actor.zones:
   if zone.has("body"): zone.body.freeze=value
 ctx.breeze.stream_paused=value
 if is_instance_valid(ctx.engine): ctx.engine.stream_paused=value
 if value: ctx.saved_motion.clear()
 for i in ctx.segments.size():
  var part=ctx.segments[i]
  if value: ctx.saved_motion.append([part.linear_velocity,part.angular_velocity])
  part.freeze=value
  if not value and i<ctx.saved_motion.size():
   part.linear_velocity=ctx.saved_motion[i][0]
   part.angular_velocity=ctx.saved_motion[i][1]
 for piece in ctx.debris: piece.freeze=value
 for i in ctx.loose_wheels:
  if ctx.carried!=i: ctx.loose_wheels[i].freeze=value
 for h in ctx.bodies:
  if h.has("rest_y"): continue
  h.rigid.freeze=value
  for limb in h.links: limb.rb.freeze=value

func resume():
 set_rigid_pause(false)
 ctx.mode="hunt"
 Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func click(a,p):
 var purse=ctx.data.cash
 var noted=ctx.note
 pressed(a,p)
 # What it did decides how it sounds.
 if ctx.data.cash<purse: ctx.sound.own("ui_buy")
 elif ctx.note!=noted and (ctx.note.begins_with("NEED") or ctx.note.begins_with("PURCHASE")): ctx.sound.own("ui_no")
 elif a[0] in ["porch","exit","quit","resume","mirror_done"]: ctx.sound.own("ui_back")
 elif a[0] in ["level","truck","parked","carry","species","kind","low_gfx","lean","stride","goggles","style"]: ctx.sound.own("ui_switch")
 elif a[0] in ["go","open_coop"]: ctx.sound.own("ui_yes")
 elif a[0] not in ["volume","sens","loud","nature"]: ctx.sound.own("ui_click")

func pressed(a,p):
 if a[0]=="mirror_done":
  ctx.porch.leave_mirror()
  return
 if a[0]=="open_coop":
  ctx.porch.open("MAP TABLE")
  return
 if a[0]=="parked":
  if ctx.party.peer==null or ctx.party.hosting:
   ctx.armored=bool(a[1])
   if ctx.party.hosting: ctx.party.publish()
  return
 if a[0]=="porch":
  ctx.porch.start()
  return
 if a[0]=="trucks_home":
  ctx.party.wire.ask("map",["trucks",0])
  ctx.say("THE TRUCKS ARE BACK IN THE GARAGE",2.)
  return
 if a[0]=="update":
  ctx.porch.updater.press()
  return
 if a[0]=="party":
  ctx.party.click(a[1])
  return
 if ctx.party.peer!=null and a[0] in ["level","truck","go"]:
  # In a lobby the host picks, and everybody sees it on their own table.
  if ctx.party.hosting:
   if a[0]=="level": ctx.level_id=a[1]
   ctx.party.publish()
  return
 match a[0]:
  "resume": resume()
  "lean":
   ctx.data.lean_toggle=a[1]
   ctx.profile.save()
   ctx.lowland.peek_to=0.
  "low_gfx": ctx.lowland.lights.choose(a[1])
  "exit": ctx.menu("HUNT ENDED    /    $%d BANKED"%ctx.earned)
  "quit": ctx.get_tree().quit()
  "wall_slot": ctx.edit_slot=a[1]
  "pick":
   ctx.selected=a[1]
   ctx.porch.spin=Vector2(.5,.12)
  "kind": ctx.guide_type=a[1]
  "carry":
   ctx.edit_slot=a[1]
   ctx.profile.assign_weapon()
  "buy_gun":
   var price=ctx.guns[ctx.selected][1]
   if ctx.selected in ctx.data.owned: return
   if ctx.data.cash<price:
    ctx.say("NEED $%d MORE"%(price-ctx.data.cash))
    return
   ctx.data.cash-=price
   ctx.data.owned.append(ctx.selected)
   ctx.lowland.lodge_guns()
  "slot":
   ctx.page=0
   ctx.edit_slot=a[1]
   ctx.selected=ctx.data.gun if ctx.edit_slot==0 else ctx.data.secondary
   preview()
  "species":
   ctx.guide_type=a[1]
   preview()
  "stride": ctx.guide_walk=not ctx.guide_walk
  "page":
   ctx.page=a[1]
   ctx.selected=ctx.data.gun if ctx.edit_slot==0 else ctx.data.secondary
   preview()
  "gun":
   ctx.selected=a[1]
   if ctx.selected in ctx.data.owned: ctx.profile.assign_weapon()
   preview()
  "buy":
   var cost=ctx.guns[ctx.selected][1]
   if ctx.data.cash>=cost:
    ctx.data.cash-=cost
    ctx.data.owned.append(ctx.selected)
    ctx.profile.assign_weapon()
    ctx.say("WEAPON EQUIPPED")
   else: ctx.say("NEED $%d MORE"%(cost-ctx.data.cash))
  "part":
   var i=a[1]
   var j=a[2]
   var id="%d-%d-%d"%[ctx.selected,i,j]
   if ctx.profile.fixed_part(i): return
   if not ctx.selected in ctx.data.owned:
    ctx.say("PURCHASE WEAPON FIRST")
    return
   if j and not id in ctx.data.parts:
    if ctx.data.cash<ctx.prices[i][j]:
     ctx.say("NEED $%d MORE"%(ctx.prices[i][j]-ctx.data.cash))
     return
    ctx.data.cash-=ctx.prices[i][j]
    ctx.data.parts.append(id)
   ctx.profile.kit()[i]=j
   preview()
  "goggles":
   ctx.data.goggles=a[1]
   ctx.preview_down=false
   ctx.preview_flip=0.
   ctx.nv_down=false
   ctx.nv_phase=1.
   preview()
  "visor_preview": ctx.preview_down=a[1]
  "zoom_hunter": ctx.preview_zoom=not ctx.preview_zoom
  "style":
   ctx.data.look[a[1]]=a[2]
   preview()
  "volume","sens","loud","nature":
   ctx.dragging=true
   ctx.volume_drag=a[0]
   slide(a[0],p.x)
   if a[0]=="volume": ctx.sound.footstep(false,false)
   elif a[0]=="loud": ctx.sound.own("ui_click")
  "truck": ctx.armored=not ctx.armored
  "level": ctx.level_id=a[1]
  "go": ctx.launch()
 if ctx.party.peer!=null and a[0] in ["gun","buy","part","style","goggles","carry","buy_gun"]: ctx.party.ready_up(false)
 ctx.profile.save()

func paint():
 ctx.buttons.clear()
 if ctx.porch.walking or ctx.porch.intro>0.: ctx.porch.hud()
 elif ctx.porch.sheet!="": ctx.porch.draw_sheet()
 elif ctx.mode=="menu":
  if ctx.porch.yard!=null: bench()
 elif ctx.mode=="pause":
  ctx.rect(0,0,1280,720,Color("08151bee"))
  ctx.field_menu.mark(613,159)
  ctx.field_menu.label(0,274,"HUNT PAUSED",39,ctx.field_menu.PAPER,1280,1,true)
  ctx.btn(468,319,344,56,"RESUME     /     ESC",["resume"],false,true)
  ctx.btn(468,389,344,56,"BANK & RETURN",["exit"])
  if ctx.lowland.active(): ctx.lowland.lights.menu()
 elif ctx.mode=="flight":
  ctx.rect(0,0,1280,76,ctx.INK)
  ctx.rect(0,644,1280,76,ctx.INK)
  if ctx.level_id==ctx.farm.LEVEL:
   var outcome="EXTRACTED" if not ctx.party.active or ctx.party.local_id in ctx.horde.evacuated else "LEFT BEHIND    /    SPECTATING"
   ctx.center(690,outcome+"     /     "+ctx.horde.result,19,ctx.GOLD)
  else:
   ctx.center(690,("ROPE INBOUND" if ctx.elapsed<.82 else ("EXTRACTION" if ctx.elapsed<3.62 else ("CLIMBING" if ctx.elapsed<6.39 else ("CITY CLEAR" if ctx.city.active() else "RESERVE CLEAR"))))+"     /     + $%d"%ctx.earned,20,ctx.GOLD)
  ctx.rect(0,0,1280,720,Color(0,0,0,smoothstep(6.85,7.42,ctx.elapsed)))
 else:
  if ctx.party.watching: ctx.center(655,"SPECTATING    /    ESC   MENU",17,ctx.MINT)
  elif not ctx.party.busy(ctx.party.local_id): hud()
  if ctx.party.active: ctx.party.team_hud()
  if ctx.party.loading: ctx.center(324,"WAITING FOR HUNTERS",26)
  elif ctx.party.active and not ctx.party.watching: ctx.party.medical_hud()
  if ctx.crossing>0. and ctx.entry_time<=0.: ctx.rect(0,0,1280,720,Color(0.024,.036,.042,.48*smoothstep(.23,.51,ctx.crossing)))
 if ctx.ttl>0 and ctx.note!="" and ctx.mode in ["menu","hunt"] and not (ctx.mode=="hunt" and ctx.level_id==ctx.farm.LEVEL and ctx.gps):
  var y=153 if ctx.mode=="hunt" and ctx.level_id==ctx.farm.LEVEL else 105
  ctx.rect(441,y-26,398,39,ctx.INK)
  ctx.center(y,ctx.note,16,ctx.GOLD)
 if ctx.party.active and ctx.party.overlay: ctx.party.draw_overlay()
 if ctx.show_fps:
  var top=0 if ctx.mode=="menu" else (70 if ctx.seat==-1 and not ctx.chase else 8)
  var size=14 if ctx.mode=="menu" else 16
  ctx.rect(1024,top,248,size+6,ctx.INK)
  ctx.txt(1024,top+size,"%d FPS    /    %.1f ms peak"%[ctx.fps_value,ctx.peak_us*.001],size,ctx.RED if ctx.peak_us>33333 else ctx.MINT,236,HORIZONTAL_ALIGNMENT_RIGHT)

func bench():
 ctx.field_menu.bench(ctx)

func hud():
 if ctx.lowland.active():
  ctx.lowland.hud()
  return
 if ctx.level_id==ctx.farm.LEVEL: ctx.horde.hud()
 if ctx.feeding:
  ctx.rect(454,630,372,56,ctx.INK)
  ctx.center(657,"LOADING   /   "+("LEFT" if ctx.feeding==1 else "RIGHT")+" MINIGUN",16,ctx.GOLD)
  ctx.rect(466,669,348*ctx.mounts[ctx.feeding].feed/ctx.FEED_SECONDS,6,ctx.GOLD)
  return
 if ctx.gun_side:
  ctx.turrets.rotary_hud()
  return
 if ctx.puppet==null:
  if not ctx.practice: ctx.repairs.chassis_hud()
  if ctx.repairs.working(): return
  ctx.repairs.tire_hud()
  if ctx.carried>=0: return
  if ctx.seat or ctx.in_bed or ctx.repairs.nearest_tire()<0: ctx.vehicles.truck_hud()
  if ctx.seat==1 or (ctx.seat==-1 and ctx.chase): return
 if ctx.puppet!=null:
  ctx.rect(490,637,300,46,ctx.INK)
  ctx.center(667,"IMPACT    /    "+("DOWNED" if ctx.hp<=0 else "%d HP"%int(ctx.hp)),18,ctx.GOLD)
  return
 if ctx.hurt>0: ctx.rect(0,0,1280,720,Color(1,.05,.02,ctx.hurt*.63))
 if ctx.lift>.02:
  var y=102+int((1-ctx.lift)*670)
  for d in [-1,1]:
   ctx.ui.draw_line(Vector2(640+d*356,y+676),Vector2(640+d*281,y+394),Color(ctx.colors[ctx.data.look[0]]),102,true)
   ctx.ui.draw_circle(Vector2(640+d*272,y+373),52,Color(ctx.appearance.hand_paint()).darkened(.18))
  ctx.rect(382,y-18,516,554,Color("232a28"))
  ctx.rect(397,y,486,516,ctx.INK)
  for d in [-1,1]:
   for i in 4: ctx.rect(640+d*257-19,y+311+27*i,38,23,Color(ctx.appearance.hand_paint()))
  var farm_map=ctx.level_id==ctx.farm.LEVEL
  var map_scale=.53 if farm_map else 2.
  ctx.txt(421,y+33,("HARVEST FLATS GPS" if farm_map else "RIDGE GPS")+"     /     N ↑",19,ctx.MINT)
  ctx.rect(419,y+48,442,410,Color("304a40"))
  for i in 11:
   ctx.line(440+40*i,y+53,440+40*i,y+453,Color("496458"))
   ctx.line(435,y+53+i*40,845,y+53+i*40,Color("496458"))
  var mid=Vector2(640,y+253)
  if farm_map:
   ctx.farm.draw_chart(mid,map_scale)
   ctx.stations.chart(mid,map_scale)
   var loot=ctx.farm_run.loot
   if loot.life>0.:
    var drop=mid+Vector2(loot.point.x,loot.point.z)*map_scale
    ctx.ui.draw_arc(drop,9,0,TAU,16,Color(loot.COLORS[loot.kind]),3,true)
   if ctx.farm_run.job>=0:
    var rack=ctx.stations.racks[ctx.farm_run.job]
    ctx.ui.draw_arc(mid+Vector2(rack.x,rack.z)*map_scale,12,0,TAU,18,ctx.MINT,3,true)
   if ctx.farm_run.salvage>=0:
    var pin=ctx.stations.racks[ctx.farm_run.salvage]
    ctx.ui.draw_arc(mid+Vector2(pin.x,pin.z)*map_scale,12,0,TAU,18,ctx.GOLD,3,true)
   var goal=ctx.horde.destination if ctx.horde.unlocked() else ctx.horde.compass_target
   if ctx.crossings.needed(): goal=ctx.crossings.target()
   if goal!=Vector3.ZERO: ctx.ui.draw_circle(mid+Vector2(goal.x,goal.z)*map_scale,10,ctx.MINT)
  for h in ctx.hogs:
   var p=mid+Vector2(h.n.position.x,h.n.position.z).snapped(Vector2.ONE*6)*map_scale
   var c=[ctx.MINT,ctx.GOLD,ctx.RED][h.t]
   ctx.ui.draw_circle(p,11,Color(c,.23))
   ctx.ui.draw_circle(p,4+h.t,c)
  for rig in ctx.party.avatars.values():
   if not rig.visible: continue
   ctx.ui.draw_circle(mid+Vector2(rig.position.x,rig.position.z)*map_scale,5,Color("57bdff"))
  var marker=mid+Vector2(ctx.truck.position.x,ctx.truck.position.z)*map_scale
  ctx.rect(marker.x-5,marker.y-5,10,10,Color("ffa160"))
  var pos=mid+Vector2(ctx.origin.x,ctx.origin.z)*map_scale
  ctx.ui.draw_circle(pos,6,ctx.WHITE)
  ctx.ui.draw_line(pos,pos+Vector2.UP.rotated(-ctx.yaw)*19,ctx.WHITE,3)
  for i in 3: ctx.txt(439+144*i,y+492,"● "+ctx.TYPES[i],16,[ctx.MINT,ctx.GOLD,ctx.RED][i])
 elif ctx.charge_kind=="frag":
  var center_point=Vector2(640,360)
  ctx.ui.draw_circle(center_point,2.,ctx.WHITE)
  if ctx.frag_age>=ctx.FRAG_PIN and not ctx.charge_released and ctx.charge_time<.737*ctx.FRAG_DURATION:
   var age=ctx.frag_age-ctx.FRAG_PIN
   var beat=smoothstep(0.,.44,fmod(age,1.))
   var tint=ctx.GOLD.lerp(ctx.RED,smoothstep(1.,3.,age))
   ctx.ui.draw_arc(center_point,11.,0,TAU,48,Color(tint,.65),1.5,true)
   ctx.ui.draw_arc(center_point,11.+beat*13.,0,TAU,48,Color(tint,1.-beat),2.6,true)
 elif ctx.slot>=2 or ctx.limbs.arms(ctx.lost)==0:
  ctx.ui.draw_arc(Vector2(640,360),9 if ctx.slot==3 else 4,0,TAU,32,ctx.WHITE,1.5)
  ctx.ui.draw_circle(Vector2(640,360),1.5,ctx.GOLD)
 elif ctx.reload_time<=0 or (ctx.ads>.62 and ctx.profile.kit()[3]==2):
  if ctx.ads>.62 and ctx.profile.kit()[3]==2:
   var aperture=smoothstep(.62,.93,ctx.ads)
   ctx.ui.draw_arc(Vector2(640,360),lerpf(620.,554.,aperture),0,TAU,128,Color(0,0,0,aperture),580)
   # Carry the lens tint through the frame where the close model disappears.
   if ctx.ads>.86 and ctx.ads<1.:
    ctx.ui.draw_circle(Vector2(640,360),268,Color(.13,.33,.38,.78*(1.-smoothstep(.86,1.,ctx.ads))))
   var reticle=Color(ctx.INK,smoothstep(.83,1.,ctx.ads))
   ctx.line(375,360,905,360,reticle,2)
   ctx.line(640,95,640,625,reticle,2)
   for i in 6: ctx.line(633,380+i*22,647,380+i*22,reticle,2)
  elif ctx.ads<.85 and not ctx.profile.kit()[0]:
   var gap=5+ctx.gun_heat*461.+ctx.speed.length()*.83-ctx.profile.kit()[0]*1.5
   # The gap marks the one-handed spread, about 461 px per radian here.
   if ctx.limbs.arms(ctx.lost)==1: gap+=(ctx.limbs.BLOOM+ctx.bloom)*461.
   for d in [Vector2.LEFT,Vector2.UP,Vector2.RIGHT,Vector2.DOWN]:
    ctx.ui.draw_line(Vector2(640,360)+d*gap,Vector2(640,360)+d*(gap+6),ctx.WHITE,2)
  if ctx.ads>.85 and ctx.profile.kit()[3]==1:
   var lens=ctx.cam.unproject_position(ctx.optic.to_global(Vector3(0,.113,-.044)))
   if lens.distance_to(Vector2(640,360))<43:
    ctx.ui.draw_circle(Vector2(640,360),7,Color(1,0,0,.21))
    ctx.ui.draw_circle(Vector2(640,360),3.2,Color("ff2616"))
  elif ctx.ads<.85 and not ctx.profile.kit()[0]: ctx.ui.draw_circle(Vector2(640,360),1.6,ctx.WHITE)
  if ctx.mark>0:
   for i in 4:
    var d=Vector2.ONE.rotated(PI*.5*i)
    ctx.ui.draw_line(Vector2(640,360)+d*7,Vector2(640,360)+d*14,ctx.GOLD,3)
 if ctx.level_id==ctx.farm.LEVEL: return
 ctx.rect(25,23,287,51,ctx.INK)
 if ctx.arena.active(): ctx.txt(41,55,"PVP ARENA",18,ctx.MINT)
 elif ctx.city.active(): ctx.city.hud()
 elif ctx.practice:
  ctx.txt(41,55,"02    /    TEST RANGE",18,ctx.MINT)
  ctx.rect(923,23,332,51,ctx.INK)
  ctx.txt(939,55,("HOST RESET    /    %d HITS" if ctx.party.active and not ctx.party.hosting else "T   RESET ALL    /    %d HITS")%ctx.range_hits,16,ctx.GOLD)
 else: ctx.txt(41,55,"%02d  LEFT     /     $%d   +%d"%[ctx.hogs.size(),ctx.data.cash,ctx.earned],18)
 ctx.limbs.hud()
 if ctx.arena.active(): ctx.arena.prompt()
 ctx.rect(25,637,224,58,ctx.INK)
 ctx.txt(41,671,"+ %03d"%maxi(0,int(ctx.hp)),19)
 ctx.rect(116,657,114,10,Color("423f3b"))
 ctx.rect(116,657,1.14*maxf(ctx.hp,0),10,ctx.RED if ctx.hp<35 else ctx.MINT)
 ctx.rect(986,637,269,58,ctx.INK)
 if ctx.limbs.arms(ctx.lost)==0:
  ctx.txt(1001,672,"HEADBUTT",19,ctx.GOLD)
  ctx.rect(441,665,398,36,ctx.INK)
  ctx.center(690,"LMB   /   HEADBUTT UP CLOSE",16,ctx.GOLD)
  return
 var names=[ctx.guns[ctx.run_guns[0]][0],ctx.guns[ctx.run_guns[1]][0],"Knife","RPG"]
 ctx.txt(1001,662 if ctx.slot<2 else 672,str(ctx.slot+1)+"   "+names[ctx.slot],16)
 if ctx.slot<2: ctx.txt(1001,683,ctx.profile.cartridge_name(),14,ctx.MINT)
 var reserve=ctx.cartridges[ctx.slot]-ctx.ammo if ctx.level_id==ctx.farm.LEVEL and ctx.slot<2 else ctx.profile.cap()
 ctx.txt(1143,672,("%02d / %02d"%[ctx.ammo,reserve]) if ctx.slot<2 else ("MELEE" if ctx.slot==2 else str(ctx.rockets)+" LEFT"),19,ctx.GOLD)
 ctx.rect(315,655,646,40,ctx.INK)
 for i in 4: ctx.txt(329+119*i,680,str(i+1)+"  "+names[i],14,ctx.GOLD if i==ctx.slot else ctx.DIM)
 ctx.txt(799,680,"G  Frag %d    B  Mine %d"%[ctx.grenades,ctx.mines],14,ctx.MINT)
 if ctx.reload_time>0 or (ctx.slot==3 and ctx.rpg_loading and ctx.cd>0.): ctx.center(563,"RELOADING",17)
 elif ctx.slot<2 and not ctx.ammo and reserve<=0: ctx.center(563,"OUT OF AMMO   /   RESUPPLY AT BARN",18,ctx.GOLD)
 elif ctx.slot<2 and not ctx.ammo and not ctx.limbs.can_reload(): ctx.center(563,"CANNOT RELOAD ONE-HANDED   /   SWITCH WEAPON",18,ctx.GOLD)
 elif ctx.slot<2 and not ctx.ammo: ctx.center(563,"R   /   RELOAD",18,ctx.GOLD)
 var edge=ctx.farm.LIMIT-5. if ctx.level_id==ctx.farm.LEVEL else 89.
 if ctx.box_map()==null and (absf(ctx.origin.z)>edge or absf(ctx.origin.x)>(ctx.farm.WIDTH-5. if ctx.level_id==ctx.farm.LEVEL else edge)): ctx.center(162,"RESERVE BOUNDARY",16,ctx.GOLD)

func trot(beat,j):
 var phase=beat+(PI if j in [0,3] else 0.)+(.12 if j%2 else -.12)
 return .93*sin(phase)+.07*sin(phase*2.)

func pose_guide():
 ctx.display.position.y=-.214+(.014*cos(ctx.clock*14.) if ctx.guide_walk else .004*sin(ctx.clock*2.4))
 ctx.display.rotation.z=.026*sin(ctx.clock*7.) if ctx.guide_walk else 0.
 for j in 4:
  var leg=guide_model.legs[j]
  leg.rotation.x=trot(ctx.clock*7,j)*.34 if ctx.guide_walk else [.16,-.11,-.12,.09][j]
  leg.position=leg.get_meta("hip")-leg.basis.y*.5
