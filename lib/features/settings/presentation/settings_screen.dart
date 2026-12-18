import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/router.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../../shared/widgets/common.dart';
import '../../review/review_prompter.dart';
import '../../sensors/data/sensor_source.dart';
import '../../sensors/presentation/sensor_providers.dart';
import '../../solar/domain/sky_factor.dart';
import '../data/settings_controller.dart';
import '../domain/app_settings.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static final Map<double, String> albedoOptions = <double, String>{
    0.2: 'Grass or soil (0.20)',
    0.3: 'Concrete or light roof (0.30)',
    0.1: 'Dark ground, tarmac (0.10)',
    0.6: 'Sand or white gravel (0.60)',
    0.8: 'Fresh snow (0.80)',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppSettings s = ref.watch(settingsProvider);
    final SettingsController ctl = ref.read(settingsProvider.notifier);
    final LocationInfo loc = ref.watch(locationProvider);
    final SensorCapabilities? caps = ref.watch(capabilitiesProvider).value;
    final TextTheme t = Theme.of(context).textTheme;

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.md,
        AppSpace.lg,
        AppSpace.md,
        AppSpace.xs,
      ),
      child: Text(
        text,
        style: t.titleSmall?.copyWith(
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );

    final String locSubtitle = loc.fix == null
        ? switch (loc.status) {
            LocationStatus.denied => 'Location access is off',
            LocationStatus.serviceOff => 'Location services are off',
            LocationStatus.manualMissing => 'Not set',
            _ => 'Finding…',
          }
        : Fmt.latLon(loc.fix!.lat, loc.fix!.lon);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpace.xl),
        children: <Widget>[
          header('Location'),
          RadioGroup<LocationMode>(
            groupValue: s.locationMode,
            onChanged: (LocationMode? m) async {
              if (m == null) return;
              if (m == LocationMode.manual && !s.hasManualLocation) {
                await _editLocation(context, ref);
                return;
              }
              await ctl.update((AppSettings x) => x.copyWith(locationMode: m));
              if (m == LocationMode.gps) {
                await ref.read(locationProvider.notifier).refresh();
              }
            },
            child: const Column(
              children: <Widget>[
                RadioListTile<LocationMode>(
                  value: LocationMode.gps,
                  title: Text('Use the phone\'s location'),
                  subtitle: Text('Approximate, only while the app is open'),
                ),
                RadioListTile<LocationMode>(
                  value: LocationMode.manual,
                  title: Text('Enter a location'),
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.place_outlined),
            title: Text(locSubtitle),
            subtitle: s.locationMode == LocationMode.manual
                ? Text('Altitude ${s.manualAltM.round()} m')
                : null,
            trailing: s.locationMode == LocationMode.manual
                ? const Icon(Icons.edit_outlined)
                : (loc.status == LocationStatus.denied ||
                      loc.status == LocationStatus.serviceOff)
                ? TextButton(
                    onPressed: () =>
                        ref.read(locationProvider.notifier).openSettings(),
                    child: const Text('Open settings'),
                  )
                : IconButton(
                    tooltip: 'Refresh',
                    icon: const Icon(Icons.refresh),
                    onPressed: () =>
                        ref.read(locationProvider.notifier).request(),
                  ),
            onTap: s.locationMode == LocationMode.manual
                ? () => _editLocation(context, ref)
                : null,
          ),

          header('Sky brightness'),
          SwitchListTile(
            title: Text(
              caps?.camera == true
                  ? 'Measure with the camera'
                  : 'Measure with the light sensor',
            ),
            subtitle: Text(
              caps != null && !caps.anyBrightness
                  ? 'This phone has no usable brightness sensor: the condition below is used.'
                  : 'Off: use the condition below instead',
            ),
            value: s.skySource == SkySource.sensor,
            onChanged: (bool v) => ctl.update(
              (AppSettings x) => x.copyWith(
                skySource: v ? SkySource.sensor : SkySource.manual,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.wb_cloudy_outlined),
            title: const Text('Sky condition (when not measured)'),
            subtitle: Text(
              '${s.manualSky.label} · ${Fmt.percent(s.manualSky.factor)} of clear sky',
            ),
            onTap: () => _pickSky(context, ref, s.manualSky),
          ),
          ListTile(
            leading: const Icon(Icons.tune),
            title: const Text('Calibrate brightness sensor'),
            subtitle: Text(
              s.calibrationGains.isEmpty
                  ? 'Not calibrated (works without)'
                  : 'Calibrated',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.calibration),
          ),

          header('Estimate'),
          ListTile(
            leading: const Icon(Icons.thermostat_outlined),
            title: const Text('Air temperature'),
            subtitle: Text(
              '${s.ambientC.round()} °C · hot panels produce less',
            ),
            onTap: () => _editNumber(
              context,
              title: 'Air temperature',
              suffix: '°C',
              initial: s.ambientC,
              min: -40,
              max: 55,
              onSave: (double v) =>
                  ctl.update((AppSettings x) => x.copyWith(ambientC: v)),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.landscape_outlined),
            title: const Text('Ground around the panel'),
            subtitle: Text(
              albedoOptions[s.albedo] ?? 'Reflectance ${s.albedo}',
            ),
            onTap: () => _pickAlbedo(context, ref, s.albedo),
          ),
          ListTile(
            leading: const Icon(Icons.explore_outlined),
            title: const Text('Magnetic declination'),
            subtitle: Text(
              '${s.manualDeclinationDeg.toStringAsFixed(1)}° · only used when the phone can\'t correct its compass to true north itself',
            ),
            onTap: () => _editNumber(
              context,
              title: 'Magnetic declination',
              suffix: '° (east +)',
              initial: s.manualDeclinationDeg,
              min: -60,
              max: 60,
              signed: true,
              onSave: (double v) => ctl.update(
                (AppSettings x) => x.copyWith(manualDeclinationDeg: v),
              ),
            ),
          ),

          header('About'),
          ListTile(
            leading: const Icon(Icons.science_outlined),
            title: const Text('How the estimate works'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.howItWorks),
          ),
          ListTile(
            leading: const Icon(Icons.star_outline),
            title: const Text('Rate the app'),
            onTap: () => ref.read(reviewControllerProvider).openStoreListing(),
          ),
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: const Text('Help and support'),
            onTap: () => _open(AppConstants.supportUrl),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy policy'),
            onTap: () => _open(AppConstants.privacyPolicyUrl),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Text(
              '${AppConstants.appName} · ${AppConstants.copyright}\n'
              'No account, no tracking, no ads. Everything stays on this phone.',
              textAlign: TextAlign.center,
              style: t.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> _open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  static Future<void> _pickSky(
    BuildContext context,
    WidgetRef ref,
    SkyCondition current,
  ) async {
    final SkyCondition? v = await showModalBottomSheet<SkyCondition>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext c) => SafeArea(
        child: RadioGroup<SkyCondition>(
          groupValue: current,
          onChanged: (SkyCondition? v) => Navigator.pop(c, v),
          child: ListView(
            shrinkWrap: true,
            children: <Widget>[
              for (final SkyCondition k in SkyCondition.values)
                RadioListTile<SkyCondition>(
                  value: k,
                  title: Text(k.label),
                  subtitle: Text(
                    'About ${Fmt.percent(k.factor)} of a clear sky',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (v != null) {
      await ref
          .read(settingsProvider.notifier)
          .update((AppSettings s) => s.copyWith(manualSky: v));
    }
  }

  static Future<void> _pickAlbedo(
    BuildContext context,
    WidgetRef ref,
    double current,
  ) async {
    final double? v = await showModalBottomSheet<double>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext c) => SafeArea(
        child: RadioGroup<double>(
          groupValue: current,
          onChanged: (double? v) => Navigator.pop(c, v),
          child: ListView(
            shrinkWrap: true,
            children: <Widget>[
              for (final MapEntry<double, String> e in albedoOptions.entries)
                RadioListTile<double>(value: e.key, title: Text(e.value)),
            ],
          ),
        ),
      ),
    );
    if (v != null) {
      await ref
          .read(settingsProvider.notifier)
          .update((AppSettings s) => s.copyWith(albedo: v));
    }
  }

  static Future<void> _editNumber(
    BuildContext context, {
    required String title,
    required String suffix,
    required double initial,
    required double min,
    required double max,
    bool signed = false,
    required Future<void> Function(double) onSave,
  }) async {
    final TextEditingController c = TextEditingController(
      text: initial.toStringAsFixed(1),
    );
    final double? v = await showDialog<double>(
      context: context,
      builder: (BuildContext ctx) {
        String? error;
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter set) => AlertDialog(
            title: Text(title),
            content: TextField(
              controller: c,
              autofocus: true,
              keyboardType: TextInputType.numberWithOptions(
                decimal: true,
                signed: signed,
              ),
              decoration: InputDecoration(suffixText: suffix, errorText: error),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () {
                  final double? d = parseNum(c.text);
                  if (d == null || d < min || d > max) {
                    set(
                      () => error = 'Between ${min.round()} and ${max.round()}',
                    );
                    return;
                  }
                  Navigator.pop(ctx, d);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        );
      },
    );
    c.dispose();
    if (v != null) await onSave(v);
  }

  static Future<void> _editLocation(BuildContext context, WidgetRef ref) async {
    final AppSettings s = ref.read(settingsProvider);
    final GeoPoint? p = await showDialog<GeoPoint>(
      context: context,
      builder: (_) => _LocationDialog(
        lat: s.manualLat,
        lon: s.manualLon,
        alt: s.manualAltM,
      ),
    );
    if (p != null) {
      await ref
          .read(settingsProvider.notifier)
          .setManualLocation(p.lat, p.lon, p.alt);
    }
  }
}

typedef GeoPoint = ({double lat, double lon, double alt});

class _LocationDialog extends StatefulWidget {
  const _LocationDialog({this.lat, this.lon, required this.alt});
  final double? lat;
  final double? lon;
  final double alt;

  @override
  State<_LocationDialog> createState() => _LocationDialogState();
}

class _LocationDialogState extends State<_LocationDialog> {
  late final TextEditingController _lat = TextEditingController(
    text: widget.lat?.toString() ?? '',
  );
  late final TextEditingController _lon = TextEditingController(
    text: widget.lon?.toString() ?? '',
  );
  late final TextEditingController _alt = TextEditingController(
    text: widget.alt.round().toString(),
  );
  String? _error;

  @override
  void dispose() {
    _lat.dispose();
    _lon.dispose();
    _alt.dispose();
    super.dispose();
  }

  void _save() {
    final double? lat = parseNum(_lat.text);
    final double? lon = parseNum(_lon.text);
    final double alt = parseNum(_alt.text) ?? 0;
    if (lat == null || lat < -90 || lat > 90) {
      return setState(() => _error = 'Latitude must be between -90 and 90');
    }
    if (lon == null || lon < -180 || lon > 180) {
      return setState(() => _error = 'Longitude must be between -180 and 180');
    }
    if (alt < -500 || alt > 9000) {
      return setState(
        () => _error = 'Altitude must be between -500 and 9000 m',
      );
    }
    Navigator.pop(context, (lat: lat, lon: lon, alt: alt));
  }

  @override
  Widget build(BuildContext context) {
    const TextInputType num = TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    );
    return AlertDialog(
      title: const Text('Location'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextField(
            controller: _lat,
            keyboardType: num,
            decoration: const InputDecoration(
              labelText: 'Latitude',
              hintText: '51.507 (south is negative)',
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          TextField(
            controller: _lon,
            keyboardType: num,
            decoration: const InputDecoration(
              labelText: 'Longitude',
              hintText: '-0.128 (west is negative)',
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          TextField(
            controller: _alt,
            keyboardType: num,
            decoration: const InputDecoration(
              labelText: 'Altitude',
              suffixText: 'm',
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
