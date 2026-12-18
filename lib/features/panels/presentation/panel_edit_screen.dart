import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/common.dart';
import '../../solar/domain/irradiance.dart';
import '../../solar/domain/panel_output.dart';
import '../data/profiles_controller.dart';
import '../domain/panel_profile.dart';

/// Create or edit a panel profile.
class PanelEditScreen extends ConsumerStatefulWidget {
  const PanelEditScreen({super.key, this.profileId});
  final String? profileId;

  @override
  ConsumerState<PanelEditScreen> createState() => _PanelEditScreenState();
}

class _PanelEditScreenState extends ConsumerState<PanelEditScreen> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _watts;
  late final TextEditingController _count;
  late final TextEditingController _gamma;
  late final TextEditingController _noct;
  late final TextEditingController _losses;
  late final TextEditingController _inverter;
  late final TextEditingController _tilt;
  late final TextEditingController _azimuth;
  final TextEditingController _area = TextEditingController();
  final TextEditingController _eff = TextEditingController();
  PanelProfile? _existing;
  bool _advanced = false;

  @override
  void initState() {
    super.initState();
    for (final PanelProfile p in ref.read(profilesProvider)) {
      if (p.id == widget.profileId) _existing = p;
    }
    final PanelProfile? e = _existing;
    final PanelSpec s = e?.spec ?? const PanelSpec();
    String n(double v) =>
        v == v.roundToDouble() ? v.toInt().toString() : v.toString();
    _name = TextEditingController(text: e?.name ?? '');
    _watts = TextEditingController(
      text: e == null ? '' : n(s.ratedWattsPerPanel),
    );
    _count = TextEditingController(text: '${s.panelCount}');
    _gamma = TextEditingController(text: n(s.tempCoefficientPctPerC));
    _noct = TextEditingController(text: n(s.noctC));
    _losses = TextEditingController(text: n(s.systemLossesPct));
    _inverter = TextEditingController(text: n(s.inverterEfficiencyPct));
    _tilt = TextEditingController(
      text: e?.orientation == null
          ? ''
          : e!.orientation!.tiltDeg.round().toString(),
    );
    _azimuth = TextEditingController(
      text: e?.orientation == null
          ? ''
          : e!.orientation!.azimuthDeg.round().toString(),
    );
  }

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _name,
      _watts,
      _count,
      _gamma,
      _noct,
      _losses,
      _inverter,
      _tilt,
      _azimuth,
      _area,
      _eff, //
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _range(
    String? v,
    double min,
    double max, {
    bool optional = false,
    bool wholeNumber = false,
  }) {
    if ((v == null || v.trim().isEmpty) && optional) return null;
    final double? d = parseNum(v ?? '');
    if (d == null) return 'Enter a number';
    // "2.5 panels" was silently rounded to 3; say so instead.
    if (wholeNumber && d != d.roundToDouble()) return 'Whole panels only';
    String n(double x) =>
        x == x.roundToDouble() ? x.toInt().toString() : x.toString();
    if (d < min || d > max) return 'Between ${n(min)} and ${n(max)}';
    return null;
  }

  Future<void> _capture() async {
    final PlaneOrientation? p = await context.push<PlaneOrientation>(
      Routes.capture,
    );
    if (p == null || !mounted) return;
    setState(() {
      _tilt.text = p.tiltDeg.clamp(0, 90).round().toString();
      _azimuth.text = p.azimuthDeg.round().toString();
    });
  }

  void _fromArea() {
    final double? a = parseNum(_area.text);
    final double? e = parseNum(_eff.text);
    if (a == null || e == null || a <= 0 || e <= 0 || e > 50) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter area (m²) and efficiency (%) first'),
        ),
      );
      return;
    }
    setState(
      () => _watts.text = PanelSpec.ratedFromAreaEfficiency(
        a,
        e,
      ).round().toString(),
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final PanelSpec spec = PanelSpec(
      ratedWattsPerPanel: parseNum(_watts.text)!,
      panelCount: parseNum(_count.text)!.round(),
      tempCoefficientPctPerC: parseNum(_gamma.text)!,
      noctC: parseNum(_noct.text)!,
      systemLossesPct: parseNum(_losses.text)!,
      inverterEfficiencyPct: parseNum(_inverter.text)!,
    );
    final String? err = spec.validate();
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    final double? tilt = parseNum(_tilt.text);
    final double? az = parseNum(_azimuth.text);
    final PlaneOrientation? o = tilt == null
        ? null
        : PlaneOrientation(tiltDeg: tilt, azimuthDeg: az ?? 180);
    final ProfilesController ctl = ref.read(profilesProvider.notifier);
    final String name = _name.text.trim().isEmpty
        ? 'My panels'
        : _name.text.trim();
    await ctl.upsert(
      PanelProfile(
        id: _existing?.id ?? ctl.newId(),
        name: name,
        spec: spec,
        orientation: o,
      ),
    );
    if (mounted) context.pop();
  }

  Future<void> _delete() async {
    final PanelProfile? e = _existing;
    if (e == null) return;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: Text('Delete "${e.name}"?'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(profilesProvider.notifier).delete(e.id);
    if (mounted) context.pop();
  }

  Widget _field(
    TextEditingController c,
    String label, {
    String? suffix,
    String? helper,
    String? Function(String?)? validator,
    bool signed = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpace.md),
    child: TextFormField(
      controller: c,
      keyboardType: TextInputType.numberWithOptions(
        decimal: true,
        signed: signed,
      ),
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        helperText: helper,
        helperMaxLines: 3,
      ),
      validator: validator,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_existing == null ? 'Add panel' : 'Edit panel'),
        actions: <Widget>[
          if (_existing != null)
            IconButton(
              tooltip: 'Delete',
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(AppSpace.md),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.md),
              child: TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 40,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  hintText: 'e.g. House roof',
                ),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  flex: 3,
                  child: _field(
                    _watts,
                    'Rated power per panel',
                    suffix: 'W',
                    helper: 'Wp / Pmax on the label',
                    validator: (String? v) => _range(v, 1, 2000),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  flex: 2,
                  child: _field(
                    _count,
                    'Panels',
                    validator: (String? v) =>
                        _range(v, 1, 500, wholeNumber: true),
                  ),
                ),
              ],
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                'No watt rating? Use area and efficiency',
                style: t.bodyMedium,
              ),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(child: _field(_area, 'Area', suffix: 'm²')),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(child: _field(_eff, 'Efficiency', suffix: '%')),
                  ],
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _fromArea,
                    child: const Text('Work out rated power'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            SectionCard(
              title: 'Mounting angle (optional)',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Save the angle your panel is (or will be) mounted at, then choose "Saved panel" on the meter.',
                    style: t.bodySmall,
                  ),
                  const SizedBox(height: AppSpace.md),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _field(
                          _tilt,
                          'Tilt',
                          suffix: '°',
                          validator: (String? v) =>
                              _range(v, 0, 90, optional: true),
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: _field(
                          _azimuth,
                          'Facing',
                          suffix: '°',
                          helper: '180 = south',
                          validator: (String? v) =>
                              _range(v, 0, 360, optional: true),
                        ),
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: _capture,
                    icon: const Icon(Icons.screen_rotation_alt),
                    label: const Text('Measure with the phone'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Advanced'),
              subtitle: const Text('Temperature, losses and inverter'),
              value: _advanced,
              onChanged: (bool v) => setState(() => _advanced = v),
            ),
            if (_advanced) ...<Widget>[
              const SizedBox(height: AppSpace.sm),
              _field(
                _gamma,
                'Temperature coefficient of Pmax',
                suffix: '%/°C',
                helper: 'Usually -0.25 to -0.45 on the datasheet',
                signed: true,
                validator: (String? v) => _range(v, -1, 0),
              ),
              _field(
                _noct,
                'NOCT',
                suffix: '°C',
                helper: 'Nominal operating cell temperature, usually 41–47',
                validator: (String? v) => _range(v, 20, 80),
              ),
              _field(
                _losses,
                'System losses',
                suffix: '%',
                helper:
                    'Wiring, dirt, mismatch, ageing. 14% is a common default',
                validator: (String? v) => _range(v, 0, 60),
              ),
              _field(
                _inverter,
                'Inverter efficiency',
                suffix: '%',
                helper: 'Use 100 to see DC power before the inverter',
                validator: (String? v) => _range(v, 50, 100),
              ),
            ],
            const SizedBox(height: AppSpace.md),
            FilledButton(onPressed: _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}
