import 'dart:math';
import 'dart:typed_data';

/// ML-KEM-768 (FIPS 203), the post-quantum half of device pairing, in plain Dart. It matches the
/// desktop's `ml-kem` crate byte for byte (checked by test/mlkem_test.dart against FIPS 202
/// digests, and against the crate itself when the desktop checkout is around).
///
/// Sizes: encapsulation key 1184 bytes, decapsulation key 2400, ciphertext 1088, secret 32.
class MlKem768 {
  static const n = 256, q = 3329, k = 3, eta1 = 2, eta2 = 2, du = 10, dv = 4;
  static const ekBytes = 384 * k + 32, dkBytes = 768 * k + 96, ctBytes = 32 * (du * k + dv);

  /// A new key pair: (encapsulation key, decapsulation key). [seed] (64 bytes: d‖z) is for tests.
  static (Uint8List, Uint8List) generate({Uint8List? seed}) {
    final s = seed ?? _random(64);
    final d = s.sublist(0, 32), z = s.sublist(32, 64);
    final (ek, dkPke) = _pkeKeyGen(d);
    final dk = BytesBuilder(copy: false)
      ..add(dkPke)
      ..add(ek)
      ..add(Keccak.sha3_256(ek))
      ..add(z);
    return (ek, dk.toBytes());
  }

  /// Encapsulates to [ek]: (ciphertext, shared secret). [m] (32 bytes) is for tests.
  static (Uint8List, Uint8List) encapsulate(Uint8List ek, {Uint8List? m}) {
    if (ek.length != ekBytes) throw ArgumentError('bad encapsulation key length');
    // Modulus check (FIPS 203 §7.2): every coefficient must already be below q.
    for (var i = 0; i < k; i++) {
      final p = _decode(ek.sublist(384 * i, 384 * (i + 1)), 12, reduce: false);
      if (p.any((c) => c >= q)) throw ArgumentError('bad encapsulation key');
    }
    final msg = m ?? _random(32);
    final kr = Keccak.sha3_512(_cat([msg, Keccak.sha3_256(ek)]));
    final key = kr.sublist(0, 32), r = kr.sublist(32, 64);
    return (_encrypt(ek, msg, r), key);
  }

  static Uint8List decapsulate(Uint8List dk, Uint8List c) {
    if (dk.length != dkBytes || c.length != ctBytes) throw ArgumentError('bad key or ciphertext length');
    final dkPke = dk.sublist(0, 384 * k);
    final ek = dk.sublist(384 * k, 768 * k + 32);
    final h = dk.sublist(768 * k + 32, 768 * k + 64);
    final z = dk.sublist(768 * k + 64);
    final m = _decrypt(dkPke, c);
    final kr = Keccak.sha3_512(_cat([m, h]));
    final key = kr.sublist(0, 32), r = kr.sublist(32, 64);
    final reject = Keccak.shake256(_cat([z, c]), 32);
    final c2 = _encrypt(ek, m, r);
    // Constant-time choice between the real and the implicit-rejection key.
    var diff = 0;
    for (var i = 0; i < c.length; i++) {
      diff |= c[i] ^ c2[i];
    }
    final mask = ((diff | -diff) >> 63) & 0xff; // 0xff when they differ
    return Uint8List.fromList([for (var i = 0; i < 32; i++) (key[i] & ~mask) | (reject[i] & mask)]);
  }

  // --- K-PKE -------------------------------------------------------------------------------------

  static (Uint8List, Uint8List) _pkeKeyGen(Uint8List d) {
    final g = Keccak.sha3_512(_cat([d, Uint8List.fromList([k])]));
    final rho = g.sublist(0, 32), sigma = g.sublist(32, 64);
    final a = _matrix(rho);
    var nonce = 0;
    final s = [for (var i = 0; i < k; i++) _ntt(_cbd(_prf(sigma, nonce++, eta1), eta1))];
    final e = [for (var i = 0; i < k; i++) _ntt(_cbd(_prf(sigma, nonce++, eta1), eta1))];
    final ek = BytesBuilder(copy: false);
    for (var i = 0; i < k; i++) {
      var t = Int32List(n);
      for (var j = 0; j < k; j++) {
        t = _add(t, _mulNtt(a[i][j], s[j]));
      }
      ek.add(_encode(_add(t, e[i]), 12));
    }
    ek.add(rho);
    final dk = BytesBuilder(copy: false);
    for (final p in s) {
      dk.add(_encode(p, 12));
    }
    return (ek.toBytes(), dk.toBytes());
  }

