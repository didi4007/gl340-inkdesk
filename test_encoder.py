import send,collections,binascii
packet=send.encode('cat.png')
assert packet[:4]==b'W340' and len(packet)==30006
assert int.from_bytes(packet[4:6],'big')==binascii.crc_hqx(packet[6:],65535)
def dot(i):
    mask=128>>(i%8)
    return (int(bool(packet[6+i//8]&mask)),int(bool(packet[15006+i//8]&mask)))
counts=collections.Counter(dot(i) for i in range(120000))
print(counts)
assert counts=={(1,1):103780,(0,1):14748,(0,0):1472}
assert dot(60*400+309)==(0,0) and dot(204*400+84)==(0,1)
print('PASS orientation, black, white, red, packet size and CRC')
