import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data.dart';
import 'io.dart';

const gap = SizedBox(height: 18);
const smallGap = SizedBox(height: 8);
Color muted(BuildContext context) =>
    Theme.of(context).colorScheme.onSurface.withValues(alpha: .67);
Color accent(BuildContext context) => Theme.of(context).colorScheme.primary;

class Brand {
  const Brand(
    this.name,
    this.tagline,
    this.workspace,
    this.icon,
    this.primary,
    this.paper,
    this.ink,
    this.darkAccent, {
    this.darkFirst = false,
    this.serif = false,
    this.sidebar,
    this.surface = Colors.white,
    this.darkSurface = const Color(0xff151e2b),
    this.darkPaper = const Color(0xff0d1520),
    this.darkInk = const Color(0xffedf2fa),
    this.fontFamily = 'Body',
    this.editorialFontFamily = 'Editorial',
  });
  final String name, tagline, workspace;
  final IconData icon;
  final Color primary, paper, ink, darkAccent;
  final Color? sidebar;
  final Color surface, darkSurface, darkPaper, darkInk;
  final String? fontFamily, editorialFontFamily;
  final bool darkFirst, serif;

  ThemeData theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final color = dark ? darkAccent : primary;
    final base = ThemeData(brightness: brightness, fontFamily: fontFamily);
    final scheme =
        ColorScheme.fromSeed(seedColor: color, brightness: brightness).copyWith(
          primary: color,
          onPrimary: dark ? const Color(0xff101823) : Colors.white,
          surface: dark ? darkSurface : surface,
          onSurface: dark ? darkInk : ink,
          outlineVariant: dark
              ? Color.alphaBlend(darkAccent.withValues(alpha: .17), darkSurface)
              : Color.alphaBlend(color.withValues(alpha: .14), paper),
        );
    return ThemeData(
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: dark ? darkPaper : paper,
      textTheme: base.textTheme
          .copyWith(
            displaySmall: base.textTheme.displaySmall?.copyWith(
              fontFamily: serif ? editorialFontFamily : fontFamily,
              fontWeight: serif ? FontWeight.w500 : FontWeight.w800,
              letterSpacing: -1.6,
            ),
            headlineSmall: base.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -.55,
            ),
            titleMedium: base.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.4),
          )
          .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        isDense: true,
        fillColor: scheme.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
      ),
      dividerColor: scheme.outlineVariant,
    );
  }
}

class Destination {
  const Destination(this.label, this.icon);
  final String label;
  final IconData icon;
}

typedef PageBuilder = Widget Function(BuildContext, int, ValueChanged<int>);

class PortfolioApp extends StatefulWidget {
  const PortfolioApp({
    super.key,
    required this.brand,
    required this.data,
    required this.destinations,
    required this.buildPage,
  });
  final Brand brand;
  final LocalData data;
  final List<Destination> destinations;
  final PageBuilder buildPage;
  @override
  State<PortfolioApp> createState() => _PortfolioAppState();
}

class _PortfolioAppState extends State<PortfolioApp> {
  late Future<void> loading = widget.data.load();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.data,
    builder: (context, _) => MaterialApp(
      title: widget.brand.name,
      debugShowCheckedModeBanner: false,
      theme: widget.brand.theme(Brightness.light),
      darkTheme: widget.brand.theme(Brightness.dark),
      themeMode: switch (widget.data.setting('theme')) {
        'dark' => ThemeMode.dark,
        'light' => ThemeMode.light,
        'system' => ThemeMode.system,
        _ => widget.brand.darkFirst ? ThemeMode.dark : ThemeMode.light,
      },
      home: FutureBuilder<void>(
        future: loading,
        builder: (context, status) {
          if (status.hasError) {
            return Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Local data could not be opened.'),
                    smallGap,
                    FilledButton(
                      onPressed: () =>
                          setState(() => loading = widget.data.load()),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }
          if (status.connectionState != ConnectionState.done) {
            return Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(widget.brand.icon, size: 46, color: accent(context)),
                    gap,
                    const SizedBox(
                      width: 105,
                      child: LinearProgressIndicator(),
                    ),
                  ],
                ),
              ),
            );
          }
          return _Workspace(
            widget.brand,
            widget.data,
            widget.destinations,
            widget.buildPage,
          );
        },
      ),
    ),
  );
}

