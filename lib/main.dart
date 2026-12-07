import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'core/data.dart';
import 'core/ui.dart';
import 'environment.dart';
import 'room_showcase.dart';

const brand = Brand(
  'Habitat',
  'Rooms, sensors and environmental readings.',
  'Environment console',
  Icons.home_work_outlined,
  Color(0xff45604c),
  Color(0xfff2f0e7),
  Color(0xff25352b),
  Color(0xffb7d5b6),
  sidebar: Color(0xff26392f),
  surface: Color(0xfffaf9f3),
  darkSurface: Color(0xff222e28),
  darkPaper: Color(0xff19241f),
  darkInk: Color(0xffecf3e9),
  fontFamily: null,
);

typedef _RuleAlert = ({Record rule, Record device});

const _metrics = {
  'temp': (label: 'Temperature', unit: '°C'),
  'humidity': (label: 'Humidity', unit: '%'),
  'co2': (label: 'CO₂', unit: ' ppm'),
  'watts': (label: 'Power', unit: ' W'),
};

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(habitatApp(LocalData('habitat.v1', habitatSeed)));
}

Widget habitatApp(LocalData data) => PortfolioApp(
  brand: brand,
  data: data,
  destinations: const [
    Destination('Overview', Icons.grid_view_rounded),
    Destination('Rooms', Icons.meeting_room_outlined),
    Destination('Devices', Icons.sensors_outlined),
    Destination('Rules', Icons.bolt_outlined),
  ],
  buildPage: (context, tab, go) => Habitat(data, tab, go),
);

class Habitat extends StatefulWidget {
  const Habitat(this.data, this.tab, this.go, {super.key});
  final LocalData data;
  final int tab;
  final ValueChanged<int> go;

  @override
  State<Habitat> createState() => _HabitatState();
}

class _HabitatState extends State<Habitat> {
  static const _roomSelection = 'habitat.overview.room';
  String? selectedRoom;
  String? selectedTopic;
  String metric = 'temp';
  bool busy = false;
  Timer? timer;

