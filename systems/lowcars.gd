extends RefCounted

# The measurements of everything on four wheels. The truck's own numbers are the
# ones it always had. In car space the nose points down -z, the driver sits left.
# axles: half track, wheel radius, front and rear z. wide/nose/tail: the outline.
# sill and roof: height of the floor and the top. door: from and to along z.
const SHAPES={
 "wagon":{"axles":[1.17,.47,-1.94,2.22],"mass":Vector3(0,1.02,.14),"weight":1800.,"wide":1.36,"nose":-3.12,"tail":3.62,"sill":.6,"belt":1.4,"roof":2.2,"cab":[-1.27,.05],"door":[-1.48,-.2],"scuttle":-1.58,"limit":3.06,"top":22.,"seat":.56,"pad":[3.7,Vector2(0,.24),Vector2(1.34,3.3)]},
 "sedan":{"axles":[.87,.36,-1.45,1.4],"mass":Vector3(0,.66,.0),"weight":1150.,"wide":1.02,"nose":-2.62,"tail":2.45,"sill":.36,"belt":.96,"roof":1.55,"cab":[-.42,1.0],"door":[-.95,.2],"scuttle":-1.05,"limit":1.5,"top":28.,"seat":.42},
 "coupe":{"axles":[.9,.38,-1.55,1.3],"mass":Vector3(0,.6,-.1),"weight":1200.,"wide":1.06,"nose":-2.72,"tail":2.3,"sill":.34,"belt":.94,"roof":1.45,"cab":[-.12,.62],"door":[-.7,.55],"scuttle":-.8,"limit":1.6,"top":30.,"seat":.42},
 "ute":{"axles":[.92,.42,-1.55,1.6],"mass":Vector3(0,.78,-.05),"weight":1400.,"wide":1.08,"nose":-2.72,"tail":2.7,"sill":.5,"belt":1.14,"roof":1.8,"cab":[-.6,.3],"door":[-1.,.18],"scuttle":-1.1,"limit":1.9,"top":27.,"seat":.42},
 "van":{"axles":[.95,.4,-1.55,1.65],"mass":Vector3(0,.84,.1),"weight":1600.,"wide":1.12,"nose":-2.62,"tail":2.85,"sill":.46,"belt":1.2,"roof":2.12,"cab":[-.95,2.7],"door":[-1.4,-.2],"scuttle":-1.6,"limit":2.2,"top":25.5,"seat":.46}}
# Who comes along besides the driver: [where, side they lean out of].
const CREW={
 "sedan":[["front",1.],["rear",-1.],["rear",1.]],
 "coupe":[["front",1.]],
 "ute":[["bed",0.],["front",1.]],
 "van":[["hatch",0.],["front",1.]]}
const PAINT=["b23b34","d98a2b","3f6f8f","5d7a45","d9cba6","6a4f7d","3b4148","a8653a"]
static var made={}

static func shape(kind):
 if made.has(kind): return made[kind]
 var k=SHAPES[kind].duplicate(true)
 k.kind=kind
 var a=k.axles
 k.radius=a[1]
 k.axles=[Vector3(-a[0],a[1],a[2]),Vector3(a[0],a[1],a[2]),Vector3(-a[0],a[1],a[3]),Vector3(a[0],a[1],a[3])]
 if not k.has("pad"): k.pad=[Vector2(k.wide,(k.tail-k.nose)*.5).length(),Vector2(0,(k.nose+k.tail)*.5),Vector2(k.wide,(k.tail-k.nose)*.5)]
 # The driver's seat, and a sill, a bed or a hatch for the others.
 var sz=(k.cab[0]+k.door[1])*.5+.21
 k.drive=Vector3(-k.seat,k.roof-2.06,sz)
 k.front=Vector3(k.wide-.26,k.belt-.8,sz-.1)
 k.rear=Vector3(k.wide-.26,k.belt-.8,sz+.9)
 k.bed=Vector3(0,k.sill+.17,.95)
 k.hatch=Vector3(0,k.roof-.98,.95)
 # Circles another car runs into.
 k.dots=[]
 if kind=="wagon":
  for x in [-1.1,0.,1.1]:
   for z in [-2.8,-1.4,0.,1.4,2.9]: k.dots.append(Vector3(x,.6,z))
 else:
  for x in [-k.wide+.24,0.,k.wide-.24]:
   for i in 4: k.dots.append(Vector3(x,.5,lerpf(k.nose+.3,k.tail-.3,i/3.)))
 made[kind]=k
 return k
