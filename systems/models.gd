extends "res://systems/system.gd"

# Weapon meshes, stocks, ammo belts, magazines and attachments.

func make_gun(parent,fp):
 ctx.weapon=ctx.group(parent)
 var long=ctx.selected>=2
 var rev=ctx.selected==1
 var dark="19252c"
 var steel="394750"
 var finish=ctx.guns[ctx.selected][8]
 var length=[.194,.296,.633,.608,.758,.853,.772,.72,.765][ctx.selected]
 var tail=.12 if long else .068
 ctx.slider=ctx.group(ctx.weapon)
 ctx.clip=ctx.group(ctx.weapon)
 if ctx.selected in [0,4,5,6,7]:
  match ctx.selected:
   0: model_92()
   4: model_m14()
   5: model_hunter()
   6: model_twin()
   7: model_pump()
  if long and ctx.profile.kit()[3] and ctx.selected!=5:
   ctx.shape(ctx.weapon,Vector3(0,.047,-.061),Vector3(.05,.018,.256),dark)
   for i in 10: ctx.shape(ctx.weapon,Vector3(0,.06,.05-i*.025),Vector3(.054,.01,.013),steel)
 else:
  var wood=ctx.selected in [2,4,5,6]
  var classic=ctx.selected in [4,5,6,7]
  var stock_color=finish if wood or ctx.selected==3 else dark
  var grip=Vector3(0,-.094,.026)
  if not classic:
   ctx.shape(ctx.weapon,grip,Vector3(.055,.155,.073),"733c25" if rev else dark).rotation.x=-.21
   for i in 6:
    ctx.shape(ctx.weapon,grip+Vector3(0,i*.014-.042,-(i*.014-.042)*.2),Vector3(.057,.005,.074),"995332" if rev else steel)
  ctx.shape(ctx.weapon,Vector3(0,-.078,-.052),Vector3(.02,.009,.082),dark)
  ctx.shape(ctx.weapon,Vector3(0,-.058,-.09),Vector3(.017,.047,.01),dark)
  ctx.shape(ctx.weapon,Vector3(0,-.058,-.04),Vector3(.012,.028,.009),"bea36e")
  if ctx.selected!=6: ctx.rod(ctx.weapon,Vector3(0,.01,-.24 if ctx.selected==8 else -.07),Vector3(0,.01,-length),.041,dark)
  if long:
   var receiver=finish if ctx.selected==3 else steel
   if ctx.selected!=8: ctx.shape(ctx.weapon,Vector3(0,.002,-.082),Vector3(.078,.087,.355),receiver)
   ctx.shape(ctx.weapon,Vector3(0,-.043,-.117),Vector3(.069,.035,.204),dark)
   if ctx.selected==8:
    ctx.rod(ctx.weapon,Vector3(0,0,.06),Vector3(0,0,.34),.054,dark)
    ctx.shape(ctx.weapon,Vector3(0,-.032,.31),Vector3(.073,.14,.16),finish)
    ctx.shape(ctx.weapon,Vector3(0,0,-.35),Vector3(.08,.089,.23),finish)
   elif ctx.selected==3:
    ctx.shape(ctx.weapon,Vector3(0,-.013,.173),Vector3(.077,.074,.197),dark)
    ctx.shape(ctx.weapon,Vector3(0,-.024,.291),Vector3(.085,.121,.194),finish)
    ctx.shape(ctx.weapon,Vector3(0,.037,.254),Vector3(.079,.038,.147),"806845").rotation.x=-.07
    ctx.shape(ctx.weapon,Vector3(0,.008,-.341),Vector3(.084,.076,.216),finish)
    for i in 6: ctx.shape(ctx.weapon,Vector3(0,.018,-.264-i*.03),Vector3(.086,.017,.02),dark)
    for d in [-1,1]:
     ctx.shape(ctx.weapon,Vector3(d*.043,-.008,-.34),Vector3(.013,.022,.2),steel)
   else:
    stock_profile(stock_color,classic)
   ctx.shape(ctx.weapon,Vector3(0,-.047,.391),Vector3(.083,.147,.019),dark)
   if ctx.selected==2:
    ctx.rod(ctx.weapon,Vector3(0,.02,-.208),Vector3(0,.02,.081),.075,dark)
    ctx.shape(ctx.weapon,Vector3(0,-.018,-.343),Vector3(.087,.062,.193),finish)
    ctx.rod(ctx.weapon,Vector3(0,.046,-.238),Vector3(0,.046,-.485),.032,steel)
    ctx.rod(ctx.weapon,Vector3(0,.043,-.273),Vector3(0,.043,-.41),.053,"bd7439")
    ctx.rod(ctx.weapon,Vector3(0,.05,-.472),Vector3(0,.01,-.513),.026,dark)
    for z in [-.253,-.426]: ctx.shape(ctx.weapon,Vector3(0,-.004,z),Vector3(.091,.085,.015),dark)
    ctx.shape(ctx.weapon,Vector3(0,.037,-.578),Vector3(.024,.065,.024),steel)
   if ctx.selected in [2,3,8] or ctx.profile.kit()[3]:
    var count=19 if ctx.selected in [3,8] else 10
    var rail=ctx.group(ctx.weapon)
    rail.name="Rail"
    ctx.shape(rail,Vector3(0,.05,.075-count*.0125),Vector3(.04,.013,count*.025),dark)
    for i in count: ctx.shape(rail,Vector3(0,.06,.064-i*.025),Vector3(.052,.009,.013),steel)
   if ctx.selected not in [6,7]:
    ctx.rod(ctx.slider,Vector3(.03,0,0),Vector3(.089,-.01,.005),.015,steel)
    ctx.shape(ctx.slider,Vector3(.089,-.01,.005),Vector3.ONE*.029,dark,1)
   if fp and ctx.profile.kit()[1] and not classic: ctx.shape(ctx.weapon,Vector3(0,-.091,-.31),Vector3(.044,.12,.056),dark).rotation.x=.18
  else:
   if rev:
    ctx.weapon.set_meta("cylinder",ctx.clip)
    # Open frame with a pivot ahead of the drum, below the barrel.
    ctx.shape(ctx.weapon,Vector3(0,.004,.055),Vector3(.062,.108,.041),finish)
    ctx.shape(ctx.weapon,Vector3(0,.058,-.021),Vector3(.06,.015,.178),finish)
    ctx.shape(ctx.weapon,Vector3(0,-.061,-.019),Vector3(.051,.014,.154),finish)
    ctx.shape(ctx.weapon,Vector3(0,-.008,-.112),Vector3(.062,.1,.067),finish)
    ctx.shape(ctx.weapon,Vector3(0,.028,-.188),Vector3(.062,.04,.217),finish)
    ctx.shape(ctx.weapon,Vector3(-.021,-.053,-.11),Vector3(.066,.033,.04),steel)
    var hinge=ctx.group(ctx.weapon,Vector3(-.044,-.059,-.094))
    hinge.name="CylinderHinge"
    var axle=Vector3(.044,.059,0)
    ctx.rod(hinge,Vector3.FORWARD*.024,Vector3.BACK*.02,.035,steel)
    ctx.rod(hinge,Vector3.BACK*.019,Vector3.BACK*.023,.019,dark)
    var arm=ctx.shape(hinge,axle*.5,Vector3(.033,axle.length(),.032),finish)
    arm.rotation.z=-atan2(axle.x,axle.y)
    ctx.rod(hinge,axle+Vector3.FORWARD*.02,axle+Vector3.BACK*.016,.043,steel)
    ctx.rod(hinge,axle+Vector3.FORWARD*.088,axle+Vector3.BACK*.032,.019,dark)
    ctx.rod(ctx.clip,Vector3.BACK*.03,Vector3.BACK*.037,.032,steel)
    ctx.rod(ctx.clip,Vector3.BACK*.036,Vector3.BACK*.039,.016,dark)
    ctx.rod(ctx.weapon,Vector3(0,.003,-.069),Vector3(0,.003,-.296),.056,finish)
    ctx.rod(ctx.weapon,Vector3(0,-.029,-.077),Vector3(0,-.029,-.269),.028,steel)
    ctx.rod(ctx.clip,Vector3(0,0,.032),Vector3(0,0,-.073),.112,"747f84")
    # One witness mark makes each sixth-turn readable from the firing position.
    ctx.shape(ctx.clip,Vector3(-.054,-.004,.014),Vector3(.005,.008,.027),"d9b774")
    for i in 6:
     var p=Vector3(sin(i*PI/3),cos(i*PI/3),0)*.036
     if not fp: ctx.rod(ctx.clip,p+Vector3.BACK*.029,p+Vector3.BACK*.036,.019,"e7b057")
     ctx.rod(ctx.clip,p*1.48+Vector3.FORWARD*.064,p*1.48+Vector3.BACK*.003,.016,steel)
   ctx.shape(ctx.weapon,Vector3(0,.027,.074),Vector3(.023,.048,.025),steel).rotation.x=.53
  if ctx.selected==8:
   # The belt and ammunition box travel together during the box swap.
   var depth=.166+.059*ctx.profile.kit()[4]
   ctx.shape(ctx.weapon,Vector3(0,-.042,-.126),Vector3(.121,.044,.32),finish)
   ctx.shape(ctx.weapon,Vector3(0,-.017,-.145),Vector3(.128,.006,.118),steel)
   for z in [-.244,-.026]:
    ctx.shape(ctx.weapon,Vector3(0,-.012,z),Vector3(.121,.054,.081 if z<-.2 else .117),finish)
   ctx.shape(ctx.weapon,Vector3(.053,-.001,-.145),Vector3(.012,.03,.117),dark)
   var lid=ctx.group(ctx.weapon,Vector3(0,.033,-.26))
   lid.name="Cover"
   ctx.shape(lid,Vector3(0,-.004,.141),Vector3(.126,.043,.284),steel)
   ctx.rod(ctx.weapon,Vector3(-.069,.033,-.26),Vector3(.069,.033,-.26),.022,dark)
   ctx.shape(lid,Vector3(-.066,.001,.249),Vector3(.021,.028,.046),dark)
   ctx.shape(ctx.clip,Vector3(-.022,-.061-depth*.5,-.147),Vector3(.171,depth,.158),finish)
   for edge in [-.062,-.061-depth]:
    ctx.shape(ctx.clip,Vector3(-.022,edge,-.147),Vector3(.18,.019,.166),dark)
   for j in 4:
    ctx.shape(ctx.clip,Vector3(-.109,-.061-depth*.5,-.092-.036*j),Vector3(.009,depth*.76,.015),"455236")
   # Feed chute extends from the box to the fixed pivot of the loose belt.
   ctx.shape(ctx.clip,Vector3(-.126,-.104,-.147),Vector3(.048,.024,.107),dark)
   for z in [-.202,-.092]:
    ctx.shape(ctx.clip,Vector3(-.128,-.091,z),Vector3(.045,.048,.008),steel)
   var links=ctx.group(ctx.clip,Vector3(-.142,-.083,-.100))
   links.name="Links"
   ctx.weapon.set_meta("bison_chain",links)
   for j in 11:
    var link=ctx.group(links)
    ctx.rod(link,Vector3.ZERO,Vector3.FORWARD*.077,.017,"dcaa54" if j%3 else "bf883e")
    ctx.rod(link,Vector3.FORWARD*.077,Vector3.FORWARD*.094,.014,"aa582f",3)
    ctx.rod(link,Vector3.FORWARD*.024,Vector3.FORWARD*.04,.02,dark)
   bison_feed(links,ctx.profile.cap(),0.)
   for i in 8:
    var z=-.466-i*.024
    ctx.rod(ctx.weapon,Vector3(0,.01,z),Vector3(0,.01,z-.013),.074,steel)
   for d in [-1,1]:
    ctx.rod(ctx.weapon,Vector3(.035*d,-.018,-.651),Vector3(.058*d,-.078,-.35),.021,dark)
    ctx.shape(ctx.weapon,Vector3(.058*d,-.078,-.35),Vector3(.043,.018,.055),steel)
  elif ctx.selected==2:
   for i in 8+ctx.profile.kit()[4]*3:
    var a=i*.089
    var pos=Vector3(0,-.06-.329*sin(a),-.148-.329*(1.-cos(a)))
    ctx.shape(ctx.clip,pos,Vector3(.062,.038,.096),dark).rotation.x=a
    ctx.shape(ctx.clip,pos,Vector3(.064,.035,.049),steel).rotation.x=a
  elif ctx.selected==3:
   var depth=.181+ctx.profile.kit()[4]*.055
   ctx.shape(ctx.clip,Vector3(0,-depth*.5-.041,-.157),Vector3(.067,depth,.103),dark).rotation.x=.075
   for z in [-.19,-.166,-.142]: ctx.shape(ctx.clip,Vector3(0,-depth*.5-.041,z),Vector3(.071,depth*.86,.01),steel).rotation.x=.075
 var muzzle_start=ctx.weapon.get_child_count()
 ctx.barrel=length+(.146 if ctx.profile.kit()[2] else .032)
 if ctx.selected==0:
  if ctx.profile.kit()[2]: ctx.rod(ctx.weapon,Vector3(0,.022,-.198),Vector3(0,.022,-ctx.barrel),.056,dark)
  else: ctx.barrel=.21
  ctx.rod(ctx.weapon,Vector3(0,.022,-ctx.barrel),Vector3(0,.022,-ctx.barrel-.001),.022,"0e1216")
 elif ctx.selected!=6: ctx.rod(ctx.weapon,Vector3(0,.01,-length+.012),Vector3(0,.01,-ctx.barrel),.066 if ctx.profile.kit()[2] else .049,steel)
 var muzzle_end=ctx.weapon.get_child_count()
 ctx.optic=ctx.group(ctx.weapon)
 if ctx.profile.kit()[3]==1:
  ctx.shape(ctx.optic,Vector3(0,.065,-.027),Vector3(.077,.039,.076),dark)
  for side in [-1,1]:
   ctx.shape(ctx.optic,Vector3(.038*side,.109,-.044),Vector3(.006,.052,.016),dark)
   ctx.shape(ctx.optic,Vector3(.033*side,.139,-.044),Vector3(.006,.016,.016),dark).rotation.z=side*.785
   ctx.shape(ctx.optic,Vector3(.04*side,.074,-.02),Vector3(.014,.019,.026),steel)
  ctx.shape(ctx.optic,Vector3(0,.145,-.044),Vector3(.058,.006,.016),dark)
 elif ctx.profile.kit()[3]==2:
  if ctx.selected==5: ctx.optic.position.z=-.29
  else: ctx.shape(ctx.optic,Vector3(0,.075,-.035),Vector3(.048,.055,.08),dark)
  var z=.112 if ctx.profile.kit()[3]==2 else .029
  ctx.rod(ctx.optic,Vector3(0,.113,z),Vector3(0,.113,-z-.08),.089,dark)
  for side in [z,-z-.08]:
   ctx.rod(ctx.optic,Vector3(0,.113,side-.015),Vector3(0,.113,side+.015),.103,steel)
  ctx.rod(ctx.optic,Vector3(0,.113,z),Vector3(0,.113,z+.016),.078,"235461")
 else:
  var rear={0:.032,4:.018,6:-.103,7:-.021}.get(ctx.selected,tail-.035)
  if ctx.selected in [0,4,6,7]: ctx.shape(ctx.optic,Vector3(0,.044,rear),Vector3(.042,.028,.029),dark)
  var post={0:-.166,4:-.657,6:-.774,7:-.659}.get(ctx.selected,-.428 if long else -.11)
  var front_mount=ctx.group(ctx.weapon)
  ctx.shape(ctx.optic,Vector3(0,.064,rear),Vector3(.051,.019,.019),dark)
  for side in [-1,1]:
   ctx.shape(ctx.optic,Vector3(side*.014,.08,rear),Vector3(.017,.014,.019),dark)
   ctx.shape(ctx.optic,Vector3(side*.011,.082,rear+.0096),Vector3(.003,.003,.001),"f4f3e9")
  ctx.shape(front_mount,Vector3(0,.05,post),Vector3(.018,.053,.016) if ctx.selected in [0,4,6,7] else Vector3(.022,.04,.018),steel)
  ctx.shape(front_mount,Vector3(0,.079,post),Vector3(.006,.016,.012),dark)
  ctx.shape(front_mount,Vector3(0,.0848,post+.006),Vector3(.003,.003,.001),"ffcf66")
  if ctx.selected==6:
   front_mount.reparent(ctx.slider,false)
   front_mount.position=-ctx.slider.position
  if ctx.selected==0:
   ctx.optic.position.y=-.028
   front_mount.position.y=-.028
   ctx.optic.reparent(ctx.slider,false)
   front_mount.reparent(ctx.slider,false)
 var lamp_start=ctx.weapon.get_child_count()
 # Harvest Flats lends a Flood to bare guns without changing saved kits.
 var lamp_kind=ctx.profile.kit()[5] if ctx.profile.kit().size()>5 else 0
 if not lamp_kind and ctx.level_id==ctx.farm.LEVEL and ctx.mode in ["hunt","pause","flight"]:
  lamp_kind=1
 if lamp_kind: ctx.lights.mount_lamp(length,lamp_kind)
 if not fp:
  var pieces=[[],[],[],[ctx.optic],[ctx.clip],[]]
  for n in range(muzzle_start,muzzle_end): pieces[2].append(ctx.weapon.get_child(n))
  for n in range(lamp_start,ctx.weapon.get_child_count()): pieces[5].append(ctx.weapon.get_child(n))
  if ctx.profile.kit()[1]:
   var grip=ctx.group(ctx.weapon,Vector3(0,-.058,-.31 if long else -.118))
   var deep=.09 if long else .046
   ctx.shape(grip,Vector3(0,-deep*.45,0),Vector3(.052,deep,.062),dark if ctx.profile.kit()[1]==1 else "755744").rotation.x=.18
   for k in 3: ctx.shape(grip,Vector3(0,-deep*(.28+k*.22),-.005),Vector3(.056,.007,.064),steel)
   pieces[1].append(grip)
  if ctx.selected==5:
   pieces[4].append(ctx.shape(ctx.weapon,Vector3(0,-.062,-.112),Vector3(.058,.03 if ctx.profile.kit()[4] else .012,.11),dark))
  if ctx.selected==7: pieces[4]=[ctx.weapon.get_meta("tube")]
  ctx.weapon.set_meta("work_parts",pieces)
 ctx.laser=ctx.group(ctx.weapon,Vector3(-.061,.003,-.452 if long else -.133))
 if rev: ctx.laser.position=Vector3(-.073,.003,-.244)
 if not fp: ctx.weapon.get_meta("work_parts")[0].append(ctx.laser)
 if ctx.profile.kit()[0]:
  if rev: ctx.shape(ctx.laser,Vector3(.031,0,.046),Vector3(.059,.028,.054),steel)
  else: ctx.shape(ctx.laser,Vector3(.018,0,.052),Vector3(.038,.029,.067),steel)
  if ctx.selected==6:
   ctx.laser.reparent(ctx.slider,false)
   ctx.laser.position-=ctx.slider.position
  ctx.rod(ctx.laser,Vector3.ZERO,Vector3.BACK*.085,.031,dark)
  ctx.rod(ctx.laser,Vector3.BACK*.005,Vector3.BACK*.016,.035,steel)
  if fp:
   var tint="ff3621" if ctx.profile.kit()[0]==1 else "6dff65"
   # The emitter owns the entire beam. Its local -Z axis is the bore axis.
   ctx.beam=ctx.shape(ctx.laser,Vector3.ZERO,Vector3.ONE,tint,2)
   # The laser alone changes its taper with distance.
   ctx.beam.mesh=ctx.beam.mesh.duplicate()
   ctx.beam.rotation.x=-PI*.5
   var glow=ctx.mats[tint].duplicate()
   glow.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
   glow.albedo_color=Color(Color(tint),.48)
   ctx.beam.material_override=glow
   ctx.spot=ctx.shape(ctx.laser,Vector3.ZERO,Vector3.ONE,tint,1)
   ctx.beam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   ctx.spot.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  ctx.shape(ctx.laser,Vector3.ZERO,Vector3.ONE*.015,"ff3621" if ctx.profile.kit()[0]==1 else "6dff65",1)
 ctx.flash=ctx.shape(ctx.weapon,Vector3(0,.022 if ctx.selected==0 else .01,-ctx.barrel-.045),Vector3(.09,.09,.16),"ffcf66",1)
 ctx.flash.hide()
 if fp:
  ctx.support=ctx.group(ctx.weapon,Vector3(-.035,-.086,-.299 if long else -.036))
  ctx.support.set_meta("rest_grip",ctx.support.position)
  ctx.appearance.view_hand(ctx.support,Vector3.ZERO,0)
  ctx.shape(ctx.cam,Vector3.ZERO,Vector3.ONE*.14,ctx.colors[ctx.data.look[0]],1).name="Elbow"
  ctx.appearance.view_hand(ctx.weapon,Vector3(.023,-.1,.046),1).name="GripHand"
  if ctx.selected not in [5,6,7]:
   var motion=preload("res://reload_motion.gd").new()
   motion.name="ReloadMotion"
   ctx.weapon.add_child(motion)
   motion.build(ctx)

  for i in 2:
   ctx.shape(ctx.cam,Vector3.ZERO,Vector3.ONE,ctx.colors[ctx.data.look[0]],2).name="Sleeve"+str(i)
   ctx.shape(ctx.cam,Vector3.ZERO,Vector3.ONE,ctx.colors[ctx.data.look[0]],2).name="Wrist"+str(i)
  ctx.lights.hunter_layer(ctx.cam,ctx.LOCAL_HUNTER_LAYER)

