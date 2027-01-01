extends RefCounted

# A public county loop with cross-valley connections. No road depends on a job.
const MAIN=[
 [-91,232],[-53,198],[5,170],[60,163],[123,163],[158,173],[173,141],[197,132],
 [231,96],[240,38],[224,-12],[193,-62],[178,-119],[152,-160],
 [113,-163],[70,-163],[19,-172],[-38,-179],[-102,-161],[-157,-163],
 [-207,-139],[-232,-85],[-218,-30],[-226,16],[-206,28],[-221,87],[-199,148],
 [-157,202],[-119,234],[-91,232]]
const BRANCHES=[
 # Barn crossroads and covered river bridge.
 [[-218,-30],[-190,-36],[-146,-31],[-113,-2],[-67,14],[-29,15],[-20,12],[0,7],[38,0],[74,0],[123,0],[163,-21],[193,-62]],
 [[5,170],[0,134],[0,84],[0,32],[0,7],[0,-20],[0,-84],[0,-127],[19,-172]],
 [[0,126],[22,108],[30,84],[30,36],[38,0],[30,-47],[30,-84],[29,-132],[19,-172]],
 # The long drive past pasture, river and old mill.
 [[-119,234],[-93,268],[-8,284],[56,262],[97,226],[123,163]],
 [[158,173],[201,199],[251,167],[231,96]],
 [[123,163],[141,110],[130,57],[123,0],[131,-69],[152,-160]],
 [[240,38],[192,58],[130,57]],
 # Western freight road and the causeway between the silos and orchard.
 [[-157,202],[-125,160],[-92,116],[-83,63],[-67,14],[-85,-47],[-102,-106],[-102,-161]],
 [[-206,28],[-170,14],[-169,-15],[-170,-46],[-170,-82],[-157,-122],[-157,-163]],
 [[-232,-85],[-206,-106],[-157,-122],[-102,-106],[-61,-111],[0,-127]],
 [[-199,148],[-154,119],[-92,116],[-35,126],[0,134]],
 [[-170,14],[-147,65],[-154,119]],
 # The high circuit. Three separate approaches to the landing field.
 [[-207,-139],[-222,-208],[-187,-255],[-117,-277],[-67,-295],[-20,-300],[18,-282],[70,-261],[101,-217],[113,-163]],
 [[-157,-163],[-168,-207],[-140,-234],[-117,-277]],
 [[-102,-161],[-105,-187],[-105,-231],[-72,-253],[-67,-295]],
 [[19,-172],[8,-207],[-23,-239],[-20,-300]],
 [[152,-160],[162,-211],[185,-249],[156,-285],[70,-261]],
 [[178,-119],[220,-149],[247,-218],[185,-249]],
 # Farm lanes connect the work sites to the county loop.
 [[-91,232],[-101,212],[-104,186],[-100,148],[-92,116]],
 [[158,173],[158,126],[166,93],[192,58]],
 [[224,-12],[211,-65],[211,-112],[220,-149]],
 [[-29,15],[-47,-7],[-47,-32],[-63,-63],[-85,-47]],
 [[152,-160],[135,-201],[135,-254],[156,-285]]]
var route=PackedVector2Array()
var lanes=[]
var mask=PackedByteArray()
const STRIDE=640

func bake():
 mask.resize(STRIDE*704)
 mask.fill(0)
 lanes.clear()
 for branch in BRANCHES: lanes.append(trace(branch,5.5,1))
 route=trace(MAIN,7.,2)

func trace(knots,radius,kind):
 var curve=Curve2D.new()
 curve.bake_interval=1.5
 for i in knots.size():
  var p=Vector2(knots[i][0],knots[i][1])
  var a=knots[maxi(0,i-1)]
  var b=knots[mini(i+1,knots.size()-1)]
  var tangent=Vector2(b[0]-a[0],b[1]-a[1]).limit_length(36.)/6.
  curve.add_point(p,-tangent,tangent)
 var path=curve.get_baked_points()
 for p in path:
  for z in range(ceili(p.y-radius),floori(p.y+radius)+1):
   var dx=sqrt(maxf(0.,radius*radius-(p.y-z)*(p.y-z)))
   var base=(z+352)*STRIDE+320
   for x in range(ceili(p.x-dx),floori(p.x+dx)+1): mask[base+x]=kind
 return path

func road(p:Vector2):
 if absf(p.x)>318. or absf(p.y)>350. or mask.is_empty(): return 0
 return mask[(roundi(p.y)+352)*STRIDE+roundi(p.x)+320]

func chart(ui,mid,scale):
 for path in lanes:
  var line=PackedVector2Array()
  for i in range(0,path.size(),4): line.append(mid+path[i]*scale)
  ui.draw_polyline(line,Color("dfcea5"),1.3,true)
 var road_line=PackedVector2Array()
 for i in range(0,route.size(),3): road_line.append(mid+route[i]*scale)
 ui.draw_polyline(road_line,Color("ffbf50"),2.5,true)
