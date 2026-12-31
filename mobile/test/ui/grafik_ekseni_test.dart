import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/ui/aliskanliklar/gun_cizimleri.dart';

GrafikCizici _grafik(double enCok) => GrafikCizici(
      miktarlar: [0, enCok],
      etiketler: const ['a', 'b'],
      hedef: null,
      renk: Colors.black,
      cizgi: Colors.black,
      hedefRengi: Colors.black,
      stil: const TextStyle(),
      olcek: TextScaler.noScaling,
    );

void main() {
  test('large amounts get a round axis top that is not under them; small ones keep their own', () {
    expect(
      [for (final v in [0.0, 8.0, 99.5, 100.0, 1000.0, 1452.0, 2904.0, 3744.0, 6500.0, 9100.0]) _grafik(v).tavan],
      [1, 8, 99.5, 100, 1000, 2000, 3000, 4000, 8000, 10000],
    );
  });
}
