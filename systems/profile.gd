extends "res://systems/system.gd"

# Saved loadouts, kit migration, capacity and slot selection.

const NO_GRIP=[0,1,2,5,6,7]

func extend_kits(kits):
 while kits.size()<ctx.guns.size(): kits.append([0,0,0,0,0])
 for row in kits:
  while row.size()<ctx.mods.size(): row.append(0)
 for id in NO_GRIP: kits[id][1]=0

func save():
 if not ctx.testing(): FileAccess.open("user://ridge.save",FileAccess.WRITE).store_var(ctx.data)

func kit():
 if ctx.lowland.active() and not ctx.lowland.map.hub and ctx.porch.sheet!="GUN BENCH" and not ctx.lowland.arms.kits.is_empty(): return ctx.lowland.arms.kit()
 return ctx.data.kits[ctx.selected]

func cap():
 return int(ctx.guns[ctx.selected][3]*(1+.5*kit()[4]))

func fixed_part(i):
 return (i==1 and ctx.selected in NO_GRIP) or (ctx.selected==5 and i==3) or (ctx.selected in [1,6] and i in [2,4])

func assign_weapon():
 if ctx.edit_slot==0:
  if ctx.selected==ctx.data.secondary: ctx.data.secondary=ctx.data.gun
  ctx.data.gun=ctx.selected
 else:
  if ctx.selected==ctx.data.gun: ctx.data.gun=ctx.data.secondary
  ctx.data.secondary=ctx.selected

func migrate_arsenal(profile):
 if profile.get("arsenal",1)>=2: return
 var remap=[0,0,1,2,3,5,5,0,4,7,6,8]
 var costs=[0,260,420,720,1080,1360,2020,560,1240,1550,0,1840]
 var unlocked=[0,6]
 var kits=[]
 extend_kits(kits)
 kits[5][3]=2
 var parts=[]
 for old in profile.owned:
  var id=remap[old]
  if id in unlocked: profile.cash+=costs[old]
  else: unlocked.append(id)
  if old<profile.kits.size():
   for i in 5:
    if profile.kits[old][i]>0: kits[id][i]=profile.kits[old][i]
 for tag in profile.parts:
  var bits=tag.split("-")
  var id=remap[int(bits[0])]
  var category=int(bits[1])
  var option=int(bits[2])
  var new_tag="%d-%d-%d"%[id,category,option]
  if new_tag in parts or (id==6 and category in [2,4]):
   profile.cash+=ctx.prices[category][option]
  else: parts.append(new_tag)
 if 1 in profile.owned and "0-2-1" not in parts: parts.append("0-2-1")
 kits[5][3]=2
 kits[6][2]=0
 kits[6][4]=0
 profile.gun=remap[profile.gun]
 profile.secondary=remap[profile.get("secondary",10)]
 if profile.secondary==profile.gun: profile.secondary=6 if profile.gun==0 else 0
 profile.owned=unlocked
 profile.parts=parts
 profile.kits=kits
 profile.arsenal=2

func cartridge_name():
 return "9mm Subsonic" if ctx.selected==0 and kit()[2] else ctx.guns[ctx.selected][9]
