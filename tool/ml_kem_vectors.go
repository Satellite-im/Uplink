// Command ml_kem_vectors writes the ML-KEM-768 answers lib/net/ml_kem.dart is held to (test/ml_kem_test.dart), as
// Go's standard library gives them:
//
//	go run tool/ml_kem_vectors.go > test/vectors/ml_kem_768.json
//
// Go 1.26's crypto/mlkem is FIPS 203 itself, written and checked apart from ours, and crypto/mlkem/mlkemtest gives
// its derandomized encapsulation (ML-KEM.Encaps_internal), so every answer here comes from a fixed seed or message
// and the file comes out the same, byte for byte, each time it is made. Only the standard library is used.
//
// Go keeps the 2400-byte decapsulation key to itself (Bytes gives the 64-byte seed). The one part of it not found
// elsewhere, ByteEncode12(ŝ), is read from Go's key with reflect, read-only and without unsafe; so that a change in
// Go's insides can't pass unnoticed, the same reading must give back the encapsulation key's t̂ and ρ and its H(ek),
// or nothing is written.
package main

import (
	"bytes"
	"crypto/mlkem"
	"crypto/mlkem/mlkemtest"
	"crypto/sha3"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"os"
	"reflect"
	"runtime"
)

const q = 3329

type encapsulation struct {
	M string `json:"m"`
	C string `json:"c"`
	K string `json:"k"`
}

type tampered struct {
	Changed string `json:"changed"`
	C       string `json:"c"`
	K       string `json:"k"`
}

type key struct {
	Seed string `json:"seed"`
	Ek   string `json:"ek"`
	Dk   string `json:"dk"`
	// The most SHAKE128 blocks (168 bytes) SampleNTT read for any entry of this key's matrix Â: four is past the
	// three that are enough nearly always, so a key with four shows that path is taken.
	MostXofBlocks  int             `json:"most_xof_blocks"`
	Encapsulations []encapsulation `json:"encapsulations"`
	Tampered       []tampered      `json:"tampered"`
}

type refused struct {
	Why string `json:"why"`
	Ek  string `json:"ek"`
}

type edge struct {
	Why string `json:"why"`
	Ek  string `json:"ek"`
	encapsulation
}

type file struct {
	About       string    `json:"about"`
	MadeBy      string    `json:"made_by"`
	Keys        []key     `json:"keys"`
	Edge        edge      `json:"edge_encapsulation"`
	RefusedKeys []refused `json:"refused_encapsulation_keys"`
	Shake128    struct {
		Input  string `json:"input"`
		Output string `json:"output"`
	} `json:"shake128"`
	Accumulated struct {
		N        int    `json:"n"`
		Shake128 string `json:"shake128"`
	} `json:"accumulated"`
}

func fail(format string, args ...any) {
	fmt.Fprintf(os.Stderr, "ml_kem_vectors: "+format+"\n", args...)
	os.Exit(1)
}

// derived gives n bytes named by label, so every seed and message is fixed.
func derived(n int, label string, args ...any) []byte {
	return sha3.SumSHAKE256([]byte(fmt.Sprintf("uplink ml-kem-768 vectors: "+label, args...)), n)
}

// encode12 is ByteEncode12 (FIPS 203, algorithm 5) of one polynomial read through reflect.
func encode12(poly reflect.Value) []byte {
	out := make([]byte, 0, 384)
	for i := 0; i < 256; i += 2 {
		a, b := poly.Index(i).Uint(), poly.Index(i+1).Uint()
		if a >= q || b >= q {
			fail("a coefficient read from Go's key is not below q")
		}
		x := a | b<<12
		out = append(out, byte(x), byte(x>>8), byte(x>>16))
	}
	return out
}

// expanded is the decapsulation key in FIPS 203's 2400-byte form, ByteEncode12(ŝ) || ek || H(ek) || z.
func expanded(dk *mlkem.DecapsulationKey768, seed, ek []byte) []byte {
	inner := reflect.ValueOf(dk).Elem().FieldByName("key").Elem()
	s, t, rho, h := inner.FieldByName("s"), inner.FieldByName("t"), inner.FieldByName("ρ"), inner.FieldByName("h")
	if !s.IsValid() || !t.IsValid() || !rho.IsValid() || !h.IsValid() || s.Len() != 3 || t.Len() != 3 {
		fail("crypto/mlkem's key is no longer laid out as this program reads it (%s)", runtime.Version())
	}
	var sBytes, tBytes, rhoBytes, hBytes []byte
	for i := 0; i < 3; i++ {
		sBytes = append(sBytes, encode12(s.Index(i))...)
		tBytes = append(tBytes, encode12(t.Index(i))...)
	}
	for i := 0; i < 32; i++ {
		rhoBytes = append(rhoBytes, byte(rho.Index(i).Uint()))
		hBytes = append(hBytes, byte(h.Index(i).Uint()))
	}
	hk := sha3.Sum256(ek)
	if !bytes.Equal(tBytes, ek[:1152]) || !bytes.Equal(rhoBytes, ek[1152:]) || !bytes.Equal(hBytes, hk[:]) {
		fail("what reflect reads from Go's key does not give back its encapsulation key")
	}
	out := append(append(append(sBytes, ek...), hk[:]...), seed[32:]...)
	if len(out) != 2400 {
		fail("expanded key is %d bytes", len(out))
	}
	return out
}

