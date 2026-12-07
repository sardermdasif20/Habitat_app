# Habitat

Habitat monitors indoor comfort and device health for a home, studio or lab. The sample floor plan lets you explore the application without a physical sensor.

## Quick start

Run `flutter pub get` and `flutter run -d chrome --no-web-resources-cdn`. Select a room to inspect temperature, humidity, optional air-quality and power measurements, and history. Generate a single sample or start **Auto sample**. Register devices by topic, enter calibration offsets, and add threshold rules. The rules display in-app alerts for the selected data source.

## Optional MQTT setup

1. Start a broker you administer, with a publisher account limited to `habitat/+` as appropriate.
2. In `backend/`, run `npm ci`. Set `HABITAT_BROKER_URL`, a random `HABITAT_TOKEN` of at least 24 characters, and broker username/password if required. Set `HABITAT_ORIGIN` to the browser’s exact origin. Its default is `http://localhost:8074`.
3. Run `npm start` in `backend/`. For a localhost browser demo on that origin, run `flutter run -d chrome --web-port 8074 --no-web-resources-cdn` from the app directory. Enter `http://127.0.0.1:8765/snapshot` and the token in **MQTT snapshots**. The bridge accepts connections on loopback.
4. Publish `{"temp":22.4,"humidity":47.3}` to a matching topic such as `habitat/living`. Optional numeric `co2` and `watts` values use ppm and watts. The bridge timestamps new messages, skips retained messages and excludes readings older than five minutes. Register the topic in **Devices** and fetch a snapshot.

The browser requires an authorized exact origin. The app also accepts HTTPS snapshot endpoints for trusted reverse proxies on another host. The token is entered for the current fetch. Use MQTT over TLS where appropriate. The sample firmware uses ordinary TCP for a trusted private test LAN.

## ESP32

Install Arduino’s ESP32 board support, PubSubClient, and Adafruit DHT libraries. The sketch expects a DHT22 data line on GPIO 4, power at 3.3 V, common ground and the sensor-appropriate pull-up. Copy the example header to `device_config.h`, add your local Wi-Fi and broker settings, then compile and flash **HabitatSensor**. Keep the populated header out of source control. The sketch publishes approximately every 15 seconds.

## Implementation

`lib/environment.dart` implements schema checks, calibration, comfort scoring, outlier detection and rules. `lib/main.dart` implements the room plan and data source switch. Local snapshots contain `rooms`, `devices`, `samples`, `rules` and `settings`. Sample and MQTT data remain distinguishable in reports. DM Sans is bundled.

Run `flutter analyze`, `flutter test`, and `npm test` in the bridge folder. Remote deployments, physical actuators, native background monitoring and notification delivery are outside the current app. Future work could add broker subscriptions in the app, collection retention, and per-sensor device health.

**Subjects applied** · IoT, Electronics, Embedded Systems, Signals and Systems, Digital Signal Processing.

