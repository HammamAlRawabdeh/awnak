import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../strings.dart';
import '../theme.dart';
import 'common.dart';

class ZonesScreen extends StatelessWidget {
  const ZonesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    final watch = store.watch;
    if (watch == null) return const Scaffold();

    Future<void> remove(Zone z) async {
      if (!await confirm(context, title: s('removePerson', z.name), text: s('zonesHelp'), action: s('remove'))) return;
      if (!context.mounted) return;
      await attempt(context, () async {
        await store.removeZone(z.id);
        return null;
      });
    }

    return Scaffold(
      appBar: AppBar(title: Text(s('zones'))),
      floatingActionButton: watch.canEdit && watch.zones.length < 5
          ? FloatingActionButton.extended(
              onPressed: () => open(context, _AddZoneScreen(watch: watch)),
              icon: const Icon(Icons.add),
              label: Text(s('addZone')),
            )
          : null,
      body: watch.zones.isEmpty
          ? Empty(icon: Icons.shield_outlined, title: s('noZones'), help: s('zonesHelp'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Text(s('zonesHelp')),
                const SizedBox(height: 12),
                for (final z in watch.zones) ...[
                  Panel(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      leading: Icon(
                        z.inside == false ? Icons.wrong_location_outlined : Icons.shield_outlined,
                        color: z.inside == false ? Brand.orange : Brand.teal,
                      ),
                      title: Text(z.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        '${s('zoneRadius', z.radius.round())}\n${s(switch (z.inside) {
                          true => 'zoneInside',
                          false => 'zoneOutside',
                          null => 'zoneUnknown',
                        })}',
                      ),
                      trailing: watch.canEdit
                          ? IconButton(
                              tooltip: s('remove'),
                              onPressed: () => remove(z),
                              icon: const Icon(Icons.delete_outline),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                if (!const ['gps', 'emergency'].contains(watch.mode)) Text(s('zonesMode'), style: captionStyle),
              ],
            ),
    );
  }
}

class _AddZoneScreen extends StatefulWidget {
  const _AddZoneScreen({required this.watch});
  final Watch watch;
  @override
  State<_AddZoneScreen> createState() => _AddZoneScreenState();
}

class _AddZoneScreenState extends State<_AddZoneScreen> {
  static const _amman = LatLng(31.9539, 35.9106);

  final _name = TextEditingController();
  late LatLng _center = switch (widget.watch.place) {
    final p? => LatLng(p.lat, p.lon),
    null => _amman,
  };
  double _radius = 200;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final store = StoreScope.of(context);
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      await store.addZone(_name.text.trim(), _center.latitude, _center.longitude, _radius);
      return null;
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s('addZone'))),
      body: Column(
        children: [
          Notice(s('zoneMove'), icon: Icons.open_with),
          Expanded(
            // Maps are not mirrored in Arabic.
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  FlutterMap(
                    options: MapOptions(
                      initialCenter: _center,
                      initialZoom: widget.watch.place == null ? 12 : 16,
                      maxZoom: 19,
                      backgroundColor: Brand.mint,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                      ),
                      onPositionChanged: (camera, _) => setState(() => _center = camera.center),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.awnak.app',
                      ),
                      CircleLayer(
                        circles: [
                          CircleMarker(
                            point: _center,
                            radius: _radius,
                            useRadiusInMeter: true,
                            color: Brand.softTeal.withValues(alpha: 0.2),
                            borderColor: Brand.teal,
                            borderStrokeWidth: 2,
                          ),
                        ],
                      ),
                      SimpleAttributionLayer(
                        builder: (_) => const Text('© OpenStreetMap contributors', style: TextStyle(fontSize: 10)),
                      ),
                    ],
                  ),
                  const IgnorePointer(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 44),
                      child: Icon(Icons.location_on, size: 48, color: Brand.orange),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _name,
                    maxLength: 40,
                    decoration: InputDecoration(labelText: s('zoneName'), counterText: ''),
                  ),
                  const SizedBox(height: 8),
                  Text(s('zoneRadius', _radius.round())),
                  Slider(
                    value: _radius,
                    min: 100,
                    max: 2000,
                    divisions: 19,
                    label: '${_radius.round()}',
                    onChanged: (v) => setState(() => _radius = v),
                  ),
                  BusyButton(label: s('save'), busy: _busy, onPressed: _save),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