class _Workspace extends StatefulWidget {
  const _Workspace(this.brand, this.data, this.tabs, this.page);
  final Brand brand;
  final LocalData data;
  final List<Destination> tabs;
  final PageBuilder page;
  @override
  State<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<_Workspace> {
  int tab = 0;
  bool welcomeHidden = false;
  void select(int value) => setState(() => tab = value);

  @override
  Widget build(BuildContext context) {
    final brand = widget.brand, data = widget.data;
    final theme = Theme.of(context), colors = theme.colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 860;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final railBackground = brand.sidebar ?? colors.surface;
    final railText = brand.sidebar == null
        ? colors.onSurface
        : const Color(0xfff0f3f5);
    final railAccent = brand.sidebar == null ? colors.primary : Colors.white;
    final settings = widget.tabs.length;
    final logo = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 35,
          height: 35,
          decoration: BoxDecoration(
            color: wide && brand.sidebar != null
                ? Colors.white.withValues(alpha: .12)
                : colors.primary,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            brand.icon,
            size: 21,
            color: wide && brand.sidebar != null
                ? Colors.white
                : colors.onPrimary,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            brand.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: wide ? railText : colors.onSurface,
              fontSize: 21,
              fontWeight: FontWeight.w800,
              letterSpacing: -.6,
            ),
          ),
        ),
      ],
    );
    Widget item(Destination destination, int index) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        selected: tab == index,
        button: true,
        child: InkWell(
          onTap: () => select(index),
          borderRadius: BorderRadius.circular(9),
          child: AnimatedContainer(
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 220),
            decoration: BoxDecoration(
              color: tab == index
                  ? railAccent.withValues(alpha: .13)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 13),
            child: Row(
              children: [
                Icon(
                  destination.icon,
                  size: 19,
                  color: tab == index
                      ? railAccent
                      : railText.withValues(alpha: .65),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    destination.label,
                    style: TextStyle(
                      color: tab == index
                          ? railAccent
                          : railText.withValues(alpha: .83),
                      fontWeight: tab == index
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
                if (tab == index)
                  Icon(Icons.circle, size: 6, color: railAccent),
              ],
            ),
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: wide
          ? null
          : AppBar(
              title: logo,
              toolbarHeight: 65,
              backgroundColor: theme.scaffoldBackgroundColor,
              actions: [
                IconButton(
                  tooltip: 'Settings',
                  onPressed: () => select(settings),
                  icon: const Icon(Icons.tune),
                ),
                const SizedBox(width: 8),
              ],
            ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              height: 67,
              selectedIndex: tab == settings ? 0 : tab,
              onDestinationSelected: select,
              destinations: [
                for (final item in widget.tabs)
                  NavigationDestination(
                    icon: Icon(item.icon, size: 21),
                    label: item.label,
                  ),
              ],
            ),
      body: SafeArea(
        top: wide,
        bottom: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide)
              Container(
                width: 212,
                color: railBackground,
                child: Material(
                  color: Colors.transparent,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(17, 26, 17, 19),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 7),
                          child: logo,
                        ),
                        const SizedBox(height: 42),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(11, 0, 0, 11),
                          child: Kicker(
                            brand.workspace.toUpperCase(),
                            color: railText.withValues(alpha: .65),
                          ),
                        ),
                        for (final (index, destination) in widget.tabs.indexed)
                          item(destination, index),
                        const Spacer(),
                        Divider(color: railText.withValues(alpha: .18)),
                        item(
                          const Destination('Settings', Icons.tune_rounded),
                          settings,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 12, 0, 2),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 15,
                                backgroundColor: railText.withValues(
                                  alpha: .13,
                                ),
                                child: Icon(
                                  Icons.person_outline_rounded,
                                  color: railText,
                                  size: 17,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  data.setting('name', 'Personal workspace'),
                                  style: TextStyle(
                                    color: railText,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (wide) VerticalDivider(width: 1, color: colors.outlineVariant),
            Expanded(
              child: AnimatedSwitcher(
                duration: reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 250),
                layoutBuilder: (active, previous) =>
                    active ?? const SizedBox.shrink(),
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(.015, .015),
                      end: Offset.zero,
                    ).animate(a),
                    child: child,
                  ),
                ),
                child: SingleChildScrollView(
                  key: ValueKey(tab),
                  padding: EdgeInsets.fromLTRB(
                    wide ? 38 : 17,
                    wide ? 33 : 12,
                    wide ? 38 : 17,
                    35,
                  ),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1200),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!welcomeHidden &&
                              data.setting('welcomed') != 'yes' &&
                              tab == 0)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(13, 2, 4, 2),
                                decoration: BoxDecoration(
                                  color: colors.primary.withValues(alpha: .075),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.info_outline,
                                      size: 17,
                                      color: colors.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    const Expanded(
                                      child: Text(
                                    'Changes are saved on this device.',
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Dismiss welcome',
                                      onPressed: () {
                                        setState(() => welcomeHidden = true);
                                        perform(
                                          context,
                                          () => data.set('welcomed', 'yes'),
                                        );
                                      },
                                      icon: const Icon(Icons.close, size: 17),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (tab == settings)
                            _Settings(brand, data)
                          else
                            widget.page(context, tab, select),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Settings extends StatelessWidget {
  const _Settings(this.brand, this.data);
  final Brand brand;
  final LocalData data;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PageTitle(brand.name.toUpperCase(), 'Settings', brand.tagline),
      gap,
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle('Profile & appearance'),
            gap,
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Workspace name'),
              subtitle: Text(data.setting('name', 'Personal workspace')),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () async {
                final result = await editFields(
                  context,
                  'Workspace name',
                  const [Field('name', 'Display name')],
                  {'name': data.setting('name')},
                );
                if (result != null && context.mounted) {
                  await perform(
                    context,
                    () => data.set('name', result['name']!),
                  );
                }
              },
            ),
            const Divider(),
            Text('Color theme', style: Theme.of(context).textTheme.titleMedium),
            smallGap,
            Wrap(
              spacing: 8,
              runSpacing: 7,
              children: [
                for (final theme in ['Light', 'Dark', 'System'])
                  ChoiceChip(
                    label: Text(theme),
                    selected:
                        data.setting(
                          'theme',
                          brand.darkFirst ? 'dark' : 'light',
                        ) ==
                        theme.toLowerCase(),
                    onSelected: (_) => perform(
                      context,
                      () => data.set('theme', theme.toLowerCase()),
                    ),
                  ),
              ],
            ),
            gap,
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('In-app alerts'),
              subtitle: const Text(
                'Highlight items that may need your attention.',
              ),
              value: data.setting('alerts', 'yes') == 'yes',
              onChanged: (value) => perform(
                context,
                () => data.set('alerts', value ? 'yes' : 'no'),
              ),
            ),
            const Divider(),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.phonelink_lock_outlined),
              title: Text('Local workspace'),
              subtitle: Text(
                'Records stay in app storage on this device until you export them.',
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class PageTitle extends StatelessWidget {
  const PageTitle(
    this.eyebrow,
    this.title,
    this.subtitle, {
    super.key,
    this.action,
  });
  final String eyebrow, title, subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, space) {
      final caption = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Kicker(eyebrow),
          smallGap,
          Text(title, style: Theme.of(context).textTheme.displaySmall),
          const SizedBox(height: 5),
          Text(subtitle, style: TextStyle(color: muted(context), fontSize: 15)),
        ],
      );
      if (action == null) return caption;
      if (space.maxWidth < 650) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [caption, gap, action!],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: caption),
          const SizedBox(width: 15),
          action!,
        ],
      );
    },
  );
}