# A full 150-round box with folded linked rows and an exposed feed leader.
func ammo_can(parent,leader=true):
 var box=ctx.group(parent)
 var steel="292e2c"
 # Open top and two inspection slots in the wall facing the operator.
 ctx.shape(box,Vector3(0,-.115,0),Vector3(.405,.022,.256),steel)
 ctx.shape(box,Vector3(0,0,.114),Vector3(.386,.22,.012),"556044")
 for d in [-1,1]:
  ctx.shape(box,Vector3(.188*d,0,0),Vector3(.012,.22,.24),"556044")
  ctx.shape(box,Vector3(.16*d,0,-.114),Vector3(.066,.22,.012),"556044")
  ctx.shape(box,Vector3(0,.104,.121*d),Vector3(.405,.022,.014),steel)
  ctx.shape(box,Vector3(.195*d,.104,0),Vector3(.015,.022,.234),steel)
 ctx.shape(box,Vector3(0,0,-.114),Vector3(.147,.22,.012),"556044")
 for d in [-1,1]:
  ctx.rod(box,Vector3(.22*d,-.062,0),Vector3(.22*d,.104,0),.036,steel)
  for y in [-.064,.094]: ctx.rod(box,Vector3(.18*d,y,0),Vector3(.225*d,y,0),.031,steel)
  for x in [-.161,.161]:
   ctx.shape(box,Vector3(x,0,.12*d),Vector3(.026,.219,.014),"3e4835")
 for j in 3:
  ctx.shape(box,Vector3(.045*(j-1),0,-.122),Vector3(.021,.09,.006),"e0b058").rotation.z=-.32
 build_reserve(box)
 if not leader: return box
 var chain=ctx.group(box)
 chain.name="Feed"
 for j in 24:
  var link=ctx.group(chain)
  ctx.rod(link,Vector3.LEFT*.083,Vector3.RIGHT*.062,.022,"efb553")
  ctx.rod(link,Vector3.RIGHT*.062,Vector3.RIGHT*.088,.02,"ac5c37",3)
  ctx.rod(link,Vector3.LEFT*.036,Vector3.LEFT*.012,.025,steel)
  ctx.shape(link,Vector3(-.024,-.008,0),Vector3(.019,.027,.014),steel)
  if j%3==0: ctx.rod(link,Vector3.LEFT*.079,Vector3.LEFT*.068,.024,"c45025")
 position_links(box,ctx.BELT)
 return box

