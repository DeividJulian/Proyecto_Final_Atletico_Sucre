// Attendance, payments, coach notes, announcements and club data. Field names follow the API.

DateTime _date(Object? value) => DateTime.parse(value as String);

class AttendanceRecord {
  const AttendanceRecord({required this.date, required this.status, required this.venueName, required this.startTime});

  final DateTime date;

  /// present | absent | late | excused
  final String status;
  final String venueName;
  final String startTime;

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) => AttendanceRecord(
        date: _date(json['session_date']),
        status: json['status'] as String,
        venueName: json['venue_name'] as String,
        startTime: json['start_time'] as String,
      );
}

class AttendanceSummary {
  const AttendanceSummary({
    required this.total,
    required this.present,
    required this.absent,
    required this.late,
    required this.excused,
    required this.rate,
    required this.records,
  });

  final int total;
  final int present;
  final int absent;
  final int late;
  final int excused;

  /// Percentage (present + late).
  final double rate;
  final List<AttendanceRecord> records;

  factory AttendanceSummary.fromJson(Map<String, dynamic> json) => AttendanceSummary(
        total: json['total'] as int,
        present: json['present'] as int,
        absent: json['absent'] as int,
        late: json['late'] as int,
        excused: json['excused'] as int,
        rate: (json['rate'] as num).toDouble(),
        records: (json['records'] as List<dynamic>)
            .map((item) => AttendanceRecord.fromJson(item as Map<String, dynamic>))
            .toList(),
      );
}

class MonthState {
  const MonthState({required this.year, required this.month, required this.monthName, required this.status});

  final int year;
  final int month;
  final String monthName;

  /// paid | in_review | due | overdue | not_enrolled | grace | upcoming
  final String status;

  bool get isPending => status == 'overdue' || status == 'due';

  factory MonthState.fromJson(Map<String, dynamic> json) => MonthState(
        year: json['year'] as int,
        month: json['month'] as int,
        monthName: json['month_name'] as String,
        status: json['status'] as String,
      );
}

class PaymentRecord {
  const PaymentRecord({
    required this.id,
    required this.concept,
    required this.periodYear,
    required this.periodMonth,
    required this.amount,
    required this.method,
    required this.paidOn,
    required this.status,
    required this.rejectionReason,
  });

  final int id;
  final String concept;
  final int? periodYear;
  final int? periodMonth;
  final int amount;
  final String method;
  final DateTime paidOn;

  /// pending_verification | verified | rejected
  final String status;
  final String? rejectionReason;

  factory PaymentRecord.fromJson(Map<String, dynamic> json) => PaymentRecord(
        id: json['id'] as int,
        concept: json['concept'] as String,
        periodYear: json['period_year'] as int?,
        periodMonth: json['period_month'] as int?,
        amount: json['amount'] as int,
        method: json['method'] as String,
        paidOn: _date(json['paid_on']),
        status: json['status'] as String,
        rejectionReason: json['rejection_reason'] as String?,
      );
}

class AccountStatus {
  const AccountStatus({
    required this.isUpToDate,
    required this.enrollmentPaid,
    required this.overdueMonths,
    required this.amountDue,
    required this.months,
    required this.payments,
  });

  final bool isUpToDate;
  final bool enrollmentPaid;
  final int overdueMonths;
  final int amountDue;
  final List<MonthState> months;
  final List<PaymentRecord> payments;

  factory AccountStatus.fromJson(Map<String, dynamic> json) => AccountStatus(
        isUpToDate: json['is_up_to_date'] as bool,
        enrollmentPaid: json['enrollment_paid'] as bool,
        overdueMonths: json['overdue_months'] as int,
        amountDue: json['amount_due'] as int,
        months: (json['months'] as List<dynamic>)
            .map((item) => MonthState.fromJson(item as Map<String, dynamic>))
            .toList(),
        payments: (json['payments'] as List<dynamic>)
            .map((item) => PaymentRecord.fromJson(item as Map<String, dynamic>))
            .toList(),
      );
}

class CoachNote {
  const CoachNote({required this.date, required this.content});

  final DateTime date;
  final String content;

  factory CoachNote.fromJson(Map<String, dynamic> json) =>
      CoachNote(date: _date(json['note_date']), content: json['content'] as String);
}

class Announcement {
  const Announcement({
    required this.id,
    required this.categoryName,
    required this.title,
    required this.body,
    required this.createdAt,
  });

  final int id;

  /// Null = for the whole club.
  final String? categoryName;
  final String title;
  final String body;
  final DateTime createdAt;

  factory Announcement.fromJson(Map<String, dynamic> json) => Announcement(
        id: json['id'] as int,
        categoryName: json['category_name'] as String?,
        title: json['title'] as String,
        body: json['body'] as String,
        createdAt: _date(json['created_at']),
      );
}

/// /public/club: WhatsApp of the club, fees and how to pay.
class ClubInfo {
  const ClubInfo({
    required this.whatsapp,
    required this.enrollmentFee,
    required this.dueDay,
    required this.nequiNumber,
    required this.nequiHolder,
    required this.paymentContactMessage,
    this.monthlyFee = 0,
    this.dataPolicyVersion = '',
    this.dataPolicyText = '',
  });

  /// "57XXXXXXXXXX"
  final String whatsapp;
  final int enrollmentFee;
  final int dueDay;
  final String? nequiNumber;
  final String? nequiHolder;
  final String? paymentContactMessage;
  final int monthlyFee;

  /// Ley 1581: the text the family accepts when signing up, and its version.
  final String dataPolicyVersion;
  final String dataPolicyText;

  factory ClubInfo.fromJson(Map<String, dynamic> json) => ClubInfo(
        whatsapp: json['whatsapp'] as String,
        enrollmentFee: json['enrollment_fee'] as int,
        dueDay: json['due_day'] as int,
        nequiNumber: json['nequi_number'] as String?,
        nequiHolder: json['nequi_holder'] as String?,
        paymentContactMessage: json['payment_contact_message'] as String?,
        monthlyFee: json['monthly_fee'] as int? ?? 0,
        dataPolicyVersion: json['data_policy_version'] as String? ?? '',
        dataPolicyText: json['data_policy_text'] as String? ?? '',
      );
}
