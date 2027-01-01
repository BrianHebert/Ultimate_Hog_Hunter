extends RefCounted

# The worn hairstyle and its webbing use the same sagittal contour.
static func path(cut):
 var top=[1.027,1.078,1.078,1.056,1.133,1.213,1.164,1.167,1.095][cut-5]
 var wide=cut in [9,10]
 var front=-.355 if wide else -.324
 var rear=.338 if wide else .232
 var shoulder=minf(.971,top-.056)
 return [Vector3(0,.896,front),Vector3(0,shoulder,-.301),Vector3(0,top-.039,-.212),Vector3(0,top,-.093),Vector3(0,top-(.012 if cut==9 else 0.),.07),Vector3(0,top-(.092 if cut==9 else .043),rear-(.126 if cut==9 else .061)),Vector3(0,shoulder,rear-(.04 if cut==9 else .004)),Vector3(0,.896,rear)]
