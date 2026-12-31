import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/icon_set.dart';
import 'package:egeon_mobile/commons/touch_icons.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'todo ícone só do celular tem desenho no icons.json, dentro da grade',
    () {
      final set = EgIconSet.current;
      for (final icon in const [
        TouchIcons.home,
        TouchIcons.library,
        TouchIcons.benches,
        TouchIcons.nodes,
        TouchIcons.laptop,
        EgIcons.settings,
      ]) {
        final shape = set.shapeOf(icon);
        expect(shape, isNotNull, reason: icon.name);
        for (final metric in shape!.path.computeMetrics()) {
          for (var at = 0.0; at <= metric.length; at += 0.25) {
            final p = metric.getTangentForOffset(at)!.position;
            expect(p.dx, inInclusiveRange(1, set.grid - 1), reason: icon.name);
            expect(p.dy, inInclusiveRange(1, set.grid - 1), reason: icon.name);
          }
        }
      }
    },
  );
}
