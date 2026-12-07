#include <WiFi.h>
#include <PubSubClient.h>
#include <DHT.h>
#include "device_config.h"

constexpr int kDhtPin = 4;
constexpr unsigned long kPublishIntervalMs = 15000;
constexpr unsigned long kRetryIntervalMs = 5000;
DHT sensor(kDhtPin, DHT22);
WiFiClient tcp;
PubSubClient mqtt(tcp);

unsigned long lastWifiAttempt = 0;
unsigned long lastMqttAttempt = 0;
unsigned long lastPublish = 0;

void setup() {
  Serial.begin(115200);
  sensor.begin();
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  mqtt.setServer(MQTT_HOST, MQTT_PORT);
  mqtt.setSocketTimeout(3);
  lastWifiAttempt = millis();
}

void loop() {
  const unsigned long now = millis();
  if (WiFi.status() != WL_CONNECTED) {
    if (now - lastWifiAttempt >= kRetryIntervalMs) {
      lastWifiAttempt = now;
      WiFi.reconnect();
    }
    delay(25);
    return;
  }
  if (!mqtt.connected() && (lastMqttAttempt == 0 || now - lastMqttAttempt >= kRetryIntervalMs)) {
    lastMqttAttempt = now;
    mqtt.connect(MQTT_CLIENT_ID, MQTT_USERNAME, MQTT_PASSWORD);
  }
  mqtt.loop();
  if (!mqtt.connected() || now - lastPublish < kPublishIntervalMs) {
    delay(25);
    return;
  }
  lastPublish = now;
  const float humidity = sensor.readHumidity();
  const float temperature = sensor.readTemperature();
  if (isnan(temperature) || isnan(humidity)) {
    Serial.println("DHT22 reading unavailable");
    return;
  }
  char payload[96];
  snprintf(payload, sizeof(payload), "{\"temp\":%.2f,\"humidity\":%.2f}", temperature, humidity);
  if (!mqtt.publish(MQTT_TOPIC, payload, false)) Serial.println("Publish failed");
}

