"""Recompile the supplied Tokkun build to C. Capstone runs only at build time."""

import hashlib
import re
import struct
import sys
from contextlib import redirect_stdout
from pathlib import Path

root = Path(__file__).resolve().parents[1]
exe = (root / "original" / "TKKN.EXE").read_bytes()
if (
    hashlib.sha256(exe).hexdigest()
    != "a5345d731e3071a9a7c508aabef7d600b9d358b853cb2eeca0a2305c262cd7df"
):
    sys.exit("This translator requires the original TKKN.EXE 0.02 beta in original/.")


try:
    from capstone import CS_ARCH_X86, CS_MODE_32, Cs
except ModuleNotFoundError:
    from system_capstone import decode
else:
    decoder = Cs(CS_ARCH_X86, CS_MODE_32)

    def decode(exe, pc):
        offset = pc - 0x400C00
        if not 0x400 <= offset < 0x5800:
            raise ValueError(hex(pc))
        _, size, op, args = next(
            decoder.disasm_lite(exe[offset : offset + 16], pc, count=1)
        )
        return op, args.split(", "), pc + size


def u32(offset):
    return struct.unpack_from("<I", exe, offset)[0]


imports = {}
for offset in range(0x5800, 0x5864, 20):
    slot = u32(offset + 16)
    name = u32(offset) or slot
    while rva := u32(name - 0x1800):
        imports[slot + 0x400000] = exe[rva - 0x1800 + 2 :].split(b"\0")[0].decode()
        slot += 4
        name += 4

# Code and data share a section. Follow control flow from initialization,
# the window procedure and the frame routine, including their switch tables.
entries = [0x401258, 0x4013E0, 0x402F14]
tables = {
    0x4013D0: 4,
    0x401F2C: 21,
    0x4024D0: 4,
    0x4024E0: 8,
    0x40285C: 5,
    0x402EEC: 10,
    0x402ED8: 5,
    0x40458C: 4,
}
# Use the game's scalar path. Omit Windows shutdown and display-mode changes.
host_calls = {0x406050: "eax=1;", 0x40609B: "", 0x4047C1: "", 0x404FCB: ""}
code = {}
targets = set(entries)
returns = set()
pending = list(entries)
apis = set()
while pending:
    pc = pending.pop()
    while pc not in code:
        op, args, after = code[pc] = decode(exe, pc)
        a = args[0]
        if op == "call" or op.startswith("j"):
            if a.startswith("0x"):
                dest = int(a, 16)
                if dest not in host_calls:
                    targets.add(dest)
                    pending.append(dest)
                    if op == "call":
                        returns.add(after)
            elif op == "jmp":
                base = int(re.search(r"0x[0-9a-f]+", a)[0], 16)
                for i in range(tables[base]):
                    dest = u32(base - 0x400C00 + 4 * i)
                    targets.add(dest)
                    pending.append(dest)
            else:
                apis.add(imports[int(re.search(r"0x[0-9a-f]+", a)[0], 16)])
        if op in ("ret", "jmp"):
            break
        pc = after

# Number of arguments removed by each stdcall import. wsprintf uses cdecl.
groups = {
    0: "GetCurrentProcess GetCurrentThread GetProcessHeap joyGetNumDevs timeGetTime wsprintfA",
    1: "CreateCompatibleDC CreateFontIndirectA DeleteDC DeleteObject DispatchMessageA GetDC GetKeyState GetKeyboardState PostQuitMessage RegisterClassA SaveDC SetKeyboardState ShowCursor Sleep TranslateMessage joyReleaseCapture lstrlenA",
    2: "BeginPaint EndPaint GetSystemMenu LoadCursorA LoadIconA RestoreDC SelectObject SetBkColor SetBkMode SetPriorityClass SetTextColor SetThreadPriority ShowWindow joyGetPos lstrcpyA",
    3: "CreateCompatibleBitmap HeapAlloc HeapFree InvalidateRect joyGetDevCapsA",
    4: "DefWindowProcA GetTextExtentPoint32A PostMessageA SetDIBColorTable joySetCapture",
    5: "DialogBoxParamA DrawTextA InsertMenuA PeekMessageA TextOutA",
    6: "CreateDIBSection PatBlt",
    9: "BitBlt",
    11: "StretchBlt",
}
argc = {name: n for n, names in groups.items() for name in names.split()}
conditions = {
    "je": "l==r",
    "jne": "l!=r",
    "ja": "l>r",
    "jae": "l>=r",
    "jb": "l<r",
    "jbe": "l<=r",
    "jl": "(int32_t)l<(int32_t)r",
    "jle": "(int32_t)l<=(int32_t)r",
    "jg": "(int32_t)l>(int32_t)r",
    "jge": "(int32_t)l>=(int32_t)r",
}


def operand(s):
    if "[" in s:
        width = {"byte": 8, "word": 16, "dword": 32, "qword": 64}[s.split()[0]]
        return f"M{width}({s[s.index('[') + 1 : -1]})", width
    if len(s) == 2 and s.isalpha():
        reg = "e" + s[0] + ("x" if s[1] in "lh" else s[1])
        if s[1] in "lh":
            return f"REG8({reg},{int(s[1] == 'h')})", 8
        return f"REG16({reg})", 16
    return s, 32


