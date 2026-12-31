import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/models/hatirlatici.dart';
import '../data/repositories/aliskanlik_repository.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/bildirim_izni.dart';
import '../data/repositories/bildirim_repository.dart';
import '../data/repositories/brifing_repository.dart';
import '../data/repositories/esitleyici.dart';
import '../data/repositories/eylem_repository.dart';
import '../data/repositories/gun_repository.dart';
import '../data/repositories/hatirlatici_bildirim_yoneticisi.dart';
import '../data/repositories/hatirlatici_repository.dart';
import '../data/repositories/isler_repository.dart';
import '../data/repositories/kilo_repository.dart';
import '../data/repositories/kronometre_repository.dart';
import '../data/repositories/kullanici_repository.dart';
import '../data/repositories/ozet_repository.dart';
import '../data/repositories/spor_repository.dart';
import '../data/repositories/yakala_taslagi.dart';
import '../data/repositories/yakalama_repository.dart';
import '../data/services/api_service.dart';
import '../data/services/ekran_tutucu.dart';
import '../ui/aliskanliklar/aliskanlik_detay_screen.dart';
import '../ui/aliskanliklar/aliskanlik_detay_view_model.dart';
import '../ui/aliskanliklar/aliskanlik_form_screen.dart';
import '../ui/aliskanliklar/aliskanlik_form_view_model.dart';
import '../ui/aliskanliklar/aliskanlik_liste_screen.dart';
import '../ui/aliskanliklar/aliskanlik_liste_view_model.dart';
import '../ui/bildirimler/bildirimler_screen.dart';
import '../ui/bildirimler/bildirimler_view_model.dart';
import '../ui/bugun/bugun_screen.dart';
import '../ui/bugun/bugun_kartlari_view_model.dart';
import '../ui/gun/gun_view_model.dart';
import '../ui/takvim/takvim_screen.dart';
import '../ui/takvim/takvim_view_model.dart';
import '../ui/bugun/bugun_view_model.dart';
import '../ui/giris/giris_screen.dart';
import '../ui/hatirlaticilar/hatirlatici_form_screen.dart';
import '../ui/hatirlaticilar/hatirlatici_form_view_model.dart';
import '../ui/isler/isler_screen.dart';
import '../ui/isler/isler_view_model.dart';
import '../ui/kilo/kilo_screen.dart';
import '../ui/kilo/kilo_view_model.dart';
import '../ui/olcum/olcum_bolumu.dart';
import '../ui/ozet/ozet_screen.dart';
import '../ui/ozet/ozet_view_model.dart';
import '../ui/giris/giris_view_model.dart';
import '../ui/oturum/kronometre_view_model.dart';
import '../ui/oturum/oturum_screen.dart';
import '../ui/oturum/oturum_view_model.dart';
import '../ui/oturum/sayac_kronometre_screen.dart';
import '../ui/profil/sifre_screen.dart';
import '../ui/profil/sifre_view_model.dart';
import '../ui/raf/oge_detay_screen.dart';
import '../ui/raf/oge_detay_view_model.dart';
import '../ui/raf/oge_form_screen.dart';
import '../ui/raf/oge_form_view_model.dart';
import '../ui/shell/ana_iskele.dart';
import '../ui/spor/antrenman_gunu_screen.dart';
import '../ui/spor/antrenman_gunu_view_model.dart';
import '../ui/spor/antrenman_screen.dart';
import '../ui/spor/antrenman_view_model.dart';
import '../ui/spor/gunler_screen.dart';
import '../ui/spor/gunler_view_model.dart';
import '../ui/spor/hareket_screen.dart';
import '../ui/spor/hareketler_screen.dart';
import '../ui/spor/hareketler_view_model.dart';
import '../ui/spor/spor_screen.dart';
import '../ui/spor/spor_view_model.dart';
import '../ui/oneriler/oneri_view_model.dart';
import '../ui/yakala/yakala_screen.dart';
import '../ui/yakala/yakala_view_model.dart';
import '../ui/yonetim/yonetim_screen.dart';
import '../ui/yonetim/yonetim_view_model.dart';

