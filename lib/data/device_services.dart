import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import 'complaint_repository.dart';

/// ตำแหน่ง GPS และกล้อง/คลังภาพของเครื่อง (แยกไว้เพื่อเทสต์ได้)
abstract class DeviceServices {
  /// ตำแหน่งปัจจุบัน หรือ null ถ้าไม่ได้รับอนุญาต/หาไม่เจอ
  Future<LatLng?> currentPosition();

  /// ถ่ายรูป (camera = true) หรือเลือกจากคลังภาพ
  Future<ComplaintPhoto?> pickPhoto({required bool camera});
}

class RealDeviceServices implements DeviceServices {
  final _picker = ImagePicker();

  @override
  Future<LatLng?> currentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return null;
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return LatLng(pos.latitude, pos.longitude);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<ComplaintPhoto?> pickPhoto({required bool camera}) async {
    final f = await _picker.pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 75,
    );
    if (f == null) return null;
    return ComplaintPhoto(await f.readAsBytes());
  }
}
