"""Project-local MCP adapter: activate opened documents before editing.

OpenDoc6 may return an already-open document without activating it. Sketch COM
operations need the active document too. No installed MCP files are modified.
"""
from solidworks_mcp.session import SolidWorksSession
from solidworks_mcp import server, binding
from pathlib import Path
from solidworks_mcp.units import mm_to_m

original_open = SolidWorksSession.open_part

def activated_open(self, path):
    requested=Path(path).resolve()
    root=Path('E:/FPGA_CAD/Piano25_system_v2').resolve()
    if not requested.is_relative_to(root): raise RuntimeError('Refusing geometry open outside isolated v2.')
    sw=self._ensure()
    active=binding.wrap(sw.ActiveDoc,self._mod.IModelDoc2)
    if active is not None and active.GetPathName() and Path(active.GetPathName()).resolve()==requested:
        sk=binding.wrap(active.SketchManager,self._mod.ISketchManager)
        if sk.ActiveSketch is not None: raise RuntimeError('Active sketch must be inspected before further geometry edits.')
        self._model=active
        return {'ok':True,'path':str(requested),'title':active.GetTitle(),'reused_active_document':True}
    result = original_open(self, path)
    self._sw.ActivateDoc3(self._model.GetTitle(), True, 0, 0)
    active = binding.wrap(self._sw.ActiveDoc, self._mod.IModelDoc2)
    if active is None or active.GetPathName().lower() != self._model.GetPathName().lower():
        raise RuntimeError('Opened part was not activated; refusing geometry edits.')
    return result

SolidWorksSession.open_part = activated_open

def circle_on_face_no_inferencing(self,face,diameter_mm,x_mm,y_mm,z_mm):
    sk,sketch=self._open_sketch_on_face(face,(x_mm,y_mm,z_mm))
    try:
        u,v=self._model_to_sketch_uv(sketch,mm_to_m(x_mm),mm_to_m(y_mm),mm_to_m(z_mm),face)
        previous=bool(sk.AddToDB)
        sk.AddToDB=True
        try: circle=sk.CreateCircleByRadius(u,v,0.0,mm_to_m(diameter_mm/2))
        finally: sk.AddToDB=previous
        if not circle: raise RuntimeError('CreateCircleByRadius returned nothing')
        return self._define_sketch(sk,circles=[circle],names={('x',0):'x',('y',0):'y'})
    finally:
        self._model.ClearSelection2(True)
        sk.InsertSketch(True)

SolidWorksSession._sketch_circle_on_face=circle_on_face_no_inferencing

def close_only_saved_v2_references(self):
    """Never close unrelated or unnamed/modified user documents during cleanup."""
    model = self._require_model()
    keep_title = model.GetTitle()
    root = Path('E:/FPGA_CAD/Piano25_system_v2').resolve()
    doc = binding.wrap(self._sw.GetFirstDocument(), self._mod.IModelDoc2)
    candidates = []
    while doc is not None:
        candidates.append((doc.GetTitle(), doc.GetPathName(), bool(doc.GetSaveFlag())))
        doc = binding.wrap(doc.GetNext(), self._mod.IModelDoc2)
    closed, skipped = [], []
    for title, path, modified in candidates:
        if title == keep_title:
            continue
        if path and not modified and Path(path).resolve().is_relative_to(root):
            self._sw.CloseDoc(title)
            closed.append(title)
        else:
            skipped.append(title)
    self._sw.ActivateDoc3(keep_title, True, 0, 0)
    self._model = model
    return {'ok': True, 'kept': keep_title, 'closed_count': len(closed),
            'closed': closed, 'protected_unrelated_or_modified': skipped}

SolidWorksSession.close_inactive_documents = close_only_saved_v2_references

def inspect_active_v2(self):
    sw=self._ensure()
    active=binding.wrap(sw.ActiveDoc,self._mod.IModelDoc2)
    if active is None: return {'ok':True,'active':None}
    path=active.GetPathName()
    root=Path('E:/FPGA_CAD/Piano25_system_v2').resolve()
    if not path or not Path(path).resolve().is_relative_to(root):
        return {'ok':False,'error':'Active document is outside isolated v2; refusing further inspection.'}
    sk=binding.wrap(active.SketchManager,self._mod.ISketchManager)
    editing=sk.ActiveSketch is not None
    features=[]
    feat=binding.wrap(active.FirstFeature(),self._mod.IFeature)
    while feat is not None and len(features)<400:
        features.append({'name':feat.Name,'type':feat.GetTypeName2()})
        feat=binding.wrap(feat.GetNextFeature(),self._mod.IFeature)
    return {'ok':True,'path':path,'modified':bool(active.GetSaveFlag()),
            'active_sketch':editing,'features':features}

SolidWorksSession.inspect_active_v2=inspect_active_v2

@server.mcp.tool()
async def inspect_active_v2():
    """Read active isolated-v2 path, modified/sketch state and feature names."""
    return await server._call(server._session.inspect_active_v2)

server.main()
