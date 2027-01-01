extends "res://systems/system.gd"

# Hog hit zones, wound shaders, damage and surface marks.

const TITAN_LEG_HP=320.

# Each opening is stored in the animal's own space. Only the outer hide is cut.
func tissue_layer(part):
 var mat=ShaderMaterial.new()
 mat.shader=ctx.tissue_shader
 var axes=PackedVector3Array()
 if part.has_meta("centers"):
  for p in part.get_meta("centers"): axes.append(p/part.scale)
  mat.set_shader_parameter("leg",true)
 else:
  for ring in part.mesh.get_meta("rings"):
   axes.append((ring[0]+ring[ring.size()/2])*.5-part.position)
 mat.set_shader_parameter("total",axes.size())
 axes.resize(8)
 mat.set_shader_parameter("axis",axes)
 mat.set_shader_parameter("pivot",part.get_aabb().get_center())
 return mat

func init_wounds():
 # Draw a closed inner copy, following each ring so bent legs and long
 # snouts keep their profile. No additional physics or scene nodes.
 ctx.tissue_shader.code="""
shader_type spatial;
render_mode cull_disabled;
uniform vec3 axis[8];
uniform bool leg=false;
uniform int total;
uniform vec3 pivot;
varying vec3 tissue;
void vertex(){
 vec3 center=axis[0];
 for(int i=1;i<8;i++){
  if(i>=total){break;}
  vec3 a=abs(VERTEX-axis[i]);
  vec3 b=abs(VERTEX-center);
  if((leg?a.y:a.z)<(leg?b.y:b.z)){center=axis[i];}
 }
 VERTEX=mix(center,VERTEX,leg?0.72:0.74);
 if(leg){VERTEX.y=mix(VERTEX.y,pivot.y,0.022);}
 else{VERTEX.z=mix(VERTEX.z,pivot.z,0.012);}
 tissue=VERTEX*(leg?vec3(0.21,0.54,0.24):vec3(1.0));
}
void fragment(){
 vec3 p=tissue*vec3(46.0,69.0,34.0);
 float fold=sin(p.y+1.6*sin(p.z)+cos(p.x))+0.58*sin(p.x+p.z+sin(2.2*p.y));
 float fleck=sin(2.4*p.x+p.y)*sin(2.8*p.z-p.y);
 vec3 base=mix(vec3(0.14,0.009,0.015),vec3(0.33,0.023,0.032),smoothstep(-1.3,1.4,fold+0.38*fleck));
 ALBEDO=mix(base,vec3(0.43,0.058,0.055),smoothstep(1.18,1.8,fold+0.44*fleck));
 ROUGHNESS=0.79;
 SPECULAR=0.16;
}
"""
 ctx.wound_shader.code="""
shader_type spatial;
render_mode cull_disabled;
uniform vec4 hide_color : source_color;
uniform vec3 socket=vec3(0.0);
uniform mat4 piece;
uniform sampler2D damage_map : filter_linear, repeat_disable;
float layer(vec2 xy,float z){
 vec2 tile=vec2(mod(z,12.0),floor(z/12.0));
 return texture(damage_map,(tile*48.0+xy+0.5)/vec2(576.0,384.0)).r;
}
varying vec3 local_pos;
void vertex() {
 local_pos = (piece*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
 vec3 cell=clamp((local_pos-vec3(0.0,0.60,-0.18))/0.03+vec3(24.,24.,48.),vec3(0.),vec3(47.,47.,95.));
 if(socket.x>0.0 && length((vec3(abs(local_pos.x),local_pos.yz)-socket)/vec3(.15,.058,.072))<1.0){discard;}
 float slice=floor(cell.z);
 float edge=mix(layer(cell.xy,slice),layer(cell.xy,min(slice+1.,95.)),fract(cell.z))*0.24-0.12;
 float rough=0.012*sin(local_pos.x*98.0+local_pos.z*76.0)*cos(local_pos.y*89.0);
 edge+=rough;
 if(edge<0.0){discard;}
 ALBEDO=mix(vec3(0.34,0.012,0.019),hide_color.rgb,smoothstep(0.016,0.065,edge));
 if(!FRONT_FACING){ ALBEDO=vec3(0.145,0.008,0.013); }
 ROUGHNESS=0.8;
}
"""

 ctx.bruise_shader.code=ctx.wound_shader.code.replace("if(edge<0.0){discard;}","")
 ctx.interior_shader.code=ctx.wound_shader.code.replace("if(edge<0.0){discard;}","if(edge>0.006){discard;}").replace("ALBEDO=mix(vec3(0.34,0.012,0.019),hide_color.rgb,smoothstep(0.016,0.065,edge));","ALBEDO=hide_color.rgb;").replace("if(!FRONT_FACING){ ALBEDO=vec3(0.145,0.008,0.013); }","")

