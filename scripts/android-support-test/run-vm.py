#!/usr/bin/env python3
"""Boots the disk of make-image.sh in QEMU and does what guest.sh asks for on the serial line:

  @@SHOT NAME        a picture of the screen, OUT_DIR/NAME.png
  @@CLICK X Y        a click at X, Y (0..1 of the screen)
  @@KEY CODE         a key, by its QEMU name
  @@TYPE TEXT        small letters, digits and / . - on the keyboard
  @@DONE CODE        the end

Usage: run-vm.py IMAGE_DIR OUT_DIR"""
import json
import socket
import subprocess
import sys
import threading
import time
from pathlib import Path

images, out = Path(sys.argv[1]), Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
qmp_path = "/tmp/qmp.sock"
vm = subprocess.Popen(
    ["qemu-system-x86_64", "-enable-kvm", "-cpu", "host", "-smp", "4", "-m", "8G",
     "-kernel", str(images / "vmlinuz"), "-append", "root=/dev/vda rw console=tty0 console=ttyS0 loglevel=4",
     "-drive", f"file={images / 'disk.img'},format=raw,if=virtio,cache=unsafe",
     "-nic", "user,model=virtio-net-pci", "-vga", "std", "-global", "VGA.xres=1600", "-global", "VGA.yres=1000",
     "-usb", "-device", "usb-tablet", "-display", "none", "-serial", "stdio", "-monitor", "none",
     "-audiodev", "none,id=a", "-qmp", f"unix:{qmp_path},server,nowait"],
    stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
limit = threading.Timer(50 * 60, vm.kill)
limit.start()

time.sleep(2)
control = socket.socket(socket.AF_UNIX)
control.connect(qmp_path)
answers = control.makefile("r")
answers.readline()


def qmp(command, **arguments):
    control.sendall((json.dumps({"execute": command, "arguments": arguments}) + "\n").encode())
    while True:
        answer = json.loads(answers.readline())
        if "return" in answer or "error" in answer:
            if "error" in answer:
                print("QMP", command, answer["error"], flush=True)
            return


def click(x, y):
    place = [{"type": "abs", "data": {"axis": a, "value": int(v * 32767)}} for a, v in (("x", x), ("y", y))]
    qmp("input-send-event", events=place)
    for down in (True, False):
        time.sleep(0.15)
        qmp("input-send-event", events=[{"type": "btn", "data": {"down": down, "button": "left"}}])


def press(*keys):
    qmp("send-key", keys=[{"type": "qcode", "data": k} for k in keys])


qmp("qmp_capabilities")
code = 1
for raw in vm.stdout:
    line = raw.decode(errors="replace").rstrip()
    print(line, flush=True)
    word, _, rest = line.partition(" ")
    if word == "@@SHOT":
        qmp("screendump", filename=str(out / f"{rest}.png"), format="png")
    elif word == "@@CLICK":
        click(*map(float, rest.split()))
    elif word == "@@KEY":
        press(*rest.split("+"))
    elif word == "@@TYPE":
        for letter in rest:
            press({"/": "slash", ".": "dot", "-": "minus"}.get(letter, letter))
            time.sleep(0.1)
    elif word == "@@DONE":
        code = int(rest)
        qmp("quit")
        break
limit.cancel()
vm.wait(timeout=60)
sys.exit(code)
