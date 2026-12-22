import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/utils/metin.dart';

void main() {
  test('lower case with Turkish rules', () {
    expect(trKucuk('Işık'), 'ışık');
    expect(trKucuk('İnceleme'), 'inceleme');
  });
}
