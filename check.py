from pathlib import Path
b=Path('bridge/main/bridge.c').read_text()
r=Path('receiver/receiver.c').read_text()
assert 'gpio_set_pull_mode(ACK,GPIO_PULLDOWN_ONLY)' in b, 'open ACK must be low'
assert 'P2INP|=6' in r and 'P2SEL&=~6' not in r
assert 'gpio_set_level(ACK' not in b
for clock in (24000000,26000000,27000000):
    for us,lo,hi in [(24,5,34),(80,44,116)]:
        for jitter in range(-8,9):
            assert lo <= (us+jitter)*clock/32000000 <= hi
print('PASS input mode and timing window model')