func bison_feed(chain,count,cooldown):
 # Feed from chute to breech over 68 ms, driven by the replicated shot clock.
 var travel=smoothstep(0.,.068,ctx.guns[8][4]-cooldown)
 var remaining=float(count)+1.-travel
 if chain.get_meta("remaining",-1.)==remaining: return
 chain.set_meta("remaining",remaining)
 for link in chain.get_children():
  var pitch_index=fposmod(link.get_index()-remaining,11.)
  link.visible=pitch_index>=11.-remaining-.0001
  if not link.visible: continue
  var angle=minf(pitch_index,6.)*PI/12.
  link.position=Vector3(.081*(1.-cos(angle))+.022*maxf(0.,pitch_index-6.),.081*sin(angle),0)
  # The lead round disappears inside the breech before recycling at the chute.
  link.scale=Vector3.ONE*maxf(.001,1.-smoothstep(10.,11.,pitch_index))

func position_links(box,remaining):
 # Each shot advances one pitch. Recycle links only out of sight inside the can.
 var chain=box.get_node("Feed")
 # As layers disappear, more of the same belt hangs inside the can.
 var hanging=clampi(floori((ctx.BELT-remaining)/14.),0,10)
 for link in chain.get_children():
  var j=link.get_index()
  var offset=fposmod(j+remaining-ctx.BELT,24.)
  link.visible=offset<9.+hanging and offset<remaining
  if not link.visible: continue
  var a=1.-offset/9.
  var bend=a*PI*.5
  link.position=Vector3(0,.126+.161*sin(bend),.015+.13*(1.-cos(bend)))
  if a<0.:
   bend=0.
   link.position=Vector3(0,.126+.207*a,.015)
  link.rotation.x=bend
 var count=clampi(ceili(remaining)-9-hanging,0,ctx.BELT-9)
 for batch in box.get_node("Reserve").get_children():
  batch.multimesh.visible_instance_count=count