  static Uint8List _encrypt(Uint8List ek, Uint8List m, Uint8List r) {
    final t = [for (var i = 0; i < k; i++) _decode(ek.sublist(384 * i, 384 * (i + 1)), 12)];
    final rho = ek.sublist(384 * k);
    final a = _matrix(rho);
    var nonce = 0;
    final y = [for (var i = 0; i < k; i++) _ntt(_cbd(_prf(r, nonce++, eta1), eta1))];
    final e1 = [for (var i = 0; i < k; i++) _cbd(_prf(r, nonce++, eta2), eta2)];
    final e2 = _cbd(_prf(r, nonce, eta2), eta2);
    final out = BytesBuilder(copy: false);
    for (var i = 0; i < k; i++) {
      var u = Int32List(n);
      for (var j = 0; j < k; j++) {
        u = _add(u, _mulNtt(a[j][i], y[j]));
      }
      u = _add(_invNtt(u), e1[i]);
      out.add(_encode(_compress(u, du), du));
    }
    var v = Int32List(n);
    for (var j = 0; j < k; j++) {
      v = _add(v, _mulNtt(t[j], y[j]));
    }
    final mu = _decompress(_decode(m, 1), 1);
    v = _add(_add(_invNtt(v), e2), mu);
    out.add(_encode(_compress(v, dv), dv));
    return out.toBytes();
  }

  static Uint8List _decrypt(Uint8List dkPke, Uint8List c) {
    final w = Int32List(n);
    final u = [for (var i = 0; i < k; i++) _decompress(_decode(c.sublist(32 * du * i, 32 * du * (i + 1)), du), du)];
    final v = _decompress(_decode(c.sublist(32 * du * k), dv), dv);
    var acc = Int32List(n);
    for (var i = 0; i < k; i++) {
      final s = _decode(dkPke.sublist(384 * i, 384 * (i + 1)), 12);
      acc = _add(acc, _mulNtt(s, _ntt(u[i])));
    }
    final sNtt = _invNtt(acc);
    for (var i = 0; i < n; i++) {
      w[i] = _mod(v[i] - sNtt[i]);
    }
    return _encode(_compress(w, 1), 1);
  }

  /// Â with Â[i][j] = SampleNTT(ρ‖j‖i).
  static List<List<Int32List>> _matrix(Uint8List rho) => [
        for (var i = 0; i < k; i++) [for (var j = 0; j < k; j++) _sampleNtt(_cat([rho, Uint8List.fromList([j, i])]))],
      ];

  // --- sampling ----------------------------------------------------------------------------------

  static Int32List _sampleNtt(Uint8List seed) {
    final x = Keccak.shake128Reader(seed);
    final a = Int32List(n);
    var j = 0;
    while (j < n) {
      final c = x.read(3);
      final d1 = c[0] + 256 * (c[1] & 0x0f);
      final d2 = (c[1] >> 4) + 16 * c[2];
      if (d1 < q) a[j++] = d1;
      if (d2 < q && j < n) a[j++] = d2;
    }
    return a;
  }

  static Uint8List _prf(Uint8List s, int b, int eta) => Keccak.shake256(_cat([s, Uint8List.fromList([b])]), 64 * eta);

  static Int32List _cbd(Uint8List b, int eta) {
    final f = Int32List(n);
    int bit(int i) => (b[i >> 3] >> (i & 7)) & 1;
    for (var i = 0; i < n; i++) {
      var x = 0, y = 0;
      for (var j = 0; j < eta; j++) {
        x += bit(2 * i * eta + j);
        y += bit(2 * i * eta + eta + j);
      }
      f[i] = _mod(x - y);
    }
    return f;
  }

