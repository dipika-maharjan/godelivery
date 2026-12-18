/// Result of applying a campaign code (`CampaignJoinResultDto`).
class CampaignJoinResult {
  const CampaignJoinResult({
    required this.status,
    required this.message,
    this.campaignName,
    this.code,
  });

  factory CampaignJoinResult.fromJson(Map<String, dynamic> json) =>
      CampaignJoinResult(
        status: json['status'] as String? ?? 'REJECTED',
        message: json['message'] as String? ?? '',
        campaignName: json['campaignName'] as String?,
        code: json['code'] as String?,
      );

  /// JOINED, ALREADY_JOINED, REJECTED or PENDING_SIGNUP.
  final String status;
  final String message;
  final String? campaignName;
  final String? code;

  bool get joined => status == 'JOINED' || status == 'ALREADY_JOINED';
}
