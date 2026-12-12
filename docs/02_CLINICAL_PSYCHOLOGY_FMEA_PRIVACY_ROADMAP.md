# Kalkan — Klinik Psikolojik Kullanılabilirlik, FMEA Risk Analizi, KVKK/GDPR ve Yol Haritası

## 1. Klinik Psikolojik Kullanılabilirlik Analizi

Hedef kitledeki bireyler (Otizm Spektrum Bozukluğu, Down Sendromu, zihinsel yetersizlik, epilepsi, demans, konuşamayan bireyler) için geleneksel acil durum uygulamaları **ikincil travma ve duyusal aşırı yüklenme (sensory overload)** yaratabilir:

| Tasarım Kararı | Psikolojik Gerekçe | Kalkan Uygulaması |
| :--- | :--- | :--- |
| **Ani siren / yüksek ses yasağı** | Otizmli bireylerde ani yüksek desibel, panik atağı veya donakalma (freeze) tepkisini şiddetlendirir. | Seviye 1 yalnızca sessiz görsel kart; Seviye 2 kademeli yumuşak titreşim + sakin insan sesi ("İyiysen yeşil tuşa dokun"). |
| **Renk ve kontrast seçimi** | Parlak yanıp sönen kırmızı ışık epilepsiyi tetikleyebilir, anksiyeteyi artırır. | Koyu arduvaz (`#0F172A`) zemin üzerinde yüksek kontrastlı sıcak kehribar (`#D97706`) SOS ve zümrüt yeşili (`#059669`) iptal tuşu. |
| **Bilişsel yükün azaltılması** | Kriz anında okuma-yazma veya çoklu menü kullanımı mümkün değildir. | Tek ekran, en fazla 3 büyük resimli/ikonlu buton, somut ve kısa Türkçe ifadeler. |
| **Stimming / vokalizasyon toleransı** | Otizm veya Down sendromunda yüksek sesli tekrarlayan vokalizasyon acil durum olmayabilir. | `RiskProfile.sensoryVocalizationDiscount` (0.3–1.0) ile ses tek başına eşiği aşamaz; fiziksel sensör doğrulaması aranır. |

---

## 2. Hata Türü ve Etkileri Analizi (FMEA)

*S: Şiddet (1–10), O: Olasılık (1–10), D: Saptama Zorluğu (1–10), RPN = S × O × D*

| Bileşen | Olası Hata Türü | Etki | S | O | D | RPN | Önlem / Azaltma Stratejisi |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :--- |
| **Ses AI (YAMNet/Whisper)** | TV/radyodan gelen çığlık ile yanlış alarm | Gereksiz panik ve bakım veren yorgunluğu | 5 | 7 | 3 | 105 | `singleModalityCap = 0.52` ile tek başına ses alarmı L1 altında tutulur; IMU/saat doğrulaması gerekir. |
| **İnternet Bağlantısı** | Kriz anında Wi-Fi / hücresel veri kesik | Sunucuya push/WebSocket ulaşmaz | 10 | 4 | 2 | 80 | Android/iOS native **Offline SMS Fallback** + yerel GPS koordinatı ve Google Maps linki gönderimi. |
| **Düşme Algılama (IMU)** | Telefonun koltuğa sert bırakılması | Yanlış düşme alarmı | 4 | 6 | 3 | 72 | 2 fazlı dedektör: serbest düşme + darbe + **4 saniye hareketsizlik** şartı. |
| **Epilepsi / Nöbet** | Sessiz tonik-klonik nöbette ses olmaması | Ses tabanlı sistemin kaçırması | 10 | 4 | 4 | 160 | `FallAndMotionDetector` içinde 3–7 Hz ritmik salınım (`seizureMotion`) + akıllı saat nabız/SpO₂ füzyonu. |
| **Pil Tükenmesi** | Sürekli Whisper çalışmasıyla pilin 3 saatte bitmesi | Cihaz kapanır, koruma durur | 9 | 5 | 2 | 90 | Silero VAD gating + %15 pil altında düşük güç modu + bakım verene düşük pil uyarısı. |

---

## 3. KVKK (6698) ve GDPR Uyumlu Gizlilik Politikası Özeti

1. **Veri Minimizasyonu ve Amaçla Sınırlılık:** Mikrofon ve sensör verileri yalnızca acil durum tespiti amacıyla **cihaz içi RAM'de** işlenir. Ham ses ve görüntü hiçbir koşulda kaydedilmez veya üçüncü taraflara aktarılmaz.
2. **Açık Rıza ve Granüler Kontrol:** Kullanıcı (veya yasal vasisi) `consent_preferences` üzerinden GPS konumu, pil seviyesi, risk skoru, algılanan ses etiketi, düşme durumu, son hareket zamanı ve 30 saniyelik olay özetinin hangilerinin paylaşılacağını ayrı ayrı seçebilir.
3. **Saklama ve Silme Hakkı (Madde 7 / GDPR Art. 17):** Olay özetleri varsayılan 90 gün sonunda anonimleştirilir veya kullanıcının tek tıkla "Tüm Verilerimi Sil" talebiyle kalıcı olarak silinir.

---

## 4. Yol Haritası (MVP → Beta → Production)

1. **Faz 1 — MVP (Hafta 1–6):** `kalkan_core` füzyon ve durum makinesi, Silero VAD + YAMNet + Türkçe anahtar kelime eşleme, tek tuş SOS ekranı, NestJS alarm API + FCM + SMS fallback.
2. **Faz 2 — Beta (Hafta 7–12):** Wear OS & watchOS nabız/SpO₂ entegrasyonu, Whisper quantized on-device ASR, aile yönetim paneli (geofence, ilaç saatleri, rutin takibi), klinik psikolog eşliğinde 30+ nöroçeşitli kullanıcı ile saha testi.
3. **Faz 3 — Production (Hafta 13–18):** 112 / E112 mevzuat entegrasyonu (ülke bazlı AML/NG112), MQTT akıllı ev entegrasyonu (acil durumda ışıkları aç / kapı kilidini çöz), bağımsız KVKK/GDPR penetrasyon testi ve mağaza yayını.
