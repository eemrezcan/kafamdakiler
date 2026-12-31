import '../data/models/eylem.dart';

// The words of the action modes on the management screen (the web has the same ones in EylemGorunum.cs).

String eylemKipAdi(EylemKipi kip) => kip == EylemKipi.sor ? 'Öner' : 'Önerme';

String eylemKipAciklamasi(EylemKipi kip) =>
    kip == EylemKipi.sor ? 'Öneri gelir, onayını bekler.' : 'Bu türde öneri hiç kaydedilmez.';
