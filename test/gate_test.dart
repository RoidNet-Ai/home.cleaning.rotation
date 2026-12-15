import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/iap_config.dart';
import 'package:home_cleaning_rotation/pro.dart';
import 'package:home_cleaning_rotation/rotation.dart';
import 'package:home_cleaning_rotation/upgrade/pro_store.dart';

/// The free app is the first two rooms and the paid tier is the whole
/// rotation. The gate is the provider the planner reads, so this is the test
/// that matters: a free rotation cannot reach a paid room from any screen.
void main() {
  final rooms = readRooms(File('assets/checklists.json').readAsStringSync());

  ProviderContainer container() => ProviderContainer(
    overrides: [catalogProvider.overrideWith((ref) async => rooms)],
  );

  test('a build with no store key locks nothing', () {
    // No RC key is compiled into a test build, so no one can be shown a lock
    // with no way to pay for it.
    expect(ProStore.instance.configured, isFalse);
    expect(ProStore.instance.gating, isFalse);
  });

  test('the free rotation is the first four rooms and nothing else', () async {
    ProStore.instance.debugSetPro(false);
    final c = container();
    addTearDown(c.dispose);
    await c.read(catalogProvider.future);
    final allowed = c.read(allowedRoomsProvider);
    expect(IAPConfig.freeRooms, 4);
    expect(allowed, hasLength(IAPConfig.freeRooms));
    expect(allowed.every((r) => r.routine), isTrue);
    expect(
      allowed.map((r) => r.id).toList(),
      rooms.where((r) => r.routine).take(4).map((r) => r.id).toList(),
    );
    expect(allowed.length, lessThan(rooms.length));
  });

  test('a purchase opens the whole rotation at once', () async {
    ProStore.instance.debugSetPro(false);
    final c = container();
    addTearDown(c.dispose);
    await c.read(catalogProvider.future);
    expect(c.read(allowedRoomsProvider), hasLength(IAPConfig.freeRooms));
    ProStore.instance.debugSetPro(true);
    expect(c.read(allowedRoomsProvider), hasLength(rooms.length));
    ProStore.instance.debugSetPro(false);
  });
}
