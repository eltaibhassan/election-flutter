import 'package:election/screens/home/stages/election_main.dart';
import 'package:get/get.dart';
import 'package:election/screens/more/more_page.dart';
import 'package:election/screens/polls/polls.dart';

class WelcomeController extends GetxController {
  static WelcomeController get instance => Get.find();

  var currentIndex = 0.obs;

  var screens = [const ElectionMain(), const PollsScreen(), const MorePage()];
}
