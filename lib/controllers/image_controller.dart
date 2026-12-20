import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:package_info_plus/package_info_plus.dart';

class PackageInfoController extends GetxController {
  static PackageInfoController get instance => Get.find();

  PackageInfo? _packageInfo;
  PackageInfo? get packageInfo => _packageInfo;

  XFile? _imgFile;
  XFile? get imgFile => _imgFile;
  final List<XFile> _images = [];
  List<XFile> get images => List.unmodifiable(_images);
  String? _imgUrl;
  String? get imgUrl => _imgUrl;

  @override
  void onInit() {
    initPackageInfo();
    super.onInit();
  }

  void setImageFile(XFile? imageFile) {
    _imgFile = imageFile;
    _images.clear();
    if (imageFile != null) {
      _images.add(imageFile);
    }
    update();
  }

  void addImage(XFile imageFile) {
    _images.add(imageFile);
    _imgFile = _images.isNotEmpty ? _images.first : null;
    update();
  }

  void removeImageAt(int index) {
    if (index < 0 || index >= _images.length) return;
    _images.removeAt(index);
    _imgFile = _images.isNotEmpty ? _images.first : null;
    update();
  }

  void clearImages() {
    _images.clear();
    _imgFile = null;
    update();
  }

  void setImageUrl({String? imgUrl}) {
    _imgUrl = imgUrl;
    update();
  }

  Future<void> initPackageInfo() async {
    _packageInfo = await PackageInfo.fromPlatform();
  }
}
