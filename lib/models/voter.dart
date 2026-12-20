// voter_model.dart

import 'package:election/models/voters.dart';

class VoterResponse {
  final VotersModel data;
  VoterResponse({required this.data});
  factory VoterResponse.fromJson(Map<String, dynamic> json) {
    return VoterResponse(data: VotersModel.fromJson(json));
  }
}
