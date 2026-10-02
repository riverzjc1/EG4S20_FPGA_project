"""Separate v3 scope; read/activate/export only newly generated v3 documents."""
from pathlib import Path
from solidworks_mcp import server, binding
from solidworks_mcp.session import SolidWorksSession
from solidworks_mcp.units import mm_to_m

ROOT = Path('E:/FPGA_CAD/Piano25_system_v3').resolve()

def scoped(path):
    p = Path(path).resolve()
    if not p.is_relative_to(ROOT):
        raise RuntimeError('Outside v3 scope: '+str(p))
    return str(p)

original_open = SolidWorksSession.open_part
def activated_open(self, path):
    p=scoped(path)
    sw=self._ensure()
    doc=sw.GetOpenDocumentByName(p)
    if doc is None:
        doc=sw.OpenDoc6(p,1,1,'',0,0)  # Silent; never prompt on referenced parts.
        if isinstance(doc,tuple):doc=doc[0]
    self._model=binding.wrap(doc,self._mod.IModelDoc2)
    if self._model is None:raise RuntimeError('Could not open v3 part: '+p)
    result={'ok':True,'path':p,'title':self._model.GetTitle()}
    self._sw.ActivateDoc3(self._model.GetTitle(), True, 0, 0)
    active = binding.wrap(self._sw.ActiveDoc, self._mod.IModelDoc2)
    if active is None or active.GetPathName().lower() != self._model.GetPathName().lower():
        raise RuntimeError('Wrong active document')
    self._model = active
    return result
SolidWorksSession.open_part = activated_open

def recover_v3_documents(self):
    sw=self._ensure(); doc=binding.wrap(sw.GetFirstDocument(),self._mod.IModelDoc2); own=[]
    while doc is not None:
        path=doc.GetPathName()
        if path and Path(path).resolve().is_relative_to(ROOT):own.append({'title':doc.GetTitle(),'path':path})
        doc=binding.wrap(doc.GetNext(),self._mod.IModelDoc2)
    for item in own:sw.CloseDoc(item['title'])
    self._model=None
    return {'ok':True,'closed_only_v3':own,'saved_changes':False}
SolidWorksSession.recover_v3_documents=recover_v3_documents
@server.mcp.tool()
async def recover_v3_documents():
    return await server._call(server._session.recover_v3_documents)

def shutdown_if_empty(self):
    sw=self._ensure(); doc=binding.wrap(sw.GetFirstDocument(),self._mod.IModelDoc2); docs=[]
    while doc is not None:
        docs.append({'title':doc.GetTitle(),'path':doc.GetPathName(),'modified':bool(doc.GetSaveFlag())})
        doc=binding.wrap(doc.GetNext(),self._mod.IModelDoc2)
    if docs:return {'ok':True,'exited':False,'open_documents':docs}
    sw.ExitApp();self._model=None
    return {'ok':True,'exited':True,'open_documents':[]}
SolidWorksSession.shutdown_if_empty=shutdown_if_empty
@server.mcp.tool()
async def shutdown_if_empty():
    return await server._call(server._session.shutdown_if_empty)

def snapshot_open_documents(self):
    sw=self._ensure(); doc=binding.wrap(sw.GetFirstDocument(),self._mod.IModelDoc2); docs=[]
    backup=ROOT/'backups'/'pre_shutdown_20260929';backup.mkdir(parents=True,exist_ok=True)
    while doc is not None:
        path=doc.GetPathName(); modified=bool(doc.GetSaveFlag())
        title=doc.GetTitle();nextdoc=binding.wrap(doc.GetNext(),self._mod.IModelDoc2)
        if path:
            source=Path(path).resolve()
            allowed=Path('E:/FPGA_CAD/Piano25_system_v2').resolve()
            if not source.is_relative_to(allowed) and not source.is_relative_to(ROOT):
                raise RuntimeError('Unexpected open document: '+path)
            target=backup/source.name
            # swSaveAsOptions_Silent | swSaveAsOptions_Copy: snapshot, not overwrite.
            success=doc.Extension.SaveAs(str(target),0,3,None,0,0)
            if isinstance(success,tuple):success=success[0]
            if not success or not target.exists():raise RuntimeError('Snapshot failed: '+title)
            docs.append({'source':path,'snapshot':str(target),'modified':modified,'saved_copy':True})
        elif modified:raise RuntimeError('Modified unnamed document: '+title)
        doc=nextdoc
    import json
    (backup/'snapshot_manifest.json').write_text(json.dumps(docs,indent=2),encoding='utf-8')
    return {'ok':True,'backup':str(backup),'snapshot_count':len(docs),'all_named_saved_as_copy':True}
SolidWorksSession.snapshot_open_documents=snapshot_open_documents
@server.mcp.tool()
async def snapshot_open_documents():
    return await server._call(server._session.snapshot_open_documents)

def circle_no_inferencing(self, face, diameter_mm, x_mm, y_mm, z_mm):
    sk, sketch = self._open_sketch_on_face(face, (x_mm,y_mm,z_mm))
    try:
        u,v = self._model_to_sketch_uv(sketch,mm_to_m(x_mm),mm_to_m(y_mm),mm_to_m(z_mm),face)
        previous = bool(sk.AddToDB)
        sk.AddToDB = True
        try: circle = sk.CreateCircleByRadius(u,v,0,mm_to_m(diameter_mm/2))
        finally: sk.AddToDB = previous
        if not circle: raise RuntimeError('Circle creation failed')
        return self._define_sketch(sk,circles=[circle],names={('x',0):'x',('y',0):'y'})
    finally:
        self._model.ClearSelection2(True)
        sk.InsertSketch(True)
SolidWorksSession._sketch_circle_on_face = circle_no_inferencing

for name in ('save_part','save_assembly','export','open_assembly','insert_component'):
    original = getattr(SolidWorksSession,name)
    def wrapper(self,path,*args,_original=original,**kwargs):
        return _original(self,scoped(path),*args,**kwargs)
    setattr(SolidWorksSession,name,wrapper)

server.main()
