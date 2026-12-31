import 'package:dio/dio.dart';

import 'fake_adapter.dart';

/// A small workout and weight server for the tests (K-0048): it keeps what it is sent, and can be taken offline.
/// Names and numbers are made up.
class SahteOlcum {
  SahteOlcum() {
    adapter = FakeAdapter(_yanitla);
  }

  late final FakeAdapter adapter;
  bool cevrimdisi = false;

  /// Says true for a write the server takes but whose answer never arrives.
  bool Function()? cevapKayip;

  /// "METHOD path" of everything that reached the server, with the bodies of the writes.
  final List<(String, Object?)> yazilanlar = [];

  /// The writes only, without the reads.
  List<String> get yazmalar => [for (final y in yazilanlar) y.$1];

  Object? govde(String istek) => yazilanlar.lastWhere((y) => y.$1 == istek).$2;

  /// Workouts the server has: id -> `{id, bitti, hareketler: [{id, setler: [...]}]}`.
  final Map<String, Map<String, dynamic>> antrenmanlar = {};

  /// Weighings, newest first.
  final List<Map<String, dynamic>> kilolar = [];
  double? hedefKg;

  /// Set to refuse the next start: another workout is open.
  bool baskaAcik = false;

  Map<String, dynamic> durum = {'acik': null, 'siradakiGunId': 'g1', 'son': _son, 'buHafta': 0};
  List<Map<String, dynamic>> ozetler = [_son];
  List<Map<String, dynamic>> gunler = [
    _gun('g1', 'İtiş', 1, 'h1', 'Bench press'),
    _gun('g2', 'Çekiş', 2, 'h2', 'Barbell row'),
  ];
  List<Map<String, dynamic>> hareketler = [
    _hareket('h1', 'Bench press', 'gogus'),
    _hareket('h2', 'Barbell row', 'sirt'),
  ];

  /// `GET /api/spor/hareketler/{id}/gecmis`, by exercise.
  final Map<String, List<Map<String, dynamic>>> gecmisler = {};

  /// What the two chart endpoints answer, by range; an absent range answers an empty one.
  final Map<String, Map<String, dynamic>> sporGrafikleri = {};
  final Map<String, Map<String, dynamic>> kiloGrafikleri = {};

  static const Map<String, dynamic> _son = {
    'id': 'a0',
    'gun': '2026-12-28',
    'gunAdi': 'İtiş',
    'baslangic': '2026-12-28T15:00:00Z',
    'bitis': '2026-12-28T15:50:00Z',
    'bitti': true,
    'hareketSayisi': 1,
    'setSayisi': 3,
    'hacim': 1800,
  };

  static Map<String, dynamic> _gun(String id, String ad, int sira, String hareketId, String hareketAdi) => {
        'id': id,
        'ad': ad,
        'sira': sira,
        'arsivlendi': false,
        'kullanildi': true,
        'hareketler': [
          {
            'id': '$id-1',
            'hareketId': hareketId,
            'hareketAdi': hareketAdi,
            'tur': 'agirlik',
            'hareketArsivlendi': false,
            'setSayisi': 3,
            'tekrarAlt': 8,
            'tekrarUst': 10,
            'isinmaSayisi': 0,
          },
        ],
      };

  static Map<String, dynamic> _hareket(String id, String ad, String kas) =>
      {'id': id, 'ad': ad, 'kasGrubu': kas, 'tur': 'agirlik', 'tekDambil': false, 'artisAdimi': 2.5, 'not': null, 'arsivlendi': false};

  /// `GET /api/spor/gunler/{id}/hazirlik`: three sets of 60 kg × 10, as last time.
  Map<String, dynamic> hazirlik(String gunId) {
    final gun = gunler.firstWhere((g) => g['id'] == gunId);
    final satir = (gun['hareketler'] as List).first as Map<String, dynamic>;
    return {
      'id': 'hazir',
      'gun': '2026-12-31',
      'gunId': gunId,
      'gunAdi': gun['ad'],
      'bitti': false,
      'hareketler': [
        {
          'id': 'hazir-satir',
          'hareketId': satir['hareketId'],
          'ad': satir['hareketAdi'],
          'kasGrubu': 'gogus',
          'tur': 'agirlik',
          'tekDambil': false,
          'artisAdimi': 2.5,
          'sira': 1,
          'hedefSet': 3,
          'tekrarAlt': 8,
          'tekrarUst': 10,
          'atlandi': false,
          'gecenSefer': {
            'antrenmanId': 'a0',
            'gun': '2026-12-28',
            'setler': [for (var i = 0; i < 3; i++) {'isinma': false, 'kilo': 60, 'tekrar': 10}],
          },
          'oneri': {'kilo': 62.5, 'artir': true},
          'setler': [
            for (var i = 1; i <= 3; i++) {'id': 'hazir-$i', 'sira': i, 'isinma': false, 'kilo': 60, 'tekrar': 10, 'onaylandi': false},
          ],
        },
      ],
    };
  }

