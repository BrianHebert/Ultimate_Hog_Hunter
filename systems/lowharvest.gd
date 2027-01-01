extends "res://systems/system.gd"

# The Harvest Flats run: waves, seven jobs, gun racks, perks, the mystery chest,
# ammo crates, relays and drops. Points are spent, dollars are banked.
const SIZES=[0,8,11,14,17,19,21,24,28]
const TITANS=[0,0,0,0,0,1,1,1,1]
const CARRY=[105,42,150,100,60,25,32,36,225]
const PERKS=[
 ["Second wind",450,"Heal 5 HP per kill"],
 ["Demolition",550,"Refills give 3 grenades and 2 mines"],
 ["Deadeye",650,"+50% headshot damage"],
 ["Trail legs",475,"Sprint 20% faster"],
 ["Cold steel",650,"Half minigun heat"],
 ["Thick hide",600,"Half bite damage"],
 ["Heavy hitter",850,"+30% gun damage"]]
const TITLES=["","Open season","Dust runners","The choir","Battering rams","Gold rush","Night riders","Last stand","Get out"]
const HINTS=["E at a gun rack buys its perk","Chain 5 kills for a damage boost","Orange runners sprint around your flanks","Drop the gold howlers before they rally the pack","Blue bruisers shove hunters and hammer tires","Fight near the marked rack for double pay","Fast packs and a Titan in the dark","Mixed packs and two Titans","Keep the landing field clear until it leaves"]
const JOBS=[
 ["RANCH POWER",["Take the fuel can","Fuel the generator"],"2 s ammo refills all run",[.6,2.]],
 ["WINDMILL",["Release the mill brake","Guard the hopper"],"Sell flour for 600 PT",[1.4,5.]],
 ["HAY YARD",["Collect the hay bales"],"Pad the tires against 8 bites",[.85,.85,.85]],
 ["BARN WORKSHOP",["Take the tool kit","Restore the press"],"Truck repairs twice as fast",[.6,2.5]],
 ["SILO EXPORT",["Open the grain valves"],"Ammo, explosives and turret belts",[2.,2.]],
 ["ORCHARD",["Gather the apple crates"],"+50 HP and full healing at breaks",[.9,.9,.9]],
 ["RESCUE RADIO",["Raise the antenna","Guard the radio"],"Resupply now and at pickup",[2.,7.]]]
# Model and place of every job step, from its site.
const STEPS=[
 [["fuelcan",7,5],["genset",-5,-10]],
 [["machine",4,9],["hopper",2.5,-10]],
 [["bales",13,-9],["bales",-13,-3],["bales",1,13]],
 [["toolkit",3,29],["machine",-7,8]],
 [["valve",-8,-3],["valve",2,-6]],
 [["fruitbox",-14,-8],["fruitbox",12,-13],["fruitbox",9,12]],
 [["machine",-4,-8],["radio",5,-9]]]
const GROUPED=[2,4,5]
const COST=[1000,2000]
const PRICE=650
const POOL=[1,2,2,3,4,4,5,7,7,8]
const SPIN=3.2
const OFFER=15.
const REST=65.
const DROPS=[["Belt rush","ffb54c"],["Payday","ffe064"],["Field kit","68ffc0"],["Hot lead","ff7855"]]
const PLAIN=0
const RUNNER=1
const HOWLER=2
const BRUISER=3
var map
var wave=0
var wave_size=0
var pending=0
var delay=10.
var next_pack=0.
var titans_left=0
var titan_budget=0
var packs=0
var bonus=0
var spent=0
var perks=[]
var tuned={}
var event=0
var upcoming=1
var order=[]
var bounty=0
var streak=0
var window=0.
var frenzy=0.
var lure=0.
var horn_wait=0.
var rally=0.
var warning=0.
var banner=""
var banner_left=0.
var crates=[]
var racks=[]
var cooled={}
var filling=0.
var done=0
var claimed=-1
var phase=0
var work=[0.,0.,0.]
var carrying=false
var steps=[]
var arrow
var hand
var guards=0
var relay=-1
var relay_node
var relay_time=0.
var salvage=-1
var cases=[]
var found=0
var drop={}
var drop_in=5
var payday=0.
var hot=0.
var chest
var chest_at=0
var chest_state=""
var chest_left=0.
var chest_gun=-1
var chest_show
var rolls=4
var calling=0.
var called=false
var countdown=-1.
var lost_for=0.
var ended=false

func W(): return ctx.party.wire

func land():
 return ctx.lowland

func lift(p): return Vector3(p.x,land().height(p),p.z)

func say(text,time=3.5):
 banner=text
 banner_left=time

func balance(): return ctx.earned+bonus-spent
func owns(i): return i in perks
func earned(i): return (done&(1<<i))!=0
func jobs_done():
 var n=0
 for i in 7: n+=int(earned(i))
 return n

# ---------------------------------------------------------------- the places

