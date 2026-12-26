#!/bin/sh
set -eu
sdcc -mmcs51 --model-small --opt-code-speed --code-size 32768 --xram-loc 0xf000 --xram-size 4096 receiver.c
makebin -p receiver.ihx receiver.bin
