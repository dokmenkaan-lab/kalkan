# Kalkan — Sistem Mimarisi, UML Diyagramları, Güvenlik ve Optimizasyon

## 1. Genel Sistem Mimarisi (Edge-First + Zero-Audio-Retention)

Kalkan, **cihaz içi (on-device)** yapay zekâ ve sensör füzyonu ile çalışır. İnternet bağlantısı olmasa dahi algılama, 4 seviyeli kademeli uyarı ve **çevrimdışı SMS fallback** çalışmaya devam eder.

```mermaid
flowchart LR
  subgraph Edge["Mobil Cihaz + Akıllı Saat (Edge AI)"]
    MIC["Mikrofon (16kHz PCM, 3sn RAM Ring Buffer)"] --> VAD["Silero VAD (ONNX ~1.8MB)"]
    MIC --> YAM["YAMNet (TFLite ~3.7MB)"]
    VAD -->|"Konuşma varsa"| WHI["Whisper Tiny/Base (Quantized)"]
    YAM --> FUS["RiskFusionEngine (Noisy-OR + Decay)"]
    WHI -->|"In-RAM Keyword Match"| FUS
    IMU["İvmeölçer / Jiroskop (50Hz)"] --> FALL["Fall & Seizure Detector"] --> FUS
    WATCH["Wear OS / watchOS (HR, SpO2, BLE)"] --> FUS
    GPS["GPS / Geofence / Beacon"] --> FUS
    FUS --> SM["AlarmStateMachine (L1-L4)"]
    SM -->|"L1/L2"| UI["Sensory-Safe UI + Soft Haptics"]
    SM -->|"L3/L4 Offline"| SMS["Native Android/iOS SMS"]
    SM -->|"L3/L4 Online"| FILTER["AlertPayloadBuilder (KVKK/GDPR Consent)"]
  end

  subgraph Cloud["Sunucu (NestJS + PostgreSQL + Redis + MQTT)"]
    FILTER -->|"TLS 1.3 + JWT"| API["NestJS REST + Socket.IO"]
    API --> PG["PostgreSQL 16 (Şifreli Acil Kart, Olay Özeti)"]
    API --> RED["Redis 7 (Canlı Heartbeat / Rate Limit)"]
    API --> FCM["Firebase Cloud Messaging"]
    API --> MQTT["Mosquitto MQTT (Akıllı Ev Işık/Kapı)"]
  end

  FCM --> CARE["Aile / Bakım Veren Paneli"]
  API --> CARE
```

---

## 2. UML Diyagramları

### 2.1 Gerçek Zamanlı Acil Durum Sıralama Diyagramı (Sequence Diagram)

```mermaid
sequenceDiagram
  autonumber
  participant Mic as Mikrofon (RAM Buffer)
  participant AI as Silero VAD + YAMNet + Whisper
  participant IMU as FallDetector
  participant Fusion as RiskFusionEngine
  participant SM as AlarmStateMachine
  participant UI as CalmSosScreen
  participant API as NestJS + FCM/SMS

  Mic->>AI: 30ms PCM Frame (diske yazılmaz)
  AI->>Fusion: Scream (%92) + Keyword("imdat")
  IMU->>Fusion: Fall (%88) + Immobility (%95)
  Fusion->>SM: RiskAssessment (score=%97, 2 bağımsız sensör)
  SM->>UI: Level 1 -> "Kötü durumda mısın?" (5-15sn bekle)
  Note over UI: Kullanıcı yanıt vermezse
  SM->>UI: Level 2 -> Yumuşak titreşim + sakin ses ("İyiysen iptal et")
  Note over UI: 20sn yanıt yok
  SM->>API: Level 3 -> KVKK Consent Filtreli JSON + Yakınları Ara + SMS
  Note over API: 30sn yanıt yok
  SM->>API: Level 4 -> 112 Yönlendirme/E112 + Canlı Konum + 30sn Özet
```

### 2.2 Alarm Durum Makinesi (State Diagram)

```mermaid
stateDiagram-v2
  [*] --> Idle
  Idle --> Level1CheckIn: score >= 0.55
  Level1CheckIn --> Idle: Kullanıcı "İyiyim" (45sn cooldown)
  Level1CheckIn --> Level2GentleAlert: 15sn (veya >=0.90 ise 5sn) yanıt yok
  Level2GentleAlert --> Idle: Kullanıcı "İyiyim"
  Level2GentleAlert --> Level3ContactAlert: 20sn yanıt yok
  Idle --> Level3ContactAlert: Manuel Tek Tuş SOS
  Level3ContactAlert --> Level4Emergency: 30sn onay yok
  Level3ContactAlert --> Idle: Bakım veren / Kullanıcı iptali
  Level4Emergency --> Idle: Acil durum sonlandırıldı
```

---

## 3. Gerçek Zamanlı Çalışma, Performans ve Pil Optimizasyonları

1. **VAD Gating (Silero VAD → Whisper):** Whisper yalnızca `speechProbability >= 0.55` olduğunda tetiklenir. Sessiz ortamlarda ASR CPU kullanımı **%0**, ortalama pil tasarrufu **~%70–75** düzeyindedir.
2. **İki Aşamalı IMU Örnekleme:** Normal durumda ivmeölçer **25 Hz** düşük güç modunda çalışır; serbest düşme (`< 5.5 m/s²`) veya ani darbe algılandığında 10 saniyeliğine **50 Hz** yüksek çözünürlüğe çıkar.
3. **Gece Modu & Doze Uyumu:** Android'de `ForegroundService` (`PARTIAL_WAKE_LOCK` olmadan sensör batching), iOS'ta `HKWorkoutSession` / `BGProcessingTask` + CoreMotion batching kullanılır.
4. **Bellek Güvenliği:** Ses ring buffer sabit **3 saniye (96 KB)** boyutundadır; GC baskısını azaltmak için önceden ayrılmış `Float32List` pencereleri kullanılır.

---

## 4. Güvenlik Mimarisi

- **Transport & Auth:** TLS 1.3 (certificate pinning opsiyonel), kısa ömürlü JWT Access Token (15 dk) + Refresh Token rotasyonu + OAuth2 (Google/Apple Sign-In).
- **Veri Şifreleme:** Acil durum kartı (kan grubu, alerji, sakinleştirme talimatları) istemci tarafında **AES-256-GCM** ile şifrelenip `emergency_card_enc` (`BYTEA`) alanında saklanır.
- **Yetkilendirme (RBAC + Caregiver Link):** Bir bakım veren yalnızca `caregiver_links` tablosunda onaylı olduğu `protected_user_id` verisine erişebilir; tüm erişimler `audit_logs` tablosuna yazılır.
- **Sıfır Medya Saklama:** Ham ses, ham kamera görüntüsü ve tam konuşma dökümleri asla diske yazılmaz, sunucuya gönderilmez.
