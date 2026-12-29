import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../strings.dart';
import '../theme.dart';
import 'common.dart';

class LocationCard extends StatelessWidget {
  const LocationCard({super.key, required this.watch});
  final Watch watch;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    final place = watch.place;
    final busy = watch.pending.contains('locate');
    final old = place != null && DateTime.now().difference(place.at).inMinutes > 60;

    // A report without GPS matters once it is newer than what the map shows.
    final noFixAt = watch.noFixAt;
    final noFix = noFixAt != null && (place == null || noFixAt.difference(place.at).inMinutes >= 1);

    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (place != null)
            SizedBox(
              height: 200,
              child: _Map(key: ValueKey(watch.imei), place: place, zones: watch.zones),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.my_location, color: Brand.teal),
                    const SizedBox(width: 10),
                    Text(s('currentLocation'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 6),
                if (place == null) ...[
                  Text(s('noLocation'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (!noFix) Text(s('noLocationHelp'), style: captionStyle),
                ] else ...[
                  Text(s('updated', s.ago(place.at)), style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (old)
                    Text(
                      s('oldLocation'),
                      style: const TextStyle(color: Brand.danger, fontWeight: FontWeight.w600),
                    ),
                  Text(place.gps ? s('gpsFix') : s('approximate', place.accuracy?.round() ?? '?'), style: captionStyle),
                ],
                if (noFix) ...[
                  const SizedBox(height: 6),
                  Text(s('noFix', s.ago(noFixAt)), style: captionStyle.copyWith(color: const Color(0xFF8A4310))),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (watch.canEdit)
                      Expanded(
                        child: FilledButton(
                          onPressed: busy
                              ? null
                              : () => attempt(
                                  context,
                                  () async => s(await store.command('locate') ? 'sentToWatch' : 'watchOffline'),
                                ),
                          child: Text(
                            s(
                              busy && watch.online
                                  ? 'locating'
                                  : busy
                                  ? 'waitingForWatch'
                                  : 'locateNow',
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    if (place != null) ...[
                      if (watch.canEdit) const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => openMaps(place.lat, place.lon),
                          child: Text(s('openMaps'), textAlign: TextAlign.center),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Map extends StatefulWidget {
  const _Map({super.key, required this.place, required this.zones});
  final Place place;
  final List<Zone> zones;
  @override
  State<_Map> createState() => _MapState();
}

class _MapState extends State<_Map> {
  final _controller = MapController();
  LatLng get _point => LatLng(widget.place.lat, widget.place.lon);

  @override
  void didUpdateWidget(_Map old) {
    super.didUpdateWidget(old);
    if (old.place.lat != widget.place.lat || old.place.lon != widget.place.lon) {
      _controller.move(_point, _controller.camera.zoom);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accuracy = widget.place.accuracy;
    // Maps are not mirrored in Arabic.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: FlutterMap(
        mapController: _controller,
        options: MapOptions(
          initialCenter: _point,
          initialZoom: 16,
          maxZoom: 19,
          backgroundColor: Brand.mint,
          // One finger scrolls the page; two fingers or double tap zoom the map.
          interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.pinchZoom | InteractiveFlag.pinchMove | InteractiveFlag.doubleTapZoom,
          ),
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.awnak.app',
          ),
          CircleLayer(
            circles: [
              for (final z in widget.zones)
                CircleMarker(
                  point: LatLng(z.lat, z.lon),
                  radius: z.radius,
                  useRadiusInMeter: true,
                  color: Brand.softTeal.withValues(alpha: 0.12),
                  borderColor: Brand.softTeal,
                  borderStrokeWidth: 2,
                ),
            ],
          ),
          if (!widget.place.gps && accuracy != null)
            CircleLayer(
              circles: [
                CircleMarker(
                  point: _point,
                  radius: accuracy,
                  useRadiusInMeter: true,
                  color: Brand.teal.withValues(alpha: 0.15),
                  borderColor: Brand.teal,
                  borderStrokeWidth: 1.5,
                ),
              ],
            ),
          MarkerLayer(
            markers: [
              Marker(
                point: _point,
                width: 48,
                height: 48,
                alignment: Alignment.topCenter,
                child: const Icon(Icons.location_on, size: 48, color: Brand.orange),
              ),
            ],
          ),
          SimpleAttributionLayer(
            builder: (_) => const Text('© OpenStreetMap contributors', style: TextStyle(fontSize: 10)),
          ),
        ],
      ),
    );
  }
}