func build():
 for i in map.SITES.size():
  var s=map.SITES[i]
  var c=s[1]
  var crate=c+Vector3(-3.2,0,1.)
  crates.append(lift(crate))
  map.prop("ammo",crate,.15,1.15,Vector2(.98,.53),.95)
  var spot=c+Vector3(3.2,0,.4)
  racks.append(lift(spot)+Vector3(0,0,1.3))
  var rack=map.prop("gunrack",spot,.0,1.1,Vector2(1.25,.2),2.6)
  var shown=land().body.build_gun(rack,s[2],[0,0,0,2 if s[2]==5 else 0,0,0])
  shown.root.position=Vector3(.12,1.5,.2)
  shown.root.rotation.y=PI*.5
  shown.root.scale=Vector3.ONE*(2. if s[2]==1 else 1.35)
  shown.flash.hide()
  sign_text(rack,Vector3(0,2.42,.17),s[0].to_upper(),.0052,Color("5a3a24"))
  sign_text(rack,Vector3(0,1.06,.09),"%s   %d PT"%[s[4],s[3]],.0045,Color("fff0c8"))
  land().lights.omni(rack.position+Vector3(0,2.1,1.2),"ffd594",5.,.9)
  var row=[]
  for q in STEPS[i]:
   var p=lift(c+Vector3(q[1],0,q[2]))
   var n=land().place(q[0],p,.3*q[1],1.15)
   if q[0] in ["machine","genset","hopper","radio","valve"]: land().wall(n,Vector2.ZERO,Vector2(.85,.5) if q[0] in ["machine","genset","radio"] else Vector2(.45,.45))
   if q[0] in ["fuelcan","toolkit"]:
    # Small things wait on a crate, not in the grass.
    map.prop("crate",p,.3*q[1],1.1,Vector2(.38,.38),.7)
    n.position.y+=.8
   row.append([p,n])
  steps.append(row)
 chest_at=3
 var e=land().assemble("chest",ctx.world)
 chest=e
 arrow=MeshInstance3D.new()
 arrow.mesh=land().faces([[Vector3(-.3,.4,0),Vector3(.3,.4,0),Vector3(0,0,0),Color("ffb52a",0.)],[Vector3(.3,.4,0),Vector3(-.3,.4,0),Vector3(0,0,0),Color("ffb52a",0.)]])
 arrow.material_override=land().skin
 ctx.world.add_child(land().off(arrow))
 arrow.hide()

func sign_text(parent,at,text,size,color):
 var n=Label3D.new()
 n.text=text
 n.font_size=64
 n.pixel_size=size
 n.outline_size=0
 n.modulate=color
 n.position=at
 parent.add_child(n)
 return n

func place_chest(i):
 var c=map.SITES[i][1]
 var p=lift(c+Vector3(.2,0,-3.8))
 chest.root.position=p
 chest.root.rotation.y=0.
 if chest.has("pad"): land().pads.erase(chest.pad)
 land().wall(chest.root,Vector2.ZERO,Vector2(1.1,.56))
 chest.pad=land().pads[-1]

func begin():
 place_chest(chest_at)
 order=[0,1,2,3,4,5,6,7,8]
 for pair in [2,4]:
  if randf()<.5:
   order[pair]=pair+1
   order[pair+1]=pair
 bounty=order.find(5)-1
 rolls=randi_range(3,6)
 drop_in=randi_range(4,6)
 land().arms.stock=CARRY.duplicate()
 land().arms.ammo_ready()
 say("RANCH FIRST   /   WAVE 1 IN 10 SECONDS",6.)

# ---------------------------------------------------------------- waves

func breather():
 if wave<7: upcoming=order[wave+1]
 else:
  var pool=[2,3,4,5,6,7]
  pool.erase(event)
  upcoming=pool.pick_random()
 if upcoming==5: bounty=randi_range(0,6)
 if wave%2==1:
  var first=randi_range(0,6)
  set_relay(first,(first+randi_range(1,6))%7)

func begin_wave():
 wave+=1
 event=upcoming
 titans_left=TITANS[wave] if wave<7 else 2+floori((wave-7)/4.)
 titan_budget=titans_left
 packs=0
 pending=SIZES[mini(wave,8)]+maxi(0,wave-8)*3+(W().hunters().size()-1)*(1+mini(wave,8)/3)
 wave_size=pending
 next_pack=0.
 lost_for=0.
 ctx.sound.own("wave")
 say("WAVE %d   /   %s"%[wave,TITLES[event].to_upper()],3.)

func living():
 var out=[]
 for e in land().actors:
  if not e.dead and not e.person: out.append(e)
 return out

var remaining=0
func left(): return living().size()+pending if W().boss() else remaining

func sky():
 # Afternoon runs down to sunset over five waves, and the sixth is night.
 if wave<=5: return snappedf(clampf((wave-1)*.085,0.,.36),.02)
 return 1.

func spawn_spot(around,near,far,wide):
 for i in 40:
  var a=randf()*TAU
  var p=around+Vector3(sin(a),0,cos(a))*randf_range(near,far)
  if Vector2(p.x,p.z).length()>map.edge-6.: continue
  p=lift(p)
  if map.wet(p)>0. or W().nearest(p)<24.: continue
  var q=land().slide(p,wide)
  if Vector2(q.x-p.x,q.z-p.z).length()>.05: continue
  return p
 return null

func role(i):
 match event:
  2: return RUNNER if i%3==0 else PLAIN
  3: return HOWLER if i==0 else PLAIN
  4: return BRUISER if i==0 else PLAIN
  5: return RUNNER if i==1 else PLAIN
  6: return RUNNER if i%2==0 else HOWLER if i==1 else PLAIN
  7,8: return [BRUISER,RUNNER,HOWLER,PLAIN][i%4]
 return PLAIN

