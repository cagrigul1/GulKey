# GulKey

iPhone ve iPad için Türkçe arayüzlü bir çeviri klavyesi. iOS 26 ve iPadOS 26 veya üzerini hedefler. Çeviri için Apple’ın cihaz içi Translation altyapısını ve yüksek doğruluk stratejisini kullanır. iOS ve iPadOS 26.4 veya üzerinde yüksek doğruluk modu, cihaz desteklediğinde ve Apple Intelligence açık olduğunda kullanılır. Diğer durumlarda Apple’ın standart çevirisi devreye girer. Türkçeyle Farsça, Kurmancî ve Soranî arasında kişisel Gemini API anahtarıyla Gemini 3.5 Flash-Lite kullanır. Türkçe ↔ İngilizce ve Türkçe ↔ Rusça Apple’ın cihaz içi çevirisiyle çalışır.

## Windows ile Codemagic ve Ad Hoc kurulum

1. Codemagic’te GulKey deposunu aç ve **Start new build → GulKey - Ad Hoc** akışını seç.
2. Kurulum yapılacak iPhone veya iPad Apple Developer hesabında UDID’siyle kayıtlı olmalı. Yeni bir cihaz eklediğinde GulKey uygulaması ve klavyesi için kullanılan Ad Hoc profillerine cihazı dahil edip yeniden build al.
3. İş akışı mevcut Apple Developer Portal bağlantısını ve Codemagic’teki `gulkey_signing` grubunu kullanır. `com.dildendile.translate` ve `com.dildendile.translate.keyboard` için ayrı Ad Hoc profilleri hazırlar ve iki hedefi aynı dağıtım sertifikasıyla imzalar.
4. Build tamamlandığında Codemagic’in build sayfasındaki kurulum QR kodunu kayıtlı iPhone veya iPad ile okut. İmzalı `GulKey.ipa` dosyası da aynı sayfadaki **Artifacts** bölümünde bulunur.

Akış, Codemagic’in proje derleme sayısını iki hedefin de build numarası olarak kullanır.

