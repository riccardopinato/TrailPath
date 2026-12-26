import 'dart:io';

import 'package:permission_handler/permission_handler.dart';
import 'package:trail_path/core/domain/models.dart';

PermissionHealth permissionHealthFromStatus(PermissionStatus status) {
  if (status.isGranted) return PermissionHealth.granted;
  if (status.isPermanentlyDenied) return PermissionHealth.permanentlyDenied;
  if (status.isRestricted) return PermissionHealth.restricted;
  if (status.isDenied) return PermissionHealth.denied;
  return PermissionHealth.unknown;
}

PermissionHealth reconcileLocationHealth(
  PermissionHealth permission,
  bool? engineGranted,
) {
  if (permission == PermissionHealth.unsupported) return permission;
  if (permission == PermissionHealth.granted && engineGranted != true) {
    return PermissionHealth.unknown;
  }
  if (engineGranted == true && permission != PermissionHealth.granted) {
    return PermissionHealth.unknown;
  }
  return permission;
}

class RuntimePermissionService {
  const RuntimePermissionService();

  Future<PermissionHealth> inspectPermission(Permission permission) async {
    if (!Platform.isAndroid) return PermissionHealth.unsupported;
    try {
      return permissionHealthFromStatus(await permission.status);
    } on Object {
      return PermissionHealth.unknown;
    }
  }

  Future<void> prepareRecording() async {
    if (!Platform.isAndroid) {
      return;
    }

    final notification = await Permission.notification.status;
    if (notification.isDenied) {
      await Permission.notification.request();
    }

    var location = await Permission.locationWhenInUse.status;
    if (location.isDenied) {
      location = await Permission.locationWhenInUse.request();
    }

    if (!location.isGranted) {
      if (location.isPermanentlyDenied) {
        throw const RecordingPermissionException(
          'Location permission is permanently denied. Open Android app settings and enable location for TrailPath.',
        );
      }
      throw const RecordingPermissionException(
        'Location permission is required to record a trail.',
      );
    }
  }

  Future<bool> openSettings() => openAppSettings();
}

class RecordingPermissionException implements Exception {
  const RecordingPermissionException(this.message);

  final String message;

  @override
  String toString() => message;
}