func send():
 var due=floori(float(titan_budget-titans_left)*wave_size/maxi(1,titan_budget))
 var titan=titans_left>0 and (wave_size-pending>=due or pending<=titans_left)
 var now=living()
 if titan and pending>titans_left and now.any(func(e): return e.kind=="titan"): titan=false
 var team=W().hunters().filter(func(h): return not h.down)
 if team.is_empty(): return
 var prey=team.pick_random().p
 var room=5+team.size()*2+mini(6,floori(wave*.5))-now.size()
 if room<=0:
  next_pack=.2
  return
 var count=1 if titan else mini(room,mini(pending-titans_left,4))
 var at=spawn_spot(prey,46.,64.,2.)
 if at==null or count<=0:
  next_pack=.4
  return
 for i in count:
  var p=at+Vector3(sin(i*2.4),0,cos(i*2.4))*(2.6 if i else 0.)
  var e=land().add(["titan" if titan else "pack",p.x,p.z])
  e.hp*=1.+minf(.5 if titan else 1.,maxi(0,wave-1)*.04)
  e.max=e.hp
  e.hunting=true
  e.mark=[p,0.]
  if not titan:
   dress(e,role(i))
   if e.special!=PLAIN: W().echo("dress",e,[e.special])
 ctx.sound.hear("titan_roar" if titan else "pack_growl",at,3.,1.,2.)
 if titan:
  titans_left-=1
  packs=1
 else: packs+=1
 pending-=count
 next_pack=7. if titan else maxf(2.45,5.6-wave*.32)

# Coloured crests tell the special ones apart at a glance.
func dress(e,kind):
 e.special=kind
 if kind==PLAIN: return
 var row=[null,[.6,1.35,"ff6a2a"],[.85,1.,"ffd04c"],[1.8,.95,"49b6ff"]][kind]
 e.hp*=row[0]
 e.max=e.hp
 e.fast=row[1]
 var box=e.parts.body.box
 var list=[]
 var hue=Color(row[2],0.)
 for i in 4:
  var z=lerpf(box.position.z*.55,box.end.z*.5,i/3.)
  var tall=.34 if kind==RUNNER else .44
  var a=Vector3(-.09,0,z-.1)
  var b=Vector3(.09,0,z-.1)
  var c=Vector3(0,0,z+.14)
  var top=Vector3(0,tall,z+(.2 if kind==RUNNER else 0.))
  for t in [[a,b,top],[b,c,top],[c,a,top]]:
   list.append([t[0],t[1],t[2],hue])
   list.append([t[1],t[0],t[2],hue.darkened(.2)])
 var n=MeshInstance3D.new()
 n.mesh=land().faces(list)
 n.material_override=land().skin
 e.parts.body.node.add_child(land().off(n))
 n.position=Vector3(0,box.end.y-.06,0)

func mind(e,dt):
 if not e.get("hunting",false): return false
 if W().fallen(): return false
 e.alert=20.
 if e.kind=="pack" and e.mode in ["idle","walk"]: e.mode="stalk"
 var T=land().trucks
 if lure>0. and e.kind=="pack" and T.trucks and not T.trucks[0].wrecked and not T.in_cab():
  # The horn pulls the packs onto the truck for a while.
  var at=T.trucks[0].root.position
  if e.p.distance_to(at)>4.:
   land().steer(e,at,8.,dt,5.)
   e.p=land().slide(e.p+Vector3(-sin(e.yaw),0,-cos(e.yaw))*e.v*dt,.7)
   e.p.y=land().height(e.p)
   e.beat+=e.v*dt*3.3
   return true
 # Stuck behind something: come from another side.
 e.mark[1]+=dt
 if e.p.distance_to(e.mark[0])>3.: e.mark=[e.p,0.]
 elif e.mark[1]>5. and W().nearest(e.p)>17.:
  var p=spawn_spot(W().prey(e).p,30.,44.,1.6)
  if p!=null: e.p=p
  e.mark=[e.p,0.]
 if e.get("special",0)==HOWLER:
  if not e.has("call"):
   if W().nearest(e.p)<32.: e.call=4.
  else:
   e.call-=dt
   if e.call<=0.:
    e.call=10.
    rally=4.
    ctx.sound.hear("pack_growl",e.p,8.,.7,2.)
   elif e.call<2.5: warning=e.call if warning<=0. else minf(warning,e.call)
 return false

# ---------------------------------------------------------------- scoring

func killed(e):
 if e.person or ended: return
 var base=ctx.payout[1 if e.kind=="pack" else 2]
 var pay=base
 if event==5 and e.p.distance_to(racks[bounty])<42.: pay+=base
 W().pay(pay)
 if payday>0.: bonus+=pay
 if frenzy<=0.:
  streak+=1
  window=4.
  if streak>=5:
   streak=0
   window=0.
   frenzy=7.
 if drop.is_empty():
  drop_in-=1
  if drop_in<=0:
   drop_in=randi_range(7,11)
   make_drop(e.p)

func force(h,s):
 var k=1.
 if owns(6): k*=1.3
 if owns(2) and h.name=="head": k*=1.5
 if frenzy>0.: k*=1.5
 if hot>0.: k*=2.
 return k*(1.+.35*tuned.get(land().arms.id,0))

func award(text,points):
 bonus+=points
 say("%s   +%d PT"%[text,points])

# True when a padded tire takes the bite.
func guard(_p):
 if guards<=0: return false
 guards-=1
 return true

# Something for the whole team, taken by each hunter on their own screen.
func gift(kind,amount=0.):
 if ctx.party.active: W().spread("gift",[kind,amount])
 take_gift(kind,amount)