  // --- NTT ---------------------------------------------------------------------------------------

  static int _mod(int x) {
    final r = x % q;
    return r < 0 ? r + q : r;
  }

  static int _pow(int b, int e) {
    var r = 1;
    b %= q;
    while (e > 0) {
      if (e & 1 == 1) r = r * b % q;
      b = b * b % q;
      e >>= 1;
    }
    return r;
  }

  static int _bitRev7(int x) {
    var r = 0;
    for (var i = 0; i < 7; i++) {
      r = (r << 1) | ((x >> i) & 1);
    }
    return r;
  }

  static final List<int> _zetas = [for (var i = 0; i < 128; i++) _pow(17, _bitRev7(i))];
  static final List<int> _gammas = [for (var i = 0; i < 128; i++) _pow(17, 2 * _bitRev7(i) + 1)];

  static Int32List _ntt(Int32List f) {
    final a = Int32List.fromList(f);
    var i = 1;
    for (var len = 128; len >= 2; len >>= 1) {
      for (var start = 0; start < n; start += 2 * len) {
        final zeta = _zetas[i++];
        for (var j = start; j < start + len; j++) {
          final t = zeta * a[j + len] % q;
          a[j + len] = _mod(a[j] - t);
          a[j] = (a[j] + t) % q;
        }
      }
    }
    return a;
  }

  static Int32List _invNtt(Int32List f) {
    final a = Int32List.fromList(f);
    var i = 127;
    for (var len = 2; len <= 128; len <<= 1) {
      for (var start = 0; start < n; start += 2 * len) {
        final zeta = _zetas[i--];
        for (var j = start; j < start + len; j++) {
          final t = a[j];
          a[j] = (t + a[j + len]) % q;
          a[j + len] = zeta * _mod(a[j + len] - t) % q;
        }
      }
    }
    for (var j = 0; j < n; j++) {
      a[j] = a[j] * 3303 % q;
    }
    return a;
  }

  static Int32List _mulNtt(Int32List f, Int32List g) {
    final h = Int32List(n);
    for (var i = 0; i < 128; i++) {
      final a0 = f[2 * i], a1 = f[2 * i + 1], b0 = g[2 * i], b1 = g[2 * i + 1];
      h[2 * i] = (a0 * b0 + (a1 * b1 % q) * _gammas[i]) % q;
      h[2 * i + 1] = (a0 * b1 + a1 * b0) % q;
    }
    return h;
  }

  static Int32List _add(Int32List a, Int32List b) => Int32List.fromList([for (var i = 0; i < n; i++) (a[i] + b[i]) % q]);

  // --- encoding ----------------------------------------------------------------------------------

  static Int32List _compress(Int32List f, int d) =>
      Int32List.fromList([for (final x in f) (((x << d) + (q >> 1)) ~/ q) & ((1 << d) - 1)]);

  static Int32List _decompress(Int32List f, int d) => Int32List.fromList([for (final y in f) (y * q + (1 << (d - 1))) >> d]);

  static Uint8List _encode(Int32List f, int d) {
    final out = Uint8List(32 * d);
    var bitPos = 0;
    for (final c in f) {
      for (var j = 0; j < d; j++) {
        if ((c >> j) & 1 == 1) out[bitPos >> 3] |= 1 << (bitPos & 7);
        bitPos++;
      }
    }
    return out;
  }

  static Int32List _decode(Uint8List b, int d, {bool reduce = true}) {
    final f = Int32List(n);
    var bitPos = 0;
    for (var i = 0; i < n; i++) {
      var c = 0;
      for (var j = 0; j < d; j++) {
        c |= ((b[bitPos >> 3] >> (bitPos & 7)) & 1) << j;
        bitPos++;
      }
      f[i] = d == 12 && reduce ? c % q : c;
    }
    return f;
  }

  static Uint8List _cat(List<Uint8List> parts) {
    final b = BytesBuilder(copy: false);
    for (final p in parts) {
      b.add(p);
    }
    return b.toBytes();
  }

  static Uint8List _random(int len) {
    final r = Random.secure();
    return Uint8List.fromList(List<int>.generate(len, (_) => r.nextInt(256)));
  }
}