[Apple Ad Hoc profil kılavuzu](https://developer.apple.com/help/account/provisioning-profiles/create-an-ad-hoc-provisioning-profile/)

## Xcode ile yerel kurulum

1. Mac’te, iOS 26 SDK’sını içeren Xcode ile `GulKey.xcodeproj` dosyasını aç.
2. `GulKey` ve `GulKeyKeyboard` hedeflerinin **Signing & Capabilities** bölümlerinde takımını seç. Xcode tanımlayıcının kullanımda olduğunu söylerse iki hedefe de benzersiz tanımlayıcı ver. Klavye tanımlayıcısı uygulama tanımlayıcısının nokta ile ayrılan bir uzantısı olmalı.
3. `GulKey` şemasıyla fiziksel iPhone veya iPad’de çalıştır. Dil indirmelerini ve klavyeler arası geçişi cihazda kontrol et.
4. Apple ile çevrilecek dil çiftini seç ve **Dilleri hazırla** düğmesine dokun. Farsça ve Kürtçe için uygulamadaki **Gemini çevirisi** bölümüne kişisel Gemini API anahtarını girip kaydet.
5. **Ayarlar → Genel → Klavye → Klavyeler → Yeni Klavye Ekle** yolundan GulKey’i ekle. Panoyu kullanmak için aynı ekranda klavyeye **Tam Erişime İzin Ver** seçeneğini aç.

## Kullanım

- Farsça veya Kürtçe çevirisi için iPhone veya iPad’de GulKey’i aç, **Gemini çevirisi** bölümünden kendi Gemini API anahtarını kaydet ve klavyenin **Tam Erişim** seçeneğini aç. Anahtar telefondaki ortak Keychain’de tutulur. Kurulum için anahtarı GitHub’a, Codemagic’e veya proje dosyasına ekleme.
- Gönderim için yazdığın dili Türkçe tutup hedef olarak Farsça, **Kurmancî (Kürtçe)** veya **Soranî (Kürtçe)** seç. **Çevir**’e dokunduğunda Gemini’ye seçtiğin metin veya taslak gider. Çeviri başarısız olursa taslak yerinde kalır.
- Gelen mesajlar için pano hedefini **Türkçe**, pano kaynak dilini **Otomatik algıla** yap. Klavye menüsünde **Otomatik pano çevirisi**ni ve uygulamada **Pano metnini otomatik olarak Gemini’ye gönder** iznini aç. Klavye ekrandayken kopyalanan yeni Farsça ve Kürtçe adayları Gemini’ye gider, çeviri önizlemede görünür. Önizleme sohbet kutusuna yazmak için **Ekle** düğmesini kullanır. Çok kısa veya ayırt edilemeyen mesajlarda pano kaynak dilini elle seçebilirsin.

- Sohbet yazı kutusunu aç, dünya tuşundan GulKey’i seç ve klavyenin dil menüsünden yazdığın dili ve gönderilecek mesajın dilini ayarla. Bu klavyeyle boş kutuya yazdığın metni **Çevir** ile çevir. Hazır bir taslak için metni seçip **Çevir**’e dokun. Çeviri yazı kutusuna gelir ve gönderme kararını sen verirsin.
- Gelen mesajı kopyala. Klavyedeki pano simgesine dokununca çeviri klavyede görünür. **Ekle** düğmesi çeviriyi yazı kutusuna aktarır. Pano çevirisinin hedefi dil menüsündeki **Panodaki mesajı göster** bölümünden ayarlanır. Pano kaynak dili otomatik algılanır. Algılama sonuç vermezse gönderim hedef dili kullanılır. Özellikle kısa mesajlar için kaynak dili klavyedeki **Kopyalanan mesajın dili** menüsünden elle de seçebilirsin.
- **••• → Otomatik pano çevirisi** ayarı açıkken klavye ekrandayken yapılan yeni kopyalamaları kontrol eder. iOS pano erişimine izin verirse çeviri kendiliğinden görünür. Klavye kapalıyken kopyalanan metin için açınca pano simgesini kullan.
- Bazı uygulamalar özel klavyeleri kapatabilir. iOS güvenli alanlarda kendi klavyesine geçer. Sohbet kutusundaki uzun taslağın tamamı klavyeye görünmüyorsa metni seçip **Çevir**’e dokun.

## Testler

`swift test` komutu dil yönlendirmesi, Gemini API istek ve hata kuralları ile taslak değiştirme regresyon testlerini çalıştırır. Otomatik testler gerçek bir Gemini anahtarı kullanmaz. Codemagic bu testleri arşiv oluşturmadan önce çalıştırır.

Ad Hoc kurulumunu tamamlayınca kayıtlı iPhone veya iPad’de şu akışları doğrula.

| Akış | Beklenen davranış |
| --- | --- |
| **Uygulamada çevir** ile “Müsaitsen yarın saat üçte konuşalım.” cümlesini Türkçeden İngilizceye çevir | Zaman ve koşul korunur. Çeviri dil paketleri hazırken uygulamada görünür. |
| Bir sohbet kutusunda GulKey ile boş alana “Bir kahve alıp geleyim ☕” yaz ve **Çevir**’e dokun | Çeviri taslağın yerine gelir, emoji korunur ve mesaj gönderilmez. |
| Var olan bir taslağın yalnızca bir bölümünü seç ve çevir | Seçili bölüm değişir, çevresindeki yazı korunur. |
| Çeviri sürerken klavyeden yazmaya devam et veya farklı alana geç | Eski sonuç yeni taslağın ya da alanın üzerine yazılmaz. |
| Kısa bir mesajı kopyala ve gerekirse kaynak dilini elle seç | Sonuç pano önizlemesinde görünür. **Ekle** seçilene kadar sohbet kutusu değişmez. |
| Otomatik panoyu aç, bir metin kopyala ve pano iznini reddederek tekrar dene | iOS erişime izin verdiğinde klavye açıkken önizleme çıkar. İzin verilmezse pano simgesiyle elle çeviri denenebilir. |
| Tam Erişim kapalıyken yaz, ardından iPad’de klavyeyi yatay ve yüzen boyutlarda dene | Yazma tuşları ve dünya düğmesi çalışır. Pano ve Gemini çevirisi için Tam Erişim gerekir. |
| Anahtarı kaydet ve Farsça çevirisini uygulamada ve klavyede dene | İkisi de anahtarı ortak Keychain’den okur. Otomatik pano izni kapalıyken Gemini pano çevirisi elle başlatılır. |
| Klavye açıkken Farsça, Kurmancî ve Soranîden birer mesaj kopyala | Her sonuç cihazda sohbet kutusuna yazılmadan klavye önizlemesinde Türkçe görünür. |
| Otomatik Gemini pano iznini kapat ve yeni bir Kürtçe mesaj kopyala | Metin Gemini’ye otomatik gönderilmez. Pano simgesiyle elle çeviri yapılabilir. |
| İnterneti veya Tam Erişimi kapat, anahtarı kaldır ya da geçersiz bir test anahtarı kullanıp taslağı çevirmeyi dene | Hata görünür. Yazdığın ya da seçtiğin taslak korunur. |
| İngilizce ve Rusça çevirisini Gemini anahtarı olmadan dene | Dil paketleri hazırsa çeviri Apple üzerinden cihazda çalışır. |

İlk cihaz denemesinde çeviri kalitesini, Apple Intelligence’ın açık ve kapalı olduğu cihazlarda Türkçe–İngilizce üzerinden ayrı ayrı değerlendir.
