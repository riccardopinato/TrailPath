import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/infrastructure/permissions/runtime_permission_service.dart';

void main() {
  test('permission statuses preserve permanent denial and restriction', () {
    expect(
      permissionHealthFromStatus(PermissionStatus.granted),
      PermissionHealth.granted,
    );
    expect(
      permissionHealthFromStatus(PermissionStatus.denied),
      PermissionHealth.denied,
    );
    expect(
      permissionHealthFromStatus(PermissionStatus.permanentlyDenied),
      PermissionHealth.permanentlyDenied,
    );
    expect(
      permissionHealthFromStatus(PermissionStatus.restricted),
      PermissionHealth.restricted,
    );
    expect(
      permissionHealthFromStatus(PermissionStatus.limited),
      PermissionHealth.unknown,
    );
  });

  test('unverified or contradictory GPS checks cannot report granted', () {
    for (final value in <bool?>[false, null]) {
      expect(
        reconcileLocationHealth(PermissionHealth.granted, value),
        PermissionHealth.unknown,
      );
    }
    expect(
      reconcileLocationHealth(PermissionHealth.denied, true),
      PermissionHealth.unknown,
    );
    expect(
      reconcileLocationHealth(PermissionHealth.granted, true),
      PermissionHealth.granted,
    );
  });

  test('denial and unsupported status stay explicit', () {
    expect(
      reconcileLocationHealth(PermissionHealth.permanentlyDenied, false),
      PermissionHealth.permanentlyDenied,
    );
    expect(
      reconcileLocationHealth(PermissionHealth.unsupported, true),
      PermissionHealth.unsupported,
    );
  });
}