def translate(pc, op, args, after):
    a = args[0]
    if op in conditions:
        return f"if ({conditions[op]}) goto L{a[2:]};"
    if op == "jmp" and "[" in a:
        base = int(re.search(r"0x[0-9a-f]+", a)[0], 16)
        index = re.search(r"e..\*4", a)[0][:3]
        cases = " ".join(
            f"case {i}: goto L{u32(base - 0x400C00 + 4 * i):x};"
            for i in range(tables[base])
        )
        return f"switch ({index}) {{ {cases} default: abort(); }}"
    if op == "call" and "[" in a:
        api = imports[int(re.search(r"0x[0-9a-f]+", a)[0], 16)]
        return f"eax = service(API_{api}, (uint32_t*)ptr(esp)); esp += {4 * argc[api]};"
    if op in ("jmp", "call"):
        addr = int(a, 16)
        if addr in host_calls:
            return host_calls[addr]
        push = f"esp -= 4; M32(esp)={after:#x}; " if op == "call" else ""
        return push + f"goto L{addr:x};"
    if op == "ret":
        return f"pc=M32(esp); esp+={4 + int(a or '0', 0)}; goto dispatch;"
    if op == "lea":
        return f"{a}={args[1][1:-1]};"
    x, bits = operand(a)
    y = operand(args[1])[0] if len(args) > 1 else ""
    if op in ("mov", "movzx"):
        return f"{x}={y};"
    if op == "push":
        return f"esp-=4; M32(esp)={x};"
    if op == "pop":
        return f"{x}=M32(esp); esp+=4;"
    if op == "cmp":
        return f"l=(uint32_t)({x})<<{32 - bits}; r=(uint32_t)({y})<<{32 - bits};"
    if op == "test":
        return f"l=(uint32_t)({x} & {y})<<{32 - bits}; r=0;"
    # This build branches on comparisons, tests and zero results only.
    if op in ("inc", "dec", "xor"):
        expr = {"inc": "++", "dec": "--", "xor": f"^={y}"}[op]
        return f"{x}{expr}; l={x}; r=0;"
    if op in ("add", "sub", "and", "shl", "shr"):
        sym = {"add": "+", "sub": "-", "and": "&", "shl": "<<", "shr": ">>"}[op]
        return f"{x} {sym}= {y};"
    if op == "sar":
        return f"{x}=(int{bits}_t){x} >> {y};"
    if op == "neg":
        return f"{x}=-{x};"
    if op == "imul":
        return f"{x}=(uint32_t){y} * {args[2] if len(args) == 3 else x};"
    if op in ("idiv", "div"):
        sign = "int" if op == "idiv" else "uint"
        return (
            f"{{ {sign}64_t n=((uint64_t)edx<<32)|eax; {sign}32_t d={x}; "
            "eax=n/d; edx=n%d; }"
        )
    if op == "cwde":
        return "eax=(int16_t)eax;"
    if op == "rep stosd":
        return "while(ecx){ M32(edi)=eax; edi+=4; ecx--; }"
    if op == "movsd":
        return "M32(edi)=M32(esi); edi+=4; esi+=4;"
    if op == "pxor":
        return ""  # MMX is only used to clear pixels.
    if op == "movq":
        return f"{x}=0;"
    raise ValueError((hex(pc), op, args))


def write_header():
    print("enum Service {", ", ".join("API_" + s for s in sorted(apis)), "};")
    print("""static uint32_t service(enum Service, const uint32_t *);
static void run(uint32_t pc, uint32_t esp) {
    uint32_t eax=0, ebx=0, ecx=0, edx=0, esi=0, edi=0, ebp=0, l=0, r=0;
    esp-=4; M32(esp)=0;
dispatch:
    switch(pc) {
    case 0: return;""")
    for pc in sorted(returns.union(entries)):
        print(f"    case {pc:#x}: goto L{pc:x};")
    print("    default: abort(); }")
    for pc, ins in sorted(code.items()):
        if pc in targets or pc in returns:
            print(f"L{pc:x}: ;")
        print("    " + translate(pc, *ins))
    print("}")

    # Only constant data is needed at runtime. No Windows loader or executable.
    print("static void loadData(void) {")
    for start, end in [
        (0x401000, 0x401078),
        (0x4051F8, 0x406050),
        (0x408000, 0x409000),
    ]:
        offset = start - (0x400C00 if start < 0x408000 else 0x401E00)
        print(f"    memcpy(ptr({start:#x}), (const uint8_t[]){{")
        for pos in range(offset, offset + end - start, 16):
            print(
                "        "
                + ",".join(map(str, exe[pos : min(pos + 16, offset + end - start)]))
                + ","
            )
        print(f"    }}, {end - start});")
    print("}")


# Window icon from resource group 101, shared by both builds.
rva, length = struct.unpack_from("<II", exe, 0x75F0)
ico = struct.pack("<HHHBBBBHHII", 0, 1, 1, 32, 32, 16, 0, 1, 4, length, 22)
output = root / "build" / "translated"
output.mkdir(parents=True, exist_ok=True)
with (output / "tkkn.h").open("w") as header, redirect_stdout(header):
    write_header()
(output / "icon.ico").write_bytes(ico + exe[rva - 0x4C00 : rva - 0x4C00 + length])
