import { createServer } from 'node:http';
import { timingSafeEqual } from 'node:crypto';
import { pathToFileURL } from 'node:url';

const readingLifetime = 300_000;
const readingLimit = 100;

export function decodeReading(topic, payload, time = new Date()) {
  if (!/^habitat\/[a-zA-Z0-9_-]{1,60}$/.test(topic) || payload.length > 4096) return null;
  let input;
  try { input = JSON.parse(payload.toString()); } catch { return null; }
  if (!input || typeof input !== 'object') return null;
  const limits = {temp: [-100, 150], humidity: [0, 100], co2: [0, 1000000], watts: [0, 1000000]};
  const sample = {topic, time: time.toISOString()};
  for (const [field, [low, high]] of Object.entries(limits)) {
    const value = input[field];
    if (value == null && ['co2', 'watts'].includes(field)) continue;
    if (typeof value !== 'number' || !Number.isFinite(value) || value < low || value > high) return null;
    sample[field] = value;
  }
  return sample;
}

export function storeReading(readings, reading, now = Date.now()) {
  if (!readings.has(reading.topic) && readings.size >= readingLimit) {
    for (const [topic, sample] of readings) {
      if (now - Date.parse(sample.time) >= readingLifetime) readings.delete(topic);
    }
    if (readings.size >= readingLimit) return;
  }
  readings.set(reading.topic, reading);
}

export function snapshotHandler(readings, {token, origin, now = Date.now}) {
  const expected = Buffer.from('Bearer ' + token);
  return (req, res) => {
    res.setHeader('Cache-Control', 'no-store');
    if (req.headers.origin && req.headers.origin !== origin) {
      res.writeHead(403).end(); return;
    }
    if (req.url !== '/snapshot') { res.writeHead(404).end(); return; }
    if (req.headers.origin) res.setHeader('Access-Control-Allow-Origin', origin);
    res.setHeader('Vary', 'Origin');
    if (req.method === 'OPTIONS') {
      res.setHeader('Access-Control-Allow-Methods', 'GET');
      res.setHeader('Access-Control-Allow-Headers', 'Authorization');
      res.writeHead(204).end(); return;
    }
    if (req.method !== 'GET') { res.writeHead(405).end(); return; }
    const supplied = Buffer.from(req.headers.authorization ?? '');
    if (supplied.length !== expected.length || !timingSafeEqual(supplied, expected)) {
      res.writeHead(401).end(); return;
    }
    const time = now();
    const samples = [...readings.values()].filter(r => time - Date.parse(r.time) < readingLifetime);
    res.writeHead(200, {'Content-Type': 'application/json; charset=utf-8'});
    res.end(JSON.stringify({version: 1, samples}));
  };
}

async function start() {
  const {HABITAT_BROKER_URL, HABITAT_TOKEN, HABITAT_ORIGIN='http://localhost:8074',
    HABITAT_MQTT_USERNAME, HABITAT_MQTT_PASSWORD} = process.env;
  if (!HABITAT_BROKER_URL || !HABITAT_TOKEN || HABITAT_TOKEN.length < 24) {
    throw new Error('Set HABITAT_BROKER_URL and a random HABITAT_TOKEN of at least 24 characters.');
  }
  const broker = new URL(HABITAT_BROKER_URL);
  if (!['mqtt:', 'mqtts:'].includes(broker.protocol)) throw new Error('Use an mqtt:// or mqtts:// broker.');
  const readings = new Map();
  const { connect } = await import('mqtt');
  const client = connect(broker.href, {
    username: HABITAT_MQTT_USERNAME, password: HABITAT_MQTT_PASSWORD,
    reconnectPeriod: 3000, clean: true,
  });
  client.on('connect', () => client.subscribe('habitat/+', {qos: 0}, error => {
    if (error) console.error('Could not subscribe to sensor topics.');
  }));
  client.on('error', () => console.error('Broker connection error.'));
  client.on('message', (topic, payload, packet) => {
    if (packet.retain) return;
    const reading = decodeReading(topic, payload);
    if (!reading) return;
    storeReading(readings, reading);
  });
  const server = createServer(snapshotHandler(readings, {token: HABITAT_TOKEN, origin: HABITAT_ORIGIN}));
  server.listen(8765, '127.0.0.1', () => console.log('Habitat bridge listening at http://127.0.0.1:8765/snapshot'));
  for (const event of ['SIGINT', 'SIGTERM']) process.on(event, () => {
    client.end(true);
    server.close();
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) start();