/// "2026-11-11" as a date-only UTC value; null when it is not a real date.
DateTime? gunMetnindenTarih(String? metin) {
  if (metin == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(metin)) return null;
  final g = DateTime.tryParse(metin);
  if (g == null) return null;
  final utc = DateTime.utc(g.year, g.month, g.day);
  return utc.toIso8601String().startsWith(metin) ? utc : null;
}

abstract final class Rotalar {
  // The five bottom tabs, in the order they are shown: Bugün · Takvim · Yakala · İşler · Alışkanlıklar (K-0043).
  static const bugun = '/';
  static const takvim = '/takvim';
  static const yakala = '/yakala';
  static const isler = '/isler';
  static const aliskanliklar = '/aliskanliklar';

  /// The tabs' routes, in tab order.
  static const sekmeler = [bugun, takvim, yakala, isler, aliskanliklar];

  /// The notification list: opened by the bell in the top bar of the tabs.
  static const bildirimler = '/bildirimler';

  /// The Sahip's management screen: opened from the profile sheet, a full-screen page.
  static const yonetim = '/yonetim';

  /// The weekly summary (K-0049), a full-screen page of the Sahip: from the profile sheet and Bugün's "Hafta bitti" card.
  static const ozet = '/ozet';

  /// Workouts and weight, under Alışkanlıklar (K-0048): full-screen pages.
  static const spor = '/spor';
  static const kilo = '/kilo';

  /// "Şifremi değiştir": opened from the profile sheet, a full-screen page for every signed-in user.
  static const sifre = '/sifre';
  static const giris = '/giris';
}

/// The addresses of screens that are gone (K-0043/m05, K-0045/m02): an old notification, link or shortcut must not end on an error
/// page. `:x` stands for one part of the path.
const eskiYollar = <String, String>{
  '/asistan': Rotalar.bugun,
  '/asistan/:kimlik': Rotalar.isler, // a work card, or the form of a new one
  '/eylemler': Rotalar.bugun,
  '/eylem/:id': Rotalar.bugun,
  '/gelen': Rotalar.yakala,
  '/yakalamalar': Rotalar.yakala,
  '/yakalama/:id/duzenle': Rotalar.yakala,
  '/isler/:kimlik': Rotalar.isler,
  '/beyin': Rotalar.isler,
  '/ara': Rotalar.isler,
  '/not': Rotalar.isler,
  '/projeler': Rotalar.isler,
  '/projeler/:kimlik': Rotalar.isler,
  '/hatirlaticilar': Rotalar.takvim,
  '/daha-fazla': Rotalar.bugun,
};

final _eskiDesenler = [
  for (final e in eskiYollar.entries) (RegExp('^${e.key.replaceAll(RegExp(r':\w+'), '[^/]+')}\$'), e.value),
];

/// Where [rota] leads today: the new place of a removed screen, a day's address (`/gun/{tarih}`, sözleşme E8) as Takvim on
/// that day, any other address as it is.
String guncelRota(String rota) {
  final yol = Uri.parse(rota).path;
  if (yol.startsWith('/gun/')) {
    final tarih = yol.substring('/gun/'.length);
    return gunMetnindenTarih(tarih) == null ? Rotalar.takvim : '${Rotalar.takvim}?gun=$tarih';
  }
  for (final (desen, yeni) in _eskiDesenler) {
    if (desen.hasMatch(yol)) return yeni;
  }
  return rota;
}

/// Opens [rota]: a tab is switched to (`go`), any other page is put on top (`push`), so back from it returns.
void rotayiAc(GoRouter router, String rota) {
  final yeni = guncelRota(rota);
  if (Rotalar.sekmeler.contains(Uri.parse(yeni).path)) {
    router.go(yeni);
  } else {
    router.push(yeni);
  }
}

