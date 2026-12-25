# Kafamdakiler: tasarım ilkeleri

## Nasıl hissettirmeli

Sakin, kesin, hafif. Görsel dil mikroskoptur: arayüz iyi bir ölçüm aleti gibi geri planda durur, rengi içerik taşır (K-0022). Kalabalık bir gösterge paneli ya da parlak, gradyanlı bir tanıtım sayfası gibi olmamalı.

## Görünüş

- **Renk:** az ve anlamlı. Vurgu mordur (açıkta `#5a3e9e`, koyuda `#b6a8ef`). Pembe yalnız nöron sinyallerindedir. Ana düğme düz mürekkep rengidir. Kırmızı yalnız hata ve silme içindir.
- **Mod:** açık ve koyu birlikte tasarlanır, ikisinde de denenir; varsayılan cihazın ayarıdır.
- **Yazı:** her yerde Inter. Başlık 600, sayılar eşit genişlikte (`tabular-nums`).
- **Yüzey:** ince çizgi, sakin zemin. Gradyan ve parıltı yok.
- **Alışkanlık kartı** seçilen rengin hafif tonunu taşır; metin yine tema rengindedir ve WCAG AA kontrastını geçer.

Değerler tek yerde durur: web `backend/wwwroot/css/site.css` (`--kd-*`), mobil `mobile/lib/config/app_theme.dart`. Ekrana elle renk yazılmaz; biri değişince öbürü de değişir.

## Kullanım

- Önce telefon. Sık yapılan iş (yakala, bitir, işaretle) bir iki dokunuşta biter; ikinci adım ancak gerçekten bilgi eksikse çıkar.
- Alt menü: Bugün, Takvim, Asistan, Alışkanlıklar, Beyin. Web aynı yapıyı kendi düzeninde izler.
- Geri alınabilen işte onay penceresi yerine "Geri al" vardır. Geri alınamayan işte ne olacağı açıkça sorulur.
- Hata, olduğu yerde ve ne yapılacağını söyleyerek yazılır; yazılan silinmez. Sağ altta kaybolan bildirimle form hatası gösterilmez.
- Boş ekran boş bırakılmaz: neyin geleceğini ve ilk adımı söyler.
- Bir işlem sürerken ekran bunu gösterir; ikinci basış aynı işi iki kez yapmaz.

## Yeni ekran

Yanına Alışkanlıklar ekranı konur: boşluk, köşe, yazı boyu ve düğme yeri aynı aileden görünmelidir. Web ile mobil arasında yalnız ekran genişliğinden doğan farklar kabul edilir (istisna: kronometre yalnız mobilde, K-0041).
