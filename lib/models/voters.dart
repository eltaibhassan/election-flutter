// voter_model.dart
import 'package:election/utils/function/bio_text.dart';
import 'package:election/models/nomination_allowance.dart';

/// Pagination meta: { page, limit, total, pages }
class VotersMeta {
  final int page;
  final int limit;
  final int total;
  final int pages;
  final Map<String, NominationAllowance> participationAllowances;

  VotersMeta({
    required this.page,
    required this.limit,
    required this.total,
    required this.pages,
    this.participationAllowances = const {},
  });

  factory VotersMeta.fromJson(Map<String, dynamic> json) {
    return VotersMeta(
      page: (json['page'] as num?)?.toInt() ?? 1,
      limit: (json['limit'] as num?)?.toInt() ?? 20,
      total: (json['total'] as num?)?.toInt() ?? 0,
      pages: (json['pages'] as num?)?.toInt() ?? 1,
      participationAllowances:
          (json['participationAllowances'] as Map<String, dynamic>? ?? const {})
              .map(
                (id, value) => MapEntry(
                  id,
                  NominationAllowance.fromJson(
                    Map<String, dynamic>.from(value as Map),
                  ),
                ),
              ),
    );
  }

  Map<String, dynamic> toJson() => {
    'page': page,
    'limit': limit,
    'total': total,
    'pages': pages,
    'participationAllowances': participationAllowances.map(
      (id, value) => MapEntry(id, value.toJson()),
    ),
  };
}

class VotersResponse {
  final List<VotersModel> data;
  final VotersMeta meta;

  VotersResponse({required this.data, VotersMeta? meta})
    : meta = meta ?? VotersMeta(page: 1, limit: 20, total: 0, pages: 1);

  factory VotersResponse.fromJson(Map<String, dynamic> json) {
    return VotersResponse(
      data: ((json['data'] as List?) ?? const [])
          .map((e) => VotersModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      meta: json['meta'] != null && json['meta'] is Map<String, dynamic>
          ? VotersMeta.fromJson(json['meta'] as Map<String, dynamic>)
          : null,
    );
  }
}

/// enums (عدّل القيم لتطابق @/_mock عندك)
enum VCandidateStatus {
  ready,
  nominated,
  seconded,
  withdrawn,
  confirmed,
  excluded,
}

VCandidateStatus vCandidateStatusFromJson(dynamic v) {
  final s = (v ?? '').toString();
  switch (s) {
    case 'Ready':
      return VCandidateStatus.ready;
    case 'Nominated':
      return VCandidateStatus.nominated;
    case 'Seconded':
      return VCandidateStatus.seconded;
    case 'Withdrawn':
      return VCandidateStatus.withdrawn;
    case 'Confirmed':
      return VCandidateStatus.confirmed;
    case 'Excluded':
      return VCandidateStatus.excluded;
    default:
      return VCandidateStatus.ready;
  }
}

String vCandidateStatusToJson(VCandidateStatus v) {
  switch (v) {
    case VCandidateStatus.ready:
      return 'Ready';
    case VCandidateStatus.nominated:
      return 'Nominated';
    case VCandidateStatus.seconded:
      return 'Seconded';
    case VCandidateStatus.withdrawn:
      return 'Withdrawn';
    case VCandidateStatus.confirmed:
      return 'Confirmed';
    case VCandidateStatus.excluded:
      return 'Excluded';
  }
}

enum VElectionStatus { registered, attended, voted }

VElectionStatus vElectionStatusFromJson(dynamic v) {
  final s = (v ?? '').toString();
  switch (s) {
    case 'Registered':
      return VElectionStatus.registered;
    case 'Attended':
      return VElectionStatus.attended;
    case 'Voted':
      return VElectionStatus.voted;
    default:
      return VElectionStatus.registered;
  }
}

String vElectionStatusToJson(VElectionStatus v) {
  switch (v) {
    case VElectionStatus.registered:
      return 'Registered';
    case VElectionStatus.attended:
      return 'Attended';
    case VElectionStatus.voted:
      return 'Voted';
  }
}

enum AttendedStatus { attended, notAttended }

AttendedStatus vAttendedStatusFromJson(dynamic v) {
  final s = (v ?? '').toString();
  switch (s) {
    case 'Attended':
      return AttendedStatus.attended;
    case 'NotAttended':
      return AttendedStatus.notAttended;
    default:
      return AttendedStatus.notAttended;
  }
}

String vAttendedStatusToJson(AttendedStatus v) {
  switch (v) {
    case AttendedStatus.attended:
      return 'Attended';
    case AttendedStatus.notAttended:
      return 'NotAttended';
  }
}

enum VoteStatus { voted, notVoted }

VoteStatus vVoteStatusFromJson(dynamic v) {
  final s = (v ?? '').toString();
  switch (s) {
    case 'Voted':
      return VoteStatus.voted;
    case 'NotVoted':
      return VoteStatus.notVoted;
    default:
      return VoteStatus.notVoted;
  }
}

String vVoteStatusToJson(VoteStatus v) {
  switch (v) {
    case VoteStatus.voted:
      return 'Voted';
    case VoteStatus.notVoted:
      return 'NotVoted';
  }
}

/// Display text shown when a voter has no biography. The backend omits `bio`
/// for voters who never wrote one, so this is a *display* default and must
/// never be treated as the voter's own text (it would be saved back).
const String kNoBioPlaceholder = 'لا يوجد وصف';

class VotersModel {
  final String electionId;
  final String id;
  final String fullName;
  final String photoURL;
  final String cv;
  final String phone;
  final String bio;
  final NominatedModel? nominatedBy;
  final NominatedModel? secondedBy;
  final VCandidateStatus vCandidateStatus;
  final AttendedStatus attendedStatus;
  final VoteStatus voteStatus;
  final bool canbeCandidate;