class Kicker extends StatelessWidget {
  const Kicker(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.38,
      color: color ?? accent(context),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.description});
  final String title;
  final Widget? action;
  final String? description;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.headlineSmall),
            if (description != null) ...[
              const SizedBox(height: 3),
              Text(description!, style: TextStyle(color: muted(context))),
            ],
          ],
        ),
      ),
      ?action,
    ],
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(21),
    this.color,
    this.radius = 16,
  });
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final double radius;
  @override
  Widget build(BuildContext context) => Material(
    color: color ?? Theme.of(context).colorScheme.surface,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class ResponsiveColumns extends StatelessWidget {
  const ResponsiveColumns(
    this.first,
    this.second, {
    super.key,
    this.left = 3,
    this.right = 2,
    this.breakpoint = 690,
  });
  final Widget first, second;
  final int left, right;
  final double breakpoint;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, space) => space.maxWidth < breakpoint
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, gap, second],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: left, child: first),
              const SizedBox(width: 18),
              Expanded(flex: right, child: second),
            ],
          ),
  );
}

class Metrics extends StatelessWidget {
  const Metrics(this.metrics, {super.key});
  final List<Metric> metrics;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, space) {
      final count = math.min(
        metrics.length,
        space.maxWidth >= 730
            ? 4
            : space.maxWidth >= 345
            ? 2
            : 1,
      );
      final width = (space.maxWidth - (count - 1) * 12) / count;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final metric in metrics) SizedBox(width: width, child: metric),
        ],
      );
    },
  );
}

