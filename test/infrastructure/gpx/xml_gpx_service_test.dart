import 'package:flutter_test/flutter_test.dart';
import 'package:trail_path/infrastructure/gpx/xml_gpx_service.dart';

void main() {
  const service = XmlGpxService();

  test('parses namespaced GPX track with elevation and time', () async {
    const xml = '''
<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1" xmlns="http://www.topografix.com/GPX/1/1">
  <metadata><name>Mountain Loop</name></metadata>
  <trk>
    <name>Ignored fallback</name>
    <trkseg>
      <trkpt lat="45.0000" lon="11.0000"><ele>100.5</ele><time>2026-09-22T10:00:00Z</time></trkpt>
      <trkpt lat="45.0100" lon="11.0100"><ele>130.0</ele><time>2026-09-22T10:10:00Z</time></trkpt>
    </trkseg>
  </trk>
</gpx>
''';

    final document = await service.parse(xml);

    expect(document.name, 'Mountain Loop');
    expect(document.points, hasLength(2));
    expect(document.points.first.elevationMeters, 100.5);
    expect(document.points.last.timestamp?.toUtc().year, 2026);
  });

  test('falls back to route points when track points are absent', () async {
    const xml = '''
<gpx version="1.1">
  <rte>
    <name>Road Route</name>
    <rtept lat="45.0" lon="11.0"/>
    <rtept lat="45.1" lon="11.1"/>
  </rte>
</gpx>
''';

    final document = await service.parse(xml);

    expect(document.name, 'Road Route');
    expect(document.points, hasLength(2));
  });

  test('exports and reparses a GPX document', () async {
    const source = '''
<gpx version="1.1">
  <trk><name>Roundtrip</name><trkseg>
    <trkpt lat="45.0" lon="11.0"><ele>100</ele></trkpt>
    <trkpt lat="45.1" lon="11.1"><ele>120</ele></trkpt>
  </trkseg></trk>
</gpx>
''';

    final parsed = await service.parse(source);
    final exported = await service.export(parsed);
    final reparsed = await service.parse(exported);

    expect(exported, contains('creator="TrailPath"'));
    expect(reparsed.name, 'Roundtrip');
    expect(reparsed.points, hasLength(2));
    expect(reparsed.points.last.elevationMeters, 120);
  });

  test(
    'rejects invalid coordinates instead of bridging a missing leg',
    () async {
      const badPoints = [
        '<trkpt lat="NaN" lon="11.001"/>',
        '<trkpt lat="45.001" lon="NaN"/>',
        '<trkpt lat="Infinity" lon="11.001"/>',
        '<trkpt lat="45.001" lon="-Infinity"/>',
        '<trkpt lat="91" lon="11.001"/>',
        '<trkpt lat="45.001" lon="-181"/>',
        '<trkpt lat="45.001"/>',
        '<trkpt lat="bad" lon="11.001"/>',
      ];

      for (final badPoint in badPoints) {
        final xml =
            '''
<gpx version="1.1">
  <trk><trkseg>
    <trkpt lat="45.0" lon="11.0"/>
    $badPoint
    <trkpt lat="45.002" lon="11.002"/>
  </trkseg></trk>
</gpx>
''';
        await expectLater(
          service.parse(xml),
          throwsA(
            isA<GpxException>().having(
              (error) => error.message,
              'message',
              contains('invalid route coordinate'),
            ),
          ),
          reason: badPoint,
        );
      }
    },
  );

  test('rejects non-finite route and waypoint fallback coordinates', () async {
    for (final pointType in ['rtept', 'wpt']) {
      final points =
          '<$pointType lat="45.0" lon="11.0"/>'
          '<$pointType lat="NaN" lon="11.1"/>';
      final body = pointType == 'rtept' ? '<rte>$points</rte>' : points;
      await expectLater(
        service.parse('<gpx version="1.1">$body</gpx>'),
        throwsA(isA<GpxException>()),
      );
    }
  });

  test(
    'preserves selected family precedence and multiple segment order',
    () async {
      const track = '''
<gpx version="1.1">
  <trk><trkseg>
    <trkpt lat="45.0" lon="11.0"/>
    <trkpt lat="45.001" lon="11.001"/>
  </trkseg><trkseg>
    <trkpt lat="45.002" lon="11.002"/>
    <trkpt lat="45.003" lon="11.003"/>
  </trkseg></trk>
  <rte><rtept lat="NaN" lon="11.1"/><rtept lat="45.1" lon="11.2"/></rte>
  <wpt lat="bad" lon="11.0"/>
</gpx>
''';
      final parsed = await service.parse(track);
      expect(parsed.points.map((point) => point.latitude).toList(), [
        45.0,
        45.001,
        45.002,
        45.003,
      ]);

      const fallback = '''
<gpx version="1.1">
  <trk><trkseg><trkpt lat="NaN" lon="11.0"/></trkseg></trk>
  <rte>
    <rtept lat="45.1" lon="11.1"/>
    <rtept lat="45.2" lon="11.2"/>
  </rte>
</gpx>
''';
      final route = await service.parse(fallback);
      expect(route.points.map((point) => point.latitude).toList(), [
        45.1,
        45.2,
      ]);
    },
  );

  test(
    'invalid optional altitude remains unknown without losing geometry',
    () async {
      const xml = '''
<gpx version="1.1"><trk><trkseg>
  <trkpt lat="45.0" lon="11.0"><ele>100.5</ele></trkpt>
  <trkpt lat="45.001" lon="11.001"><ele>NaN</ele></trkpt>
  <trkpt lat="45.002" lon="11.002"><ele>Infinity</ele></trkpt>
  <trkpt lat="45.003" lon="11.003"><ele>-Infinity</ele></trkpt>
  <trkpt lat="45.004" lon="11.004"><ele>bad</ele></trkpt>
  <trkpt lat="45.005" lon="11.005"><ele>-12.5</ele></trkpt>
</trkseg></trk></gpx>
''';
      final document = await service.parse(xml);
      expect(document.points, hasLength(6));
      expect(document.points.map((point) => point.elevationMeters).toList(), [
        100.5,
        null,
        null,
        null,
        null,
        -12.5,
      ]);
      expect(document.points[1].latitude, 45.001);
      final reparsed = await service.parse(await service.export(document));
      expect(reparsed.points.map((point) => point.elevationMeters).toList(), [
        100.5,
        null,
        null,
        null,
        null,
        -12.5,
      ]);
    },
  );

  test('rejects GPX files without usable route points', () async {
    await expectLater(
      service.parse('<gpx version="1.1"><metadata/></gpx>'),
      throwsA(isA<GpxException>()),
    );
  });
}