  /// The confirmed sets the server has of the workout [id], as "kilo×tekrar".
  List<String> setler(String id) => [
        for (final h in (antrenmanlar[id]?['hareketler'] as List? ?? const []))
          for (final s in ((h as Map)['setler'] as List))
            if ((s as Map)['onaylandi'] == true) '${s['kilo']}×${s['tekrar']}',
      ];

  ResponseBody _yanitla(RequestOptions o) {
    if (cevrimdisi) throw DioException.connectionError(requestOptions: o, reason: 'offline');
    final yol = o.path.split('/').where((p) => p.isNotEmpty).skip(1).toList(); // without "api"
    final istek = '${o.method} ${o.path}';
    if (o.method != 'GET') yazilanlar.add((istek, o.data));
    final yanit = yol.first == 'kilo' ? _kilo(o, yol) : _spor(o, yol);
    if (o.method != 'GET' && (cevapKayip?.call() ?? false)) {
      throw DioException.receiveTimeout(timeout: const Duration(seconds: 1), requestOptions: o);
    }
    return yanit;
  }

  static ResponseBody _yok() => jsonYanit(404, {'title': 'Bulunamadı'});

  ResponseBody _spor(RequestOptions o, List<String> yol) {
    switch ((o.method, yol.sublist(1))) {
      case ('GET', ['durum']):
        return jsonYanit(200, durum);
      case ('GET', ['gunler']):
        return jsonYanit(200, o.queryParameters['arsiv'] == true ? const [] : gunler);
      case ('GET', ['gunler', final id, 'hazirlik']):
        return jsonYanit(200, hazirlik(id));
      case ('GET', ['hareketler']):
        return jsonYanit(200, o.queryParameters['arsiv'] == true ? const [] : hareketler);
      case ('GET', ['hareketler', final id, 'gecmis']):
        return jsonYanit(200, gecmisler[id] ?? const []);
      case ('GET', ['antrenmanlar']):
        return jsonYanit(200, ozetler);
      case ('GET', ['antrenmanlar', final id]):
        final a = antrenmanlar[id];
        return a == null ? _yok() : jsonYanit(200, a);
      case ('GET', ['grafik']):
        final aralik = o.queryParameters['aralik'] as String;
        return jsonYanit(200, sporGrafikleri[aralik] ??
            {'aralik': aralik, 'baslangic': '2026-12-01', 'bitis': '2026-12-31', 'adim': 'hafta', 'noktalar': const [], 'kasGruplari': const []});
      case ('POST', ['antrenmanlar']):
        final govde = Map<String, dynamic>.from(o.data as Map);
        final id = govde['id'] as String;
        final eski = antrenmanlar[id];
        if (govde['bitti'] != true && baskaAcik) return jsonYanit(409, {'title': 'Çakışma', 'acikId': 'x'});
        if (eski != null && (eski['bitti'] == true || govde['bitti'] != true)) return jsonYanit(200, eski);
        antrenmanlar[id] = {..._kopya(govde), 'bitti': govde['bitti'] == true};
        (antrenmanlar[id]!['hareketler'] as List?)?.forEach((h) => _adlandir(h as Map<String, dynamic>));
        antrenmanlar[id]!['hareketler'] ??= <dynamic>[];
        return jsonYanit(eski == null ? 201 : 200, antrenmanlar[id]);
      case ('POST', ['antrenmanlar', final id, 'hareketler']):
        final a = antrenmanlar[id];
        if (a == null) return _yok();
        final satirlar = a['hareketler'] as List;
        final govde = _kopya(o.data as Map);
        if (!satirlar.any((h) => (h as Map)['id'] == govde['id'])) satirlar.add(_adlandir(govde));
        return jsonYanit(201, a);
      case ('POST', ['antrenmanlar', final id, 'hareketler', final satirId, 'setler']):
        final satir = (antrenmanlar[id]?['hareketler'] as List?)?.cast<Map<dynamic, dynamic>>().where((h) => h['id'] == satirId).firstOrNull;
        if (satir == null) return _yok();
        (satir['setler'] as List).add(_kopya(o.data as Map));
        return jsonYanit(201, antrenmanlar[id]);
      case ('PUT', ['setler', final setId]):
        for (final a in antrenmanlar.values) {
          for (final h in a['hareketler'] as List) {
            for (final s in (h as Map)['setler'] as List) {
              if ((s as Map)['id'] == setId) {
                s.addAll(o.data as Map);
                return jsonYanit(200, a);
              }
            }
          }
        }
        return _yok();
      case ('DELETE', ['setler', final setId]):
        var silindi = false;
        for (final a in antrenmanlar.values) {
          for (final h in a['hareketler'] as List) {
            final liste = (h as Map)['setler'] as List;
            final once = liste.length;
            liste.removeWhere((s) => (s as Map)['id'] == setId);
            silindi = silindi || liste.length < once;
          }
        }
        return silindi ? jsonYanit(204, null) : _yok();
      case ('DELETE', ['antrenmanlar', final id]):
        return antrenmanlar.remove(id) == null ? _yok() : jsonYanit(204, null);
      case ('DELETE', ['antrenmanlar', final id, 'hareketler', final satirId]):
        (antrenmanlar[id]?['hareketler'] as List?)?.removeWhere((h) => (h as Map)['id'] == satirId);
        return jsonYanit(204, null);
      case ('PUT', ['antrenmanlar', final id]):
        antrenmanlar[id]?.addAll(Map<String, dynamic>.from(o.data as Map));
        return jsonYanit(200, antrenmanlar[id]);
      default:
        return _yok();
    }
  }

