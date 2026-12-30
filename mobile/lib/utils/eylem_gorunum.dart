import '../data/models/eylem.dart';

// The words of the action modes on the management screen (the web has the same ones in EylemGorunum.cs).

String eylemKipAdi(EylemKipi kip) => switch (kip) {
      EylemKipi.sor => 'Sor',
      EylemKipi.kendinYap => 'Kendin yap',
      EylemKipi.yasak => 'Yasak',
    };

String eylemKipAciklamasi(EylemKipi kip) => switch (kip) {
      EylemKipi.sor => 'Önce onayını bekler.',
      EylemKipi.kendinYap => 'Hemen uygular, geri alınabilir. Dış kaynaklı öneriler yine onay bekler.',
      EylemKipi.yasak => 'Bu türde öneri hiç kaydedilmez.',
    };