func limb_distance(leg,q):
 var p=leg.transform.affine_inverse()*q*leg.scale
 var points=leg.get_meta("centers")
 var best=INF
 for i in range(1,points.size()):
  best=minf(best,p.distance_to(Geometry3D.get_closest_point_to_segment(p,points[i-1],points[i])))
 return best

func closest_leg(h,q):
 var best=null
 var dist=INF
 for leg in h.legs:
  if not leg.visible: continue
  var d=limb_distance(leg,q)
  if d<dist:
   best=leg
   dist=d
 return best

func prune_details(h,p:Vector3,r:float,expose:bool):
 # Small meshes are whole attachments. Remove the whole feature if the cut
 # reaches either its base or its center. Never cut a slice out of its stem.
 for part in h.anchors:
  if not part.visible: continue
  if not part.has_meta("pending_cut"):
   var root=h.anchors[part]
   var projected=root if root.is_equal_approx(part.position) else Geometry3D.get_closest_point_to_segment(p,root,part.position)
   if projected.distance_to(p)>=r+.043: continue
  if expose: part.hide()
  else: part.set_meta("pending_cut",true)
 if not expose: return
 for part in h.anchors:
  if part.has_meta("base") and not part.get_meta("base").visible:
   part.hide()

func ring_hit(mesh,q):
 var rows=mesh.get_meta("rings")
 var half=rows[0].size()/2
 for j in range(1,rows.size()):
  var a=rows[j-1]
  var b=rows[j]
  var u=(a[0]+a[half])*.5
  var v=(b[0]+b[half])*.5
  var along=v-u
  var t=clampf((q-u).dot(along)/maxf(.0001,along.length_squared()),0,1)
  var center=u.lerp(v,t)
  if absf(q.z-center.z)>.115: continue
  var r=lerpf(a[0].distance_to(u),b[0].distance_to(v),t)+.018
  var w=lerpf(absf(a[half/2].x),absf(b[half/2].x),t)+.02
  if Vector2(q.y-center.y,q.z-center.z).length_squared()/(r*r)+q.x*q.x/(w*w)<=1: return true
 return false

func fallen_head_contact(h,start,end):
 # Test the travelled segment in each moving mesh's own frame, including
 # the ears and snout that extend beyond the approximate skull rings.
 var best=INF
 for part in h.neck.get_children():
  if not part is MeshInstance3D or not part.visible: continue
  if part!=h.hide[1] and not h.anchors.has(part): continue
  var a=part.to_local(start)
  var b=part.to_local(end)
  if part.get_aabb().intersects_segment(a,b)==null: continue
  if not part.mesh.has_meta("faces"): part.mesh.set_meta("faces",part.mesh.get_faces())
  var faces:PackedVector3Array=part.mesh.get_meta("faces")
  for j in range(0,faces.size(),3):
   var point=Geometry3D.segment_intersects_triangle(a,b,faces[j],faces[j+1],faces[j+2])
   if point!=null: best=minf(best,a.distance_to(point)/maxf(.000001,a.distance_to(b)))
 return best

func hit_zone(h,q):
 var skull_q=ctx.carcasses.rest_hit(h,q,"head")
 if not h.get("head_lost",false) and skull_q.z<-.34:
  if h.snout.visible and skull_q.distance_to(h.snout.position)<.135: return "snout"
  if ring_hit(h.hide[1].mesh,skull_q): return "head"
  for part in h.anchors:
   if part.visible and part.has_meta("cranial") and part.position.distance_to(skull_q)<.079: return "head"
 if q.y<.55 or h.has("neck"):
  for leg in h.legs:
   if not leg.visible: continue
   var local=leg.transform.affine_inverse()*q*leg.scale
   var centers=leg.get_meta("centers")
   for j in range(1,centers.size()):
    if local.distance_to(Geometry3D.get_closest_point_to_segment(local,centers[j-1],centers[j]))<[0,.182,.14,.092,.074][j]: return "leg"
 if ring_hit(h.hide[0].mesh,q): return "body"
 if h.tail.visible and (q-h.tail.position).length()<.135: return "tail"
 return ""

