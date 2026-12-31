import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../data/models/eylem.dart';
import '../../data/repositories/esitleyici.dart';
import '../../data/repositories/eylem_repository.dart';
import '../../data/services/database/app_database.dart';
import '../../utils/oneri_duzeltme.dart';
import '../core/hata_metni.dart';

/// What was typed into "Düzelt" when Kur was refused, so the fields come back filled.
typedef DuzeltmeDenemesi = ({String? baslik, String? gun, String? saat});

/// What a decision said: the line to show, whether it is a refusal, and the action "Geri al" would take back.
typedef OneriSonucu = ({String ileti, bool hata, Eylem? geriAl});

/// The suggestions on a screen (K-0044/m02): the waiting ones, the ones that could not be set up and the last set up
/// ones, and the decisions about them. Every decision goes into the phone's queue first and is sent at once when it can
/// be; offline it waits there.
class OneriViewModel extends ChangeNotifier {
  OneriViewModel({
    required this._repo,
    required this._esitleyici,
    required this.okuyabilir,
    required this.onaylayabilir,
  }) : _gorulenGonderim = _esitleyici.gonderimSayisi {
    _repo.addListener(_yerelYenile);
    _esitleyici.addListener(_kuyrukDegisti);
  }

  static const sonKurulanSayisi = 10;
  static const zatenKarar = 'Bu öneri zaten karara bağlanmış.';

  final EylemRepository _repo;
  final Esitleyici _esitleyici;

  /// The `eylem.oku` and `eylem.onayla` permissions.
  final bool Function() okuyabilir;
  final bool Function() onaylayabilir;

  int _gorulenGonderim;
  int _istek = 0;
  bool _kapandi = false;

  List<Eylem> _liste = const [];

  String? _hata;

  /// Why the list could not be read (the server answered with an error).
  String? get hata => _hata;

  final Set<String> _islemde = {};

  /// A decision about it is on its way: its buttons wait.
  bool islemde(String id) => _islemde.contains(id);

  final Map<String, DuzeltmeDenemesi> _denemeler = {};
  DuzeltmeDenemesi? deneme(String id) => _denemeler[id];

  List<Eylem> get bekleyenler => [for (final e in _liste) if (e.durum == EylemDurumu.bekliyor) e];
  List<Eylem> get hatalilar => [for (final e in _liste) if (e.durum == EylemDurumu.hatali) e];

  /// The last set up ones, newest first.
  List<Eylem> get kurulanlar {
    DateTime an(Eylem e) => e.kararAni ?? e.createdAt;
    final kurulan = [for (final e in _liste) if (e.durum == EylemDurumu.uygulandi) e]
      ..sort((a, b) => an(b).compareTo(an(a)));
    return kurulan.take(sonKurulanSayisi).toList();
  }

  /// The waiting suggestions of one capture, oldest first.
  List<Eylem> yakalamaninBekleyenleri(String yakalamaId) => _yakalamaninki(bekleyenler, yakalamaId);
  List<Eylem> yakalamaninHatalilari(String yakalamaId) => _yakalamaninki(hatalilar, yakalamaId);

  static List<Eylem> _yakalamaninki(List<Eylem> liste, String yakalamaId) =>
      [for (final e in liste) if (e.yakalamaId == yakalamaId) e]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  Future<void> yukle() async {
    final istek = ++_istek;
    if (!okuyabilir()) {
      _liste = const [];
      _bildir();
      return;
    }
    List<Eylem> liste;
    String? hata;
    try {
      liste = (await _repo.listele()).liste;
    } on DioException catch (e) {
      hata = hataMetni(e, islem: 'Öneriler alınamadı');
      liste = await _repo.yerelListe();
    }
    if (istek != _istek || _kapandi) return; // a newer read is on its way
    _liste = liste;
    _hata = hata;
    _bildir();
  }

  Future<void> _yerelYenile() async {
    if (!okuyabilir()) return;
    final liste = await _repo.yerelListe();
    if (_kapandi) return;
    _liste = liste;
    _bildir();
  }

  void _kuyrukDegisti() {
    if (_esitleyici.gonderimSayisi == _gorulenGonderim) return;
    _gorulenGonderim = _esitleyici.gonderimSayisi;
    yukle();
  }

  static bool _eylemKaydi(BekleyenIslemlerData b) =>
      b.tur == BekleyenTur.eylemUygula || b.tur == BekleyenTur.eylemReddet || b.tur == BekleyenTur.eylemGeriAl;