class Metric extends StatelessWidget {
  const Metric(this.label, this.value, this.detail, this.icon, {super.key});
  final String label, value, detail;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.all(15),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 17, color: accent(context)),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: muted(context),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          child: Align(
            key: ValueKey(value),
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w800,
                letterSpacing: -.7,
              ),
            ),
          ),
        ),
        Text(detail, style: TextStyle(color: muted(context), fontSize: 12)),
      ],
    ),
  );
}

class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.color, this.icon});
  final String label;
  final Color? color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final tone = color ?? accent(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: tone),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: tone,
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void message(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
Future<void> perform(
  BuildContext context,
  Future<void> Function() task, {
  String? success,
}) async {
  try {
    await task();
    if (context.mounted && success != null) message(context, success);
  } on Object catch (error) {
    if (!context.mounted) return;
    if (error is FormatException) {
      message(context, error.message);
    } else if (error is UnsupportedError) {
      message(context, error.message ?? 'Unavailable here.');
    } else {
      message(context, 'The change could not be completed.');
    }
  }
}

Future<void> exportText(
  BuildContext context,
  String name,
  String contents, [
  String type = 'application/json',
]) => perform(context, () async {
  final saved = await download(name, contents, type);
  if (context.mounted) {
    message(
      context,
      saved ? 'Export downloaded.' : 'Export copied to clipboard.',
    );
  }
});

class Field {
  const Field(
    this.key,
    this.label, {
    this.optional = false,
    this.lines = 1,
    this.number = false,
    this.date = false,
    this.min,
    this.max,
    this.options = const [],
    this.hint,
    this.obscure = false,
  });
  final String key, label;
  final bool optional, number, date, obscure;
  final int lines;
  final num? min, max;
  final List<String> options;
  final String? hint;
  String? validate(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return optional ? null : 'Enter $label.';
    if (number) {
      final parsed = double.tryParse(text);
      if (parsed == null || !parsed.isFinite) return 'Enter a finite number.';
      if (min != null && parsed < min!) return 'Enter at least $min.';
      if (max != null && parsed > max!) return 'Enter no more than $max.';
    }
    if (date) {
      final parsed = DateTime.tryParse(text);
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text) ||
          parsed == null ||
          isoDay(parsed) != text) {
        return 'Use a valid YYYY-MM-DD date.';
      }
    }
    return null;
  }
}