func build_reserve(box):
 # Nine rounds ride the feed. Pack the other 141 bottom-up in alternating rows.
 # Three instanced meshes per box keep draw calls independent of the ammo count.
 var stack=ctx.group(box)
 stack.name="Reserve"
 var template=ctx.group(box)
 ctx.rod(template,Vector3.FORWARD*.096,Vector3.BACK*.065,.021,"d69a43")
 ctx.rod(template,Vector3.BACK*.065,Vector3.BACK*.094,.019,"ae592e",3)
 ctx.rod(template,Vector3.FORWARD*.042,Vector3.FORWARD*.017,.024,"292e2c")
 for part in template.get_children():
  var batch=MultiMeshInstance3D.new()
  var mm=MultiMesh.new()
  mm.transform_format=MultiMesh.TRANSFORM_3D
  mm.mesh=part.mesh
  mm.instance_count=ctx.BELT-9
  for i in mm.instance_count:
   var idx=i+9
   var layer=floori(idx/15.)
   var column=idx%15 if layer%2==0 else 14-idx%15
   var offset=Vector3((column-7)*.024,-.092+layer*.023,0)
   mm.set_instance_transform(i,part.transform.translated(offset))
  batch.multimesh=mm
  stack.add_child(batch)
 template.queue_free()

func stock_profile(color,classic):
 var profile=PackedVector2Array([Vector2(.045,.02),Vector2(.142,.013),Vector2(.208,.031),Vector2(.386,.017),Vector2(.386,-.113),Vector2(.23,-.087),Vector2(.137,-.061),Vector2(.048,-.058)])
 if classic:
  profile[6]=Vector2(.089,-.098)
  profile[7]=Vector2(.005,-.044)
 var faces=Geometry2D.triangulate_polygon(profile)
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 st.set_smooth_group(-1)
 for side in [-1,1]:
  for k in faces.size():
   var p=profile[faces[k if side==1 else faces.size()-1-k]]
   st.add_vertex(Vector3(side*.037,p.y,p.x))
 for i in profile.size():
  var a=profile[i]
  var b=profile[(i+1)%profile.size()]
  for pair in [[a,-1],[b,-1],[a,1],[b,-1],[b,1],[a,1]]:
   st.add_vertex(Vector3(pair[1]*.037,pair[0].y,pair[0].x))
 st.generate_normals()
 var stock=MeshInstance3D.new()
 var arrays=st.commit_to_arrays()
 ctx.Craft.soften(arrays,.23)
 var stain=PackedColorArray()
 for v in arrays[Mesh.ARRAY_VERTEX]:
  var band=.84+.16*smoothstep(-.116,.01,v.y)
  stain.append(Color(band,band,band))
 arrays[Mesh.ARRAY_COLOR]=stain
 stock.mesh=ArrayMesh.new()
 stock.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
 var mat=StandardMaterial3D.new()
 mat.albedo_color=Color(color).lerp(Color("ba8552"),.16)
 mat.vertex_color_use_as_albedo=true
 mat.roughness=.92
 mat.metallic_specular=.22
 mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 stock.material_override=mat
 ctx.weapon.add_child(stock)

