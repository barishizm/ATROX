import sys
from pxr import Usd, UsdShade, UsdGeom
st = Usd.Stage.Open(sys.argv[sys.argv.index("--") + 1])
meshes = [p for p in st.Traverse() if p.IsA(UsdGeom.Mesh)]
print("VT meshes", len(meshes), "up", UsdGeom.GetStageUpAxis(st), "mpu", UsdGeom.GetStageMetersPerUnit(st))
names = [p.GetName() for p in meshes]; print("VT dup names", len(names) - len(set(names)))
withst = sum(1 for p in meshes if UsdGeom.PrimvarsAPI(p).HasPrimvar("st"))
print("VT meshes with st", withst)
for p in st.Traverse():
    if p.GetTypeName() == "Shader":
        sid = p.GetAttribute("info:id").Get()
        if sid in ("UsdUVTexture", "UsdPrimvarReader_float2", "UsdPreviewSurface") and "muscle" in str(p.GetPath()):
            print("VT", p.GetPath(), sid, {a.GetName(): a.Get() for a in p.GetAttributes() if a.GetName().startswith("inputs:") and a.Get() is not None and a.GetName() in ("inputs:file", "inputs:varname", "inputs:wrapS", "inputs:wrapT", "inputs:scale", "inputs:bias", "inputs:sourceColorSpace")})
            print("VT   conn", [ (a.GetName(), [str(s) for s in a.GetConnections()]) for a in p.GetAttributes() if a.GetConnections()])
