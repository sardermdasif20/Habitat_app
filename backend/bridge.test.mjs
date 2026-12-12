import test from 'node:test';
import assert from 'node:assert/strict';
import { decodeReading, snapshotHandler, storeReading } from './bridge.mjs';

const now = new Date('2026-10-12T10:00:00Z');
const sample = decodeReading('habitat/living', Buffer.from('{"temp":22,"humidity":48,"co2":630}'), now);

test('validates topic, payload schema and measurement bounds', () => {
  assert.deepEqual(sample, {topic:'habitat/living',time:now.toISOString(),temp:22,humidity:48,co2:630});
  assert.equal(decodeReading('home/living', Buffer.from('{"temp":22,"humidity":48}')), null);
  assert.equal(decodeReading('habitat/living', Buffer.from('{"temp":22,"humidity":101}')), null);
});

test('enforces access token, correct origin, and freshness', () => {
  const handle = snapshotHandler(new Map([['room',sample]]), {
    token:'test-token', origin:'http://localhost:8074', now:()=>now.valueOf()+50,
  });
  function run(headers) {
    const result={};
    const response={
      setHeader(){},
      writeHead(code){result.status=code;return this;},
      end(text){result.body=text;return this;},
    };
    handle({headers,url:'/snapshot',method:'GET'},response);
    return result;
  }
  assert.equal(run({origin:'http://other.example'}).status,403);
  assert.equal(run({authorization:'Bearer wrong-token'}).status,401);
  assert.deepEqual(JSON.parse(run({authorization:'Bearer test-token',origin:'http://localhost:8074'}).body).samples,[sample]);
});

test('allows new sensors when expired readings fill the cache', () => {
  const readings = new Map();
  for (let index = 0; index < 100; index++) {
    const topic = 'habitat/room-' + index;
    storeReading(readings, {...sample, topic}, now.valueOf());
  }

  const replacement = {...sample, time: new Date(now.valueOf() + 300_000).toISOString()};
  storeReading(readings, replacement, now.valueOf() + 299_999);
  assert.equal(readings.size, 100);
  assert.equal(readings.has(replacement.topic), false);

  storeReading(readings, replacement, now.valueOf() + 300_000);
  assert.deepEqual([...readings.values()], [replacement]);
});

