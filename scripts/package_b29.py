#!/usr/bin/env python3
"""Replace only the X25 UI runtime with build 29 and bump version metadata."""
import hashlib,json,plistlib,struct,sys,tempfile,zipfile,shutil,subprocess
from pathlib import Path
BASE="b222737109803bb7e39fce6b207a3e951270a3592eb38b040f509db27c672bf8"
ROOT="Payload/Twitter.app/"
MAIN=ROOT+"Twitter"
LIB=ROOT+"Frameworks/XExperiment25.dylib"
KEEP=(ROOT+"Frameworks/XExperiment24.dylib",ROOT+"Frameworks/BHTwitter.dylib",ROOT+"Frameworks/TwitterLoginFix.dylib")
def sha(b):return hashlib.sha256(b).hexdigest()
def file_sha(p):
    h=hashlib.sha256()
    with open(p,"rb") as f:
        for b in iter(lambda:f.read(4*1024*1024),b""):h.update(b)
    return h.hexdigest()
def commands(b):
    assert struct.unpack_from("<I",b,0)[0]==0xfeedfacf
    n,s=struct.unpack_from("<II",b,16);o=32
    for _ in range(n):
        c,l=struct.unpack_from("<II",b,o)
        assert l>=8 and l%8==0 and o+l<=32+s
        yield c,o,l
        o+=l
    assert o==32+s
def build(source,runtime,out):
    source,runtime,out=[Path(p).resolve() for p in (source,runtime,out)]
    assert not out.exists() and file_sha(source)==BASE
    dylib=runtime.read_bytes();assert struct.unpack_from("<I",dylib,4)[0]==0x100000c and struct.unpack_from("<I",dylib,12)[0]==6
    cmds=list(commands(dylib))
    assert any(c==0x32 and struct.unpack_from("<I",dylib,o+8)[0]==2 for c,o,l in cmds)
    assert any(c==0xd and b"@rpath/XExperiment25.dylib\0" in dylib[o:o+l] for c,o,l in cmds)
    with tempfile.TemporaryDirectory() as t:
        stage=Path(t);changed={}
        with zipfile.ZipFile(source) as z:
            assert LIB in z.namelist()
            for name in z.namelist():
                if name==ROOT+"Info.plist" or (name.startswith(ROOT+"PlugIns/") and name.endswith(".appex/Info.plist")):
                    p=plistlib.loads(z.read(name));assert p["CFBundleVersion"]=="28" and p["CFBundleShortVersionString"]=="12.44"
                    p["CFBundleVersion"]="29";changed[name]=plistlib.dumps(p,fmt=plistlib.FMT_BINARY,sort_keys=False)
            changed[LIB]=dylib
        for name,b in changed.items():
            p=stage/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(b)
            if name in (MAIN,LIB):p.chmod(0o755)
        shutil.copyfile(source,out)
        subprocess.run(["zip","-q","-X",str(out),*changed],cwd=stage,check=True)
    with zipfile.ZipFile(source) as a,zipfile.ZipFile(out) as b:
        assert b.testzip() is None
        assert set(b.namelist())==set(a.namelist())
        for n in a.namelist():
            if n not in changed:assert (a.getinfo(n).CRC,a.getinfo(n).file_size)==(b.getinfo(n).CRC,b.getinfo(n).file_size)
        for n in KEEP:assert a.read(n)==b.read(n)
        assert b.read(MAIN)==a.read(MAIN)
        for n,v in changed.items():assert b.read(n)==v
    report={"version":"12.44","build":"29","source_sha256":BASE,"sha256":file_sha(out),"size":out.stat().st_size,"runtime_sha256":sha(dylib),"changed_files":list(changed),"build24_runtime_preserved":True,"zip_verified":True,"on_device_tested":False}
    out.with_suffix(".build.json").write_text(json.dumps(report,indent=2)+"\n");print(json.dumps(report,indent=2))
if __name__=="__main__":
    if len(sys.argv)!=4:raise SystemExit("Usage: package_b29.py build28.ipa XExperiment25.dylib build29.ipa")
    build(*sys.argv[1:])

