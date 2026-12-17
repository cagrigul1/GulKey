# GulKey

Türkçe Q klavyesiyle sohbet metnini bulunduğu uygulamada çevir. Türkçe, İngilizce, Rusça, Farsça, Kurmancî ve Soranî çevirileri çevrimiçi çalışır.

## iPhone’a kur

Expo EAS üzerinde `GulKey iOS preview` iş akışını `destination=internal` ile çalıştır. Build sayfasında **Build artifact → Install** bölümündeki QR’ı kayıtlı cihazda okut. Uygulama ve klavyenin Ad Hoc profilleri aynı cihazı içermeli.

**Ayarlar → Genel → Klavye → Klavyeler → Yeni Klavye Ekle** bölümünde **GulKey**’i seç. Çevrimiçi çeviri için **Tam Erişime İzin Ver**’i aç. Dil çiftini klavye üst çubuğundan seç.

## Denenecek akışlar

1. Sohbet kutusuna Türkçe bir mesaj yazıp **Çevir**’e dokun. Çeviri aynı kutuda görünür. İnternet kesilirse ya da çeviri devam ederken taslağı değiştirirsen metnin korunur. Çeviriden hemen sonra **Geri al** ile özgün metni geri getir. Bu işlem ancak yazı kutusunun metni ve imleci değişmemişse yapılabilir.
2. Pano menüsünde **Otomatik pano çevirisi**ni aç. Klavye ekrandayken yeni bir mesaj kopyala. iOS yapıştırma izni verdikten sonra sonuç önizlemede görünür. **Ekle**’ye dokunduğunda kutuya aktarılır. Art arda iki metin kopyalandığında önceki sonuç gösterilmez.
3. Bir çeviriden sonra klavyede **••• → Çeviriyi düzelt** yolunu izle. Düzeltmeyi yazıp **Hatırla**’ya dokun. Aynı dil yönündeki benzer ifadelerde kişisel tercih kullanılır. Düzeltmeyi GulKey ana ekranında da kaydedebilirsin.

## Çeviri süresi

Ana uygulamada **Çeviri hızı** bölümünü aç. Son 30 işlemin türü, süresi ve sonucu bu cihazda tutulur. Başarılı çevirilerin ortalaması bu kayıtlardan hesaplanır. Bu ölçüme mesaj metni eklenmez ve ölçümler sunucuya gönderilmez.

## Geliştirme

`swift test` taslak koruması, dil yönleri ve kişisel düzeltmeleri sınar. `node --test src/server/translation.test.mjs` sunucu sınırlarını ve sağlayıcı yanıtlarının nasıl işlendiğini doğrular.

Sunucu Expo Hosting’de çalışır. Gemini anahtarı sunucu ortamında kalır. Kayıtlı cihazlara yönelik Ad Hoc önizleme, Expo’nun `preview` ortamından sağlanan ayrı bir erişim kimliği kullanır. Bu kimlik herkese açık dağıtım için oturum açma mekanizmasının yerini tutmaz. Kullanıcı düzeltmeleri cihazda saklanır. Çeviri sırasında yalnızca ilgili kişisel örnekler gönderilir ve model eğitimine otomatik olarak eklenmez.

## Hız ve kalite denetimi

Türkçe, İngilizce ve Rusça arasındaki bilinen dil çiftleri hızlı modelle başlar. Diğer çiftlerde ve otomatik dil algılamasında 3.5 Flash-Lite önceliklidir. İlk model gecikirse veya geçici hata verirse bir yedek istek açılabilir. İki modelin de toplam süresi sınırlıdır. Model döndüğünde klavye başarısız bir istekte taslağı korur.

GulKey’de **Kalite incelemesine gönder** düğmesi yalnızca seçtiğin kaynak mesajı, ilk çeviriyi ve düzeltmeni paylaşır. Neon PostgreSQL kaydı tutar. Expo, yanıtın ardından modelin ön incelemesini başlatır. Yapay zekâ değerlendirmesinden geçen bir kayıt ancak insan onayından sonra ortak örnekler arasına girer.

- `pwsh -File db/review.ps1 -Action list` incelenmiş kayıtları gösterir.
- `pwsh -File db/review.ps1 -Action approve -Id <kayıt-id>` seçilen düzeltmeyi onaylar.
- `pwsh -File db/review.ps1 -Action reject -Id <kayıt-id>` seçilen düzeltmeyi reddeder.
- `pwsh -File db/review.ps1 -Action review` bekleyen bir incelemeyi tekrar başlatır.
- `pwsh -File db/review.ps1 -Action export` yalnızca onaylanan örnekleri verir.

İnceleme anahtarı uygulama paketine girmez. Onaylı örnekler sunucunun arka planda yenilediği kısa ömürlü önbellekten alınır. Veritabanı erişimi normal çeviri isteğinin yanıtına eklenmez. Bu akış modele onaylı örnekler verir. Model ağırlıklarını değiştiren bir eğitim işi ayrı yürütülür.

`node db/verify-feedback.mjs` doğrulamayı `GULKEY_TEST_DATABASE_URL` ile ayrı bir Neon dalında çalıştırır.