func take_gift(kind,amount):
 match kind:
  "heal":
   if land().down<=0.: ctx.hp=minf(100.,ctx.hp+amount)
  "ammo": supply()
  "all":
   supply()
   ctx.grenades=maxi(ctx.grenades,3)
   ctx.mines=maxi(ctx.mines,2)

func supply():
 var A=land().arms
 A.stock=CARRY.duplicate()
 if owns(1):
  ctx.grenades=maxi(ctx.grenades,3)
  ctx.mines=maxi(ctx.mines,2)
 ctx.rockets=2
 A.ammo_ready()

func belts():
 for t in land().trucks.trucks:
  for side in t.guns: land().trucks.belt_full(t,side)

func full():
 var A=land().arms
 if owns(1) and (ctx.grenades<3 or ctx.mines<2): return false
 for i in land().kit.own:
  if A.stock[i]<CARRY[i]: return false
 return ctx.rockets>=2

# ---------------------------------------------------------------- every frame

func on_foot(): return land().down<=0. and land().puppet==null and not land().trucks.riding() and not land().trucks.bed and land().trucks.carried==null and not map.riding

func near(list,reach=2.7):
 if not on_foot(): return -1
 var best=reach
 var got=-1
 for i in list.size():
  var d=ctx.origin.distance_to(list[i])
  if d<best:
   best=d
   got=i
 return got

func tick(dt):
 if ended: return
 banner_left=maxf(0.,banner_left-dt)
 window=maxf(0.,window-dt)
 if window<=0.: streak=0
 frenzy=maxf(0.,frenzy-dt)
 lure=maxf(0.,lure-dt)
 horn_wait=maxf(0.,horn_wait-dt)
 rally=maxf(0.,rally-dt)
 payday=maxf(0.,payday-dt)
 hot=maxf(0.,hot-dt)
 warning=0.
 for k in cooled.keys():
  cooled[k]-=dt
  if cooled[k]<=0.: cooled.erase(k)
 refill(dt)
 point_job()
 chest_tick(dt)
 if not W().boss(): return
 job(dt)
 relay_tick(dt)
 drop_tick(dt)
 pickup(dt)
 if ended or map.stage=="leaving" or W().fallen(): return
 if delay>0.:
  delay-=dt
  if delay<=0.: begin_wave()
  return
 next_pack-=dt
 if pending>0 and next_pack<=0.: send()
 if countdown>=0.:
  if pending==0: pending=4
  return
 if pending>0: return
 var now=living()
 if now.size()<=2: lost_for+=dt
 if now.is_empty():
  breather()
  delay=16. if wave%3==0 else 12.
  gift("heal",100. if earned(5) else 25.)

func refill(dt):
 var i=near(crates)
 if i<0 or not ctx.key(KEY_F) or cooled.has(i) or full() or claimed_here():
  filling=0.
  return
 filling+=dt
 if filling>=(2. if earned(0) else 4.):
  filling=0.
  cooled[i]=REST
  supply()
  ctx.sound.own("ammo")
  say("AMMO FULL",1.6)

# ---------------------------------------------------------------- jobs

func grouped(i): return i in GROUPED

func pick_job(p=null):
 if p==null: p=ctx.origin
 if claimed>=0: return claimed
 var best=INF
 var got=-1
 for i in 7:
  if earned(i): continue
  var d=p.distance_squared_to(steps[i][0][0])
  if d<best:
   best=d
   got=i
 return got

func step_of(i,p=null):
 if p==null: p=ctx.origin
 if not grouped(i): return mini(phase if claimed==i else 0,1)
 var best=INF
 var got=0
 for j in steps[i].size():
  if claimed==i and work[j]>=1.: continue
  var d=p.distance_squared_to(steps[i][j][0])
  if d<best:
   best=d
   got=j
 return got

func guarding(i): return i in [1,6] and claimed==i and phase==1

func claimed_here():
 var i=pick_job()
 return i>=0 and on_foot() and ctx.origin.distance_to(steps[i][step_of(i)][0])<2.4

# The arrow over the next step, and the can or tool kit in the carrier's hand.
var carrier=0
func point_job():
 var i=pick_job()
 arrow.visible=i>=0 and not map.riding
 var mine=carrying and carrier==W().me()
 if mine and hand==null: hand=land().arms.mesh(land().lib["fuelcan" if claimed==0 else "toolkit"][0].mesh,ctx.cam)
 if not mine and hand!=null:
  if is_instance_valid(hand): hand.queue_free()
  hand=null
 if mine: carry_item()
 if i<0: return
 arrow.position=steps[i][step_of(i)][0]+Vector3.UP*(2.5+.12*sin(ctx.elapsed*5.))
 arrow.rotation.y=ctx.cam.rotation.y

func show_steps():
 for i in 7:
  for j in steps[i].size():
   var taken=grouped(i) and i!=4 and (earned(i) or (claimed==i and work[j]>=1.))
   if i in [0,3] and j==0: taken=earned(i) or (claimed==i and phase>=1)
   steps[i][j][1].visible=not taken

func job(dt):
 var team=W().hunters()
 if carrying and not team.any(func(h): return h.id==carrier and not h.down):
  # Whoever had it went down. It is back where it was.
  claimed=-1
  phase=0
  work=[0.,0.,0.]
  carrying=false
  show_steps()
 for h in team:
  if work_on(h,dt): return