  VotersModel({
    this.electionId = '',
    required this.id,
    required this.fullName,
    required this.photoURL,
    required this.cv,
    required this.phone,
    required this.bio,
    required this.nominatedBy,
    required this.secondedBy,
    required this.vCandidateStatus,
    required this.attendedStatus,
    required this.voteStatus,
    required this.canbeCandidate,
  });

  factory VotersModel.fromJson(Map<String, dynamic> json) {
    return VotersModel(
      electionId: (json['electionId'] ?? '').toString(),
      id: (json['_id'] ?? '').toString(),
      fullName: (json['fullName'] ?? '').toString(),
      photoURL: (json['photoURL'] ?? json['photo'] ?? '').toString(),
      cv: (json['cv'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      bio: json['bio'] == null
          ? kNoBioPlaceholder
          : bioToPlainText(json['bio'].toString()),
      nominatedBy: json['nominatedBy'] != null
          ? NominatedModel.fromJson(json['nominatedBy'])
          : null,
      secondedBy: json['secondedBy'] != null
          ? NominatedModel.fromJson(json['secondedBy'])
          : null,
      vCandidateStatus: vCandidateStatusFromJson(json['vCandidateStatus']),
      attendedStatus: vAttendedStatusFromJson(json['attendedStatus']),
      voteStatus: vVoteStatusFromJson(json['voteStatus']),
      canbeCandidate: (json['canbeCandidate'] ?? true) as bool,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'fullName': fullName,
      'photoURL': photoURL,
      'cv': cv,
      'phone': phone,
      'bio': bio,
      'nominatedBy': nominatedBy?.toJson(),
      'secondedBy': secondedBy?.toJson(),
      'vCandidateStatus': vCandidateStatusToJson(vCandidateStatus),
      'attendedStatus': vAttendedStatusToJson(attendedStatus),
      'voteStatus': vVoteStatusToJson(voteStatus),
      'canbeCandidate': canbeCandidate,
    };
  }

  @override
  String toString() {
    return 'VoterModel(id: $id, fullName: $fullName, phone: $phone, vCandidateStatus: $vCandidateStatus, attendedStatus: $attendedStatus, voteStatus: $voteStatus)';
  }

  VotersModel copyWith({
    String? id,
    String? uid,
    String? fullName,
    String? nFullName,
    String? photoURL,
    String? cv,
    String? phone,
    String? deviceToken,
    String? bio,
    String? catId,
    String? nominatedBy,
    String? secondedBy,
    VCandidateStatus? vCandidateStatus,
    AttendedStatus? attendedStatus,
    VoteStatus? voteStatus,
    bool? canbeCandidate,
    String? createdBy,
    int? createdAt,
    int? updatedAt,
  }) {
    return VotersModel(
      electionId: electionId,
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      photoURL: photoURL ?? this.photoURL,
      cv: cv ?? this.cv,
      phone: phone ?? this.phone,
      bio: bio ?? this.bio,
      // Omitted arguments keep the current value (they used to reset to null).
      nominatedBy: nominatedBy != null
          ? NominatedModel.fromJson(nominatedBy as Map<String, dynamic>)
          : this.nominatedBy,
      secondedBy: secondedBy != null
          ? NominatedModel.fromJson(secondedBy as Map<String, dynamic>)
          : this.secondedBy,
      vCandidateStatus: vCandidateStatus ?? this.vCandidateStatus,
      attendedStatus: attendedStatus ?? this.attendedStatus,
      voteStatus: voteStatus ?? this.voteStatus,
      canbeCandidate: canbeCandidate ?? this.canbeCandidate,
    );
  }
}

class NominatedModel {
  final String id;
  final String fullName;

  NominatedModel({required this.id, required this.fullName});

  factory NominatedModel.fromJson(Map<String, dynamic> json) {
    return NominatedModel(
      id: (json['_id'] ?? '').toString(),
      fullName: (json['fullName'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {'_id': id, 'fullName': fullName};
  }

  @override
  String toString() {
    return 'NominatedModel(id: $id, fullName: $fullName)';
  }

  NominatedModel copyWith({String? id, String? fullName}) {
    return NominatedModel(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
    );
  }
}
