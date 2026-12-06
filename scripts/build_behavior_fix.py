#!/usr/bin/env python3
"""Build the Xexperiment 12.44 (23) behavior update from the known full IPA.
This is a hash-locked ARM64 binary rebuild, not an X source compilation.
No login, account, signing entitlement or TLS/network verification code is changed.
"""
import hashlib, json, os, plistlib, shutil, struct, subprocess, sys, tempfile, zipfile
from pathlib import Path
BASE_SHA='48ee819f683bd9f52f40464822e12690c6c86121dac250fad7d9ab480436d523'
DYLIB_SHA='608e536e8da1679a43100f1755010f78b02e4ab70d704ea58f07ba8768a0339d'
ROOT='Payload/Twitter.app/'
LIB=ROOT+'Frameworks/BHTwitter.dylib'
def sha(path):
 h=hashlib.sha256()
 with open(path,'rb') as f:
  for b in iter(lambda:f.read(4*1024*1024),b''): h.update(b)
 return h.hexdigest()
def branch(a,b):
 assert (b-a)%4==0 and -(1<<27)<=b-a<(1<<27)
 return 0x14000000|(((b-a)//4)&0x3ffffff)
# All addresses are file offsets in the ARM64 __TEXT segment (vmaddr/fileoff = 0).
# Positive and negative paths reuse the existing NSNumber return/retain sequence.
PATCHES=[
 (0x2e3b0,0x52800008,0x52800028,'Restore native autoplay background-audio suppression'),
 (0x30740,0x14000001,branch(0x30740,0x301e4),'Communities default tab false; leave Profile branch intact'),
 (0x3092c,0x911e4000,0x911c6000,'Communities tab visibility NSNumber(0), previously NSNumber(2)'),
 (0x309e4,0x941600df,0x52800000,'Use legacy native in-app browser instead of new article WebView'),
 (0x2ff68,0xb0004148,branch(0x2ff68,0x2fcdc),'Restore Grok analyze UI feature flag via existing true return path'),
 (0x30234,0x941602cb,0x52800000,'Do not hide Grok post-analysis pills'),
 (0x35980,0x9415ecf8,0x52800000,'Do not hide the native Ask Grok button in didMoveToWindow'),
]
def main(source, output):
 source=Path(source).resolve(); output=Path(output).resolve()
 if source==output or output.exists(): raise ValueError('Use a new output path')
 if sha(source)!=BASE_SHA: raise ValueError('Input IPA hash mismatch: expected exact previous full build')
 with tempfile.TemporaryDirectory() as tmp:
  stage=Path(tmp); changed=[]; report=[]
  with zipfile.ZipFile(source) as z:
   data=bytearray(z.read(LIB))
   if hashlib.sha256(data).hexdigest()!=DYLIB_SHA: raise ValueError('Unexpected tweak version')
   assert struct.unpack_from('<Q',data,0x84a718+16)[0]==0
   assert struct.unpack_from('<Q',data,0x84a790+16)[0]==2
   for off,old,new,desc in PATCHES:
    actual=struct.unpack_from('<I',data,off)[0]
    if actual!=old: raise ValueError(f'Instruction mismatch at {off:#x}: {actual:#x}')
    struct.pack_into('<I',data,off,new)
    report.append({'offset':hex(off),'old':hex(old),'new':hex(new),'change':desc})
   p=stage/LIB;p.parent.mkdir(parents=True);p.write_bytes(data);changed.append(LIB)
   for n in z.namelist():
    if n==ROOT+'Info.plist' or (n.startswith(ROOT+'PlugIns/') and n.endswith('.appex/Info.plist')):
     info=plistlib.loads(z.read(n))
     assert info['CFBundleShortVersionString']=='12.44' and info['CFBundleVersion']=='22'
     info['CFBundleVersion']='23';p=stage/n;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(plistlib.dumps(info,fmt=plistlib.FMT_BINARY,sort_keys=False));changed.append(n)
  shutil.copyfile(source,output)
  subprocess.run(['zip','-q','-X',str(output),*changed],cwd=stage,check=True)
  with zipfile.ZipFile(source) as a,zipfile.ZipFile(output) as b:
   assert b.testzip() is None
   assert set(a.namelist())==set(b.namelist()) and len(b.namelist())==len(a.namelist())
   diffs=[n for n in a.namelist() if (a.getinfo(n).CRC,a.getinfo(n).file_size)!=(b.getinfo(n).CRC,b.getinfo(n).file_size)]
   assert set(diffs)==set(changed),diffs
   for n in (ROOT+'Twitter',ROOT+'Frameworks/TwitterLoginFix.dylib'):
    assert hashlib.sha256(a.read(n)).digest()==hashlib.sha256(b.read(n)).digest()
   assert b.read(LIB)==data
   assert plistlib.loads(b.read(ROOT+'Info.plist'))['CFBundleVersion']=='23'
  result={'version':'12.44','build':'23','source_sha256':BASE_SHA,'sha256':sha(output),'size':output.stat().st_size,'zip_crc_passed':True,'changed_files':changed,'patches':report,'runtime_tested':False}
  output.with_suffix('.build.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result,indent=2))
if __name__=='__main__':
 if len(sys.argv)!=3: raise SystemExit('usage: build_behavior_fix.py INPUT.ipa OUTPUT.ipa')
 main(*sys.argv[1:])