void rotayaGit(BuildContext context, String rota) => rotayiAc(GoRouter.of(context), rota);

final _yonetimRotalari = [
  RegExp(r'^/aliskanlik/yeni$'),
  RegExp(r'^/aliskanlik/[^/]+/duzenle$'),
  RegExp(r'^/raf/[^/]+/oge-yeni$'),
  RegExp(r'^/oge/[^/]+/duzenle$'),
  RegExp(r'^/hatirlatici/yeni$'),
  RegExp(r'^/hatirlatici/[^/]+/duzenle$'),
  RegExp(r'^/yonetim$'),
  RegExp(r'^/ozet$'),
];

/// Where a visit to [konum] must be sent instead, or null to let it through.
///
/// - Signed-out users only see the login screen.
/// - The forms that create or change content and the
///   management screen are for the Sahip role only; the route is blocked, not
///   just the button hidden (M07).
/// - The workout and weight pages need their read permission ([izinVar]).
String? yetkiYonlendirme(String konum, {required bool girisYapildi, required bool sahip, bool Function(String izin)? izinVar}) {
  final girisEkraninda = konum == Rotalar.giris;
  if (!girisYapildi) return girisEkraninda ? null : Rotalar.giris;
  if (girisEkraninda) return Rotalar.bugun;
  if (!sahip && _yonetimRotalari.any((r) => r.hasMatch(konum))) return Rotalar.aliskanliklar;
  for (final (kok, izin) in const [(Rotalar.spor, 'spor.oku'), (Rotalar.kilo, 'kilo.oku')]) {
    if ((konum == kok || konum.startsWith('$kok/')) && !(sahip || (izinVar?.call(izin) ?? false))) return Rotalar.aliskanliklar;
  }
  return null;
}

/// Builds a view model with `provider` (disposed with the route) and hands it
/// to the screen.
Widget _sayfa<T extends ChangeNotifier>(T Function(BuildContext) olustur, Widget Function(T) ekran) {
  return ChangeNotifierProvider<T>(
    create: olustur,
    child: Builder(builder: (context) => ekran(context.read<T>())),
  );
}

bool _sporYazar(BuildContext context) => context.watch<KullaniciRepository>().izinVar('spor.yaz');

/// The full-screen pages of workouts and weight (K-0048).
List<RouteBase> olcumRotalari({EkranTutucu ekran = const WakelockTutucu()}) => [
    GoRoute(
      path: Rotalar.kilo,
      builder: (context, state) => _sayfa(
        (c) => KiloViewModel(repo: c.read<KiloRepository>(), esitleyici: c.read<Esitleyici>())..yukle(),
        (vm) => Builder(builder: (context) {
          final kullanici = context.watch<KullaniciRepository>();
          return KiloScreen(viewModel: vm, yazabilir: kullanici.izinVar('kilo.yaz'), hatirlaticiKurabilir: kullanici.sahip);
        }),
      ),
    ),
    GoRoute(
      path: Rotalar.spor,
      builder: (context, state) => _sayfa(
        (c) => SporViewModel(repo: c.read<SporRepository>(), esitleyici: c.read<Esitleyici>())..yukle(),
        (vm) => Builder(builder: (context) => SporScreen(viewModel: vm, yazabilir: _sporYazar(context))),
      ),
      routes: [
        GoRoute(
          path: 'antrenman/:id',
          builder: (context, state) => _sayfa(
            (c) => AntrenmanViewModel(repo: c.read<SporRepository>(), id: state.pathParameters['id']!)..yukle(),
            (vm) => Builder(builder: (context) => AntrenmanScreen(viewModel: vm, yazabilir: _sporYazar(context), ekran: ekran)),
          ),
        ),
        GoRoute(
          path: 'gunler',
          builder: (context, state) => _sayfa(
            (c) => GunlerViewModel(repo: c.read<SporRepository>())..yukle(),
            (vm) => Builder(builder: (context) => GunlerScreen(viewModel: vm, yazabilir: _sporYazar(context))),
          ),
        ),
        GoRoute(
          path: 'gun/:id',
          builder: (context, state) => _sayfa(
            (c) => AntrenmanGunuViewModel(repo: c.read<SporRepository>(), id: state.pathParameters['id']!)..yukle(),
            (vm) => Builder(builder: (context) => AntrenmanGunuScreen(viewModel: vm, yazabilir: _sporYazar(context))),
          ),
        ),
        GoRoute(
          path: 'hareketler',
          builder: (context, state) => _sayfa(
            (c) => HareketlerViewModel(repo: c.read<SporRepository>())..yukle(),
            (vm) => Builder(builder: (context) => HareketlerScreen(viewModel: vm, yazabilir: _sporYazar(context))),
          ),
        ),
        GoRoute(
          path: 'hareket/:id',
          builder: (context, state) => _sayfa(
            (c) => HareketViewModel(repo: c.read<SporRepository>(), id: state.pathParameters['id']!)..yukle(),
            (vm) => HareketScreen(viewModel: vm),
          ),
        ),
      ],
    ),
    ];