  /// What the server's answer adds to a row the phone sent.
  Map<String, dynamic> _adlandir(Map<String, dynamic> satir) {
    final h = hareketler.firstWhere((h) => h['id'] == satir['hareketId']);
    return satir
      ..['ad'] = h['ad']
      ..['setler'] ??= <dynamic>[];
  }

  static Map<String, dynamic> _kopya(Map<dynamic, dynamic> govde) => {
        for (final e in govde.entries)
          e.key as String: switch (e.value) {
            final List<dynamic> l => [for (final x in l) x is Map ? _kopya(x) : x],
            final Map<dynamic, dynamic> m => _kopya(m),
            final Object? x => x,
          },
      };

  ResponseBody _kilo(RequestOptions o, List<String> yol) {
    switch ((o.method, yol.sublist(1))) {
      case ('GET', []):
        return jsonYanit(200, kilolar);
      case ('GET', ['hedef']):
        return jsonYanit(200, {'kg': hedefKg});
      case ('PUT', ['hedef']):
        hedefKg = ((o.data as Map)['kg'] as num?)?.toDouble();
        return jsonYanit(200, {'kg': hedefKg});
      case ('GET', ['egilim']):
        return jsonYanit(200, {'yeterli': false, 'haftalar': const []});
      case ('GET', ['grafik']):
        final aralik = o.queryParameters['aralik'] as String;
        return jsonYanit(200, kiloGrafikleri[aralik] ??
            {'aralik': aralik, 'baslangic': '2026-12-01', 'bitis': '2026-12-31', 'adim': 'olcum', 'olcumSayisi': 0, 'noktalar': const []});
      case ('POST', []):
        final govde = o.data as Map;
        final ayniKimlik = kilolar.where((k) => k['id'] == govde['id']).firstOrNull;
        if (ayniKimlik != null) return jsonYanit(200, ayniKimlik);
        final ayniGun = kilolar.where((k) => k['gun'] == govde['gun']).firstOrNull;
        if (ayniGun != null) return jsonYanit(200, ayniGun..['kg'] = govde['kg']);
        final yeni = {'id': govde['id'], 'gun': govde['gun'], 'kg': govde['kg']};
        kilolar
          ..add(yeni)
          ..sort((a, b) => (b['gun'] as String).compareTo(a['gun'] as String));
        return jsonYanit(201, yeni);
      case ('PUT', [final id]):
        final kayit = kilolar.where((k) => k['id'] == id).firstOrNull;
        if (kayit == null) return _yok();
        return jsonYanit(200, kayit..addAll({'gun': (o.data as Map)['gun'], 'kg': (o.data as Map)['kg']}));
      case ('DELETE', [final id]):
        final once = kilolar.length;
        kilolar.removeWhere((k) => k['id'] == id);
        return kilolar.length < once ? jsonYanit(204, null) : _yok();
      default:
        return _yok();
    }
  }
}
