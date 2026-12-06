# Generates lib/net/keccak.dart's two Keccak-f[1600] permutations, unrolled.
RC = [0x0000000000000001,0x0000000000008082,0x800000000000808A,0x8000000080008000,0x000000000000808B,0x0000000080000001,
0x8000000080008081,0x8000000000008009,0x000000000000008A,0x0000000000000088,0x0000000080008009,0x000000008000000A,
0x000000008000808B,0x800000000000008B,0x8000000000008089,0x8000000000008003,0x8000000000008002,0x8000000000000080,
0x000000000000800A,0x800000008000000A,0x8000000080008081,0x8000000000008080,0x0000000080000001,0x8000000080008008]
# rotation offsets r[x][y], lane index x + 5y
R = [[0,36,3,41,18],[1,44,10,45,2],[62,6,43,15,61],[28,55,25,21,56],[27,20,39,8,14]]
def idx(x,y): return x+5*y
out=[]
w=out.append
# ---- VM: 64-bit ints
w("  static void _permute64(Int64List s) {")
w("    " + " ".join(f"var a{i} = s[{i}];" for i in range(25)))
w("    for (var round = 0; round < 24; round++) {")
for x in range(5):
    w(f"      final c{x} = a{idx(x,0)} ^ a{idx(x,1)} ^ a{idx(x,2)} ^ a{idx(x,3)} ^ a{idx(x,4)};")
for x in range(5):
    cp=(x+1)%5; cm=(x-1)%5
    w(f"      final d{x} = c{cm} ^ (c{cp} << 1 | c{cp} >>> 63);")
# theta + rho + pi: B[y, 2x+3y] = rot(A[x,y] ^ D[x], r[x][y])
for x in range(5):
    for y in range(5):
        r=R[x][y]; X=y; Y=(2*x+3*y)%5
        src=f"(a{idx(x,y)} ^ d{x})"
        if r==0: w(f"      final b{idx(X,Y)} = {src};")
        else: w(f"      final t{idx(x,y)} = {src}; final b{idx(X,Y)} = t{idx(x,y)} << {r} | t{idx(x,y)} >>> {64-r};")
# chi
for y in range(5):
    for x in range(5):
        w(f"      a{idx(x,y)} = b{idx(x,y)} ^ (~b{idx((x+1)%5,y)} & b{idx((x+2)%5,y)});")
w("      a0 ^= _rc64[round];")
w("    }")
w("    " + " ".join(f"s[{i}] = a{i};" for i in range(25)))
w("  }")
w("")
# ---- web: 32-bit halves, lane i at s[2i] (low) and s[2i+1] (high)
w("  static void _permute32(Uint32List s) {")
w("    " + " ".join(f"var l{i} = s[{2*i}], h{i} = s[{2*i+1}];" for i in range(25)))
w("    for (var round = 0; round < 24; round++) {")
for x in range(5):
    w(f"      final cl{x} = l{idx(x,0)} ^ l{idx(x,1)} ^ l{idx(x,2)} ^ l{idx(x,3)} ^ l{idx(x,4)};")
    w(f"      final ch{x} = h{idx(x,0)} ^ h{idx(x,1)} ^ h{idx(x,2)} ^ h{idx(x,3)} ^ h{idx(x,4)};")
for x in range(5):
    cp=(x+1)%5; cm=(x-1)%5
    # rot1 of (ch,cl): high = ch<<1 | cl>>>31, low = cl<<1 | ch>>>31
    w(f"      final dl{x} = cl{cm} ^ ((cl{cp} << 1 | ch{cp} >>> 31) & 0xffffffff);")
    w(f"      final dh{x} = ch{cm} ^ ((ch{cp} << 1 | cl{cp} >>> 31) & 0xffffffff);")
for x in range(5):
    for y in range(5):
        r=R[x][y]; X=y; Y=(2*x+3*y)%5; i=idx(x,y); j=idx(X,Y)
        w(f"      final tl{i} = l{i} ^ dl{x}, th{i} = h{i} ^ dh{x};")
        if r==0:
            w(f"      final bl{j} = tl{i}, bh{j} = th{i};")
        elif r<32:
            w(f"      final bl{j} = (tl{i} << {r} | th{i} >>> {32-r}) & 0xffffffff, bh{j} = (th{i} << {r} | tl{i} >>> {32-r}) & 0xffffffff;")
        elif r==32:
            w(f"      final bl{j} = th{i}, bh{j} = tl{i};")
        else:
            m=r-32
            w(f"      final bl{j} = (th{i} << {m} | tl{i} >>> {32-m}) & 0xffffffff, bh{j} = (tl{i} << {m} | th{i} >>> {32-m}) & 0xffffffff;")
for y in range(5):
    for x in range(5):
        i=idx(x,y); i1=idx((x+1)%5,y); i2=idx((x+2)%5,y)
        w(f"      l{i} = bl{i} ^ (~bl{i1} & bl{i2} & 0xffffffff);")
        w(f"      h{i} = bh{i} ^ (~bh{i1} & bh{i2} & 0xffffffff);")
w("      l0 ^= _rc32[2 * round];")
w("      h0 ^= _rc32[2 * round + 1];")
w("    }")
w("    " + " ".join(f"s[{2*i}] = l{i}; s[{2*i+1}] = h{i};" for i in range(25)))
w("  }")
w("")
w("  /// The round constants, ι's, as 32-bit halves (low, high): no 64-bit literal, which JavaScript can't hold.")
w("  static const List<int> _rc32 = [")
for i in range(0,24,4):
    w("    " + " ".join(f"0x{c & 0xffffffff:08x}, 0x{c >> 32:08x}," for c in RC[i:i+4]))
w("  ];")
print("\n".join(out))
