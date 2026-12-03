// Data of the coach and admin panels. Field names follow the API.

class CategoryItem {
  const CategoryItem({required this.id, required this.name, required this.yearFrom, required this.yearTo, this.gender = 'mixed',
      this.coachId, this.isActive = true});

  final int id;
  final String name;
  final int yearFrom;
  final int yearTo;
  final String gender;
  final int? coachId;
  final bool isActive;

  factory CategoryItem.fromJson(Map<String, dynamic> json) => CategoryItem(
        id: json['id'] as int,
        name: json['name'] as String,
        yearFrom: json['birth_year_from'] as int,
        yearTo: json['birth_year_to'] as int,
        gender: json['gender'] as String? ?? 'mixed',
        coachId: json['coach_id'] as int?,
        isActive: json['is_active'] as bool? ?? true,
      );
}

class AttendanceRow {
  AttendanceRow({required this.playerId, required this.playerName, required this.jerseyNumber, required this.status});

  final int playerId;
  final String playerName;
  final int? jerseyNumber;

  /// present | absent | late | excused, or null (not marked yet)
  String? status;

  factory AttendanceRow.fromJson(Map<String, dynamic> json) => AttendanceRow(
        playerId: json['player_id'] as int,
        playerName: json['player_name'] as String,
        jerseyNumber: json['jersey_number'] as int?,
        status: json['status'] as String?,
      );
}

class AttendanceSheet {
  const AttendanceSheet({required this.sessionId, required this.date, required this.categoryName, required this.rows});

  final int sessionId;
  final DateTime date;
  final String categoryName;
  final List<AttendanceRow> rows;

  int get pending => rows.where((r) => r.status == null).length;

  factory AttendanceSheet.fromJson(Map<String, dynamic> json) => AttendanceSheet(
        sessionId: json['session_id'] as int,
        date: DateTime.parse(json['session_date'] as String),
        categoryName: json['category_name'] as String,
        rows: (json['rows'] as List<dynamic>).map((r) => AttendanceRow.fromJson(r as Map<String, dynamic>)).toList(),
      );

  /// Body of the single save request (only the marked rows).
  List<Map<String, dynamic>> records() => [
        for (final r in rows)
          if (r.status != null) {'player_id': r.playerId, 'status': r.status},
      ];
}

/// A notice as the coach and the admin manage it.
class AnnouncementItem {
  const AnnouncementItem({
    required this.id,
    required this.categoryId,
    required this.categoryName,
    required this.title,
    required this.body,
    required this.createdAt,
    this.expiresAt,
  });

  final int id;
  final int? categoryId;
  final String? categoryName;
  final String title;
  final String body;
  final DateTime createdAt;
  final DateTime? expiresAt;

  factory AnnouncementItem.fromJson(Map<String, dynamic> json) => AnnouncementItem(
        id: json['id'] as int,
        categoryId: json['category_id'] as int?,
        categoryName: json['category_name'] as String?,
        title: json['title'] as String,
        body: json['body'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
        expiresAt: json['expires_at'] == null ? null : DateTime.parse(json['expires_at'] as String),
      );

  /// Text ready to paste in the category's WhatsApp group.
  String shareText() => '📣 *$title*\n${categoryName ?? 'Todo el club'} · Club Atlético Sucre\n\n$body';
}
