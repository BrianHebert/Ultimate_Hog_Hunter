extends "res://systems/system.gd"

# The test board by the camp: a hunter whose limbs are push buttons, and a big
# lever that turns the level from day to night.
const REACH=3.4
# Centre and half size on the board, seen from the front, then the limb it works.
const PADS=[["left",Vector2(-.78,1.34),Vector2(.1,.26),0],["right",Vector2(-.12,1.34),Vector2(.1,.26),1],
 ["lleg",Vector2(-.565,.83),Vector2(.105,.26),2],["rleg",Vector2(-.335,.83),Vector2(.105,.26),3],["head",Vector2(-.45,1.77),Vector2(.14,.15),4],
 ["all_back",Vector2(-.45,1.35),Vector2(.215,.25),5],["lever",Vector2(.72,1.27),Vector2(.33,.72),6]]
const NAMES=["LEFT ARM","RIGHT ARM","LEFT LEG","RIGHT LEG","HEAD"]
var board
var picked=-1
var pushed=0.
var pushed_pad=""
var labels=[]

func land():
 return ctx.lowland

func night():
 return land().map.dark

# Before the trees, so nothing grows through it.
func build():
 labels=[]
 board=land().assemble("board",ctx.world)
 var spot=land().map.board[0]
 var facing=land().map.board[1]
 var at=Vector3(spot.x,land().height(spot)-.03,spot.z)
 board.root.position=at
 board.root.rotation.y=facing
 land().wall(board.root,Vector2.ZERO,Vector2(1.4,.12))
 land().block(at+Vector3.UP*1.2,Vector3(2.7,2.4,.2),facing)
 for row in [["DAY",Vector2(.72,1.955)],["NIGHT",Vector2(.72,.595)]]:
  var n=Label3D.new()
  n.text=row[0]
  n.font_size=64
  n.pixel_size=.0014
  n.outline_size=0
  n.modulate=Color("f4e6c4")
  n.shaded=true
  board.root.add_child(n)
  n.position=Vector3(-row[1].x,row[1].y,-.066)
  n.rotation.y=PI
  labels.append(n)
 land().lights.board_lamp(board.root.transform)

func aimed():
 if not land().map.board: return -1
 if land().down>0. or land().puppet or land().trucks.riding() or land().trucks.bed or land().trucks.carried or land().looks.open: return -1
 var inv=board.root.global_transform.affine_inverse()
 var a=inv*ctx.cam.global_position
 var d=inv.basis*-ctx.cam.global_basis.z
 if a.z>-.1 or d.z<=.05: return -1
 var p=a+d*((-.09-a.z)/d.z)
 if p.distance_to(a)>REACH: return -1
 var q=Vector2(-p.x,p.y)
 for i in PADS.size():
  var off=(q-PADS[i][1]).abs()
  if off.x<PADS[i][2].x+.01 and off.y<PADS[i][2].y+.01: return i
 return -1

func press(k):
 if k==KEY_J and land().map.switchable:
  flip()
  return true
 if k!=KEY_F: return false
 var i=aimed()
 if i<0: return false
 var pad=PADS[i]
 pushed=.16
 pushed_pad=pad[0]
 ctx.sound.own("mat")
 var what=pad[3]
 if what==6: flip()
 elif what==5: land().limbs.clear()
 elif land().limbs.gone(what): land().limbs.restore(what)
 else: land().limbs.remove(what)
 return true

func flip():
 land().map.dark=not night()
 if land().map.board: ctx.data.low_night=night()
 ctx.profile.save()
 ctx.sound.own("switch",6.,.7)

func tick(dt):
 pushed=maxf(0.,pushed-dt)
 picked=aimed()
 if not land().map.board: return
 for pad in PADS:
  if pad[3]<5:
   var off=land().limbs.gone(pad[3])
   board.parts[pad[0]+"1"].node.visible=not off
   board.parts[pad[0]+"0"].node.visible=off
  var names=[pad[0]] if pad[3]>4 else [pad[0]+"1",pad[0]+"0"]
  for n in names:
   if pad[3]==6: continue
   var part=board.parts[n]
   part.node.position.z=part.rest.z+(.035 if pushed>0. and pushed_pad==pad[0] else 0.)
   part.node.scale=Vector3.ONE*(1.07 if picked>=0 and PADS[picked][0]==pad[0] else 1.)
 # Handle up for day, down for night.
 var stick=board.parts.lever.node
 stick.rotation.x=lerpf(stick.rotation.x,-.85 if night() else .85,1.-exp(-dt*13.))
 for n in 2:
  board.parts["sun%d"%n].node.visible=bool(n)!=night()
  board.parts["moon%d"%n].node.visible=bool(n)==night()

func hud():
 if picked<0: return
 var what=PADS[picked][3]
 var text="MAKE IT "+("DAY" if night() else "NIGHT")
 if what==5: text="PUT EVERYTHING BACK"
 elif what<5: text=("PUT BACK " if land().limbs.gone(what) else "REMOVE ")+NAMES[what]
 ctx.rect(465,606,350,38,ctx.INK)
 ctx.center(631,"F   "+text,16,ctx.GOLD)
