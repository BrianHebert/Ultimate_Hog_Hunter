extends "res://systems/lowtown.gd"

# A gun shop and a clothes shop in every town. The guns on the wall are real ones: look at
# one and buy it, or swap it into your hands if it is yours. The mirror in the clothes shops
# is the one from the lodge, which goes wherever you are. The keepers are townsfolk.
var rows=[]
var wall=null            # the shop whose guns hang right now
var guns=[]
var look=0.
var mirror_at=null

func _init(g=null):
 super(g)
 key="shopfolk"
 mine="-"

func things():
 rows=[]
 wall=null
 guns=[]
 mirror_at=null
 for q in map().info.shops:
  var r={"id":q.id,"kind":q.kind,"name":q.name,"p":v3(q.at),"yaw":q.at[3],"guns":q.guns.map(func(w): return Transform3D(Basis(Vector3.UP,w[3]),v3(w))),"glass":null}
  if q.glass!=null:
   r.glass=Transform3D(Basis(Vector3.UP,q.glass[3]),v3(q.glass))
   r.floor=q.glass[4]-28.
   map().firm("mirror",r.glass*Transform3D(Basis(Vector3.UP,-PI*.5),Vector3(.03,-1.25,0)),.9)
  rows.append(r)

func v3(q): return Vector3(q[0]-map().OFF.x,q[1]-28.,q[2]-map().OFF.y)

func tick(dt):
 if G==null: return
 look-=dt
 if look<=0.:
  look=.4
  near=false
  var gun=null
  var wear=null
  for r in rows:
   var d=Vector2(ctx.origin.x-r.p.x,ctx.origin.z-r.p.z).length()
   if d<130.: near=true
   if d<42. and r.guns and (gun==null or d<gun[0]): gun=[d,r]
   if d<30. and r.glass!=null and (wear==null or d<wear[0]): wear=[d,r]
  if gun!=null and (wall==null or wall!=gun[1]): hang(gun[1])
  if gun==null and wall!=null: hang(null)
  var to=wear[1] if wear!=null else null
  if to!=mirror_at and not land().looks.open:
   mirror_at=to
   if to==null: map().mirror.home()
   else: map().mirror.move(to.glass,to.floor-to.glass.origin.y)
 if near: people(dt)

func hang(r):
 for n in guns:
  if is_instance_valid(n): n.queue_free()
 guns=[]
 wall=r
 if r==null: return
 if map().dark_steel==null: map().hang_guns()
 var tight=.82 if r.id=="kn_guns" else 1.
 for i in 9:
  var kit=ctx.data.kits[i].duplicate()
  while kit.size()<6: kit.append(0)
  var g=land().body.build_gun(ctx.world,i,kit)
  g.flash.hide()
  var small=i in [0,1]
  g.root.transform=r.guns[i]*Transform3D(Basis(Vector3.UP,PI*.5).scaled(Vector3.ONE*(1.9 if small else 1.28)*tight),Vector3(-.05 if small else -.24*tight,.05,.05))
  if i not in ctx.data.owned:
   for m in g.root.find_children("*","MeshInstance3D",true,false): m.material_override=map().dark_steel
  guns.append(g.root)

# Inside a gun shop?
func at_wall(): return wall!=null and Vector2(ctx.origin.x-wall.p.x,ctx.origin.z-wall.p.z).length()<7. and absf(ctx.origin.y-wall.p.y)<2.

func inside(): return at_wall() or mirror_at!=null and Vector2(ctx.origin.x-mirror_at.p.x,ctx.origin.z-mirror_at.p.z).length()<7. and absf(ctx.origin.y-mirror_at.p.y)<2.

# The gun under the crosshair, -1 for none.
func pick():
 if not at_wall(): return -1
 # The keeper comes first when you look him in the face.
 var f=facing()
 if f and (f.e.p+Vector3.UP*1.4-ctx.cam.global_position).normalized().dot(-ctx.cam.global_basis.z)>.88: return -1
 var from=ctx.cam.global_position
 var dir=-ctx.cam.global_basis.z
 var best=-1
 var score=1.
 for i in 9:
  var g=wall.guns[i]
  var l=g.affine_inverse()
  var a=l*from
  var d=l.basis*dir
  if a.z<.2 or a.z>5.4 or d.z>-.15: continue
  var hit=a+d*(-a.z/d.z)
  var s=maxf(absf(hit.x)/(.86 if wall.id!="kn_guns" else .8),absf(hit.y)/(.37 if wall.id!="kn_guns" else .29))
  if s<score:
   score=s
   best=i
 return best

# What is yours goes straight into your hands, in place of what you hold.
func take(i):
 var d=ctx.data
 if i!=d.gun and i!=d.secondary:
  ctx.edit_slot=int(land().arms.id==d.secondary)
  ctx.selected=i
  ctx.profile.assign_weapon()
 land().arms.refit()
 land().arms.equip(i)
 ctx.profile.save()
 ctx.say(ctx.guns[i][0].to_upper()+"   IN HAND",2.)
 ctx.sound.own("ui_switch",-2.)

func station():
 if mirror_at==null or land().looks.open: return ""
 var l=mirror_at.glass.affine_inverse()*(ctx.origin+Vector3.UP*1.25)
 if absf(l.y)>1.2 or l.x>-.2 or l.x<-2.9 or absf(l.z)>1.5: return ""
 var d=mirror_at.glass.basis.inverse()*(-ctx.cam.global_basis.z)
 return "WARDROBE" if d.x>.35 else ""

func at_ease(): return super() and ctx.porch.station=="" and ctx.porch.sheet==""
func offer(): return "talk" if at_ease() and facing() else ""
func hud():
 if offer()=="talk": land().trucks.hint("F   TALK TO "+facing().name)
func press(k):
 if k!=KEY_F or offer()!="talk": return false
 var f=facing()
 f.line+=1
 f.says=4.2
 ctx.sound.hear("man_notice",f.e.p+Vector3.UP*1.6,-13.,.95+.02*fposmod(f.long,7.))
 return true
func state(): return []
func receive(_s): pass
func asked(_w,_a=null): pass
func heard(_w,_a): pass
func watch(): pass
func always(_dt): pass
func moves(_dt): pass