# Each section is (longitudinal position, bottom, top, half-width).
# Octagonal cross sections keep the silhouette readable from the sights too.
func contour(parent,paint,sections):
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 st.set_smooth_group(-1)
 var prev=[]
 for s in sections:
  var z=s[0]
  var lo=s[1]
  var hi=s[2]
  var w=s[3]
  var bevel=minf((hi-lo)*.24,w*.43)
  var row=[Vector3(-w+bevel,hi,z),Vector3(w-bevel,hi,z),Vector3(w,hi-bevel,z),Vector3(w,lo+bevel,z),Vector3(w-bevel,lo,z),Vector3(-w+bevel,lo,z),Vector3(-w,lo+bevel,z),Vector3(-w,hi-bevel,z)]
  if not prev.is_empty():
   for i in 8:
    var j=(i+1)%8
    for v in [prev[i],row[i],row[j],prev[i],row[j],prev[j]]: st.add_vertex(v)
  if prev.is_empty() or s==sections.back():
   for i in range(1,7):
    for k in ([0,i+1,i] if prev.is_empty() else [0,i,i+1]): st.add_vertex(row[k])
  prev=row
 st.generate_normals()
 var node=MeshInstance3D.new()
 var arrays=st.commit_to_arrays()
 ctx.Craft.soften(arrays,.27)
 var wash=PackedColorArray()
 for p in arrays[Mesh.ARRAY_VERTEX]:
  var v=.88+.12*smoothstep(-.12,.035,p.y)
  wash.append(Color(v,v,v))
 arrays[Mesh.ARRAY_COLOR]=wash
 node.mesh=ArrayMesh.new()
 node.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
 var mat=StandardMaterial3D.new()
 mat.vertex_color_use_as_albedo=true
 mat.albedo_color=Color(paint).lerp(Color("926646"),.065)
 mat.roughness=.87
 mat.metallic_specular=.29
 mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 node.material_override=mat
 parent.add_child(node)
 return node