  LocalData get data => widget.data;
  List<Record> get rooms => data.rows('rooms');
  List<Record> get devices => data.rows('devices');
  List<Record> get samples => data.rows('samples');
  List<Record> get rules => data.rows('rules');
  bool get live => data.setting('source') == 'mqtt';
  bool get running => timer?.isActive ?? false;
  String get sourceName => live ? 'MQTT bridge' : 'Simulation';
  List<String> get roomNames => rooms.map((room) => s(room, 'title')).toList();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    selectedRoom ??= PageStorage.maybeOf(context)?.readState(
      context,
      identifier: _roomSelection,
    ) as String?;
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tab == 1) return spaces(context);
    final histories = <String, List<Record>>{};
    final source = sourceName;
    for (final sample in samples) {
      if (sample['source'] == source) {
        (histories[s(sample, 'topic')] ??= []).add(sample);
      }
    }
    for (final history in histories.values) {
      history.sort((a, b) => s(a, 'date').compareTo(s(b, 'date')));
    }

    return switch (widget.tab) {
      0 => overview(context, histories),
      2 => inventory(context, histories),
      _ => automations(_ruleAlerts(histories)),
    };
  }

  List<_RuleAlert> _ruleAlerts(Map<String, List<Record>> histories) {
    final activeRules = rules.where((rule) => rule['enabled'] == 'Enabled');
    final alerts = <_RuleAlert>[];
    for (final device in devices) {
      final current = histories[s(device, 'topic')]?.lastOrNull;
      if (current == null) continue;
      for (final rule in activeRules) {
        if (ruleMatches(rule, current, device)) {
          alerts.add((rule: rule, device: device));
        }
      }
    }
    return alerts;
  }

  void selectRoom(String id) {
    if (id == selectedRoom) return;
    setState(() {
      selectedRoom = id;
      selectedTopic = null;
    });
    PageStorage.maybeOf(context)?.writeState(
      context,
      id,
      identifier: _roomSelection,
    );
  }

  Widget overview(
    BuildContext context,
    Map<String, List<Record>> histories,
  ) {
    final spaces = rooms;
    final active = spaces.where((room) => room['id'] == selectedRoom).firstOrNull
        ?? spaces.firstOrNull;
    final roomDevices = active == null
        ? <Record>[]
        : devices.where((device) => device['room'] == active['title']).toList();
    final device = roomDevices
            .where((entry) => entry['topic'] == selectedTopic)
            .firstOrNull ??
        roomDevices.firstOrNull;
    final history = histories[device?['topic']] ?? const <Record>[];
    final current = history.lastOrNull;
    final recent = history.skip(math.max(0, history.length - 24));
    final dates = <String>[];
    final values = <double>[];
    for (final sample in recent) {
      final value = _measurement(sample, device, metric);
      if (value != null) {
        dates.add(_timestamp(sample));
        values.add(value);
      }
    }

    final temp = _measurement(current, device, 'temp');
    final humidity = _measurement(current, device, 'humidity');
    final reading = active == null
        ? null
        : SpaceReading(
            room: active,
            temperature: temp,
            humidity: humidity,
            comfort: temp == null || humidity == null
                ? null
                : conditionScore(temp, humidity),
            status: _readingStatus(current, device),
          );
    final alertsEnabled = data.setting('alerts', 'yes') == 'yes';
    final alerts = alertsEnabled ? _ruleAlerts(histories) : const <_RuleAlert>[];
    final roomMap = _RoomDirectory(
      rooms: spaces,
      selected: active?['id'],
      onSelect: selectRoom,
    );
    final chart = _historyView(
      context,
      active,
      roomDevices,
      device,
      current,
      dates,
      values,
      alertsEnabled,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageTitle(
          'INDOOR CONDITIONS',
          data.setting('name', 'Oak House'),
          'Explore rooms and their most recent sensor readings.',
        ),
        gap,
        _sourceControls(),
        gap,
        RoomShowcase(
          rooms: spaces,
          reading: reading,
          onSelect: selectRoom,
          onRegister: () => widget.go(1),
        ),
        if (active != null) ...[
          const SizedBox(height: 28),
          ResponsiveColumns(
            roomMap,
            chart,
            left: 3,
            right: 5,
            breakpoint: 760,
          ),
        ],
        if (alerts.isNotEmpty) ...[
          const SizedBox(height: 28),
          _activeAlerts(context, alerts),
        ],
      ],
    );
  }

  Widget _sourceControls() => Wrap(
    spacing: 9,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      ChoiceChip(
        label: const Text('Simulation'),
        selected: !live,
        onSelected: busy ? null : (_) => source(false),
      ),
      ChoiceChip(
        label: const Text('MQTT snapshots'),
        selected: live,
        onSelected: busy ? null : (_) => source(true),
      ),
      if (live)
        OutlinedButton.icon(
          onPressed: busy ? null : () => fetch(context),
          icon: const Icon(Icons.sync_rounded),
          label: Text(busy ? 'Working…' : 'Fetch snapshot'),
        )
      else ...[
        OutlinedButton.icon(
          onPressed: busy ? null : generate,
          icon: const Icon(Icons.add_chart_rounded),
          label: const Text('Next sample'),
        ),
        TextButton.icon(
          onPressed: toggleTimer,
          icon: Icon(running ? Icons.pause_rounded : Icons.play_arrow_rounded),
          label: Text(running ? 'Pause sampling' : 'Auto sample'),
        ),
      ],
    ],
  );

  Widget _historyView(
    BuildContext context,
    Record? room,
    List<Record> roomDevices,
    Record? device,
    Record? current,
    List<String> dates,
    List<double> values,
    bool alertsEnabled,
  ) {
    final tone = _metrics[metric]!;
    final co2 = _measurement(current, device, 'co2');
    final watts = _measurement(current, device, 'watts');
    final theme = Theme.of(context);
    final description = device == null
        ? 'Register a device in this room to see its readings.'
        : '${s(device, 'title')} · $sourceName';
    return Panel(
      radius: 10,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle('Sensor history', description: description),
          if (roomDevices.length > 1) ...[
            gap,
            DropdownButtonFormField<String>(
              key: ValueKey(room?['id']),
              isExpanded: true,
              initialValue: device?['topic'],
              decoration: const InputDecoration(labelText: 'Room device'),
              items: [
                for (final item in roomDevices)
                  DropdownMenuItem(
                    value: s(item, 'topic'),
                    child: Text(
                      s(item, 'title'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => selectedTopic = value),
            ),
          ],
          gap,
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              for (final entry in _metrics.entries)
                ChoiceChip(
                  label: Text(entry.value.label),
                  selected: metric == entry.key,
                  onSelected: (_) => setState(() => metric = entry.key),
                ),
            ],
          ),
          smallGap,
          if (values.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Text(
                device == null
                    ? 'This room has no registered device.'
                    : 'No ${tone.label.toLowerCase()} readings in the latest samples.',
                style: TextStyle(color: muted(context)),
              ),
            )
          else
            Trend(
              values,
              key: ValueKey((device?['topic'], metric, live)),
              color: metric == 'humidity'
                  ? (theme.brightness == Brightness.dark
                        ? const Color(0xff93cad1)
                        : const Color(0xff386772))
                  : accent(context),
              label: tone.label,
              suffix: tone.unit,
              pointLabels: dates,
              height: 145,
            ),
          if (co2 != null || watts != null || (alertsEnabled && unusual(values)))
            const Divider(height: 24),
          if (co2 != null || watts != null)
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                if (co2 != null) Text('CO₂ ${co2.toStringAsFixed(0)} ppm'),
                if (watts != null) Text('Power ${watts.toStringAsFixed(0)} W'),
              ],
            ),
          if (alertsEnabled && unusual(values))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Tag(
                  'Latest reading differs from its recent baseline',
                  color: _terracotta(context),
                  icon: Icons.warning_amber_rounded,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _activeAlerts(BuildContext context, List<_RuleAlert> alerts) => Panel(
    radius: 10,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle('Active rule alerts', description: sourceName),
        smallGap,
        for (final (index, alert) in alerts.indexed) ...[
          if (index > 0) const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.warning_amber_rounded,
              color: _terracotta(context),
            ),
            title: Text(s(alert.rule, 'title')),
            subtitle: Text(
              '${s(alert.rule, 'room')} · ${s(alert.device, 'title')}',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => widget.go(3),
          ),
        ],
      ],
    ),
  );

  Future<void> source(bool newValue) async {
    if (busy || newValue == live) return;
    timer?.cancel();
    setState(() => busy = true);
    try {
      await perform(
        context,
        () => data.set('source', newValue ? 'mqtt' : 'simulation'),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void toggleTimer() {
    if (live) return;
    setState(() {
      if (running) {
        timer?.cancel();
      } else {
        timer = Timer.periodic(const Duration(seconds: 4), (_) => generate());
      }
    });
  }

  Future<void> generate() async {
    if (busy || live) return;
    setState(() => busy = true);
    final now = DateTime.now().toUtc();
    final count = samples.length;
    try {
      await perform(
        context,
        () => data.putAll('samples', [
          for (final (i, device) in devices.indexed)
            {
              'id': 'sim-${s(device, 'id')}-${now.microsecondsSinceEpoch}',
              'topic': s(device, 'topic'),
              'source': 'Simulation',
              'ok': count % 13 == 0 && i == 1 ? 'no' : 'yes',
              'date': now.toIso8601String(),
              'temp':
                  (21.5 + i * .62 + 1.6 * math.sin(count * .32 + i))
                      .toStringAsFixed(2),
              'humidity':
                  (47 + i * 1.4 + 5 * math.cos(count * .22 + i))
                      .toStringAsFixed(2),
              if (i == 0) 'co2': '${540 + count % 210}',
              if (i == 2) 'watts': '${55 + count % 110}',
            },
        ]),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> fetch(BuildContext context) async {
    final result = await editFields(
      context,
      'Get MQTT bridge snapshot',
      const [
        Field('url', 'Snapshot URL'),
        Field('token', 'Bridge access token', obscure: true),
      ],
      {'url': data.setting('bridge', 'http://127.0.0.1:8765/snapshot')},
      'Fetch snapshot',
    );
    if (result == null || !mounted || !context.mounted || busy || !live) return;
    setState(() => busy = true);
    try {
      await perform(context, () async {
        final uri = Uri.tryParse(s(result, 'url'));
        if (uri == null ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty ||
            uri.hasFragment ||
            !(uri.scheme == 'https' ||
                (uri.scheme == 'http' &&
                    ['localhost', '127.0.0.1', '::1'].contains(uri.host)))) {
          throw const FormatException(
            'Use an HTTPS address or an HTTP loopback address.',
          );
        }
        final client = http.Client();
        try {
          final request = http.Request('GET', uri)..followRedirects = false;
          request.headers['Authorization'] = 'Bearer ${s(result, 'token')}';
          final response = await client
              .send(request)
              .timeout(const Duration(seconds: 8));
          if (response.statusCode != 200) {
            throw FormatException(
              'Bridge returned HTTP ${response.statusCode}.',
            );
          }
          final contents = await response.stream
              .timeout(const Duration(seconds: 8))
              .fold<List<int>>([], (bytes, chunk) {
                if (bytes.length + chunk.length > 500000) {
                  throw const FormatException('Snapshot is too large.');
                }
                return bytes..addAll(chunk);
              });
          final parsed = decodeSnapshot(utf8.decode(contents));
          if (parsed.isEmpty) {
            throw const FormatException(
              'The bridge has no recent measurements.',
            );
          }
          await data.putAll('samples', parsed);
          await data.set('bridge', uri.toString());
        } finally {
          client.close();
        }
      }, success: 'Bridge snapshot recorded. Match devices by MQTT topic.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget spaces(BuildContext context) {
    final registered = rooms;
    final levels = {for (final room in registered) s(room, 'floor')};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageTitle(
          'SPACE REGISTRY',
          'Rooms',
          'Group spaces by level and assign devices to them.',
          action: OutlinedButton.icon(
            onPressed: () => widget.go(0),
            icon: const Icon(Icons.view_carousel_outlined),
            label: const Text('Room slideshow'),
          ),
        ),
        gap,
        _RegistrySummary([
          ('Rooms', '${registered.length}'),
          ('Levels', '${levels.length}'),
          ('Assigned devices', '${devices.length}'),
        ]),
        gap,
        CollectionView(
          data: data,
          table: 'rooms',
          singular: 'room',
          filter: 'floor',
          icon: Icons.meeting_room_outlined,
          initial: const {'floor': 'Ground floor'},
          canDelete: false,
          flat: true,
          fields: const [
            Field('title', 'Room name'),
            Field('floor', 'Level'),
            Field('notes', 'Room notes', optional: true, lines: 3),
          ],
          subtitle: (room) => [
            s(room, 'floor'),
            s(room, 'notes'),
          ].where((part) => part.isNotEmpty).join(' · '),
          onSave: saveRoom,
        ),
      ],
    );
  }

  Future<void> saveRoom(Record entry) => data.putTables((read) {
    final rooms = read('rooms');
    final title = s(entry, 'title');
    final old = rooms.where((room) => room['id'] == entry['id']).firstOrNull;
    if (rooms.any(
      (room) =>
          room['id'] != entry['id'] &&
          s(room, 'title').toLowerCase() == title.toLowerCase(),
    )) {
      throw const FormatException('A room with this name already exists.');
    }
    return {
      'rooms': [entry],
      if (old != null && old['title'] != title)
        for (final table in ['devices', 'rules'])
          table: [
            for (final item in read(table))
              if (item['room'] == old['title']) {...item, 'room': title},
          ],
    };
  });

  Widget inventory(
    BuildContext context,
    Map<String, List<Record>> histories,
  ) {
    final registered = devices;
    final received = registered.where(
      (device) => histories.containsKey(s(device, 'topic')),
    ).length;
    final stale = live
        ? registered.where((device) {
            final reading = histories[s(device, 'topic')]?.lastOrNull;
            return reading != null && _isStale(reading);
          }).length
        : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageTitle(
          'SENSOR REGISTRY',
          'Devices & calibration',
          'Manage MQTT topics and adjust temperature and humidity offsets.',
          action: OutlinedButton.icon(
            onPressed: () => exportText(
              context,
              'habitat-history.json',
              data.export('samples'),
            ),
            icon: const Icon(Icons.download_rounded),
            label: const Text('Export readings'),
          ),
        ),
        gap,
        _RegistrySummary([
          ('Registered devices', '${registered.length}'),
          (live ? 'With snapshots' : 'With simulated samples', '$received'),
          (
            live ? 'Stale snapshots' : 'Awaiting samples',
            live ? '$stale' : '${registered.length - received}',
          ),
        ]),
        gap,
        CollectionView(
          data: data,
          table: 'devices',
          singular: 'device',
          filter: 'room',
          icon: Icons.sensors_outlined,
          flat: true,
          initial: {
            'tempOffset': '0',
            'humidityOffset': '0',
            'room': roomNames.firstOrNull ?? '',
          },
          fields: [
            const Field('title', 'Display name'),
            Field('room', 'Room', options: roomNames),
            const Field('topic', 'MQTT topic', hint: 'habitat/living'),
            const Field(
              'tempOffset',
              'Temperature offset (°C)',
              number: true,
              min: -20,
              max: 20,
            ),
            const Field(
              'humidityOffset',
              'Humidity offset (%)',
              number: true,
              min: -50,
              max: 50,
            ),
          ],
          subtitle: (device) => '${s(device, 'room')} · ${s(device, 'topic')}',
          badge: (device) => _deviceStatus(
            histories[s(device, 'topic')] ?? const [],
          ),
          onSave: (entry) => data.putTables((read) {
            if (!read('rooms').any((room) => room['title'] == entry['room'])) {
              throw const FormatException(
                'Register the room before adding a device.',
              );
            }
            if (!RegExp(r'^habitat/[a-zA-Z0-9_-]{1,60}$')
                .hasMatch(s(entry, 'topic'))) {
              throw const FormatException('Use a topic such as habitat/studio.');
            }
            if (read('devices').any(
              (device) =>
                  device['id'] != entry['id'] &&
                  device['topic'] == entry['topic'],
            )) {
              throw const FormatException('A device already uses this topic.');
            }
            return {'devices': [entry]};
          }),
        ),
      ],
    );
  }

  String _deviceStatus(List<Record> recent) {
    if (recent.isEmpty) return 'Awaiting data';
    if (live && _isStale(recent.last)) return 'Stale snapshot';
    final validCount = recent.where((reading) => reading['ok'] == 'yes').length;
    final reliability = 100 * validCount / recent.length;
    return '${reliability.toStringAsFixed(0)}% valid · ${recent.length} readings';
  }

  Widget automations(List<_RuleAlert> alerts) {
    final configured = rules;
    final enabled = configured.where((rule) => rule['enabled'] == 'Enabled');
    final matched = {for (final alert in alerts) alert.rule['id']};
    final summary = _RegistrySummary([
      ('Enabled rules', '${enabled.length}'),
      ('Paused rules', '${configured.length - enabled.length}'),
      ('Matching rules · $sourceName', '${matched.length}'),
    ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageTitle(
          'LOCAL AUTOMATION',
          'Threshold rules',
          'Set temperature, humidity, CO₂ or power limits for in-app alerts.',
        ),
        gap,
        summary,
        gap,
        CollectionView(
          data: data,
          table: 'rules',
          singular: 'rule',
          filter: 'room',
          icon: Icons.bolt_outlined,
          flat: true,
          initial: {'room': roomNames.firstOrNull ?? ''},
          fields: [
            const Field('title', 'Rule name'),
            Field('room', 'Room', options: roomNames),
            const Field(
              'metric',
              'Measurement',
              options: ['Temperature', 'Humidity', 'CO₂', 'Power'],
            ),
            const Field('direction', 'Trigger', options: ['Above', 'Below']),
            const Field(
              'threshold',
              'Threshold',
              number: true,
              min: -100,
              max: 1000000,
            ),
            const Field('enabled', 'Status', options: ['Enabled', 'Paused']),
          ],
          subtitle: (rule) =>
              '${s(rule, 'room')} · ${s(rule, 'metric')} '
              '${s(rule, 'direction').toLowerCase()} ${s(rule, 'threshold')}',
          badge: (rule) => matched.contains(rule['id'])
              ? 'Threshold matched'
              : s(rule, 'enabled'),
          quickAction: (rule) {
            final pause = rule['enabled'] == 'Enabled';
            return (
              label: pause ? 'Pause rule' : 'Enable rule',
              run: () => data.putTables((read) {
                final current = read('rules')
                    .where((entry) => entry['id'] == rule['id'])
                    .firstOrNull;
                if (current == null) {
                  throw const FormatException('This rule was removed.');
                }
                return {
                  'rules': [
                    {...current, 'enabled': pause ? 'Paused' : 'Enabled'},
                  ],
                };
              }),
            );
          },
          onSave: (entry) => data.putTables((read) {
            if (!read('rooms').any((room) => room['title'] == entry['room'])) {
              throw const FormatException(
                'Register the room before adding a rule.',
              );
            }
            return {'rules': [entry]};
          }),
        ),
      ],
    );
  }

  String _readingStatus(Record? current, Record? device) {
    if (device == null) return '$sourceName · No registered device';
    if (current == null) return '$sourceName · Awaiting a reading';
    if (live && _isStale(current)) {
      return 'Stale MQTT snapshot · ${_timestamp(current)}';
    }
    if (current['ok'] == 'no') {
      return '$sourceName · Flagged reading · ${_timestamp(current)}';
    }
    return '$sourceName · ${_timestamp(current)}';
  }
}

double? _measurement(Record? reading, Record? device, String metric) {
  if (reading == null || !reading.containsKey(metric)) return null;
  final value = corrected(reading, device, metric);
  return value.isFinite ? value : null;
}

bool _isStale(Record reading) {
  final date = DateTime.tryParse(s(reading, 'date'));
  return date == null ||
      DateTime.now().toUtc().difference(date) > const Duration(minutes: 5);
}

String _timestamp(Record reading) {
  final date = DateTime.tryParse(s(reading, 'date'))?.toUtc();
  if (date == null) return 'Time unavailable';
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${twoDigits(date.month)}-${twoDigits(date.day)} '
      '${twoDigits(date.hour)}:${twoDigits(date.minute)} UTC';
}

Color _terracotta(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xffecab8e)
        : const Color(0xff9a4f38);

class _RegistrySummary extends StatelessWidget {
  const _RegistrySummary(this.items);
  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: colors.outlineVariant),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Wrap(
          spacing: 26,
          runSpacing: 12,
          children: [
            for (final (label, value) in items)
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 105),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(value, style: Theme.of(context).textTheme.headlineSmall),
                    Text(label, style: TextStyle(color: muted(context))),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RoomDirectory extends StatelessWidget {
  const _RoomDirectory({
    required this.rooms,
    required this.selected,
    required this.onSelect,
  });

  final List<Record> rooms;
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<Record>>{};
    final tone = accent(context);
    final colors = Theme.of(context).colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    for (final room in rooms) {
      final level = s(room, 'floor');
      (groups[level.isEmpty ? 'Unassigned level' : level] ??= []).add(room);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Rooms by level'),
        gap,
        for (final group in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Text(
              group.key,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 263 &&
                      MediaQuery.textScalerOf(context).scale(14) < 21
                  ? 2
                  : 1;
              final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final room in group.value)
                    SizedBox(
                      width: width,
                      child: Semantics(
                        selected: room['id'] == selected,
                        button: true,
                        child: AnimatedContainer(
                          duration: duration,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: room['id'] == selected
                                  ? tone
                                  : colors.outlineVariant,
                            ),
                            color: room['id'] == selected
                                ? Color.alphaBlend(
                                    tone.withValues(alpha: .13),
                                    colors.surface,
                                  )
                                : colors.surface,
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => onSelect(s(room, 'id')),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 76),
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        room['id'] == selected
                                            ? Icons.radio_button_checked_rounded
                                            : Icons.room_preferences_outlined,
                                        size: 17,
                                        color: room['id'] == selected
                                            ? tone
                                            : muted(context),
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        s(room, 'title'),
                                        style: TextStyle(
                                          fontWeight: room['id'] == selected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          gap,
        ],
      ],
    );
  }
}