  /// Queues a decision with [kuyruga], tries to send it and says how it went: [red] when the server refused it, [yolda]
  /// while it still waits on the phone, else [sonuc] from the state the server now has.
  Future<OneriSonucu?> _karar(
    String id, {
    required Future<void> Function() kuyruga,
    required void Function() reddedildi,
    required OneriSonucu Function() yolda,
    required OneriSonucu Function(Eylem? son) sonuc,
  }) async {
    // A second press while the first is on its way would answer for the first.
    if (!_islemde.add(id)) return null;
    _bildir();
    try {
      await kuyruga();
      await _esitleyici.gonderVeBekle();
      final red = (await _esitleyici.reddedilenler()).where((b) => b.hedefId == id && _eylemKaydi(b)).lastOrNull;
      if (red != null) {
        // Said here and now, so it is not kept on the profile screen as well.
        await _esitleyici.sil(red.id);
        reddedildi();
        await yukle();
        return (ileti: red.hata!, hata: true, geriAl: null);
      }
      if ((await _esitleyici.bekleyenler()).any((b) => b.hedefId == id && _eylemKaydi(b))) return yolda();
      await yukle();
      return sonuc(_liste.where((e) => e.id == id).firstOrNull);
    } finally {
      _islemde.remove(id);
      _bildir();
    }
  }

  /// "Kur", and "Yeniden dene" of a failed one; [duzeltme] is what "Düzelt" holds.
  Future<OneriSonucu?> kur(Eylem e, {DuzeltmeDenemesi? duzeltme}) {
    final yuk = duzeltme == null
        ? null
        : duzeltilmisYuk(e, baslik: duzeltme.baslik, gun: duzeltme.gun, saat: duzeltme.saat);
    return _karar(
      e.id,
      kuyruga: () => _repo.uygula(e.id, yuk: yuk),
      reddedildi: () {
        if (duzeltme != null) _denemeler[e.id] = duzeltme;
      },
      yolda: () {
        _denemeler.remove(e.id);
        return (ileti: 'Gönderilecek: ${kurulanMetni(e.copyWith(yuk: yuk))}', hata: false, geriAl: e.geriAlinabilir ? e : null);
      },
      sonuc: (son) {
        _denemeler.remove(e.id);
        if (son == null) return (ileti: zatenKarar, hata: true, geriAl: null);
        if (son.durum == EylemDurumu.hatali) {
          return (ileti: 'Kurulamadı: ${son.hataMesaji ?? kurulanMetni(son)}', hata: true, geriAl: null);
        }
        if (son.durum != EylemDurumu.uygulandi) return (ileti: zatenKarar, hata: true, geriAl: null);
        return (ileti: 'Kuruldu: ${kurulanMetni(son)}', hata: false, geriAl: son.geriAlinabilir ? son : null);
      },
    );
  }

  Future<OneriSonucu?> yoksay(Eylem e, {bool birDahaOnerme = false}) {
    final ileti = birDahaOnerme ? 'Yoksayıldı; bu tür bir daha önerilmeyecek' : 'Yoksayıldı';
    return _karar(
      e.id,
      kuyruga: () => _repo.reddet(e.id, birDahaOnerme: birDahaOnerme),
      reddedildi: () {},
      yolda: () => (ileti: ileti, hata: false, geriAl: null),
      // Set up elsewhere before this arrived.
      sonuc: (son) => son?.durum == EylemDurumu.uygulandi
          ? (ileti: zatenKarar, hata: true, geriAl: null)
          : (ileti: ileti, hata: false, geriAl: null),
    );
  }

  Future<OneriSonucu?> geriAl(Eylem e) => _karar(
        e.id,
        kuyruga: () => _repo.geriAl(e.id),
        reddedildi: () {},
        yolda: () => (ileti: 'Bağlantı gelince geri alınacak', hata: false, geriAl: null),
        sonuc: (son) => son?.durum == EylemDurumu.uygulandi
            ? (ileti: 'Geri alınamadı.', hata: true, geriAl: null)
            : (ileti: 'Geri alındı', hata: false, geriAl: null),
      );

  void _bildir() {
    if (!_kapandi) notifyListeners();
  }

  @override
  void dispose() {
    _kapandi = true;
    _repo.removeListener(_yerelYenile);
    _esitleyici.removeListener(_kuyrukDegisti);
    super.dispose();
  }
}