func work_on(h,dt):
 var i=pick_job(h.p)
 if i<0 or h.down or h.limp: return false
 if carrying and h.id!=carrier: return false
 var j=step_of(i,h.p)
 var spot=steps[i][j][0]
 var rolling=i==2 and h.seat==1 and h.truck and h.truck.root.position.distance_to(spot)<3.6
 var close=h.foot and h.p.distance_to(spot)<(5. if guarding(i) else 2.5)
 if not rolling and not (close and (guarding(i) or h.use)): return false
 if claimed!=i:
  claimed=i
  phase=0
  work=[0.,0.,0.]
 work[j]=1. if rolling else minf(1.,work[j]+dt/JOBS[i][3][j])
 if work[j]<1.: return true
 ctx.sound.hear("gate",spot,-4.,1.2)
 ctx.sound.own("ui_yes")
 if grouped(i):
  if work.slice(0,steps[i].size()).count(1.)==steps[i].size(): finish(i)
  show_steps()
  return true
 phase+=1
 if i in [0,3] and phase==1:
  carrying=true
  carrier=h.id
 if phase==2: finish(i)
 show_steps()
 return true

func carry_item():
 # Held low on the left, seen past the gun.
 hand.position=Vector3(-.3,-.44+.012*sin(ctx.stride*2.),-.62)
 hand.rotation.y=.5
 hand.scale=Vector3.ONE*.62
 hand.visible=on_foot() and land().body.back<=0. and not land().kit.busy()

func finish(i):
 done|=1<<i
 claimed=-1
 phase=0
 work=[0.,0.,0.]
 carrying=false
 ctx.sound.own("job")
 say(JOBS[i][0]+"   /   "+JOBS[i][2].to_upper(),4.5)
 match i:
  1: award("FLOUR SOLD",600)
  2: guards+=8
  4,6:
   gift("all")
   belts()
  5: gift("heal",50.)
 if jobs_done()==7 and not called: say("ALL JOBS DONE   /   CALL THE HELICOPTER AT THE NORTH FIELD",6.)

# ---------------------------------------------------------------- relays and salvage

func set_relay(i,other,spots=[]):
 clear_relay()
 relay=i
 salvage=other
 relay_time=0.
 found=0
 relay_node=land().piece("relay",ctx.world)
 relay_node.position=racks[i]+Vector3(0,0,3.2)
 for k in 3:
  var p=spots[k] if spots.size()>k else null
  for t in (0 if p!=null else 40):
   var a=TAU*(k/3.+t/50.)
   var q=racks[other]+Vector3(sin(a),0,cos(a))*(6.5+t*.12)
   var c=land().slide(q,1.)
   if Vector2(c.x-q.x,c.z-q.z).length()<.05:
    p=q
    break
  if p==null: p=racks[other]+Vector3(k*2.-2.,0,5.)
  var n=land().piece("crate_loot",ctx.world)
  n.position=lift(p)
  n.rotation.y=k*1.3
  cases.append(n)

func clear_relay():
 if is_instance_valid(relay_node): relay_node.queue_free()
 for n in cases:
  if is_instance_valid(n): n.queue_free()
 cases=[]
 relay=-1
 salvage=-1

func relay_tick(dt):
 for h in W().hunters():
  if relay>=0 and h.foot: relay_by(h,dt)

func relay_by(h,dt):
 for k in cases.size():
  if found&(1<<k) or h.p.distance_to(cases[k].position)>2.: continue
  found|=1<<k
  cases[k].hide()
  ctx.sound.own("pickup")
  if found==7:
   guards+=6
   award("TIRE ARMOR   /   +6 GUARDS",350)
   clear_relay()
   return
 if h.p.distance_to(racks[relay])>9.: return
 relay_time+=dt
 if relay_time<5.: return
 gift("heal",30.)
 gift("ammo")
 belts()
 award("RELAY ONLINE   /   RESUPPLIED",350)
 clear_relay()

# ---------------------------------------------------------------- drops

func make_drop(p,kind=-1):
 if kind<0: kind=randi()%4
 var n=land().piece("drop",ctx.world)
 n.position=lift(p)
 drop={"kind":kind,"n":n,"left":17.}

func drop_tick(dt):
 if drop.is_empty(): return
 drop.left-=dt
 drop.n.rotation.y+=dt*2.
 if drop.left<=0.:
  drop.n.queue_free()
  drop={}
  return
 var at=drop.n.position
 if not W().hunters().any(func(h): return not h.down and h.p.distance_to(at)<(2.1 if h.foot else 3.8)): return
 match drop.kind:
  0:
   gift("ammo")
   belts()
  1: payday=24.
  2:
   gift("heal",45.)
   guards+=3
  3: hot=16.
 say(["AMMO AND TURRET BELTS","DOUBLE POINTS   /   24 s","+45 HP AND 3 TIRE GUARDS","DOUBLE SHOT DAMAGE   /   16 s"][drop.kind],3.)
 ctx.sound.own("pickup",1.)
 ctx.sound.own(["ammo","perk","patch","perk"][drop.kind])
 drop.n.queue_free()
 drop={}

# ---------------------------------------------------------------- mystery chest

func at_chest(): return chest_state!="away" and near([chest.root.position],2.6)==0

func show_gun(id):
 if is_instance_valid(chest_show): chest_show.queue_free()
 chest_show=null
 if id<0: return
 var g=land().body.build_gun(chest.root,id,[0,0,0,2 if id==5 else 0,0,0])
 g.flash.hide()
 g.root.scale=Vector3.ONE*(1.9 if id==1 else 1.25)
 g.root.position=Vector3(.2,1.35,0)
 g.root.rotation.y=PI*.5
 chest_show=g.root

