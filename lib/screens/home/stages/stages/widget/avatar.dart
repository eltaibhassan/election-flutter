import 'package:election/utils/constants/sizes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:election/utils/widget/cach_network.dart';

class VoterAvatar extends StatelessWidget {
  final String imageUrl;
  final double size;
  const VoterAvatar({super.key, required this.imageUrl, required this.size});

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        SizedBox(
          width: size - 1,
          height: size - 1,
          child: cachedHightWidthNetworkImage(
            mediaUrl: imageUrl,
            radiusR: myRadius,
          ),
        ),
      ],
    );
  }
}
