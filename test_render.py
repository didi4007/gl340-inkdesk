import subprocess, json, sys,tempfile
from pathlib import Path
base=Path.cwd()/'dist/GL340-InkDesk/墨水屏工作台.app/Contents/Resources'
encoder=base/'encode'
def run(data,ok=True):
    with tempfile.TemporaryDirectory() as d:
        meta=Path(d)/'input.json'
        meta.write_text(json.dumps(data,ensure_ascii=False))
        out=meta.with_suffix('.png')
        r=subprocess.run([base/'paper',meta,out,encoder],capture_output=True)
        assert (r.returncode==0)==ok,r.stderr
        if ok:
            bits=subprocess.check_output([encoder,out])
            assert len(bits)==30000 and len(set(bits))>1
            return bits
data=json.load(open(sys.argv[1]))
normal=run(data)
assert normal!=run(dict(data,heavy=False))
assert normal!=run(dict(data,large=True))
assert normal!=run(dict(data,card='今日安排\n\n下午三点开会'))
run(dict(data,card='太多文字'*40),False)
run(dict(data,picture='/nonexistent/test.jpg'),False)
pic=sys.argv[2]
assert run(dict(data,picture=pic))==subprocess.check_output([encoder,pic])
print('PASS 7 renders / photo round trip / invalid inputs')