func chest_tick(dt):
 var lid=chest.parts.lid.node
 var open=1. if chest_state in ["spin","offer"] else 0.
 lid.rotation.x=move_toward(lid.rotation.x,-1.9*open,dt*5.)
 match chest_state:
  "spin":
   var was=chest_left
   chest_left-=dt
   var pace=lerpf(.09,.34,1.-chest_left/SPIN)
   if int(was/pace)!=int(chest_left/pace):
    show_gun(POOL.pick_random())
    ctx.sound.hear("chest_spin",chest.root.position+Vector3.UP)
   if chest_left<=0. and W().boss():
    chest_state="offer"
    chest_left=OFFER
    present()
  "offer":
   chest_left-=dt
   if chest_left<=0. and W().boss(): shut()
  "away":
   # Straight up, and down again somewhere else.
   chest_left-=dt
   var u=1.-chest_left/4.
   chest.root.position.y+=dt*(4.+40.*u) if u<.5 else 0.
   if u>=.5 and W().boss() and not chest.get("moved",false):
    chest.moved=true
    var next=(chest_at+randi_range(1,6))%7
    chest_at=next
    place_chest(next)
   if u>=.5:
    var floor_y=land().height(chest.root.position)
    chest.root.position.y=floor_y+60.*(1.-pow((u-.5)*2.,2.))
   if chest_left<=0. and (W().boss() or chest_state=="away"):
    chest.root.position.y=land().height(chest.root.position)
    chest.moved=false
    chest_state=""
    rolls=randi_range(3,6)
    for i in 10: land().trucks.puff(chest.root.position,Vector3(randf_range(-4,4),1.,randf_range(-4,4)),Color("d0b98a"),.3,1.4,.9,.6)
    ctx.sound.hear("crate",chest.root.position,4.,.7)
 if is_instance_valid(chest_show):
  chest_show.position.y=1.35+.05*sin(ctx.elapsed*3.)

func present():
 show_gun(chest_gun)
 ctx.sound.hear("crate",chest.root.position)
 ctx.sound.hear("job",chest.root.position)

func shut():
 show_gun(-1)
 chest_state=""
 if rolls<=0:
  chest_state="away"
  chest_left=4.
  ctx.sound.hear("crate",chest.root.position,0.,.85)

func roll():
 if chest_state=="offer":
  W().ask("map",["shut",0])
  return
 if chest_state!="" or balance()<PRICE: return
 spent+=PRICE
 W().ask("map",["roll",land().kit.own.duplicate()])

func asked(_from,what,a):
 match what:
  "shut":
   if chest_state=="offer": shut()
  "roll":
   if chest_state=="" and a is Array: open_chest(a)
  "horn":
   if horn_wait<=0.:
    lure=5.
    horn_wait=18.

func open_chest(own):
 rolls-=1
 chest_gun=POOL.filter(func(i): return i not in own).pick_random()
 chest_state="spin"
 chest_left=SPIN
 ctx.sound.hear("crate",chest.root.position)

func give(gun,price):
 var K=land().kit
 var slot=maxi(0,K.own.find(land().arms.id))
 spent+=price
 K.own[slot]=gun
 K.tool=""
 land().arms.stock[gun]=CARRY[gun]
 land().arms.mags[gun]=land().arms.cap(gun)
 land().arms.pick(gun)

# ---------------------------------------------------------------- keys

func press(k):
 var T=land().trucks
 if k==KEY_E and T.seat==1:
  ctx.sound.hear("horn",T.me.root.position+Vector3.UP)
  W().ask("map",["horn",0])
  return true
 if not on_foot() or land().arms.loading>0.: return false
 var i=near(racks,2.4)
 if k==KEY_E:
  if at_chest():
   roll()
   return true
  if i<0: return false
  if not owns(i) and perks.size()<3 and balance()>=PERKS[i][1]:
   spent+=PERKS[i][1]
   perks.append(i)
   say("%s   /   %s"%[PERKS[i][0].to_upper(),PERKS[i][2]],3.)
   ctx.sound.own("perk")
  return true
 if k!=KEY_F: return false
 if at_chest() and not claimed_here():
  if chest_state=="offer" and chest_gun not in land().kit.own:
   give(chest_gun,0)
   W().ask("map",["shut",0])
  return true
 if i<0 or claimed_here(): return claimed_here() or near(crates)>=0
 var s=map.SITES[i]
 var gun=s[2]
 if gun in land().kit.own:
  var rank=tuned.get(gun,0)
  if land().arms.id==gun and rank<COST.size() and balance()>=COST[rank]:
   spent+=COST[rank]
   tuned[gun]=rank+1
   say("%s TUNED   /   +35%% DAMAGE"%s[4],3.)
   ctx.sound.own("cash")
   ctx.sound.own("wrench",-4.)
 elif balance()>=s[3]: give(gun,s[3])
 return true

# ---------------------------------------------------------------- the way out

