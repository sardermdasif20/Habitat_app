import 'dart:convert';
import 'dart:math' as math;

import 'core/data.dart';

Map<String, List<Record>> habitatSeed() {
  final now = DateTime.now().toUtc();
  return {
    'settings': [
      {'name': 'Oak House'},
    ],
    'rooms': [
      {
        'id': 'living',
        'title': 'Living room',
        'floor': 'Ground floor',
        'notes': 'South windows and radiator.',
      },
      {
        'id': 'kitchen',
        'title': 'Kitchen',
        'floor': 'Ground floor',
        'notes': 'Extraction fan above the cooktop.',
      },
      {
        'id': 'work',
        'title': 'Studio',
        'floor': 'Ground floor',
        'notes': 'Desk and electronics bench.',
      },
      {
        'id': 'bed',
        'title': 'Bedroom',
        'floor': 'Ground floor',
        'notes': 'North-facing window.',
      },
    ],
    'devices': [
      {
        'id': 'living-s1',
        'title': 'Living climate',
        'room': 'Living room',
        'topic': 'habitat/living',
        'tempOffset': '0',
        'humidityOffset': '0',
      },
      {
        'id': 'kitchen-s1',
        'title': 'Kitchen climate',
        'room': 'Kitchen',
        'topic': 'habitat/kitchen',
        'tempOffset': '0',
        'humidityOffset': '0',
      },
      {
        'id': 'studio-s1',
        'title': 'Studio climate',
        'room': 'Studio',
        'topic': 'habitat/studio',
        'tempOffset': '0',
        'humidityOffset': '0',
      },
      {
        'id': 'bed-s1',
        'title': 'Bedroom climate',
        'room': 'Bedroom',
        'topic': 'habitat/bed',
        'tempOffset': '0',
        'humidityOffset': '0',
      },
    ],
    'samples': [
      for (final (i, topic) in ['living', 'kitchen', 'studio', 'bed'].indexed)
        for (var sample = 0; sample < 20; sample++)
          {
            'id': 'demo-$i-$sample',
            'topic': 'habitat/$topic',
            'source': 'Simulation',
            'ok': 'yes',
            'date': now
                .subtract(Duration(minutes: (19 - sample) * 15))
                .toIso8601String(),
            'temp': (21.3 + i * .55 + math.sin(sample * .55 + i) * 1.1)
                .toStringAsFixed(2),
            'humidity': (46.3 + i * 1.4 + math.cos(sample * .44 + i) * 4)
                .toStringAsFixed(2),
            if (topic == 'living')
              'co2': (565 + math.sin(sample * .25) * 80 + sample * 3)
                  .toStringAsFixed(0),
            if (topic == 'studio')
              'watts': (77 + math.sin(sample * .2) * 22).toStringAsFixed(0),
          },
    ],
    'rules': [
      {
        'id': 'h1',
        'title': 'Warm kitchen',
        'room': 'Kitchen',
        'metric': 'Temperature',
        'direction': 'Above',
        'threshold': '26',
        'enabled': 'Enabled',
      },
      {
        'id': 'h2',
        'title': 'Dry bedroom',
        'room': 'Bedroom',
        'metric': 'Humidity',
        'direction': 'Below',
        'threshold': '35',
        'enabled': 'Enabled',
      },
    ],
  };
}

double corrected(Record reading, Record? device, String metric) {
  final raw = n(reading, metric);
  return switch (metric) {
    'temp' => raw + (device == null ? 0 : n(device, 'tempOffset')),
    'humidity' => (raw + (device == null ? 0 : n(device, 'humidityOffset')))
        .clamp(0, 100)
        .toDouble(),
    _ => raw,
  };
}

int conditionScore(double celsius, double humidity) {
  final tempPenalty = math.max(0, (22 - celsius).abs() - 2) * 8;
  final humidityPenalty = math.max(0, (50 - humidity).abs() - 10) * 2;
  return (100 - tempPenalty - humidityPenalty).round().clamp(0, 100).toInt();
}

bool unusual(List<double> values) {
  if (values.length < 6) return false;
  final prior = values.take(values.length - 1).toList();
  final mean = prior.reduce((a, b) => a + b) / prior.length;
  final sd = math.sqrt(
    prior.fold<double>(0, (sum, x) => sum + math.pow(x - mean, 2)) /
        prior.length,
  );
  return (values.last - mean).abs() > math.max(.5, 3 * sd);
}

bool ruleMatches(Record rule, Record reading, Record device) {
  if (rule['enabled'] != 'Enabled' || rule['room'] != device['room']) {
    return false;
  }
  final metric = switch (rule['metric']) {
    'Humidity' => 'humidity',
    'CO₂' => 'co2',
    'Power' => 'watts',
    _ => 'temp',
  };
  if (!reading.containsKey(metric)) return false;
  final value = corrected(reading, device, metric),
      threshold = n(rule, 'threshold');
  return rule['direction'] == 'Below' ? value < threshold : value > threshold;
}

List<Record> decodeSnapshot(String text) {
  final root = jsonDecode(text);
  if (root is! Map || root['version'] != 1 || root['samples'] is! List) {
    throw const FormatException('The bridge returned an invalid snapshot.');
  }
  final rows = root['samples'] as List;
  if (rows.length > 100) {
    throw const FormatException('A snapshot may contain up to 100 sensors.');
  }
  final items = <Record>[];
  for (final row in rows) {
    if (row is! Map || row['topic'] is! String || row['time'] is! String) {
      throw const FormatException('A reading is missing topic or time.');
    }
    final topic = row['topic'] as String;
    final date = DateTime.tryParse(row['time'] as String);
    if (date == null ||
        !RegExp(r'^habitat/[a-zA-Z0-9_-]{1,60}$').hasMatch(topic)) {
      throw const FormatException(
        'Check the bridge timestamp and topic format.',
      );
    }
    final sample = {
      'id': 'mqtt-$topic-${date.toUtc().toIso8601String()}',
      'topic': topic,
      'date': date.toUtc().toIso8601String(),
      'source': 'MQTT bridge',
      'ok': 'yes',
    };
    for (final metric in ['temp', 'humidity', 'co2', 'watts']) {
      final value = row[metric];
      if (value == null) continue;
      if (value is! num ||
          !value.isFinite ||
          value < (metric == 'temp' ? -100 : 0) ||
          value >
              (metric == 'humidity'
                  ? 100
                  : metric == 'temp'
                  ? 150
                  : 1000000)) {
        throw const FormatException(
          'The bridge returned a reading outside the accepted range.',
        );
      }
      sample[metric] = '$value';
    }
    if (!sample.containsKey('temp') || !sample.containsKey('humidity')) {
      throw const FormatException(
        'Temperature and humidity are required in each reading.',
      );
    }
    items.add(sample);
  }
  return items;
}
