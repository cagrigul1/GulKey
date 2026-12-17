# GulKey

Türkçe Q klavyesiyle sohbet metnini bulunduğu uygulamada çevir. Türkçe, İngilizce, Rusça, Farsça, Kurmancî ve Soranî çevirileri çevrimiçi çalışır.

## iPhone’a kur

Expo EAS üzerinde `GulKey iOS preview` iş akışını `destination=internal` ile çalıştır. Build sayfasında **Build artifact → Install** bölümündeki QR’ı kayıtlı cihazda okut. Uygulama ve klavyenin Ad Hoc profilleri aynı cihazı içermeli.

**Ayarlar → Genel → Klavye → Klavyeler → Yeni Klavye Ekle** bölümünde **GulKey**’i seç. Çevrimiçi çeviri için **Tam Erişime İzin Ver**’i aç. Dil çiftini klavye üst çubuğundan seç.

## Denenecek akışlar

1. Sohbet kutusuna Türkçe bir mesaj yazıp **Çevir**’e dokun. Çeviri aynı kutuda görünür. İnternet kesilirse ya da çeviri devam ederken taslağı değiştirirsen metnin korunur.
2. Pano menüsünde **Otomatik pano çevirisi**ni aç. Klavye ekrandayken yeni bir mesaj kopyala. iOS yapıştırma izni verdikten sonra sonuç önizlemede görünür. **Ekle**’ye dokunduğunda kutuya aktarılır.
3. Bir çeviriden sonra klavyede **••• → Çeviriyi düzelt** yolunu izle. Düzeltmeyi yazıp **Hatırla**’ya dokun. Aynı dil yönündeki benzer ifadelerde kişisel tercih kullanılır. Düzeltmeyi GulKey ana ekranında da kaydedebilirsin.

## Geliştirme

`swift test` taslak koruması, dil yönleri ve kişisel düzeltmeleri sınar. `node --test src/server/translation.test.mjs` sunucu sınırlarını ve sağlayıcı yanıtlarının nasıl işlendiğini doğrular.

Sunucu Expo Hosting’de çalışır. Gemini anahtarı sunucu ortamında kalır. Kayıtlı cihazlara yönelik Ad Hoc önizleme, Expo’nun `preview` ortamından sağlanan ayrı bir erişim kimliği kullanır. Bu kimlik herkese açık dağıtım için oturum açma mekanizmasının yerini tutmaz. Kullanıcı düzeltmeleri cihazda saklanır. Çeviri sırasında yalnızca ilgili kişisel örnekler gönderilir ve model eğitimine otomatik olarak eklenmez.