// mostBlocks counts, for each entry of Â, the SHAKE128 blocks SampleNTT (FIPS 203, algorithm 7) reads, and gives the
// most: ρ is the first half of G(d || k), and entry [i, j] is sampled from XOF(ρ || j || i).
func mostBlocks(seed []byte) int {
	g := sha3.Sum512(append(append([]byte{}, seed[:32]...), 3))
	most := 0
	for i := byte(0); i < 3; i++ {
		for j := byte(0); j < 3; j++ {
			x := sha3.NewSHAKE128()
			x.Write(append(append([]byte{}, g[:32]...), j, i))
			got, blocks := 0, 0
			block := make([]byte, 168)
			for got < 256 {
				x.Read(block)
				blocks++
				for at := 0; at < 168 && got < 256; at += 3 {
					d1 := int(block[at]) | int(block[at+1]&15)<<8
					d2 := int(block[at+1]>>4) | int(block[at+2])<<4
					if d1 < q {
						got++
					}
					if d2 < q && got < 256 {
						got++
					}
				}
			}
			most = max(most, blocks)
		}
	}
	return most
}

func main() {
	var out file
	out.About = "ML-KEM-768 (NIST FIPS 203) as Go's standard library gives it, for test/ml_kem_test.dart to hold " +
		"lib/net/ml_kem.dart to. All bytes are hex. A key's seed is d || z (64 bytes); ek is 1184 bytes, dk the " +
		"2400-byte expanded key. Each encapsulation is ML-KEM.Encaps_internal(ek, m) (crypto/mlkem/mlkemtest); each " +
		"tampered ciphertext is one of them with a bit flipped, and k is what Go's Decapsulate gives for it, the " +
		"implicit rejection value J(z || c). The refused keys are ones Go's NewEncapsulationKey768 turns away " +
		"(section 7.2's checks); the edge key, every coefficient q - 1, it takes. shake128 is a long SHAKE128 output, " +
		"for reading one in pieces. accumulated is Go's own TestAccumulated: n rounds of keygen, encapsulation and " +
		"decapsulation of a random ciphertext, fed from SHAKE128 of nothing and summed into another SHAKE128."
	out.MadeBy = "go run tool/ml_kem_vectors.go (" + runtime.Version() + ", crypto/mlkem and crypto/mlkem/mlkemtest)"

	// Seeds: all zeros, all ones, then derived ones; and, if none of those makes SampleNTT read a fourth block,
	// the first derived seed past them that does.
	seeds := [][]byte{make([]byte, 64), bytes.Repeat([]byte{0xff}, 64)}
	for i := 0; i < 4; i++ {
		seeds = append(seeds, derived(64, "seed %d", i))
	}
	four := false
	for _, s := range seeds {
		four = four || mostBlocks(s) >= 4
	}
	for i := 4; !four; i++ {
		if s := derived(64, "seed %d", i); mostBlocks(s) >= 4 {
			seeds, four = append(seeds, s), true
		}
	}

	for n, seed := range seeds {
		dk, err := mlkem.NewDecapsulationKey768(seed)
		if err != nil {
			fail("%v", err)
		}
		ekBytes := dk.EncapsulationKey().Bytes()
		k := key{Seed: hex.EncodeToString(seed), Ek: hex.EncodeToString(ekBytes), Dk: hex.EncodeToString(expanded(dk, seed, ekBytes)), MostXofBlocks: mostBlocks(seed)}
		for e := 0; e < 2; e++ {
			m := derived(32, "message %d.%d", n, e)
			shared, c, err := mlkemtest.Encapsulate768(dk.EncapsulationKey(), m)
			if err != nil {
				fail("%v", err)
			}
			if back, err := dk.Decapsulate(c); err != nil || !bytes.Equal(back, shared) {
				fail("Go does not decapsulate its own ciphertext")
			}
			k.Encapsulations = append(k.Encapsulations, encapsulation{hex.EncodeToString(m), hex.EncodeToString(c), hex.EncodeToString(shared)})

			// A bit flipped: in u (c1) for the first, in v (c2) for the second, at places that differ by key.
			at, bit := (n*131+7)%960, n%8
			if e == 1 {
				at, bit = 960+(n*37+3)%128, (n+3)%8
			}
			bad := append([]byte{}, c...)
			bad[at] ^= 1 << bit
			rejected, err := dk.Decapsulate(bad)
			if err != nil {
				fail("%v", err)
			}
			if want := sha3.SumSHAKE256(append(append([]byte{}, seed[32:]...), bad...), 32); !bytes.Equal(rejected, want) {
				fail("Go's answer for a changed ciphertext is not J(z || c)")
			}
			k.Tampered = append(k.Tampered, tampered{fmt.Sprintf("byte %d, bit %d", at, bit), hex.EncodeToString(bad), hex.EncodeToString(rejected)})
		}
		out.Keys = append(out.Keys, k)
	}

	// Every coefficient of t̂ is q - 1, the largest allowed, with the first key's ρ.
	ek0, _ := hex.DecodeString(out.Keys[0].Ek)
	edgeEk := make([]byte, 1152)
	for i := 0; i < 1152; i += 3 {
		x := uint32(q-1) | uint32(q-1)<<12
		edgeEk[i], edgeEk[i+1], edgeEk[i+2] = byte(x), byte(x>>8), byte(x>>16)
	}
	edgeEk = append(edgeEk, ek0[1152:]...)
	edgeKey, err := mlkem.NewEncapsulationKey768(edgeEk)
	if err != nil {
		fail("Go refuses the edge key: %v", err)
	}
	edgeM := derived(32, "edge message")
	edgeShared, edgeC, err := mlkemtest.Encapsulate768(edgeKey, edgeM)
	if err != nil {
		fail("%v", err)
	}
	out.Edge = edge{"every coefficient of t̂ is q - 1 = 3328, the largest section 7.2 allows", hex.EncodeToString(edgeEk), encapsulation{hex.EncodeToString(edgeM), hex.EncodeToString(edgeC), hex.EncodeToString(edgeShared)}}

	// Keys Go refuses, each the first key's with one thing wrong.
	withCoefficient := func(index int, value uint32) []byte {
		b := append([]byte{}, ek0...)
		at := index / 2 * 3
		x := uint32(b[at]) | uint32(b[at+1])<<8 | uint32(b[at+2])<<16
		if index%2 == 0 {
			x = x&^0xfff | value
		} else {
			x = x&^(0xfff<<12) | value<<12
		}
		b[at], b[at+1], b[at+2] = byte(x), byte(x>>8), byte(x>>16)
		return b
	}
	for _, r := range []refused{
		{Why: "the first coefficient is q", Ek: hex.EncodeToString(withCoefficient(0, q))},
		{Why: "coefficient 300 (the second polynomial's 45th) is q + 1", Ek: hex.EncodeToString(withCoefficient(300, q+1))},
		{Why: "the last coefficient is 4095", Ek: hex.EncodeToString(withCoefficient(767, 4095))},
		{Why: "one byte short", Ek: hex.EncodeToString(ek0[:1183])},
		{Why: "one byte long", Ek: hex.EncodeToString(append(append([]byte{}, ek0...), 0))},
	} {
		b, _ := hex.DecodeString(r.Ek)
		if _, err := mlkem.NewEncapsulationKey768(b); err == nil {
			fail("Go takes a key it should refuse: %s", r.Why)
		}
		out.RefusedKeys = append(out.RefusedKeys, r)
	}

	// SHAKE128 of a 34-byte XOF input, seven blocks long and a byte over.
	xofIn := append(derived(32, "shake input"), 2, 1)
	out.Shake128.Input = hex.EncodeToString(xofIn)
	out.Shake128.Output = hex.EncodeToString(sha3.SumSHAKE128(xofIn, 168*7+1))

	// Go's TestAccumulated (src/crypto/mlkem/mlkem_test.go), the short run, through the public API.
	const rounds, accumulated = 100, "1114b1b6699ed191734fa339376afa7e285c9e6acf6ff0177d346696ce564415"
	s, o := sha3.NewSHAKE128(), sha3.NewSHAKE128()
	seed, msg, ct1 := make([]byte, 64), make([]byte, 32), make([]byte, 1088)
	for i := 0; i < rounds; i++ {
		s.Read(seed)
		dk, err := mlkem.NewDecapsulationKey768(seed)
		if err != nil {
			fail("%v", err)
		}
		o.Write(dk.EncapsulationKey().Bytes())
		s.Read(msg)
		shared, c, err := mlkemtest.Encapsulate768(dk.EncapsulationKey(), msg)
		if err != nil {
			fail("%v", err)
		}
		o.Write(c)
		o.Write(shared)
		s.Read(ct1)
		k1, err := dk.Decapsulate(ct1)
		if err != nil {
			fail("%v", err)
		}
		o.Write(k1)
	}
	sum := make([]byte, 32)
	o.Read(sum)
	if hex.EncodeToString(sum) != accumulated {
		fail("the accumulated run gives %x, not Go's own test's %s", sum, accumulated)
	}
	out.Accumulated.N, out.Accumulated.Shake128 = rounds, accumulated

	text, err := json.MarshalIndent(out, "", "  ")
	if err != nil {
		fail("%v", err)
	}
	os.Stdout.Write(append(text, '\n'))
}
