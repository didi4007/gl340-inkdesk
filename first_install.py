"""Initial provisioning only. Never imported by the desktop application."""
from pathlib import Path
import hashlib, sys, time
import send

IMAGE_SHA='b2688b0f4538d34c670131fcdbf32be69c60c498702c0d7cde1c1ae529c6031f'
FULL='GL340 FULL IMAGE MATCH BEFORE RESET'
UNREADABLE='GL340 POST RESET NOT VERIFIED'
VERIFIED='GL340 verified after reset: 1340 bytes; normal reset issued'
CONFIRM='ERASE GL340'

def verdict(lines):
    if FULL in lines:
        after=lines[lines.index(FULL)+1:]
        if VERIFIED in after and lines[-1]=='GL340 END PASS':
            return 'verified'
        if UNREADABLE in after and lines[-1]=='GL340 END STOP':
            return 'test-image'
    raise RuntimeError('安装未能确认。保留终端记录，切勿重复擦写。')

def read_install(port):
    port.timeout=0.2
    end=time.monotonic()+90
    lines=[]
    partial=b''
    while time.monotonic()<end:
        partial+=port.read(256)
        while b'\n' in partial:
            line,partial=partial.split(b'\n',1)
            line=line.decode('ascii','replace').strip()
            print(line,flush=True)
            lines.append(line)
            if line.startswith('GL340 END '):
                return verdict(lines)
    raise TimeoutError('没有收到完整安装结果。状态未知，切勿重复擦写。')

def main():
    import esptool
    payload=Path(__file__).with_name('gl340_install.bin').read_bytes()
    if hashlib.sha256(payload).hexdigest()!=IMAGE_SHA:
        raise ValueError('安装镜像校验失败')
    match=send.device()
    print('仅限自有 VUSION 4.2 BWR GL340 原板 CC2510F32。请退出工作台。')
    print('请确认五线已核对、无纽扣电池、未接 5V。程序只能识别芯片，无法确认整板型号。')
    print('此操作将永久擦除价签原程序和数据，无法备份或撤销。已安装有线版请直接退出。')
    print('目标 C3 端口',match[0])
    if not sys.stdin.isatty() or input('确认上述条件并同意擦除，请亲自输入 ERASE GL340 后回车，其他输入取消\n')!=CONFIRM:
        print('已取消，未连接芯片。')
        return 0
    with send.connect(match) as chip:
        print('正在安装，勿断电。',flush=True)
        esptool.load_ram(chip,payload)
        result=read_install(chip._port)
    if result=='test-image':
        print('复位前全量匹配，复位后未验证。不要再次安装。请打开工作台试传 cat.png 核实。')
        return 2
    print('已通过复位后校验。请打开工作台试传 cat.png。')
    return 0

if __name__=='__main__':
    try: sys.exit(main())
    except Exception as e: sys.exit('已停止，请勿自动重试。'+str(e))