func pickup(dt):
 if countdown>=0.:
  # The helicopter is on its way. Everything now runs toward the field.
  if map.stage=="waiting":
   countdown-=dt
   if countdown<=0. and not map.riding:
    if W().hunters().any(func(h): return h.aboard): map.take_off()
    else:
     ended=true
     ctx.menu("PICKUP MISSED    /    $%d BANKED"%ctx.earned)
     return
  if map.stage=="leaving" and not ended:
   ended=true
   W().pay(500)
   for e in living(): e.hunting=false
  return
 if jobs_done()<7: return
 if W().hunters().any(func(h): return h.foot and h.use and Vector2(h.p.x-map.LZ.x,h.p.z-map.LZ.z).length()<12.):
  calling+=dt
  if calling>=2.:
   called=true
   countdown=30.
   delay=0.
   event=8
   if wave==0: begin_wave()
   gift("all")
   belts()
   map.call_ride()
   say("HELICOPTER INBOUND   /   HOLD THE FIELD",5.)
 else: calling=0.

# ---------------------------------------------------------------- one run, many screens

const SHARED=["wave","wave_size","pending","delay","event","upcoming","bounty","bonus","streak","window","frenzy","lure","horn_wait","rally","warning","banner","banner_left","done","claimed","phase","work","carrying","carrier","guards","relay_time","payday","hot","chest_left","chest_gun","rolls","calling","called","countdown","lost_for"]
func snapshot():
 var out=[]
 for k in SHARED: out.append(get(k))
 return [out,left(),[relay,salvage,found,cases.map(func(n): return n.position if is_instance_valid(n) else Vector3.ZERO)],[drop.kind,drop.n.position,drop.left] if not drop.is_empty() else [],chest_state,chest_at]

func receive(s):
 for i in SHARED.size(): set(SHARED[i],s[0][i])
 remaining=s[1]
 show_steps()
 if s[2][0]!=relay or s[2][1]!=salvage:
  if s[2][0]<0: clear_relay()
  else: set_relay(s[2][0],s[2][1],s[2][3])
 found=s[2][2]
 for k in cases.size(): cases[k].visible=not found&(1<<k)
 if s[3].is_empty() or (not drop.is_empty() and drop.n.position.distance_to(s[3][1])>.5):
  if not drop.is_empty(): drop.n.queue_free()
  drop={}
 if s[3]:
  if drop.is_empty(): make_drop(s[3][1],s[3][0])
  drop.left=s[3][2]
 if s[5]!=chest_at:
  chest_at=s[5]
  place_chest(chest_at)
 if s[4]!=chest_state:
  var was=chest_state
  chest_state=s[4]
  if chest_state=="offer": present()
  elif chest_state=="": show_gun(-1)
  if was=="away": place_y()

func place_y(): chest.root.position.y=land().height(chest.root.position)

# ---------------------------------------------------------------- screen

func hud():
 var C=ctx
 C.rect(24,22,300,80,C.INK)
 var rest=delay>0.
 var title=map.title if wave==0 else ("NEXT / "+TITLES[upcoming].to_upper() if rest else TITLES[event].to_upper())
 if countdown>=0.: title="HELICOPTER"
 C.txt(40,46,"WAVE %02d"%maxi(1,wave) if wave else "WAVE 1 SOON",14,C.MINT)
 C.txt(140,46,"NEXT IN %d"%ceili(delay) if rest else "%d LEFT"%left(),14,C.GOLD)
 C.txt(236,46,"%d PT"%balance(),14,C.WHITE,80,HORIZONTAL_ALIGNMENT_RIGHT)
 C.txt(40,76,title,20,C.WHITE)
 for i in 7: C.rect(40+i*38,88,34,4,C.GOLD if earned(i) else Color("4b5d53"))
 if map.riding: return
 var y=108
 var rows=[]
 if frenzy>0.: rows.append(["OVERDRIVE  +50%% DAMAGE   %ds"%ceili(frenzy),C.MINT])
 elif streak>0: rows.append(["CHAIN  %d / 5"%streak,C.MINT])
 if hot>0.: rows.append(["2x DAMAGE   %ds"%ceili(hot),Color("ff9a70")])
 if payday>0.: rows.append(["2x POINTS   %ds"%ceili(payday),C.GOLD])
 if guards>0: rows.append(["TIRE GUARDS   %d"%guards,C.WHITE])
 if not drop.is_empty(): rows.append(["%s   %d m   %ds"%[DROPS[drop.kind][0].to_upper(),int(ctx.origin.distance_to(drop.n.position)),ceili(drop.left)],Color(DROPS[drop.kind][1])])
 if relay>=0:
  rows.append(["RELAY  %s   %d m   +350"%[map.SITES[relay][0].to_upper(),int(ctx.origin.distance_to(racks[relay]))],Color("6fe9d4")])
  rows.append(["SALVAGE  %s   %d m   +350"%[map.SITES[salvage][0].to_upper(),int(ctx.origin.distance_to(racks[salvage]))],Color("f0a050")])
 for r in rows:
  C.rect(24,y,300,25,C.INK)
  C.txt(40,y+18,r[0],13,r[1])
  y+=28
 # One line of news at the top.
 var text=HINTS[upcoming if rest else event]
 if event==5 and not rest: text="Double pay near the "+map.SITES[bounty][0]+" rack"
 if banner_left>0.: text=banner
 var tint=C.WHITE
 if warning>0.:
  text="HOWLER   /   Stop the gold crest   %.1fs"%warning
  tint=C.RED
 elif rally>0.:
  text="PACK RALLY   /   Faster hogs for %ds"%ceili(rally)
  tint=C.RED
 C.rect(388,22,504,34,C.INK)
 C.center(45,text,15,tint)
 if countdown>=0. and map.stage=="waiting":
  C.rect(560,60,160,26,C.INK)
  C.center(79,"LEAVES IN %ds"%ceili(maxf(0.,countdown)),14,C.GOLD)
 if land().down>0. or land().puppet: return
 var i=pick_job()
 if i>=0 and countdown<0.:
  var j=step_of(i)
  var spot=steps[i][j][0]
  map.point_at(spot+Vector3.UP*2.2,JOBS[i][0] if claimed==i or not rest or true else "",C.GOLD if claimed==i else Color("cdb98a"))
  if claimed==i or claimed_here():
   var part=JOBS[i][1][mini(phase if claimed==i else 0,JOBS[i][1].size()-1)].to_upper()
   if grouped(i): part+="   %d / %d"%[work.slice(0,steps[i].size()).count(1.) if claimed==i else 0,steps[i].size()]
   if guarding(i): part+="   /   STAY CLOSE"
   elif claimed_here(): part="HOLD F   /   "+part
   C.rect(388,60,504,30,C.INK)
   C.center(81,part,14,C.GOLD)
   if claimed==i and work[j]>0.: C.rect(388,88,504*work[j],3,C.GOLD)
 elif i<0 and countdown<0.:
  map.point_at(map.LZ+Vector3.UP*3.,"NORTH FIELD",C.MINT)
  if Vector2(ctx.origin.x-map.LZ.x,ctx.origin.z-map.LZ.z).length()<12.:
   land().trucks.hint("HOLD F   CALL THE HELICOPTER")
   if calling>0.: C.rect(490,600,300*calling/2.,4,C.MINT)
 if lost_for>6.:
  for e in living(): map.point_at(e.p+Vector3.UP*1.6,"",Color("ffb060"))
 if land().trucks.seat==1:
  C.rect(1010,601,245,29,C.INK)
  C.txt(1026,621,"E   HORN" if horn_wait<=0. else "HORN IN %ds"%ceili(horn_wait),13,C.WHITE)
 prompts()