func anatomy(h):
 var n=h.n
 var bone="f3dab0"
 var meat="90212a"
 h.ribs=[]
 h.plates=[]
 h.spine=[]
 h.dental=[]
 for part in h.hide:
  var mat=ShaderMaterial.new()
  mat.shader=ctx.bruise_shader
  mat.set_shader_parameter("piece",part.transform)
  mat.set_shader_parameter("hide_color",part.mesh.surface_get_material(0).albedo_color)
  part.material_override=mat
 # Place the rib cage and vertebrae on the same sections as the live body.
 var rings=h.hide[0].mesh.get_meta("rings")
 var spine=[]
 for i in range(1,6):
  var row=rings[i]
  var top=row[0].lerp(row[6],.12)
  if spine.size(): ctx.rod(n,spine.back(),top,.061,bone)
  spine.append(top)
  h.spine.append(ctx.shape(n,top,Vector3(.112,.079,.109),bone,1))
 for d in [-1,1]:
  for j in 5:
   var u=1.59+j*.405
   var points=[]
   for k in 6:
    var at=k if d==1 else (12-k)%12
    var p=rings[int(u)][at].lerp(rings[int(u)+1][at],fmod(u,1.))
    var center=rings[int(u)][0].lerp(rings[int(u)+1][0],fmod(u,1.)).lerp(rings[int(u)][6].lerp(rings[int(u)+1][6],fmod(u,1.)),.5)
    points.append(center.lerp(p,.78 if k==0 else .874)+Vector3.BACK*.012*k)
   var pieces=[]
   for k in 5: pieces.append(ctx.rod(n,points[k],points[k+1],.036-k*.002,bone,3 if k==4 else 2))
   h.ribs.append(pieces)
  var hip=rings[5][3 if d==1 else 9]
  ctx.rod(n,spine.back(),hip*.81+Vector3.UP*.11,.083,bone)
  ctx.rod(n,spine[1],Vector3(d*(.45+.12*h.t)*.445,.605,-.352),.069,bone)
 var first_head=n.get_child_count()
 ctx.carcasses.build_skull(h)
 var jaw=h.hide[1].mesh.get_meta("rings")
 for side in [-1,1]:
  var edge=4 if side==1 else 6
  for i in range(1,5):
   var p=jaw[i][edge].lerp(jaw[i][5],.22)
   var b=jaw[i+1][edge].lerp(jaw[i+1][5],.22)
   ctx.rod(n,p,b,.049,bone)
   h.dental.append(ctx.shape(n,p+Vector3.UP*.027,Vector3(.035,.062,.043),bone,3))
 for part in h.anchors:
  if part.has_meta("orbit"):
   var eye=part.position
   h.dental.append(ctx.shape(n,eye*Vector3(.79,1,1),Vector3(.073,.119,.135),"301b22",1))
   h.eye=eye.abs()*Vector3(1,1,-1)
 for i in range(first_head,n.get_child_count()): n.get_child(i).set_meta("cranial",true)
 for leg in h.legs:
  # Follow the same ring centers and hip pivot as the animated leg.
  var joint=ctx.group(leg)
  joint.scale=Vector3.ONE/leg.scale
  var centers=leg.get_meta("centers")
  centers=centers.duplicate()
  centers[0]=centers[0].lerp(centers[1],.16)
  centers[4]=centers[4].lerp(centers[3],.47)
  for i in range(1,centers.size()):
   ctx.rod(joint,centers[i-1],centers[i],.039,bone)
   if i<centers.size()-1:
    ctx.shape(joint,centers[i],Vector3.ONE*.059,bone,1)
  ctx.rod(joint,centers[0],centers[1],.093,meat)
  for segment in joint.get_children(): segment.hide()
  leg.set_meta("joint",joint)
 ctx.rod(n,Vector3(0,.619,.512),Vector3(.01,.641,.608),.047,bone)
 h.inner=[]
 for part in n.get_children():
  if part in h.hide or part in h.anchors or part in h.legs or not part is MeshInstance3D: continue
  # Reveal internal geometry only within a wound, even when viewed from below.
  part.set_meta("bounds",part.transform*part.get_aabb())
  var mask=ShaderMaterial.new()
  mask.shader=ctx.interior_shader
  if part in h.plates: mask.set_shader_parameter("socket",h.eye)
  mask.set_shader_parameter("piece",part.transform)
  mask.set_shader_parameter("hide_color",part.mesh.surface_get_material(0).albedo_color)
  part.material_override=mask
  part.visible=false
  h.inner.append(part)