/// Keccak-f[1600] and the FIPS 202 functions ML-KEM needs.
class Keccak {
  static const _rc = [
    0x0000000000000001, 0x0000000000008082, 0x800000000000808A, 0x8000000080008000, //
    0x000000000000808B, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009,
    0x000000000000008A, 0x0000000000000088, 0x0000000080008009, 0x000000008000000A,
    0x000000008000808B, 0x800000000000008B, 0x8000000000008089, 0x8000000000008003,
    0x8000000000008002, 0x8000000000000080, 0x000000000000800A, 0x800000008000000A,
    0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008,
  ];
  static const _rot = [0, 1, 62, 28, 27, 36, 44, 6, 55, 20, 3, 10, 43, 25, 39, 41, 45, 15, 21, 8, 18, 2, 61, 56, 14];

  static int _rotl(int x, int s) => s == 0 ? x : (x << s) | (x >>> (64 - s));

  static void _f(List<int> a) {
    final b = List<int>.filled(25, 0);
    final c = List<int>.filled(5, 0);
    for (var round = 0; round < 24; round++) {
      for (var x = 0; x < 5; x++) {
        c[x] = a[x] ^ a[x + 5] ^ a[x + 10] ^ a[x + 15] ^ a[x + 20];
      }
      for (var x = 0; x < 5; x++) {
        final d = c[(x + 4) % 5] ^ _rotl(c[(x + 1) % 5], 1);
        for (var y = 0; y < 25; y += 5) {
          a[y + x] ^= d;
        }
      }
      for (var x = 0; x < 5; x++) {
        for (var y = 0; y < 5; y++) {
          b[y + 5 * ((2 * x + 3 * y) % 5)] = _rotl(a[x + 5 * y], _rot[x + 5 * y]);
        }
      }
      for (var y = 0; y < 25; y += 5) {
        for (var x = 0; x < 5; x++) {
          a[y + x] = b[y + x] ^ (~b[y + (x + 1) % 5] & b[y + (x + 2) % 5]);
        }
      }
      a[0] ^= _rc[round];
    }
  }

  static KeccakReader _absorb(Uint8List data, int rate, int pad) {
    final st = List<int>.filled(25, 0);
    final padded = Uint8List(((data.length ~/ rate) + 1) * rate)..setAll(0, data);
    padded[data.length] ^= pad;
    padded[padded.length - 1] ^= 0x80;
    for (var off = 0; off < padded.length; off += rate) {
      for (var i = 0; i < rate ~/ 8; i++) {
        var w = 0;
        for (var j = 0; j < 8; j++) {
          w |= padded[off + 8 * i + j] << (8 * j);
        }
        st[i] ^= w;
      }
      _f(st);
    }
    return KeccakReader(st, rate);
  }

  static Uint8List sha3_256(Uint8List d) => _absorb(d, 136, 0x06).read(32);
  static Uint8List sha3_512(Uint8List d) => _absorb(d, 72, 0x06).read(64);
  static Uint8List shake128(Uint8List d, int len) => _absorb(d, 168, 0x1f).read(len);
  static Uint8List shake256(Uint8List d, int len) => _absorb(d, 136, 0x1f).read(len);
  static KeccakReader shake128Reader(Uint8List d) => _absorb(d, 168, 0x1f);
}

class KeccakReader {
  final List<int> st;
  final int rate;
  final Uint8List _buf;
  int _pos = 0;
  KeccakReader(this.st, this.rate) : _buf = Uint8List(rate) {
    _fill();
  }

  void _fill() {
    for (var i = 0; i < rate ~/ 8; i++) {
      final w = st[i];
      for (var j = 0; j < 8; j++) {
        _buf[8 * i + j] = (w >>> (8 * j)) & 0xff;
      }
    }
    _pos = 0;
  }

  Uint8List read(int len) {
    final out = Uint8List(len);
    for (var i = 0; i < len; i++) {
      if (_pos == rate) {
        Keccak._f(st);
        _fill();
      }
      out[i] = _buf[_pos++];
    }
    return out;
  }
}
