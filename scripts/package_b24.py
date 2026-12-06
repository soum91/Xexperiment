#!/usr/bin/env python3
"""Package build 24 using the exact previous build 23 IPA and compiled iOS runtime."""
import hashlib, json, plistlib, struct, sys, tempfile, zipfile, shutil
from pathlib import Path
BASE_SHA="e241a4642bb702cadb22680602561c86e2361e802a68fade9015c3c8530d4905"
MAIN_SHA="ff4f74a79d578a24bf1efd07528fd0d660b7d3b4f7b7683c1c21d425d2a021d0"
ROOT="Payload/Twitter.app/"
RUNTIME=ROOT+"Frameworks/XExperiment24.dylib"
MAIN=ROOT+"Twitter"
TWEAK=ROOT+"Frameworks/BHTwitter.dylib"
def sha_bytes(b): return hashlib.sha256(b).hexdigest()
def sha_file(p):
    h=hashlib.sha256()
    with open(p,"rb") as f:
        for b in iter(lambda:f.read(4*1024*1024),b""):h.update(b)
    return h.hexdigest()
def commands(b):
    if struct.unpack_from("<I",b,0)[0]!=0xfeedfacf: raise ValueError("Expected thin 64-bit Mach-O")
    n,s=struct.unpack_from("<II",b,16); o=32
    for i in range(n):
        cmd,size=struct.unpack_from("<II",b,o)
        if size<8 or size%8 or o+size>32+s: raise ValueError("Invalid load command")
        yield cmd,o,size
        o+=size
    if o!=32+s: raise ValueError("Invalid command region")
def validate_runtime(b):
    assert struct.unpack_from("<I",b,4)[0]==0x100000c and struct.unpack_from("<I",b,12)[0]==6
    cmds=list(commands(b))
    assert any(c==0x32 and struct.unpack_from("<I",b,o+8)[0]==2 for c,o,s in cmds),"Not an iOS device dylib"
    assert any(c==0xd and b"@rpath/XExperiment24.dylib\0" in b[o:o+s] for c,o,s in cmds)
def inject(original):
    assert sha_bytes(original)==MAIN_SHA
    b=bytearray(original)
    list(commands(b))
    n,s=struct.unpack_from("<II",b,16)
    path=b"@rpath/XExperiment24.dylib\0"
    length=(24+len(path)+7)&~7
    end=32+s
    assert end+length<=0x4000 and not any(b[end:end+length]),"Insufficient header padding"
    cmd=struct.pack("<IIIIII",0xc,length,24,0,0,0)+path
    b[end:end+length]=cmd.ljust(length,b"\0")
    struct.pack_into("<II",b,16,n+1,s+length)
    assert b[0x4000:]==original[0x4000:]
    list(commands(b))
    return bytes(b)
def build(source,runtime,output):
    source,runtime,output=map(Path,(source,runtime,output))
    if output.exists():raise ValueError("Output exists")
    if sha_file(source)!=BASE_SHA:raise ValueError("Expected exact build 23 IPA")
    dylib=runtime.read_bytes();validate_runtime(dylib)
    changed={}
    with zipfile.ZipFile(source) as z:
        changed[MAIN]=inject(z.read(MAIN))
        t=bytearray(z.read(TWEAK))
        # Restore the old autoplay flag, while runtime limits mixing to muted video.
        assert struct.unpack_from("<I",t,0x2e3b0)[0]==0x52800028
        struct.pack_into("<I",t,0x2e3b0,0x52800008)
        # Make Communities available for selection, keep default tab false.
        assert struct.unpack_from("<I",t,0x3092c)[0]==0x911c6000
        struct.pack_into("<I",t,0x3092c,0x911e4000)
        changed[TWEAK]=bytes(t)
        for name in z.namelist():
            if name==ROOT+"Info.plist" or (name.startswith(ROOT+"PlugIns/") and name.endswith(".appex/Info.plist")):
                p=plistlib.loads(z.read(name));assert p["CFBundleVersion"]=="23" and p["CFBundleShortVersionString"]=="12.44"
                p["CFBundleVersion"]="24";changed[name]=plistlib.dumps(p,fmt=plistlib.FMT_BINARY,sort_keys=False)
        with zipfile.ZipFile(output,"w") as out:
            for info in z.infolist():
                if info.filename in changed:out.writestr(info,changed[info.filename])
                else:
                    with z.open(info) as f,out.open(info,"w") as w:shutil.copyfileobj(f,w,4*1024*1024)
            info=zipfile.ZipInfo(RUNTIME);info.compress_type=zipfile.ZIP_DEFLATED;info.external_attr=0o100755<<16
            out.writestr(info,dylib)
    with zipfile.ZipFile(source) as a,zipfile.ZipFile(output) as b:
        assert b.testzip() is None
        assert set(b.namelist())==set(a.namelist())|{RUNTIME}
        for info in a.infolist():
            if info.filename not in changed:
                other=b.getinfo(info.filename);assert (info.CRC,info.file_size)==(other.CRC,other.file_size)
        assert b.read(ROOT+"Frameworks/TwitterLoginFix.dylib")==a.read(ROOT+"Frameworks/TwitterLoginFix.dylib")
        assert b.read(MAIN)[0x4000:]==a.read(MAIN)[0x4000:]
        assert b.read(RUNTIME)==dylib
    report={"version":"12.44","build":"24","base_sha256":BASE_SHA,"sha256":sha_file(output),"size":output.stat().st_size,"runtime_sha256":sha_bytes(dylib),"changed_files":list(changed)+[RUNTIME],"zip_verified":True,"on_device_tested":False}
    output.with_suffix(".build.json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2))
if __name__=="__main__":
    if len(sys.argv)!=4:raise SystemExit("Usage: package_b24.py build23.ipa XExperiment24.dylib build24.ipa")
    build(*sys.argv[1:])