# Map the coarse ellipsoid collision to the actual faceted hide. Without this,
# a small round can leave a wound entirely above a sloping polygon.
func skin_point(part,q):
 if not part.mesh.has_meta("faces"): part.mesh.set_meta("faces",part.mesh.get_faces())
 var skin_faces=part.mesh.get_meta("faces")
 var ray=part.transform.affine_inverse()*q
 if ray.length_squared()<.000001: return q
 for i in range(0,skin_faces.size(),3):
  var hit=Geometry3D.ray_intersects_triangle(Vector3.ZERO,ray,skin_faces[i],skin_faces[i+1],skin_faces[i+2])
  if hit!=null: return part.transform*hit
 return q

# 96 slices in a 12 by 8 atlas. Minimum signed distance makes damage
# cumulative with constant GPU work regardless of round count.
func damage_cell(q):
 return (q-Vector3(0,.60,-.18))/.03+Vector3(24,24,48)

func stamp_damage(owner,q:Vector3,r:float):
 if not owner.has_meta("damage_image"):
  var blank=Image.create(576,384,false,Image.FORMAT_R8)
  blank.fill(Color.WHITE)
  owner.set_meta("damage_image",blank)
 var img:Image=owner.get_meta("damage_image")
 var c:Vector3=damage_cell(q)
 var reach:float=(r+.103)/.03
 var edge:float=(r+.12)/.03
 var lo=Vector3i((c-Vector3.ONE*reach).floor().max(Vector3.ZERO))
 var hi=Vector3i((c+Vector3.ONE*reach).ceil().min(Vector3(47,47,95)))
 # R8 stores one byte per sample. Only visit the part of each row
 # intersecting the wound, avoiding per-voxel Image calls.
 var pixels:=img.get_data()
 for z:int in range(lo.z,hi.z+1):
  var tile:int=(z%12)*48+floori(z/12.)*48*576
  var dz:float=(z-c.z)*(z-c.z)
  for y:int in range(lo.y,hi.y+1):
   var yz:float=dz+(y-c.y)*(y-c.y)
   if yz>reach*reach: continue
   var span:=sqrt(edge*edge-yz)
   var row:int=tile+y*576
   for x:int in range(maxi(lo.x,ceili(c.x-span)),mini(hi.x,floori(c.x+span))+1):
    var value:=clampi(int((sqrt(yz+(x-c.x)*(x-c.x))*.03-r+.12)*255./.24),0,255)
    if value<pixels[row+x]: pixels[row+x]=value
 img.set_data(576,384,false,Image.FORMAT_R8,pixels)
 if owner.has_meta("damage_map"):
  owner.get_meta("damage_map").update(img)
 else:
  owner.set_meta("damage_map",ImageTexture.create_from_image(img))
 return owner.get_meta("damage_map")

func wound(h,q,r):
 if not h.has("impacts"):
  anatomy(h)
  h.impacts={}
 var cell=Vector3i(damage_cell(q).round())
 var hit=Vector4(q.x,q.y,q.z,r)
 if not h.impacts.has(cell) or h.impacts[cell].w<r: h.impacts[cell]=hit
 h.wounds=[hit]
 var atlas=stamp_damage(h.n,q,r)
 var open_wound=h.life<=0 or h.t!=2
 # Remember which parts each hit reaches while armor is intact. On death
 # each part is visited once regardless of how many rounds hit the Titan.
 prune_details(h,q,r,open_wound)
 for part in h.inner:
  if part.visible: continue
  if not part.has_meta("pending_cut") and not part.get_meta("bounds").grow(r+.02).has_point(q): continue
  if open_wound:
   part.material_override.set_shader_parameter("damage_map",atlas)
   part.show()
  else: part.set_meta("pending_cut",true)
 for part in h.hide:
  if open_wound and part.material_override.shader!=ctx.wound_shader:
   part.material_override.shader=ctx.wound_shader
   part.material_override.next_pass=tissue_layer(part)
   part.material_override.set_shader_parameter("piece",part.transform)
   part.material_override.set_shader_parameter("hide_color",part.mesh.surface_get_material(0).albedo_color)
  part.material_override.set_shader_parameter("damage_map",atlas)
 var p=h.n.to_global(q)
 var outward=(q-Vector3(0,.58,0)).normalized()
 var intensity=clampf(r/.22,.22,1.25)
 for i in ceili(5*intensity):
  var v=h.n.global_basis*outward*randf_range(.6,2.7)+Vector3(randf_range(-1,1),randf_range(.4,2.2),randf_range(-1,1))
  var piece=ctx.shape(ctx.world,p,Vector3.ONE*randf_range(.026,.095)*intensity,["721320","bd262e","99222b"][i%3],1)
  ctx.fx.append([piece,randf_range(.26,.65),v])
 var pool=Vector3(p.x,ctx.terrain.floor_at(p)+.026,p.z)
 var mark_pool=stain(pool,r,r*.765,"671622")
 mark_pool.set_meta("owner_hog",h.n.get_instance_id())
 ctx.blood_pools.append(mark_pool)
 if ctx.blood_pools.size()>140: ctx.blood_pools.pop_front().queue_free()