func trigger_loop(y,paint):
 var path=[Vector3(0,y,-.008),Vector3(0,y-.034,-.022),Vector3(0,y-.044,-.067),Vector3(0,y-.037,-.084),Vector3(0,y,-.088)]
 for i in 4: ctx.rod(ctx.weapon,path[i],path[i+1],.01,paint)
 ctx.rod(ctx.weapon,Vector3(0,y,-.052),Vector3(0,y-.027,-.04),.012,"9d9278")

func model_92():
 var blue="353e46"
 var edge="525e68"
 var black="161b21"
 # Raked backstrap, flared heel and two inset grip panels.
 var handle=ctx.group(ctx.weapon,Vector3(0,-.013,.003))
 handle.rotation.x=-.287
 var core=ctx.group(handle)
 core.rotation.x=-PI*.5
 contour(core,"242b32",[[.006,-.059,.028,.028],[-.026,-.055,.033,.028],[-.049,-.046,.037,.027],[-.115,-.054,.036,.028],[-.134,-.058,.039,.03]])
 for d in [-1,1]:
  var panel=ctx.group(core,Vector3(.027*d,0,0))
  contour(panel,"111619",[[-.022,-.039,.023,.006],[-.04,-.043,.03,.008],[-.113,-.045,.029,.008],[-.124,-.046,.026,.005]])
  for j in 12:
   ctx.shape(panel,Vector3(.008*d,-.008,-.034-j*.007),Vector3(.002,.055,.002),"282e31").rotation.x=.08
  for y in [-.036,-.112]:
   ctx.rod(panel,Vector3(0,-.01,y),Vector3(.011*d,-.01,y),.009,"8c9092")
   ctx.rod(panel,Vector3(.011*d,-.01,y),Vector3(.012*d,-.01,y),.004,black)
  ctx.rod(panel,Vector3(0,-.01,-.073),Vector3(.011*d,-.01,-.073),.022,"575951")
  ctx.rod(panel,Vector3(.011*d,-.01,-.073),Vector3(.012*d,-.01,-.073),.016,black)
 var mag=ctx.group(ctx.clip,handle.position)
 mag.rotation.x=handle.rotation.x
 ctx.shape(mag,Vector3(0,-.07,.008),Vector3(.042,.137,.057),"50575a")
 ctx.shape(mag,Vector3(0,-.139,.008),Vector3(.063,.014,.1),black)
 if ctx.profile.kit()[4]: ctx.shape(mag,Vector3(0,-.154,.008),Vector3(.058,.022,.079),blue)
 contour(ctx.weapon,"292f37",[[.085,-.002,.01,.017],[.065,-.015,.007,.026],[.033,-.035,.005,.03],[-.028,-.035,.005,.029],[-.05,-.022,.005,.028],[-.162,-.019,.004,.023],[-.173,-.009,.004,.021]])
 var guard=[Vector3(0,-.034,-.015),Vector3(0,-.059,-.03),Vector3(0,-.057,-.076),Vector3(0,-.051,-.092),Vector3(0,-.019,-.092)]
 for j in 4: ctx.rod(ctx.weapon,guard[j],guard[j+1],.009,blue)
 ctx.rod(ctx.weapon,Vector3(0,-.02,-.047),Vector3(0,-.04,-.041),.009,"11181d")
 ctx.rod(ctx.weapon,Vector3(0,-.04,-.041),Vector3(0,-.048,-.05),.008,"11181d")
 # A continuous pair of slide rails frames the exposed barrel.
 contour(ctx.slider,blue,[[.066,.005,.032,.023],[.054,.005,.044,.029],[-.033,.005,.044,.029],[-.049,.005,.038,.029]])
 ctx.rod(ctx.weapon,Vector3(0,.022,-.026),Vector3(0,.022,-.21),.035,"717c83")
 contour(ctx.slider,"303941",[[-.153,.002,.024,.028],[-.166,.002,.042,.029],[-.188,.002,.04,.028],[-.195,.005,.034,.024]])
 for d in [-1,1]:
  var rail=ctx.group(ctx.slider,Vector3(.023*d,0,0))
  contour(rail,blue,[[.059,.004,.033,.006],[-.042,.004,.034,.006],[-.056,.004,.024,.006],[-.154,.004,.024,.006],[-.172,.004,.032,.006]])
  ctx.shape(rail,Vector3(.006*d,.008,-.065),Vector3(.002,.004,.24),edge)
  for j in 8: ctx.shape(rail,Vector3(.006*d,.022,.048-.006*j),Vector3(.003,.025,.003),black).rotation.x=-.19
  ctx.rod(ctx.weapon,Vector3(0,-.01,-.059),Vector3(.033*d,-.01,-.059),.018,black)
  ctx.shape(ctx.weapon,Vector3(.031*d,-.006,-.019),Vector3(.009,.009,.042),edge)
  ctx.shape(rail,Vector3(.01*d,.03,.044),Vector3(.009,.01,.035),black).rotation.x=.24
  ctx.shape(rail,Vector3(.01*d,.018,.053),Vector3(.004,.005,.005),"ea492b",1)
 ctx.rod(ctx.weapon,Vector3(0,.006,.052),Vector3(0,.031,.072),.014,black)
 ctx.rod(ctx.weapon,Vector3(-.009,.032,.071),Vector3(.009,.032,.071),.02,blue)
 ctx.rod(ctx.weapon,Vector3(-.011,.032,.071),Vector3(.011,.032,.071),.01,black)

func field_stock(wood):
 contour(ctx.weapon,wood,[[.397,-.137,.006,.035],[.36,-.133,.012,.043],[.219,-.086,.017,.039],[.161,-.068,.012,.031],[.124,-.065,-.009,.026],[.086,-.086,-.006,.028],[.035,-.128,.005,.034],[.009,-.119,.012,.03],[-.025,-.046,.014,.034],[-.119,-.045,.014,.041]])
 contour(ctx.weapon,"1b2023",[[.412,-.136,.003,.035],[.4,-.14,.007,.039],[.387,-.136,.009,.039]])
 contour(ctx.weapon,"b4824d",[[.388,-.135,.009,.04],[.382,-.134,.009,.04]])
 for d in [-1,1]:
  ctx.rod(ctx.weapon,Vector3(.042*d,-.066,.347),Vector3(.04*d,-.043,.223),.006,"6f3824")
  ctx.rod(ctx.weapon,Vector3(.041*d,-.08,.326),Vector3(.041*d,-.065,.264),.004,"b5703c")
  ctx.rod(ctx.weapon,Vector3(.033*d,-.095,.036),Vector3(.033*d,-.035,.083),.013,"613521")
 trigger_loop(-.042,"202529")