Future<Record?> editFields(
  BuildContext context,
  String title,
  List<Field> fields, [
  Record initial = const {},
  String submitLabel = 'Save',
]) {
  final values = {...initial};
  final form = GlobalKey<FormState>();
  return showDialog<Record>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 505,
        child: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final field in fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: field.options.isEmpty
                        ? TextFormField(
                            initialValue: initial[field.key],
                            maxLines: field.obscure ? 1 : field.lines,
                            obscureText: field.obscure,
                            autocorrect: !field.obscure,
                            enableSuggestions: !field.obscure,
                            decoration: InputDecoration(
                              labelText: field.label,
                              hintText:
                                  field.hint ??
                                  (field.date ? 'YYYY-MM-DD' : null),
                            ),
                            keyboardType: field.number
                                ? const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  )
                                : null,
                            validator: field.validate,
                            onSaved: (value) =>
                                values[field.key] = value!.trim(),
                          )
                        : DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue:
                                field.options.contains(initial[field.key])
                                ? initial[field.key]
                                : field.options.first,
                            decoration: InputDecoration(labelText: field.label),
                            items: [
                              for (final option in field.options)
                                DropdownMenuItem(
                                  value: option,
                                  child: Text(option),
                                ),
                            ],
                            onChanged: (_) {},
                            onSaved: (value) => values[field.key] = value!,
                          ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!form.currentState!.validate()) return;
            form.currentState!.save();
            Navigator.pop(context, values);
          },
          child: Text(submitLabel),
        ),
      ],
    ),
  );
}

typedef RecordAction = ({String label, Future<void> Function() run});

class CollectionView extends StatefulWidget {
  const CollectionView({
    super.key,
    required this.data,
    required this.table,
    required this.singular,
    required this.fields,
    required this.subtitle,
    this.badge,
    this.filter,
    this.icon = Icons.notes_rounded,
    this.initial = const {},
    this.open,
    this.onSave,
    this.canDelete = true,
    this.flat = false,
    this.quickAction,
  });
  final LocalData data;
  final String table, singular;
  final List<Field> fields;
  final String Function(Record) subtitle;
  final String Function(Record)? badge;
  final String? filter;
  final IconData icon;
  final Record initial;
  final void Function(Record)? open;
  final Future<void> Function(Record)? onSave;
  final bool canDelete, flat;
  final RecordAction Function(Record)? quickAction;
  @override
  State<CollectionView> createState() => _CollectionViewState();
}

class _CollectionViewState extends State<CollectionView> {
  String query = '', filter = '';
  bool alphabetical = false;

  Future<void> edit([Record? item]) async {
    final verb = item == null ? 'New' : 'Edit';
    final result = await editFields(
      context,
      '$verb ${widget.singular}',
      widget.fields,
      item ?? widget.initial,
    );
    if (result != null && mounted) {
      await perform(
        context,
        () =>
            widget.onSave?.call(result) ??
            widget.data.put(widget.table, result),
        success: 'Saved.',
      );
    }
  }

  Future<void> delete(Record item) async {
    final allowed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${s(item, 'title')}?'),
        content: const Text('This removes the record from this workspace.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (allowed == true && mounted) {
      await perform(
        context,
        () => widget.data.remove(widget.table, s(item, 'id')),
        success: 'Deleted.',
      );
    }
  }

