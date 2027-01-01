"""Offline fallback for Macs with Homebrew Capstone 5 and no Python wheel."""

import ctypes as c
import sys
from pathlib import Path


class Insn(c.Structure):
    _fields_ = [
        ("id", c.c_uint),
        ("address", c.c_uint64),
        ("size", c.c_uint16),
        ("bytes", c.c_byte * 24),
        ("name", c.c_char * 32),
        ("args", c.c_char * 160),
        ("detail", c.c_void_p),
    ]


library = Path("/opt/homebrew/opt/capstone/lib/libcapstone.5.dylib")
if not library.exists():
    sys.exit(
        "Install the translator dependencies with python3 -m pip install ./translate"
    )
cs = c.CDLL(str(library))
handle = c.c_size_t()
if cs.cs_open(3, 4, c.byref(handle)):  # CS_ARCH_X86, CS_MODE_32
    sys.exit("Cannot initialize Capstone 5")


def decode(exe, pc):
    p = c.POINTER(Insn)()
    offset = pc - 0x400C00
    if not 0x400 <= offset < 0x5800 or not cs.cs_disasm(
        handle,
        exe[offset : offset + 16],
        c.c_size_t(16),
        c.c_uint64(pc),
        c.c_size_t(1),
        c.byref(p),
    ):
        raise ValueError(hex(pc))
    ins = p.contents
    result = ins.name.decode(), ins.args.decode().split(", "), pc + ins.size
    cs.cs_free(p, 1)
    return result
