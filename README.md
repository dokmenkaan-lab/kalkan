# Kalkan — AI-Powered, Neurodivergent-Safe Emergency Detection System

**Kalkan** is an edge-first emergency detection and graduated alerting system designed for autistic individuals, people with Down syndrome, intellectual disabilities, non-verbal individuals, epilepsy, dementia/Alzheimer's, and elderly people living alone.

- **Privacy-by-Design (KVKK & GDPR):** Audio and motion are processed **on-device in volatile RAM** (3-second ring buffer). Raw audio, video, and full transcripts are never written to disk or sent to the cloud.
- **False-Alarm Reduction:** Multi-sensor Noisy-OR Bayesian fusion (`RiskFusionEngine`) requires cross-modal corroboration (microphone + IMU/watch) before escalating, with neurodivergent vocalization baseline tuning (`sensoryVocalizationDiscount`).
- **Graduated 4-Level Escalation:**
  1. **Level 1:** Soft visual check-in (*"Kötü durumda mısın?"*) — waits 15s (5s for severe `>= 90%` events)
  2. **Level 2:** Gentle vibration + calm voice (*"İyiysen iptal et"*) — waits 20s
  3. **Level 3:** Call & SMS trusted contacts with GPS + battery + risk summary — waits 30s
  4. **Level 4:** 112 / E112 emergency guidance, live location & 30-second non-identifying event summary

---

## Repository Structure

```text
kalkan/
├── packages/kalkan_core/   # Pure Dart safety-critical core (fusion, state machine, detectors, privacy filter)
├── server/                 # NestJS API, Socket.IO gateway, PostgreSQL 16 schema, Redis, Mosquitto MQTT, Docker
├── mobile/                 # Flutter app (Clean Architecture + MVVM), Edge AI pipeline, Android/iOS native bridges
├── docs/                   # System architecture, UML diagrams, clinical psychology, FMEA & roadmap
└── .github/workflows/ci.yml
```

---

## Prerequisites

Install the following tools for the components you want to run locally:

| Component | Required Tools |
| :--- | :--- |
| **Core (`packages/kalkan_core`)** | Dart SDK `>=3.3.0 <4.0.0` |
| **Backend (`server/`)** | Node.js `22+` & npm, **or** Docker + Docker Compose |
| **Mobile (`mobile/`)** | Flutter SDK (stable, Dart `>=3.3.0`), Android Studio / Xcode (for device builds) |

---

## 1. Run Core Package Tests (`packages/kalkan_core`)

The safety-critical fusion engine, 4-level alarm state machine, fall/seizure detector, Turkish/English keyword matcher, and KVKK consent filter have zero Flutter dependencies:

```bash
cd packages/kalkan_core
dart pub get
dart analyze --fatal-infos
dart test
```

---

## 2. Run Backend, Database, Redis & MQTT (`server/`)

### Option A: Full Stack with Docker Compose (Recommended)

This starts **PostgreSQL 16** (auto-initialized with `server/db/init.sql`), **Redis 7**, **Eclipse Mosquitto MQTT**, and the **NestJS API**.

1. Create a `.env` file in `server/` (do not commit it):

```env
POSTGRES_PASSWORD=strong_postgres_password
REDIS_PASSWORD=strong_redis_password
JWT_SECRET=replace_with_256bit_random_secret
CORS_ORIGINS=http://localhost:3001
```

2. Ensure an MQTT config exists at `server/mqtt/mosquitto.conf` (minimal local config):

```conf
listener 1883
allow_anonymous true
```

3. Start all services:

```bash
cd server
docker compose up --build -d
```

Exposed ports:
- **NestJS REST & Socket.IO API:** `http://localhost:3000/api/v1` (WebSocket namespace: `/realtime`)
- **PostgreSQL 16:** `localhost:5432` (DB: `kalkan`, User: `kalkan_app`)
- **Redis 7:** `localhost:6379`
- **MQTT Broker:** `localhost:1883` (TLS: `8883`)

### Option B: Run NestJS Locally (Development + Unit Tests)

```bash
cd server
npm install
npm test          # Run Jest unit tests
npm run build     # Compile TypeScript to dist/
npm run start:dev # Start dev server on port 3000
```

### API & WebSocket Quick Reference

- `POST /api/v1/alerts` — Record an alert event (`x-user-id` header, `CreateAlertDto` JSON body)
- `GET /api/v1/alerts/:protectedUserId` — Fetch alert history
- `PATCH /api/v1/alerts/:protectedUserId/:alertId/ack` — Acknowledge an active alert
- `POST /api/v1/caregiver/protected/:protectedUserId/heartbeat` — Report battery, network, GPS, and last movement
- `GET /api/v1/caregiver/protected/:protectedUserId/dashboard` — Live status + recent alerts for caregivers
- **Socket.IO (`/realtime`):** Join via query `protectedUserId=<id>` or emit `subscribe_user`; listens for `alert_event` and `telemetry_update`.

---

## 3. Run Flutter Mobile App (`mobile/`)

```bash
cd mobile
flutter pub get
flutter analyze
flutter test      # Runs CalmSosScreen widget tests
```

To run on a connected Android/iOS device or emulator:

```bash
flutter run
```

> **Note on On-Device AI Models & Native Services:**
> - `mobile/test/calm_sos_screen_test.dart` runs immediately using deterministic in-memory state.
> - For live microphone inference in `OnDeviceAudioPipeline`, bundle quantized **Silero VAD** (`.onnx`), **YAMNet** (`.tflite`), and **Whisper Tiny/Base** assets and wire concrete implementations of `VadEngine`, `AudioEventClassifier`, and `OnDeviceSpeechRecognizer`.
> - Native background execution and offline SMS / watch bridges are implemented in:
>   - Android: `mobile/android/app/src/main/kotlin/com/kalkan/app/KalkanForegroundService.kt`
>   - iOS / watchOS: `mobile/ios/Runner/KalkanWatchSessionManager.swift`

---

## 4. Documentation

- [System Architecture, UML Diagrams, Security & Battery Optimization](docs/01_SYSTEM_ARCHITECTURE_AND_UML.md)
- [Clinical Psychological Usability, FMEA Risk Analysis, KVKK/GDPR & Roadmap](docs/02_CLINICAL_PSYCHOLOGY_FMEA_PRIVACY_ROADMAP.md)