func titan_blast_legs(h,q,damage,direction):
 # Rank by fixed hip anchors so network peers agree even mid-stride.
 var exposed=[]
 for j in 4:
  if h.legs[j].visible: exposed.append(j)
 exposed.sort_custom(func(a,b): return q.distance_squared_to(h.legs[a].get_meta("hip"))<q.distance_squared_to(h.legs[b].get_meta("hip")))
 # Body damage was already applied. Only accumulate limb wear here.
 for rank in mini(2,exposed.size()):
  var j=exposed[rank]
  h.leg_wear[j]+=damage*(.32 if rank==0 else .12)
  if h.leg_wear[j]>=TITAN_LEG_HP:
   ctx.carcasses.break_leg(h,h.legs[j].position,direction,j)

func injure(h,q,damage,zone,direction=Vector3.ZERO,cartridge="",gun_id=-1,shooter=ctx.party.sim_id,leg_index=-1):
 if zone=="leg" and leg_index<0: leg_index=h.legs.find(closest_leg(h,q))
 if ctx.level_id==ctx.farm.LEVEL and (not ctx.party.active or ctx.party.hosting) and cartridge!="" and zone!="blast":
  damage*=1.+.35*ctx.farm_run.loot.rank(shooter,gun_id)
  if ctx.farm_run.loot.hot>0.: damage*=2.
  if ctx.farm_run.owns(6,shooter): damage*=1.3
  if zone in ["head","snout"] and ctx.farm_run.owns(2,shooter): damage*=1.5
  if ctx.farm_run.frenzy>0.: damage*=1.5
 if ctx.party.active and ctx.party.hosting: ctx.party.hog_hit.rpc(ctx.party.round_id,h.net_id,q,damage,zone,direction,cartridge,gun_id,shooter,leg_index)
 if h.get("head_lost",false) and zone in ["head","snout"]: return
 var dead=h in ctx.bodies
 if not dead and not h in ctx.hogs: return
 var head=zone in ["head","snout"]
 var blast=zone=="blast"
 var armored=h.t==2 and not dead
 var skull_factor=1.32 if armored else 1.8
 var leg_factor=.42 if armored else .68
 var amount=damage*(skull_factor if head else (leg_factor if zone=="leg" else 1.))
 if not dead:
  h.life-=amount
  if zone=="leg":
   h.leg_damage+=amount
   h.limp=not armored or h.leg_damage>=65
   h.weak_leg=leg_index
   if armored and leg_index>=0: h.leg_wear[leg_index]+=amount
  if h.t: h.alert=15.
  if ctx.party.is_local_hit(shooter): ctx.mark=.22
 # A fatal blast will replace the model immediately. Skip constructing the
 # interior, wound materials and skull tiles for an actor that won't render.
 var destroyed=blast and h.life<=0 and (amount>=57 or not dead)
 var bullet=cartridge!=""
 var entry=ctx.CARTRIDGES[cartridge][0] if bullet else clampf(.151+amount*.00122,.17,.38)
 var limit=ctx.CARTRIDGES[cartridge][1] if bullet else .49
 if bullet and zone in ["head","body"]:
  var surface=h.hide[1 if head else 0]
  var projected=skin_point(surface,q)
  if head and cartridge in [".308 Win",".338 Lapua"] and not direction.is_zero_approx():
   # Project along the bullet path instead of towards the skull center.
   var ray=(h.n.global_basis.inverse()*direction).normalized()
   var start=q-surface.position-ray*.75
   var faces=surface.mesh.get_faces()
   var nearest=INF
   for i in range(0,faces.size(),3):
    var p=Geometry3D.ray_intersects_triangle(start,ray,faces[i],faces[i+1],faces[i+2])
    if p!=null and start.distance_to(p)<nearest:
     nearest=start.distance_to(p)
     projected=surface.position+p
  q=projected
 if zone=="leg":
  entry=minf(entry,.117)
  limit=minf(limit,.147)
 if blast: entry=clampf(.22+amount*.0014,.25,.8)
 var r=entry
 var repeated=false
 for hole in h.get("impacts",{}).values():
  if q.distance_to(Vector3(hole.x,hole.y,hole.z))<hole.w+.024:
   repeated=true
   r=maxf(r,minf(hole.w+entry*.22,limit))
 if h.life>0:
  if armored: r=minf(.106,r*.62)
  elif not bullet: r=minf(r,.188)
 var perforated=not dead and h.life<=0 and head and cartridge in [".308 Win",".338 Lapua"]
 if not destroyed: wound(h,q,r)
 if perforated: ctx.carcasses.sniper_exit(h,q,direction,cartridge)
 if zone=="leg": leg_mark(h,q,r)
 if direction.is_zero_approx(): direction=(h.n.global_basis*(ctx.CENTER-q)).normalized()
 if not dead and h.life<=0:
  var money=ctx.payout[h.t]
  if ctx.level_id==ctx.farm.LEVEL: money=ctx.farm_run.score(h,shooter,money)
  ctx.earned+=money
  if not ctx.party.active or ctx.party.hosting:
   if ctx.party.sim_id==1: ctx.data.cash+=money
   else: ctx.party.bank.cash+=money
   if ctx.party.sim_id==1: ctx.profile.save()
  ctx.say(ctx.TYPES[h.t].to_upper()+"    + $"+str(money),1.65)
  ctx.hogs.erase(h)
  ctx.bodies.append(h)
  h.head_lost=h.t==0 and head and gun_id in [5,6,7]
  ctx.carcasses.fallen(h,q)
  if h.head_lost: burst_forager(h,direction)
 elif dead and h.t==0 and head and (gun_id in [5,6,7] or cartridge in [".338 Lapua","12 ga Buckshot"]):
  h.head_lost=true
  ctx.carcasses.remove_hog_link(h,h.neck)
  burst_forager(h,direction)
 if destroyed:
  ctx.carcasses.shatter(h,direction,amount)
  return
 if h.life>0 and armored:
  if blast: titan_blast_legs(h,q,amount,direction)
  elif zone=="leg" and leg_index>=0 and h.leg_wear[leg_index]>=TITAN_LEG_HP:
   ctx.carcasses.break_leg(h,q,direction,leg_index)
  return
 var fracture=not bullet or ctx.CARTRIDGES[cartridge][0]>=.15 or (repeated and r>=.13)
 if perforated:
  ctx.carcasses.break_skull(h,q,direction,3)
 elif head and fracture and (damage>=145 or repeated or blast):
  ctx.carcasses.break_skull(h,q,direction,2 if damage>=145 else 1)
 elif zone=="leg" and fracture and (damage>=90 or repeated):
  ctx.carcasses.break_leg(h,q,direction,leg_index)
 elif zone=="body" and fracture and (repeated or damage>=90):
  ctx.carcasses.break_rib(h,q,direction)
 if h.life<=0 and not h.has("rest_y"):
  # Set launch velocity explicitly, including on the frame the body is registered.
  var push=direction*minf(2.45,damage*.011)+Vector3.UP*.21
  h.rigid.sleeping=false
  h.rigid.linear_velocity=(h.rigid.linear_velocity+push).limit_length(4.)
  var contact=h.neck.to_global(q) if head else h.n.to_global(q)
  for link in h.links:
   if (head and link.visual==h.neck) or (zone=="leg" and link.visual==closest_leg(h,q)):
    link.rb.apply_impulse(push*link.rb.mass*.63,contact-link.rb.global_position)
  var offset=contact-h.rigid.global_position
  h.rigid.angular_velocity=(h.rigid.angular_velocity+offset.cross(push)*1.15).limit_length(6.)

