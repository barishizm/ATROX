import sys
from pxr import Usd, UsdGeom
p = sys.argv[sys.argv.index("--") + 1]
st = Usd.Stage.Open(p)
print("upAxis", UsdGeom.GetStageUpAxis(st), "mpu", UsdGeom.GetStageMetersPerUnit(st))
meshes = [x for x in st.Traverse() if x.IsA(UsdGeom.Mesh)]
print("meshes", len(meshes))
paths = [str(m.GetPath()) for m in meshes]
for q in paths[:6]: print(" ", q)
import re
print("pec", [q for q in paths if "pectoralis" in q][:4])
m = meshes[0]; print("attrs", [a.GetName() for a in m.GetPrim().GetAttributes() if "userProperties" in a.GetName()][:8])
xf = [x for x in st.Traverse() if x.IsA(UsdGeom.Xform)]
print("xforms", len(xf), [str(x.GetPath()) for x in xf][:8])
bb = UsdGeom.BBoxCache(Usd.TimeCode.Default(), ["default", "render"]).ComputeWorldBound(st.GetPseudoRoot()).ComputeAlignedRange()
print("bbox", bb.GetMin(), bb.GetMax())
pr = st.GetPrimAtPath(paths[0]); print("prim attrs", [a.GetName() for a in pr.GetAttributes() if "atrox" in a.GetName()])
par = pr.GetParent(); print("parent", par.GetPath(), [a.GetName() for a in par.GetAttributes() if "atrox" in a.GetName()])
names = [m.GetName() for m in meshes]; print("dupe names", len(names) - len(set(names)), "with dot/num suffix", [n for n in names if re.search(r"_0\d\d$", n)][:5])
