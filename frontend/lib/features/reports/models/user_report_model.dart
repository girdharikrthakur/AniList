class UserReportModel {
  final String ticketId;
  final String category;
  final String severity;
  final String status;
  final String title;
  final String description;
  final String? stepsToReproduce;
  final String? expectedBehavior;
  final String? actualBehavior;
  final String? targetType;
  final String? targetId;
  final String? screenshotUrl;
  final String? resolutionSummary;
  final DateTime createdAt;
  final DateTime? resolvedAt;

  const UserReportModel({
    required this.ticketId,
    required this.category,
    required this.severity,
    required this.status,
    required this.title,
    required this.description,
    this.stepsToReproduce,
    this.expectedBehavior,
    this.actualBehavior,
    this.targetType,
    this.targetId,
    this.screenshotUrl,
    this.resolutionSummary,
    required this.createdAt,
    this.resolvedAt,
  });

  factory UserReportModel.fromJson(Map<String, dynamic> json) {
    return UserReportModel(
      ticketId: (json['ticket_id'] as String?) ?? '',
      category: (json['category'] as String?) ?? 'other',
      severity: (json['severity'] as String?) ?? 'medium',
      status: (json['status'] as String?) ?? 'open',
      title: (json['title'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      stepsToReproduce: json['steps_to_reproduce'] as String?,
      expectedBehavior: json['expected_behavior'] as String?,
      actualBehavior: json['actual_behavior'] as String?,
      targetType: json['target_type'] as String?,
      targetId: json['target_id'] as String?,
      screenshotUrl: json['screenshot_url'] as String?,
      resolutionSummary: json['resolution_summary'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      resolvedAt: json['resolved_at'] != null
          ? DateTime.tryParse(json['resolved_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'ticket_id': ticketId,
      'category': category,
      'severity': severity,
      'status': status,
      'title': title,
      'description': description,
      'steps_to_reproduce': stepsToReproduce,
      'expected_behavior': expectedBehavior,
      'actual_behavior': actualBehavior,
      'target_type': targetType,
      'target_id': targetId,
      'screenshot_url': screenshotUrl,
      'resolution_summary': resolutionSummary,
      'created_at': createdAt.toIso8601String(),
      'resolved_at': resolvedAt?.toIso8601String(),
    };
  }
}