/// The suggestions of a screen, with the permissions of the signed-in user.
OneriViewModel _oneriler(BuildContext c) {
  final kullanici = c.read<KullaniciRepository>();
  return OneriViewModel(
    repo: c.read<EylemRepository>(),
    esitleyici: c.read<Esitleyici>(),
    okuyabilir: () => kullanici.izinVar('eylem.oku'),
    onaylayabilir: () => kullanici.izinVar('eylem.onayla'),
  );
}

/// Opens the briefing card when the address asks for it (a tap on the morning notification).
class _BugunSayfasi extends StatefulWidget {
  const _BugunSayfasi({required this.brifingIstegi, required this.child});

  final String? brifingIstegi;
  final Widget child;

  @override
  State<_BugunSayfasi> createState() => _BugunSayfasiState();
}

class _BugunSayfasiState extends State<_BugunSayfasi> {
  @override
  void initState() {
    super.initState();
    _iste();
  }

  @override
  void didUpdateWidget(_BugunSayfasi eski) {
    super.didUpdateWidget(eski);
    if (eski.brifingIstegi != widget.brifingIstegi) _iste();
  }

  // After the frame: the view model tells its listeners, which must not happen while the tree is being built.
  void _iste() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.read<BugunKartlariViewModel>().acmaIste(widget.brifingIstegi);
      });

  @override
  Widget build(BuildContext context) => widget.child;
}

