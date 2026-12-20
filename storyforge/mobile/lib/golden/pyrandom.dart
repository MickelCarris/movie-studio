// Python's random.Random (Mersenne Twister), exactly: same seed -> same numbers
// as Python, so the Golden Tree, the stars and the forest come out identical to
// the approved Episode 1 drawings.
class PyRandom {
  final List<int> _mt = List<int>.filled(624, 0);
  int _i = 625;

  PyRandom(int seed) {
    _initByArray(_keyFor(seed));
  }

  static List<int> _keyFor(int seed) {
    var n = seed.abs();
    if (n == 0) return [0];
    final key = <int>[];
    while (n > 0) {
      key.add(n & 0xffffffff);
      n >>= 32;
    }
    return key;
  }

  void _initGenrand(int s) {
    _mt[0] = s & 0xffffffff;
    for (var i = 1; i < 624; i++) {
      final prev = _mt[i - 1] ^ (_mt[i - 1] >> 30);
      _mt[i] = (_mul32(1812433253, prev) + i) & 0xffffffff;
    }
    _i = 624;
  }

  static int _mul32(int a, int b) {
    // (a*b) mod 2^32 without overflowing 64-bit ints
    final aLo = a & 0xffff, aHi = (a >> 16) & 0xffff;
    final lo = aLo * b;
    final hi = (aHi * b) & 0xffff;
    return (lo + (hi << 16)) & 0xffffffff;
  }

  void _initByArray(List<int> key) {
    _initGenrand(19650218);
    var i = 1, j = 0;
    final n = key.length;
    for (var k = (624 > n ? 624 : n); k > 0; k--) {
      final prev = _mt[i - 1] ^ (_mt[i - 1] >> 30);
      _mt[i] = ((_mt[i] ^ _mul32(prev, 1664525)) + key[j] + j) & 0xffffffff;
      i++;
      j++;
      if (i >= 624) {
        _mt[0] = _mt[623];
        i = 1;
      }
      if (j >= n) j = 0;
    }
    for (var k = 623; k > 0; k--) {
      final prev = _mt[i - 1] ^ (_mt[i - 1] >> 30);
      _mt[i] = ((_mt[i] ^ _mul32(prev, 1566083941)) - i) & 0xffffffff;
      i++;
      if (i >= 624) {
        _mt[0] = _mt[623];
        i = 1;
      }
    }
    _mt[0] = 0x80000000;
    _i = 624;
  }

  int _next32() {
    if (_i >= 624) {
      for (var k = 0; k < 624; k++) {
        final y = (_mt[k] & 0x80000000) | (_mt[(k + 1) % 624] & 0x7fffffff);
        var v = _mt[(k + 397) % 624] ^ (y >> 1);
        if (y & 1 != 0) v ^= 0x9908b0df;
        _mt[k] = v;
      }
      _i = 0;
    }
    var y = _mt[_i++];
    y ^= (y >> 11);
    y ^= (y << 7) & 0x9d2c5680;
    y ^= (y << 15) & 0xefc60000;
    y ^= (y >> 18);
    return y & 0xffffffff;
  }

  /// random.random()
  double random() {
    final a = _next32() >> 5, b = _next32() >> 6;
    return (a * 67108864.0 + b) * (1.0 / 9007199254740992.0);
  }

  double uniform(double a, double b) => a + (b - a) * random();

  int _getrandbits(int k) => _next32() >> (32 - k);

  int _randbelow(int n) {
    final k = n.bitLength;
    var r = _getrandbits(k);
    while (r >= n) {
      r = _getrandbits(k);
    }
    return r;
  }

  int randint(int a, int b) => a + _randbelow(b - a + 1);
  T choice<T>(List<T> s) => s[_randbelow(s.length)];
}
