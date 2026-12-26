# GPT-6. One image per launch. No writes to flash.
from pathlib import Path
import sys, time, hashlib, subprocess, binascii
root=Path(__file__).resolve().parent
def encode(path):
    data=subprocess.check_output([root/'encode',path])
    if len(data)!=30000: raise RuntimeError('图像大小不符')
    return b'W340'+binascii.crc_hqx(data,65535).to_bytes(2,'big')+data
def device():
    import re
    from serial.tools.list_ports import comports
    matches=[p for p in comports() if p.device.startswith('/dev/cu.usbmodem')
             and (p.vid,p.pid)==(0x303a,0x1001)]
    if len(matches)!=1: raise RuntimeError('请只接一块使用原生 USB 的 ESP32-C3')
    p=matches[0]
    serial=(p.serial_number or '').replace(':','').lower()
    if not re.fullmatch('[0-9a-f]{12}',serial):
        raise RuntimeError('无法确认 USB 设备序列号')
    return p.device,serial

def find_port():
    return device()[0]

from contextlib import contextmanager
@contextmanager
def connect(expected=None):
    import esptool
    dev,serial=expected or device()
    if device()!=(dev,serial): raise RuntimeError('USB 设备发生变化')
    result=subprocess.run(['/usr/sbin/lsof','-t',dev,dev.replace('cu.','tty.')],
                           stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    if result.returncode!=1: raise RuntimeError('USB 串口被占用')
    with esptool.detect_chip(port=dev,connect_attempts=3) as chip:
        if chip.CHIP_NAME!='ESP32-C3' or bytes(chip.read_mac()).hex()!=serial:
            raise RuntimeError('芯片与 USB 设备不匹配，已停止')
        yield chip

def read_status(port,seconds):
    end=time.monotonic()+seconds
    buf=b''
    while time.monotonic()<end:
        buf+=port.read(128)
        if b'WIRE ' in buf and b'\n' in buf.split(b'WIRE ',1)[1]:
            return buf.split(b'WIRE ',1)[1].splitlines()[0].decode('ascii',errors='replace').strip()
        buf=buf[-500:]
    raise RuntimeError('等待 C3 超时')
def token(match):
    return hashlib.sha256(repr(match).encode()).hexdigest()

def send(path,expected=None):
    import esptool
    match=device() if expected else None
    if expected and token(match)!=expected:
        raise RuntimeError('倒计时期间 USB 设备已变化，请重新核对')
    data=encode(path)
    bridge=(root/'gl340_bridge.bin').read_bytes()
    if hashlib.sha256(bridge).hexdigest()!='526285b7f29d44957ccb5e04b890abad07b38ba6f7413402e67c74d23b098a37':
        raise RuntimeError('C3 内存镜像校验失败')
    print('正在连接 C3。请保持五根线不动。',flush=True)
    with connect(match) as chip:
        esptool.load_ram(chip,bridge)
        port=chip._port
        port.timeout=.1
        port.write_timeout=6
        if read_status(port,6)!='READY':raise RuntimeError('C3 未准备好')
        print('正在传图和等待刷新，请勿断电。',flush=True)
        if port.write(data)!=len(data):raise RuntimeError('USB 发送不完整')
        result=read_status(port,85)
        print('WIRE',result,flush=True)
        if result!='DONE':raise RuntimeError('未收到完整刷新确认，请保留状态码。')
        print('已收到刷新确认，请目视核对屏幕。')
if __name__=='__main__':
    try:
        if sys.argv[1:]==["--probe"]: print(token(device()))
        elif len(sys.argv)==3 and sys.argv[2]: send(sys.argv[1],sys.argv[2])
        else: sys.exit("请从墨水屏工作台发送")
    except Exception as e: sys.exit(str(e))
