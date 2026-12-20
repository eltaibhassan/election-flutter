import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/utils/constants/image_string.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

class PageInfoHeader extends StatefulWidget {
  final List<String> images;
  const PageInfoHeader({super.key, required this.images});

  @override
  State<PageInfoHeader> createState() => _PageInfoHeaderState();
}

class _PageInfoHeaderState extends State<PageInfoHeader> {
  int _current = 0;
  List<Widget> imageSliders = [];
  final CarouselSliderController _controller = CarouselSliderController();
  @override
  Widget build(BuildContext context) {
    List<String> tempImage = [];

    for (var i = 0; i < widget.images.length; i++) {
      tempImage.add(widget.images[i]);
      imageSliders.add(buildCacheImage(widget.images[i]));
    }

    return Stack(
      children: [
        SizedBox(
          height: MediaQuery.of(context).size.width * .6,
          width: MediaQuery.of(context).size.width,
          child: CarouselSlider(
            items: imageSliders,
            carouselController: _controller,
            options: CarouselOptions(
              autoPlay: true,
              aspectRatio: 1.0,
              viewportFraction: 1.0,
              enlargeCenterPage: false,
              height: MediaQuery.of(context).size.width * .6,
              onPageChanged: (index, reason) {
                setState(() {
                  _current = index;
                });
              },
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: tempImage.asMap().entries.map((entry) {
              return GestureDetector(
                onTap: () => _controller.animateToPage(entry.key),
                child: Container(
                  width: 15.0,
                  height: 15.0,
                  margin: const EdgeInsets.symmetric(
                    vertical: 8.0,
                    horizontal: 4.0,
                  ),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(
                      alpha: _current == entry.key ? 0.9 : 0.3,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        // buildBack(top: 50),
        // buildSharePage(context, message: widget.shareMessage),
      ],
    );
  }

  Widget buildCacheImage(String url) {
    return Stack(
      children: [
        buildSliderCacheImage(url),
        Positioned(
          top: 0,
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            decoration: BoxDecoration(
              // borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.center,
                colors: [
                  Colors.black.withValues(alpha: .4),
                  Colors.grey.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget buildSliderCacheImage(String url) {
    return CachedNetworkImage(
      imageUrl: url,
      imageBuilder: (context, imageProvider) {
        return Container(
          decoration: BoxDecoration(
            // borderRadius: BorderRadius.circular(20),
            image: DecorationImage(image: imageProvider, fit: BoxFit.fill),
          ),
        );
      },
      placeholder: (context, url) =>
          const CupertinoActivityIndicator(animating: false, radius: 10),
      errorWidget: (context, url, error) => Image.asset(
        ThemeSettingController.instance.isLightTheme
            ? logoAssImage
            : logoAssImage,
        fit: BoxFit.fill,
      ),
    );
  }
}