  Widget recordTile(Record item) {
    final extra = widget.quickAction?.call(item);
    final badge = widget.badge?.call(item);
    final subtitle = widget.subtitle(item);
    final title = s(item, 'title');
    final badgeInMenu = !widget.flat &&
        badge != null &&
        MediaQuery.sizeOf(context).width >= 620;
    return ListTile(
      key: ValueKey(item['id']),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      minLeadingWidth: 23,
      leading: Icon(widget.icon, color: accent(context), size: 21),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(
        badge == null || badgeInMenu ? subtitle : '$subtitle · $badge',
        maxLines: widget.flat ? 3 : 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: widget.open == null ? () => edit(item) : () => widget.open!(item),
      trailing: PopupMenuButton<String>(
        tooltip: 'Actions for $title',
        onSelected: (value) async {
          switch (value) {
            case 'edit':
              await edit(item);
            case 'remove':
              await delete(item);
            case 'quick':
              if (extra != null) {
                await perform(context, extra.run, success: 'Saved.');
              }
          }
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'edit', child: Text('Edit')),
          if (extra != null)
            PopupMenuItem(value: 'quick', child: Text(extra.label)),
          if (widget.canDelete)
            const PopupMenuItem(value: 'remove', child: Text('Delete')),
        ],
        icon: badgeInMenu ? null : const Icon(Icons.more_horiz),
        child: badgeInMenu
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tag(badge!),
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.more_horiz),
                  ),
                ],
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final records = widget.data.rows(widget.table);
    final options = widget.filter == null
        ? <String>[]
        : (records
              .map((item) => s(item, widget.filter!))
              .where((item) => item.isNotEmpty)
              .toSet()
              .toList()
            ..sort());
    final active = options.contains(filter) ? filter : '';
    final shown = records.reversed
        .where(
          (item) =>
              (active.isEmpty || s(item, widget.filter!) == active) &&
              item.values.any(
                (value) => value.toLowerCase().contains(query.toLowerCase()),
              ),
        )
        .toList();
    if (alphabetical) {
      shown.sort(
        (a, b) =>
            s(a, 'title').toLowerCase().compareTo(s(b, 'title').toLowerCase()),
      );
    }
    final list = shown.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 12),
            child: Text(
              records.isEmpty
                  ? 'Add your first ${widget.singular}.'
                  : 'No records match this search.',
            ),
          )
        : Column(
            children: [
              for (final (index, item) in shown.indexed) ...[
                if (index > 0) const Divider(height: 1),
                recordTile(item),
              ],
            ],
          );
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 9,
          runSpacing: 9,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 232,
              child: TextField(
                onChanged: (value) => setState(() => query = value),
                decoration: InputDecoration(
                  labelText: 'Search ${widget.table}',
                  prefixIcon: const Icon(Icons.search_rounded, size: 19),
                ),
              ),
            ),
            if (options.isNotEmpty)
              PopupMenuButton<String>(
                tooltip: 'Filter by ${widget.filter}',
                onSelected: (value) => setState(() => filter = value),
                itemBuilder: (context) => [
                  const PopupMenuItem(value: '', child: Text('All records')),
                  for (final option in options)
                    PopupMenuItem(value: option, child: Text(option)),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Tag(
                    active.isEmpty ? 'All records' : active,
                    icon: Icons.filter_list_rounded,
                  ),
                ),
              ),
            IconButton(
              tooltip: alphabetical ? 'Sort by recent' : 'Sort alphabetically',
              onPressed: () => setState(() => alphabetical = !alphabetical),
              icon: Icon(alphabetical ? Icons.history : Icons.sort_by_alpha),
            ),
            FilledButton.icon(
              onPressed: edit,
              icon: const Icon(Icons.add, size: 19),
              label: Text('Add ${widget.singular}'),
            ),
          ],
        ),
        gap,
        if (widget.flat)
          Material(
            color: colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
              side: BorderSide(color: colors.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: list,
          )
        else
          Panel(padding: EdgeInsets.zero, child: list),
      ],
    );
  }
}