GoRouter routerOlustur(AuthRepository auth, KullaniciRepository kullanici) {
  return GoRouter(
    initialLocation: Rotalar.bugun,
    refreshListenable: Listenable.merge([auth, kullanici]),
    redirect: (context, state) => yetkiYonlendirme(
      state.matchedLocation,
      girisYapildi: auth.girisYapildi,
      sahip: kullanici.sahip,
      izinVar: kullanici.izinVar,
    ),
    routes: [
      GoRoute(
        path: Rotalar.giris,
        builder: (context, state) => _sayfa(
          (c) => GirisViewModel(c.read<AuthRepository>()),
          (vm) => GirisScreen(viewModel: vm),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AnaIskele(navigationShell: shell),
        branches: [
          // Bugün
          StatefulShellBranch(routes: [
            GoRoute(
              path: Rotalar.bugun,
              builder: (context, state) => MultiProvider(
                providers: [
                  ChangeNotifierProvider(
                    create: (c) => BugunViewModel(repo: c.read<AliskanlikRepository>(), esitleyici: c.read<Esitleyici>())..yukle(),
                  ),
                  ChangeNotifierProvider(
                    create: (c) => GunViewModel(repo: c.read<GunRepository>(), esitleyici: c.read<Esitleyici>())..yukle(),
                  ),
                  ChangeNotifierProvider(
                    create: (c) {
                      final kullanici = c.read<KullaniciRepository>();
                      return BugunKartlariViewModel(
                        brifingRepo: c.read<BrifingRepository>(),
                        ozetRepo: c.read<OzetRepository>(),
                        esitleyici: c.read<Esitleyici>(),
                        okuyabilir: () => kullanici.brifingOkuyabilir,
                        sahip: () => kullanici.sahip,
                      )..yukle();
                    },
                  ),
                ],
                child: Builder(
                  builder: (context) => _BugunSayfasi(
                    brifingIstegi: state.uri.queryParameters['brifing'],
                    child: BugunScreen(
                      viewModel: context.read<BugunViewModel>(),
                      gun: context.read<GunViewModel>(),
                      kartlar: context.read<BugunKartlariViewModel>(),
                      brifingIstegi: state.uri.queryParameters['brifing'],
                      bildirimIzni: context.read<BildirimIzni>(),
                      yazabilir: context.watch<KullaniciRepository>().sahip,
                    ),
                  ),
                ),
              ),
            ),
          ]),
          // Takvim
          StatefulShellBranch(routes: [
            GoRoute(
              path: Rotalar.takvim,
              builder: (context, state) => ChangeNotifierProvider(
                // A new day in the address (`?gun=`) makes a new view model, so the tab opens on that day.
                key: ValueKey(state.uri.queryParameters['gun']),
                create: (c) => TakvimViewModel(
                  repo: c.read<GunRepository>(),
                  esitleyici: c.read<Esitleyici>(),
                  baslangicGunu: gunMetnindenTarih(state.uri.queryParameters['gun']),
                )..yukle(),
                child: Builder(
                  builder: (context) => TakvimScreen(
                    viewModel: context.read<TakvimViewModel>(),
                    yazabilir: context.watch<KullaniciRepository>().sahip,
                  ),
                ),
              ),
            ),
          ]),
          // Yakala
          StatefulShellBranch(routes: [
            GoRoute(
              path: Rotalar.yakala,
              builder: (context, state) => MultiProvider(
                providers: [
                  ChangeNotifierProvider(create: (c) => _oneriler(c)),
                  ChangeNotifierProvider(
                    create: (c) {
                      final kullanici = c.read<KullaniciRepository>();
                      return YakalaViewModel(
                        repo: c.read<YakalamaRepository>(),
                        esitleyici: c.read<Esitleyici>(),
                        taslak: c.read<YakalaTaslagi>(),
                        oneriler: c.read<OneriViewModel>(),
                        okuyabilir: () => kullanici.izinVar('yakalama.oku'),
                        yazabilir: () => kullanici.izinVar('yakalama.yaz'),
                      );
                    },
                  ),
                ],
                // Permissions can arrive after the first frame (`/api/ben`).
                child: Builder(builder: (context) {
                  context.watch<KullaniciRepository>();
                  return YakalaScreen(viewModel: context.read<YakalaViewModel>());
                }),
              ),
            ),
          ]),
          // İşler
          StatefulShellBranch(routes: [
            GoRoute(
              path: Rotalar.isler,
              builder: (context, state) => _sayfa(
                (c) {
                  final kullanici = c.read<KullaniciRepository>();
                  return IslerViewModel(repo: c.read<IslerRepository>(), esitleyici: c.read<Esitleyici>(), sahip: () => kullanici.sahip)..yukle();
                },
                (vm) => Builder(builder: (context) {
                  final kullanici = context.watch<KullaniciRepository>();
                  return IslerScreen(
                    viewModel: vm,
                    bugunAlabilir: kullanici.izinVar('plan.yaz'),
                    ekleyebilir: kullanici.izinVar('gorev.yaz'),
                    sahip: kullanici.sahip,
                  );
                }),
              ),
            ),
          ]),
          // Alışkanlıklar
          StatefulShellBranch(routes: [
            GoRoute(
              path: Rotalar.aliskanliklar,
              builder: (context, state) => MultiProvider(
                providers: [
                  ChangeNotifierProvider(
                    create: (c) => AliskanlikListeViewModel(repo: c.read<AliskanlikRepository>(), esitleyici: c.read<Esitleyici>())..yukle(),
                  ),
                  ChangeNotifierProvider(
                    create: (c) => OlcumOzetiViewModel(
                      spor: c.read<SporRepository>(),
                      kilo: c.read<KiloRepository>(),
                      kullanici: c.read<KullaniciRepository>(),
                      esitleyici: c.read<Esitleyici>(),
                    )..yukle(),
                  ),
                ],
                child: Builder(
                  builder: (context) => AliskanlikListeScreen(
                    viewModel: context.read<AliskanlikListeViewModel>(),
                    olcum: context.read<OlcumOzetiViewModel>(),
                  ),
                ),
              ),
            ),
          ]),
        ],
      ),
      // The addresses of removed screens lead to where their content went ([guncelRota]).
      for (final yol in [...eskiYollar.keys, '/gun/:tarih']) GoRoute(path: yol, redirect: (_, state) => guncelRota(state.uri.toString())),
      GoRoute(
        path: Rotalar.bildirimler,
        builder: (context, state) => MultiProvider(
          providers: [
            ChangeNotifierProvider(
              create: (c) => BildirimlerViewModel(
                repo: c.read<BildirimRepository>(),
                hatirlaticilar: c.read<HatirlaticiRepository>(),
                esitleyici: c.read<Esitleyici>(),
              )..yukle(),
            ),
            ChangeNotifierProvider(create: (c) => _oneriler(c)..yukle()),
          ],
          child: Builder(builder: (context) {
            final kullanici = context.watch<KullaniciRepository>();
            return BildirimlerScreen(
              viewModel: context.read<BildirimlerViewModel>(),
              yazabilir: kullanici.sahip,
              oneriler: context.read<OneriViewModel>(),
              yakalamaOkuyabilir: kullanici.izinVar('yakalama.oku'),
            );
          }),
        ),
      ),
      // Full-screen pages above the tabs. `yeni` must come before `:id`.
      GoRoute(
        path: Rotalar.yonetim,
        builder: (context, state) => _sayfa(
          (c) => YonetimViewModel(api: c.read<ApiService>())..yukle(),
          (vm) => YonetimScreen(viewModel: vm),
        ),
      ),
      GoRoute(
        path: Rotalar.ozet,
        builder: (context, state) => _sayfa(
          (c) => OzetViewModel(
            repo: c.read<OzetRepository>(),
            gun: c.read<GunRepository>(),
            esitleyici: c.read<Esitleyici>(),
            hafta: state.uri.queryParameters['hafta'],
          )..yukle(),
          (vm) => OzetScreen(viewModel: vm),
        ),
      ),
      GoRoute(
        path: Rotalar.sifre,
        builder: (context, state) => _sayfa(
          (c) => SifreViewModel(
            api: c.read<ApiService>(),
            auth: c.read<AuthRepository>(),
            email: () => c.read<KullaniciRepository>().ben?.email,
          ),
          (vm) => SifreScreen(viewModel: vm),
        ),
      ),
      ...olcumRotalari(),
      GoRoute(
        path: '/hatirlatici/yeni',
        builder: (context, state) => _sayfa(
          (c) => HatirlaticiFormViewModel(
            repo: c.read<HatirlaticiRepository>(),
            esitleyici: c.read<Esitleyici>(),
            bildirim: c.read<HatirlaticiBildirimYoneticisi>(),
            // "Tartı hatırlatıcısı kur" opens the form filled in.
            ilkBaslik: state.uri.queryParameters['baslik'],
            ilkTekrar: Tekrar.values.asNameMap()[state.uri.queryParameters['tekrar']],
          ),
          (vm) => HatirlaticiFormScreen(viewModel: vm),
        ),
      ),
      GoRoute(
        path: '/hatirlatici/:id/duzenle',
        builder: (context, state) => _sayfa(
          (c) => HatirlaticiFormViewModel(
            repo: c.read<HatirlaticiRepository>(),
            esitleyici: c.read<Esitleyici>(),
            bildirim: c.read<HatirlaticiBildirimYoneticisi>(),
            duzenlenenId: state.pathParameters['id'],
          )..yukle(),
          (vm) => HatirlaticiFormScreen(viewModel: vm),
        ),
      ),
      GoRoute(
        path: '/aliskanlik/yeni',
        pageBuilder: (context, state) => AlttanSayfa(
          key: state.pageKey,
          child: _sayfa(
            (c) => AliskanlikFormViewModel(repo: c.read<AliskanlikRepository>()),
            (vm) => AliskanlikFormScreen(viewModel: vm),
          ),
        ),
      ),
      GoRoute(
        path: '/aliskanlik/:id',
        builder: (context, state) => _sayfa(
          (c) => AliskanlikDetayViewModel(
            repo: c.read<AliskanlikRepository>(),
            esitleyici: c.read<Esitleyici>(),
            id: state.pathParameters['id']!,
          )..yukle(),
          (vm) => AliskanlikDetayScreen(viewModel: vm),
        ),
        routes: [
          // The shelf used to have a page of its own; it is part of the habit's page now.
          GoRoute(path: 'raf', redirect: (_, state) => '/aliskanlik/${state.pathParameters['id']}'),
          GoRoute(
            path: 'duzenle',
            pageBuilder: (context, state) => AlttanSayfa(
              key: state.pageKey,
              child: _sayfa(
                (c) => AliskanlikFormViewModel(
                  repo: c.read<AliskanlikRepository>(),
                  duzenlenenId: state.pathParameters['id'],
                )..yukle(),
                (vm) => AliskanlikFormScreen(viewModel: vm),
              ),
            ),
          ),
          GoRoute(
            path: 'kronometre',
            builder: (context, state) => _sayfa(
              (c) => KronometreViewModel(repo: c.read<KronometreRepository>(), hedefId: state.pathParameters['id']!),
              (kronometre) => Builder(
                builder: (context) => SayacKronometreScreen(
                  aliskanlikId: state.pathParameters['id']!,
                  kronometre: kronometre,
                  repo: context.read<AliskanlikRepository>(),
                  esitleyici: context.read<Esitleyici>(),
                ),
              ),
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/raf/:aliskanlikId/oge-yeni',
        builder: (context, state) => _sayfa(
          (c) => OgeFormViewModel(
            repo: c.read<AliskanlikRepository>(),
            aliskanlikId: state.pathParameters['aliskanlikId'],
          )..yukle(),
          (vm) => OgeFormScreen(viewModel: vm),
        ),
      ),
      GoRoute(
        path: '/oge/:id',
        builder: (context, state) => _sayfa(
          (c) => OgeDetayViewModel(
            repo: c.read<AliskanlikRepository>(),
            esitleyici: c.read<Esitleyici>(),
            id: state.pathParameters['id']!,
          )..yukle(),
          (vm) => OgeDetayScreen(viewModel: vm),
        ),
        routes: [
          GoRoute(
            path: 'duzenle',
            builder: (context, state) => _sayfa(
              (c) => OgeFormViewModel(
                repo: c.read<AliskanlikRepository>(),
                duzenlenenId: state.pathParameters['id'],
              )..yukle(),
              (vm) => OgeFormScreen(viewModel: vm),
            ),
          ),
          GoRoute(
            path: 'oturum',
            builder: (context, state) => _sayfa(
              (c) => OturumViewModel(
                repo: c.read<AliskanlikRepository>(),
                esitleyici: c.read<Esitleyici>(),
                kronometre: KronometreViewModel(
                  repo: c.read<KronometreRepository>(),
                  hedefId: state.pathParameters['id']!,
                ),
                ogeId: state.pathParameters['id']!,
              )..yukle(),
              (vm) => OturumScreen(viewModel: vm),
            ),
          ),
        ],
      ),
    ],
  );
}