func model_hunter():
 var blue="202a31"
 var walnut="884629"
 contour(ctx.weapon,walnut,[[.405,-.132,.006,.036],[.36,-.124,.012,.041],[.207,-.086,.014,.036],[.153,-.078,-.014,.027],[.078,-.072,-.008,.029],[.021,-.053,.006,.038],[-.148,-.056,.006,.042],[-.32,-.039,.005,.036],[-.67,-.022,.005,.027]])
 contour(ctx.weapon,blue,[[.416,-.132,.005,.037],[.402,-.133,.007,.038]])
 contour(ctx.weapon,"703a23",[[-.171,.002,.033,.036],[-.5,.002,.026,.028],[-.66,.002,.018,.024]])
 trigger_loop(-.041,blue)
 ctx.shape(ctx.weapon,Vector3(0,-.055,-.112),Vector3(.056,.009,.109),blue)
 ctx.rod(ctx.weapon,Vector3(0,.01,-.6),Vector3(0,.01,-.853),.032,blue)
 ctx.rod(ctx.weapon,Vector3(0,-.019,-.641),Vector3(0,-.019,-.79),.008,"525960")
 for z in [-.51,-.649]:
  contour(ctx.weapon,blue,[[z+.016,-.034,.032,.034],[z-.016,-.034,.032,.034]])
 ctx.shape(ctx.weapon,Vector3(0,.031,-.812),Vector3(.012,.038,.016),blue)
 for side in [-1,1]:
  ctx.rod(ctx.weapon,Vector3(side*.04,-.06,.345),Vector3(side*.036,-.041,.219),.006,"5e301f")
  ctx.shape(ctx.weapon,Vector3(side*.031,.016,-.059),Vector3(.012,.028,.17),blue)
  ctx.shape(ctx.weapon,Vector3(side*.034,-.01,-.345),Vector3(.005,.014,.18),"613322")
 for z in [-.226,-.382]:
  ctx.shape(ctx.weapon,Vector3(0,.054,z),Vector3(.044,.052,.023),blue)
  ctx.rod(ctx.weapon,Vector3(0,.113,z-.011),Vector3(0,.113,z+.011),.1,"39444c")
 ctx.shape(ctx.weapon,Vector3(0,.003,-.058),Vector3(.053,.009,.16),"0d1217")
 for z in [.018,-.145]: ctx.rod(ctx.weapon,Vector3(0,.025,z+.019),Vector3(0,.025,z-.019),.068,blue)
 ctx.rod(ctx.slider,Vector3(0,.025,.075),Vector3(0,.025,-.14),.044,"858f91")
 ctx.rod(ctx.slider,Vector3(0,.025,.082),Vector3(0,.025,.043),.058,blue)
 ctx.rod(ctx.slider,Vector3(0,.025,.038),Vector3(.072,.025,.038),.019,"49525a")
 ctx.rod(ctx.slider,Vector3(.072,.025,.038),Vector3(.089,-.031,.058),.018,"49525a")
 ctx.shape(ctx.slider,Vector3(.089,-.031,.058),Vector3.ONE*.039,blue,1)
 ctx.rod(ctx.clip,Vector3(0,0,.046),Vector3(0,0,-.019),.021,"d59c42")
 ctx.rod(ctx.clip,Vector3(0,0,.047),Vector3(0,0,.042),.024,"ffe096")
 ctx.rod(ctx.clip,Vector3(0,0,-.019),Vector3(0,0,-.031),.016,"edbd67")
 ctx.rod(ctx.clip,Vector3(0,0,-.031),Vector3(0,0,-.053),.012,"ae5427")
 ctx.clip.hide()

func model_m14():
 field_stock("95532e")
 contour(ctx.weapon,"96542e",[[.016,-.047,.007,.036],[-.16,-.065,.009,.045],[-.25,-.06,.009,.043],[-.44,-.043,.004,.034],[-.569,-.033,.003,.029]])
 contour(ctx.weapon,"273039",[[.095,.002,.026,.022],[.047,-.004,.046,.037],[-.069,-.015,.041,.041],[-.25,-.005,.035,.032]])
 contour(ctx.weapon,"623825",[[-.238,.003,.033,.031],[-.257,.003,.042,.034],[-.545,.002,.032,.026]])
 for j in 7: ctx.shape(ctx.weapon,Vector3(0,.02,-.28-j*.036),Vector3(.068,.009,.02),"321f19")
 ctx.rod(ctx.weapon,Vector3(0,.011,-.51),Vector3(0,.011,-.767),.037,"30373d")
 ctx.rod(ctx.weapon,Vector3(0,-.023,-.513),Vector3(0,-.023,-.678),.026,"43494b")
 for z in [-.55,-.654]:
  ctx.shape(ctx.weapon,Vector3(0,.001,z),Vector3(.068,.078,.025),"252b2e")
 for j in 5: ctx.rod(ctx.weapon,Vector3(0,.01,-.702-j*.014),Vector3(0,.01,-.71-j*.014),.048,"161d20")
 for d in [-1,1]:
  ctx.rod(ctx.weapon,Vector3(0,.036,.049),Vector3(.048*d,.036,.049),.044,"1b2127")
  ctx.shape(ctx.weapon,Vector3(.041*d,-.009,-.118),Vector3(.01,.017,.219),"484f50")
 ctx.rod(ctx.slider,Vector3(.024,.021,-.042),Vector3(.075,.018,-.042),.022,"343a41")
 ctx.shape(ctx.slider,Vector3(.073,.027,-.042),Vector3(.023,.033,.049),"252829")
 var depth=.171+ctx.profile.kit()[4]*.055
 var mag=ctx.group(ctx.clip,Vector3(0,-.048,-.154))
 mag.rotation.x=.116
 ctx.shape(mag,Vector3(0,-depth*.5,0),Vector3(.066,depth,.109),"30393d")
 ctx.shape(mag,Vector3(0,-depth,0),Vector3(.071,.012,.115),"161d20")
 for z in [-.039,.039]: ctx.shape(mag,Vector3(0,-depth*.53,z),Vector3(.07,depth*.83,.008),"515858")

