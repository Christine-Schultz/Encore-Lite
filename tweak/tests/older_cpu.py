#!/usr/bin/env python3
"""LDAPR, which phones before the A12 do not have, becomes LDAR (encore_replace_ldapr): code only, with the same registers."""
import re
import subprocess
import tempfile
from pathlib import Path

PATCHER = Path(__file__).resolve().parents[1] / 'patcher'
CODE = '''.arch_extension rcpc
.globl _f
_f: ldapr w1, [x2]
 ldapr x30, [sp]
 ldaprb w3, [x4]
 ldaprh w5, [x6]
 ldar w7, [x8]
 ldr w9, [x10]
 ret
.section __TEXT,__const
_c: .long 0xb8bfc041
'''
MAIN = '''#include "rewrite.h"
#include <cstdio>
#include <fstream>
#include <iterator>
int main(int, char **v) {
    std::ifstream in(v[1], std::ios::binary); Bytes d((std::istreambuf_iterator<char>(in)), {});
    printf("%zu", encore_replace_ldapr(d));
    std::ofstream(v[2], std::ios::binary).write((const char *)d.data(), (std::streamsize)d.size());
}'''

with tempfile.TemporaryDirectory() as folder:
    work = Path(folder)
    (work / 'code.s').write_text(CODE)
    (work / 'main.cpp').write_text(MAIN)
    subprocess.run(['clang', '-arch', 'arm64', '-dynamiclib', work / 'code.s', '-o', work / 'before'], check=True)
    subprocess.run(['clang++', '-std=c++17', '-Wall', '-Werror', '-fsanitize=address,undefined', '-I', PATCHER, work / 'main.cpp',
                    *(PATCHER / n for n in ('rewrite.cpp', 'fixups.cpp')), '-o', work / 'replace'], check=True)
    count = subprocess.run([work / 'replace', work / 'before', work / 'after'], check=True, capture_output=True, text=True).stdout
    text = subprocess.run(['xcrun', 'llvm-objdump', '-d', '--no-show-raw-insn', work / 'after'], check=True, capture_output=True, text=True).stdout
    code = [' '.join(m.split()) for m in re.findall(r'^\s*[0-9a-f]+:\s+(.*)$', text, re.M)][:7]
    assert count == '4', count
    assert code == ['ldar w1, [x2]', 'ldar x30, [sp]', 'ldarb w3, [x4]', 'ldarh w5, [x6]', 'ldar w7, [x8]', 'ldr w9, [x10]', 'ret'], code
    before, after = (work / 'before').read_bytes(), (work / 'after').read_bytes()
    assert len(before) == len(after) and b'\x41\xc0\xbf\xb8' in after       # the constant stays
print('4 instructions replaced, the constant kept')