func leg_mark(h,q,r):
 var leg=closest_leg(h,q)
 if leg==null: return
 var material=ShaderMaterial.new()
 material.shader=ctx.bruise_shader if h.life>0 else ctx.wound_shader
 material.set_shader_parameter("piece",Transform3D.IDENTITY)
 material.set_shader_parameter("hide_color",leg.mesh.surface_get_material(0).albedo_color)
 var point=leg.transform.affine_inverse()*q
 var pose=Transform3D(Basis.from_scale(Vector3.ONE*.53),Vector3(0,.60,-.18))
 material.set_shader_parameter("piece",pose)
 material.set_shader_parameter("damage_map",stamp_damage(leg,pose*point,.53*clampf(3.4*r,.135,.49)))
 if h.life<=0: material.next_pass=tissue_layer(leg)
 leg.material_override=material
 for segment in leg.get_meta("joint").get_children():
  segment.visible=h.life<=0

func fit_fragment(rb):
 # Fit in the body frame so off-center rib segments and skull plates rest on the mesh.
 var vertices=PackedVector3Array()
 for part in rb.get_children():
  if not part is MeshInstance3D: continue
  if not part.mesh.has_meta("unique_points"):
   var unique={}
   var points:PackedVector3Array=part.mesh.get_meta("hull_points") if part.mesh.has_meta("hull_points") else part.mesh.get_faces()
   for point:Vector3 in points: unique[point]=true
   part.mesh.set_meta("unique_points",PackedVector3Array(unique.keys()))
  vertices.append_array(part.transform*part.mesh.get_meta("unique_points"))
 if vertices.size()<12: return
 var extent=0.
 for v in vertices: extent=maxf(extent,v.length())
 if extent<.075:
  var small=SphereShape3D.new()
  small.radius=maxf(.019,extent*.82)
  rb.get_child(0).shape=small
  return
 var hull=ConvexPolygonShape3D.new()
 hull.margin=.002
 hull.points=vertices
 rb.get_child(0).shape=hull

