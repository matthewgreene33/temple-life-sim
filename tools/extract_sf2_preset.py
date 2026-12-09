"""Cut one preset out of a SoundFont 2 file into a small, valid .sf2 of its own.
Keeps the preset, the instruments it uses and their samples; drops modulators.
usage: extract_sf2_preset.py big.sf2 bank program out.sf2 "Name" """
import struct, sys

def chunks_of(b):
    out = {}
    def walk(a, e):
        p = a
        while p + 8 <= e:
            cid = b[p:p+4].decode('latin1'); sz = struct.unpack('<I', b[p+4:p+8])[0]
            if cid == 'LIST': walk(p + 12, p + 8 + sz)
            else: out[cid] = (p + 8, sz)
            p += 8 + sz + (sz & 1)
    walk(12, len(b))
    return out

def recs(b, ch, n):
    o, s = ch
    return [b[o + i*n:o + i*n + n] for i in range(s // n)]

def gens(b, bags, gens_, i):
    g0 = struct.unpack('<H', bags[i][:2])[0]; g1 = struct.unpack('<H', bags[i+1][:2])[0]
    return [bytearray(x) for x in gens_[g0:g1]]

def main(src, bank, prog, dst, name):
    b = open(src, 'rb').read()
    c = chunks_of(b)
    phdr = recs(b, c['phdr'], 38); pbag = recs(b, c['pbag'], 4); pgen = recs(b, c['pgen'], 4)
    inst = recs(b, c['inst'], 22); ibag = recs(b, c['ibag'], 4); igen = recs(b, c['igen'], 4)
    shdr = recs(b, c['shdr'], 46); so, ss = c['smpl']
    pi = next(i for i in range(len(phdr) - 1) if struct.unpack('<HH', phdr[i][20:24]) == (prog, bank))
    b0 = struct.unpack('<H', phdr[pi][24:26])[0]; b1 = struct.unpack('<H', phdr[pi+1][24:26])[0]
    pzones = [gens(b, pbag, pgen, i) for i in range(b0, b1)]
    inst_map, inst_order = {}, []
    for z in pzones:
        for g in z:
            if struct.unpack('<H', g[:2])[0] == 41:
                ii = struct.unpack('<H', g[2:4])[0]
                if ii not in inst_map: inst_map[ii] = len(inst_order); inst_order.append(ii)
                g[2:4] = struct.pack('<H', inst_map[ii])
    izones_all, samp_map, samp_order = [], {}, []
    for ii in inst_order:
        a0 = struct.unpack('<H', inst[ii][20:22])[0]; a1 = struct.unpack('<H', inst[ii+1][20:22])[0]
        zs = [gens(b, ibag, igen, i) for i in range(a0, a1)]
        for z in zs:
            for g in z:
                if struct.unpack('<H', g[:2])[0] == 53:
                    si = struct.unpack('<H', g[2:4])[0]
                    if si not in samp_map: samp_map[si] = len(samp_order); samp_order.append(si)
                    g[2:4] = struct.pack('<H', samp_map[si])
        izones_all.append(zs)
    # Samples: copy each with 46 zero points after it.
    smpl = bytearray(); new_shdr = []
    for si in samp_order:
        r = shdr[si]
        start, end, ls, le, rate = struct.unpack('<IIIII', r[20:40])
        pitch, corr = r[40], r[41]; link, typ = struct.unpack('<HH', r[42:46])
        base = len(smpl) // 2
        smpl += b[so + start*2: so + end*2] + b'\0' * 92
        typ2 = typ & 0x7FFF
        if typ2 in (2, 4, 8) and link in samp_map: link2 = samp_map[link]
        else: link2, typ2 = 0, 1
        new_shdr.append(r[:20] + struct.pack('<IIIII', base, base + end - start, base + ls - start, base + le - start, rate)
                        + bytes([pitch, corr]) + struct.pack('<HH', link2, typ2))
    def name20(s): return s.encode('latin1')[:19].ljust(20, b'\0')
    new_shdr.append(name20('EOS') + b'\0' * 26)
    # Presets.
    pg, pb = bytearray(), bytearray()
    for z in pzones:
        pb += struct.pack('<HH', len(pg) // 4, 0)
        for g in z: pg += g
    pb += struct.pack('<HH', len(pg) // 4, 0); pg += b'\0' * 4
    ph = name20(name) + struct.pack('<HHHIII', 0, 0, 0, 0, 0, 0) + name20('EOP') + struct.pack('<HHHIII', 255, 255, len(pzones), 0, 0, 0)
    ig, ib, ih = bytearray(), bytearray(), bytearray()
    for k, zs in enumerate(izones_all):
        ih += name20(inst[inst_order[k]][:20].split(b'\0')[0].decode('latin1')) + struct.pack('<H', len(ib) // 4)
        for z in zs:
            ib += struct.pack('<HH', len(ig) // 4, 0)
            for g in z: ig += g
    ih += name20('EOI') + struct.pack('<H', len(ib) // 4)
    ib += struct.pack('<HH', len(ig) // 4, 0); ig += b'\0' * 4
    def ck(cid, data):
        data = bytes(data)
        return cid.encode() + struct.pack('<I', len(data)) + data + (b'\0' if len(data) & 1 else b'')
    def lst(kind, body): return ck('LIST', kind.encode() + body)
    info = lst('INFO', ck('ifil', struct.pack('<HH', 2, 1)) + ck('isng', b'EMU8000\0') + ck('INAM', (name + '\0').encode())
               + ck('ICOP', b'From GeneralUser GS v2.0.3 by S. Christian Collins (see LICENSE)\0'))
    sdta = lst('sdta', ck('smpl', smpl))
    pdta = lst('pdta', ck('phdr', ph) + ck('pbag', pb) + ck('pmod', b'\0' * 10) + ck('pgen', pg)
               + ck('inst', ih) + ck('ibag', ib) + ck('imod', b'\0' * 10) + ck('igen', ig) + ck('shdr', b''.join(new_shdr)))
    body = b'sfbk' + info + sdta + pdta
    open(dst, 'wb').write(b'RIFF' + struct.pack('<I', len(body)) + body)
    print(dst, len(samp_order), 'samples', len(smpl) // 1024, 'KB')

main(sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4], sys.argv[5])