func prompts():
 var C=ctx
 if claimed_here(): return
 if at_chest():
  var a="E   ROLL   /   %d PT"%PRICE if balance()>=PRICE else "NEED %d MORE PT"%(PRICE-balance())
  if chest_state=="spin": a="ROLLING..."
  if chest_state=="offer": a=("F   TAKE %s      E   PASS"%ctx.guns[chest_gun][0].to_upper() if chest_gun not in land().kit.own else "ALREADY YOURS")+"      %ds"%ceili(chest_left)
  card("MYSTERY CHEST",a)
  return
 var i=near(racks,2.4)
 if i>=0:
  var s=map.SITES[i]
  var a="F   BUY %s   /   %d PT"%[s[4],s[3]]
  if s[2] in land().kit.own:
   var rank=tuned.get(s[2],0)
   if rank>=COST.size(): a="%s   /   FULLY TUNED"%s[4]
   elif land().arms.id==s[2]: a="F   TUNE   +35%% DAMAGE   /   %d PT"%COST[rank]
   else: a="HOLD THE %s TO TUNE IT"%s[4]
  elif balance()<s[3]: a="%s   /   NEED %d MORE PT"%[s[4],s[3]-balance()]
  else: a+="   /   REPLACES YOUR GUN"
  var p=PERKS[i]
  var b="E   %s   /   %s   /   %d PT"%[p[0].to_upper(),p[2],p[1]]
  if owns(i): b="%s   /   ACTIVE"%p[0].to_upper()
  elif perks.size()>=3: b="3 OF 3 PERKS IN USE"
  elif balance()<p[1]: b="%s   /   %s   /   NEED %d MORE PT"%[p[0].to_upper(),p[2],p[1]-balance()]
  card(a,b)
  return
 i=near(crates)
 if i>=0:
  if cooled.has(i): card("AMMO CRATE","REFILLS IN %ds"%ceili(cooled[i]))
  elif full(): card("AMMO CRATE","YOU ARE FULL")
  else:
   card("AMMO CRATE","HOLD F   REFILL")
   if filling>0.: C.rect(360,588,560*filling/(2. if earned(0) else 4.),4,C.GOLD)

func card(a,b):
 ctx.rect(360,528,560,60,ctx.INK)
 ctx.center(552,a,16,ctx.GOLD)
 ctx.center(576,b,14,ctx.WHITE)

# Jobs and shops beside the field map.
func notes(o,size):
 var C=ctx
 C.rect(24,150,362,400,C.INK)
 C.txt(40,178,"JOBS    %d OF 7 DONE"%jobs_done(),16,C.GOLD)
 for i in 7:
  var tint=C.MINT if earned(i) else (C.GOLD if claimed==i else C.WHITE)
  C.txt(40,208+i*47,"%s   %s"%[JOBS[i][0],"DONE" if earned(i) else ("ACTIVE" if claimed==i else "")],14,tint)
  C.txt(40,226+i*47,JOBS[i][2],13,Color("b9c4b8"))
 C.rect(894,150,362,400,C.INK)
 C.txt(910,178,"GUN RACKS AND PERKS    %d OF 3"%perks.size(),16,C.GOLD)
 for i in 7:
  var s=map.SITES[i]
  C.txt(910,208+i*47,"%s   %s   %d PT"%[s[0].to_upper(),s[4],s[3]],14,C.WHITE)
  C.txt(910,226+i*47,"%s   %s"%[PERKS[i][0],"ACTIVE" if owns(i) else "%d PT"%PERKS[i][1]],13,C.MINT if owns(i) else Color("b9c4b8"))
