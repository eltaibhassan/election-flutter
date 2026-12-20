// stages.dart

class Stages {
  Stages._();

  static const String voterListDisplayObjections = 'VoterListDisplayObjections';
  static const String publicationFinalVoterList = 'PublicationFinalVoterList';
  static const String candidateNominations = 'CandidateNominations';
  static const String confirmAndWithdrow = 'ConfirmAndWithdrow';
  static const String publicationCandidatesListObjections =
      'PublicationCandidatesListObjections';
  static const String publicationFinalCandidatesList =
      'PublicationFinalCandidatesList';
  static const String voting = 'Voting';
  static const String publicationResultsObjections =
      'PublicationResultsObjections';
  static const String publicationFinalResults = 'PublicationFinalResults';

  static const List<String> keys = <String>[
    voterListDisplayObjections,
    publicationFinalVoterList,
    candidateNominations,
    confirmAndWithdrow,
    publicationCandidatesListObjections,
    publicationFinalCandidatesList,
    voting,
    publicationResultsObjections,
    publicationFinalResults,
  ];

  static bool isValid(String? value) => value != null && keys.contains(value);
}