func model_twin():
 var walnut="773821"
 field_stock(walnut)
 contour(ctx.weapon,walnut,[[.026,-.038,.021,.032],[-.041,-.049,.033,.054],[-.127,-.057,.04,.059],[-.189,-.043,.046,.063],[-.223,-.03,.045,.064]])
 # Flush top tang follows the slope of the walnut receiver.
 contour(ctx.weapon,"303842",[[.008,.014,.026,.006],[-.012,.018,.031,.011],[-.041,.021,.035,.011],[-.086,.024,.039,.009]])
 for d in [-1,1]:
  var x=.058*d
  ctx.rod(ctx.weapon,Vector3(x*.79,-.008,-.132),Vector3(x*1.08,-.008,-.132),.064,walnut)
  for z in [-.132,-.192]:
   ctx.rod(ctx.weapon,Vector3(0,-.008,z),Vector3(x*1.15,-.008,z),.022,"4c453e")
  ctx.rod(ctx.weapon,Vector3(.013*d,-.04,-.062),Vector3(.013*d,-.074,-.048),.009,"d2aa6c")
 ctx.slider.position=Vector3(0,-.025,-.223)
 for d in [-1,1]:
  var x=d*.032
  ctx.rod(ctx.slider,Vector3(x,.035,0),Vector3(x,.035,-.583),.062,"303842")
  for z in [0.,-.095,-.565]:
   ctx.rod(ctx.slider,Vector3(x,.035,z),Vector3(x,.035,z-.014),.066,"171e25")
  ctx.rod(ctx.slider,Vector3(x,.035,-.583),Vector3(x,.035,-.586),.048,"08090a")
  ctx.rod(ctx.slider,Vector3(x,.035,0),Vector3(x,.035,.003),.05,"090c10")
  var live=shell_model(ctx.slider,false)
  live.name="Chamber"+str(int(d>0))
  live.position=Vector3(x,.035,.007)
  var hull=shell_model(ctx.clip,true)
  hull.name="Spent"+str(int(d>0))
  hull.hide()
 contour(ctx.slider,"9b5026",[[-.015,-.014,.027,.048],[-.044,-.044,.029,.055],[-.183,-.037,.025,.05],[-.252,-.008,.017,.038]])
 ctx.shape(ctx.slider,Vector3(0,.064,-.285),Vector3(.018,.008,.57),"191c20")
 shell_model(ctx.clip,false).hide()
 for z in [-.028,-.221]:
  ctx.shape(ctx.slider,Vector3(0,-.009,z),Vector3(.102,.027,.009),"bf9255")

func model_pump():
 var black="1b232b"
 var steel="414d55"
 contour(ctx.weapon,steel,[[.089,-.028,.016,.029],[.04,-.052,.042,.042],[-.205,-.052,.042,.042],[-.245,-.039,.03,.035]])
 trigger_loop(-.047,black)
 ctx.shape(ctx.weapon,Vector3(0,-.109,.038),Vector3(.058,.147,.078),black).rotation.x=-.44
 for j in 5: ctx.shape(ctx.weapon,Vector3(0,-.09-j*.016,.027+j*.007),Vector3(.061,.007,.081),"394244").rotation.x=-.44
 ctx.rod(ctx.weapon,Vector3(0,.002,.061),Vector3(0,.002,.36),.048,black)
 contour(ctx.weapon,"414743",[[.398,-.119,.017,.039],[.35,-.111,.022,.039],[.299,-.041,.027,.036],[.155,-.029,.019,.03]])
 ctx.shape(ctx.weapon,Vector3(0,-.051,.402),Vector3(.083,.147,.026),black)
 ctx.rod(ctx.weapon,Vector3(0,-.087,.37),Vector3(0,-.026,.18),.022,black)
 ctx.rod(ctx.weapon,Vector3(0,.01,-.21),Vector3(0,.01,-.732),.052,steel)
 ctx.weapon.set_meta("tube",ctx.rod(ctx.weapon,Vector3(0,-.045,-.197),Vector3(0,-.045,-.647-.075*ctx.profile.kit()[4]),.044,black))
 ctx.shape(ctx.weapon,Vector3(0,-.012,-.591),Vector3(.057,.092,.023),black)
 ctx.shape(ctx.weapon,Vector3(.043,.009,-.123),Vector3(.005,.038,.129),black)
 ctx.shape(ctx.slider,Vector3(.047,.01,-.131),Vector3(.007,.03,.107),"878984")
 ctx.shape(ctx.weapon,Vector3(-.048,.003,-.117),Vector3(.026,.05,.179),black)
 for i in 4:
  var p=Vector3(-.061,-.041,-.059-i*.039)
  ctx.rod(ctx.weapon,p,p+Vector3.UP*.081,.029,"b13924")
  ctx.rod(ctx.weapon,p+Vector3.UP*.081,p+Vector3.UP*.096,.032,"d9a449")
  ctx.rod(ctx.weapon,p+Vector3.UP*.024,p+Vector3.UP*.051,.034,black)
 contour(ctx.slider,"514f41",[[-.231,-.065,-.008,.04],[-.249,-.09,.002,.05],[-.44,-.087,.003,.05],[-.472,-.066,-.014,.039]])
 for i in 10:
  var z=-.254-i*.019
  contour(ctx.slider,"282d2e",[[z,-.094,.004,.052],[z-.009,-.094,.004,.052]])
 ctx.shape(ctx.weapon,Vector3(0,-.053,-.15),Vector3(.057,.005,.134),"101216")
 ctx.shape(ctx.weapon,Vector3(0,-.057,-.15),Vector3(.039,.006,.104),"646b6c")
 shell_model(ctx.clip,false).hide()

func shell_model(parent,spent):
 var shell=ctx.group(parent)
 shell.name="Round"
 ctx.rod(shell,Vector3.ZERO,Vector3.FORWARD*.093,.04,"88211d" if spent else "ec3821")
 ctx.rod(shell,Vector3.BACK*.001,Vector3.FORWARD*.019,.042,"d6a03a")
 ctx.rod(shell,Vector3.BACK*.004,Vector3.ZERO,.046,"ffcd69")
 ctx.rod(shell,Vector3.BACK*.005,Vector3.BACK*.004,.016,"352822" if spent else "a77a36")
 ctx.rod(shell,Vector3.FORWARD*.093,Vector3.FORWARD*.094,.032,"151419" if spent else "982117")
 return shell