func stain(point,rx,rz,tint):
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 var rings=ceili(maxf(rx,rz)/.2)
 for i in 16:
  var a=i*TAU/16
  var b=(i+1)*TAU/16
  var v=Vector3(cos(a)*rx,0,sin(a)*rz)/rings
  var w=Vector3(cos(b)*rx,0,sin(b)*rz)/rings
  for j in rings:
   var p=ctx.terrain.on_surface(point+v*j)
   var t=ctx.terrain.on_surface(point+w*j)
   var q=ctx.terrain.on_surface(point+v*(j+1))
   var r=ctx.terrain.on_surface(point+w*(j+1))
   ctx.terrain.tri(st,p,q,r,tint)
   if j>0: ctx.terrain.tri(st,p,r,t,tint)
 var n=MeshInstance3D.new()
 n.mesh=st.commit()
 var mat=StandardMaterial3D.new()
 mat.albedo_color=Color(tint)
 mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 n.material_override=mat
 n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 ctx.world.add_child(n)
 return n

func burst_forager(h,direction):
 # The existing ragdoll keeps the torso and leg joints. No invisible head collider.
 h.neck.hide()
 h.hide[1].hide()
 for part in h.anchors:
  if part.has_meta("cranial"): part.hide()
 for part in h.inner.duplicate():
  if part.has_meta("cranial"):
   part.hide()
   h.inner.erase(part)
 h.plates.clear()
 h.dental.clear()
 var center=h.neck.to_global(ctx.CRANIUM)
 wound(h,Vector3(0,.662,-.484),.213)
 ctx.projectiles.burst(center,"8e2027")
 ctx.projectiles.burst(center,"581925")
 for i in 4:
  var outward=h.n.global_basis*Vector3(cos(i*PI*.5),.5,sin(i*PI*.5))
  var rb=ctx.ragdoll.physics_body(center+outward*.12,Vector3(.14,.117,.16)*h.s,.36)
  rb.set_meta("expire",ctx.elapsed+maxf(.05,ctx.CARCASS_TIME-h.get("decay_age",0.)))
  ctx.shape(rb,Vector3.ZERO,Vector3(.184,.158,.207)*h.s,"85232c" if i%2 else "591b26",1)
  if i%2==0: ctx.shape(rb,Vector3(.044,.054,0)*h.s,Vector3(.087,.059,.13)*h.s,"ebd6ae",1)
  ctx.carcasses.fling(rb,direction+outward,randf_range(3.4,6.1))
 ctx.sound.impact_sound(center,.78,-3)
