import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/data/models/beyin.dart';


void main() {
  group('models parse what /api/beyin answers (taken from a real answer)', () {
    test('search hit and note', () {
      final a = AramaSonucu.fromJson({'yol': 'gelen/x.md', 'baslik': 'X', 'proje': null, 'alan': 'gelen', 'alinti': 'ö'});
      expect(a.alan, 'gelen');

      final n = BeyinNotu.fromJson({'yol': 'a/b.md', 'baslik': 'B', 'etiketler': ['mimari'], 'govde': '# Başlık'});
      expect(n.etiketler, ['mimari']);
    });
  });

}
