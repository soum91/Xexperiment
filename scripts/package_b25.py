#!/usr/bin/env python3
"""Package native X25 runtime beside working build 24. No login or playback patch changes."""
import hashlib,json,plistlib,struct,sys,tempfile,zipfile,shutil,subprocess
from pathlib import Path
BASE="d609438bfe082e6bd89987aff4183253f4db18f4c606bc4f871d5cd5459dee63"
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
def inject(b):
    assert sha(b)=="6c39ed370d0877c106a476068c30d004dd04e515e4348d9a08684f57e650bb8a"
    original=b;b=bytearray(b);list(commands(b))
    n,s=struct.unpack_from("<II",b,16);end=32+s
    path=b"@rpath/XExperiment25.dylib\0";length=(24+len(path)+7)&~7
    assert end+length<=0x4000 and not any(b[end:end+length])
    b[end:end+length]=(struct.pack("<IIIIII",0xc,length,24,0,0,0)+path).ljust(length,b"\0")
    struct.pack_into("<II",b,16,n+1,s+length)
    assert b[0x4000:]==original[0x4000:];list(commands(b))
    return bytes(b)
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
            changed[MAIN]=inject(z.read(MAIN));assert LIB not in z.namelist()
            for name in z.namelist():
                if name==ROOT+"Info.plist" or (name.startswith(ROOT+"PlugIns/") and name.endswith(".appex/Info.plist")):
                    p=plistlib.loads(z.read(name));assert p["CFBundleVersion"]=="24" and p["CFBundleShortVersionString"]=="12.44"
                    p["CFBundleVersion"]="25";changed[name]=plistlib.dumps(p,fmt=plistlib.FMT_BINARY,sort_keys=False)
            changed[LIB]=dylib
        for name,b in changed.items():
            p=stage/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(b)
            if name in (MAIN,LIB):p.chmod(0o755)
        shutil.copyfile(source,out)
        subprocess.run(["zip","-q","-X",str(out),*changed],cwd=stage,check=True)
    with zipfile.ZipFile(source) as a,zipfile.ZipFile(out) as b:
        assert b.testzip() is None
        assert set(b.namelist())==set(a.namelist())|{LIB}
        for n in a.namelist():
            if n not in changed:assert (a.getinfo(n).CRC,a.getinfo(n).file_size)==(b.getinfo(n).CRC,b.getinfo(n).file_size)
        for n in KEEP:assert a.read(n)==b.read(n)
        assert b.read(MAIN)[0x4000:]==a.read(MAIN)[0x4000:]
        for n,v in changed.items():assert b.read(n)==v
    report={"version":"12.44","build":"25","source_sha256":BASE,"sha256":file_sha(out),"size":out.stat().st_size,"runtime_sha256":sha(dylib),"changed_files":list(changed),"build24_runtime_preserved":True,"zip_verified":True,"on_device_tested":False}
    out.with_suffix(".build.json").write_text(json.dumps(report,indent=2)+"\n");print(json.dumps(report,indent=2))
if __name__=="__main__":
    if len(sys.argv)!=4:raise SystemExit("Usage: package_b25.py build24.ipa XExperiment25.dylib build25.ipa")
    build(*sys.argv[1:])