class Trend extends StatefulWidget {
  const Trend(
    this.values, {
    super.key,
    required this.color,
    required this.label,
    this.suffix = '',
    this.height = 140,
    this.pointLabels = const [],
  });
  final List<double> values;
  final Color color;
  final String label, suffix;
  final double height;
  final List<String> pointLabels;

  @override
  State<Trend> createState() => _TrendState();
}

class _TrendState extends State<Trend> {
  int? selected;

  void select(int next) {
    final index = next.clamp(0, widget.values.length - 1).toInt();
    if (selected != index) setState(() => selected = index);
  }

  @override
  Widget build(BuildContext context) {
    final values = widget.values;
    if (values.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 22),
        child: Center(child: Text('No measurements available.')),
      );
    }
    final index = (selected ?? values.length - 1)
        .clamp(0, values.length - 1)
        .toInt();
    final reading = '${values[index].toStringAsFixed(1)}${widget.suffix}';
    final time = index < widget.pointLabels.length
        ? widget.pointLabels[index]
        : 'Sample ${index + 1}';
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft):
            () => select(index - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight):
            () => select(index + 1),
        const SingleActivator(LogicalKeyboardKey.home): () => select(0),
        const SingleActivator(LogicalKeyboardKey.end):
            () => select(values.length - 1),
      },
      child: Focus(
        debugLabel: 'Reading chart',
        child: Semantics(
          label: '${widget.label}. $time, $reading.',
          onIncrease: index < values.length - 1 ? () => select(index + 1) : null,
          onDecrease: index > 0 ? () => select(index - 1) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: widget.height,
                child: LayoutBuilder(
                  builder: (context, space) {
                    void highlight(double x) {
                      final width = math.max(1.0, space.maxWidth - 12);
                      select(((x - 6) / width * (values.length - 1)).round());
                    }
                    return MouseRegion(
                      cursor: SystemMouseCursors.precise,
                      onHover: (event) => highlight(event.localPosition.dx),
                      onExit: (_) => setState(() => selected = null),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (event) => highlight(event.localPosition.dx),
                        onHorizontalDragUpdate: (event) =>
                            highlight(event.localPosition.dx),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: 1),
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 540),
                          curve: Curves.easeOutCubic,
                          builder: (context, progress, _) => CustomPaint(
                            painter: _Plot(values, widget.color, index, progress),
                            size: Size.infinite,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              ExcludeSemantics(
                child: Text(
                  '$time · $reading',
                  style: TextStyle(color: widget.color, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Plot extends CustomPainter {
  _Plot(this.values, this.color, this.index, this.progress);
  final List<double> values;
  final Color color;
  final int index;
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final low = values.reduce(math.min);
    final range = math.max(.001, values.reduce(math.max) - low);
    final bottom = size.height - 6;
    final width = math.max(0.0, size.width - 12);
    final points = [
      for (final (i, value) in values.indexed)
        Offset(
          6 + width * i / math.max(1, values.length - 1),
          bottom - 8 - (bottom - 18) * (.13 + .75 * (value - low) / range),
        ),
    ];
    final rule = Paint()..color = color.withValues(alpha: .18);
    for (var i = 0; i < 4; i++) {
      final y = (bottom - 12) * i / 3 + 6;
      canvas.drawLine(Offset(6, y), Offset(size.width - 6, y), rule);
    }
    final stroke = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i], mid = (a.dx + b.dx) / 2;
      stroke.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
    }
    final fill = Path.from(stroke)
      ..lineTo(points.last.dx, bottom)
      ..lineTo(points.first.dx, bottom)
      ..close();
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * progress, size.height));
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .27), color.withValues(alpha: .015)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      stroke,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    final marker = points[index];
    canvas.drawLine(
      Offset(marker.dx, 5),
      Offset(marker.dx, bottom),
      Paint()..color = color.withValues(alpha: .40),
    );
    canvas.drawCircle(marker, 4.5, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _Plot old) =>
      old.values != values ||
      old.color != color ||
      old.index != index ||
      old.progress != progress;
}
