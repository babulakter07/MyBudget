/// A tracked income with what has been taken out of it.
class TrackerSummary {
  const TrackerSummary({
    required this.id,
    required this.incomeTransactionId,
    required this.title,
    required this.date,
    required this.accountId,
    required this.accountName,
    required this.receivedMinor,
    required this.usedMinor,
  });

  final int id;
  final int incomeTransactionId;

  /// The income's title, else its source.
  final String title;

  /// 'yyyy-MM-dd'
  final String date;
  final int accountId;
  final String accountName;
  final int receivedMinor;
  final int usedMinor;

  int get remainingMinor => receivedMinor - usedMinor;
}

/// One line of a tracker.
class TrackerEntry {
  const TrackerEntry({
    required this.id,
    required this.purposeId,
    required this.purposeName,
    required this.amountMinor,
    required this.date,
    this.note,
    this.transactionId,
    this.isTransfer = false,
  });

  final int id;
  final int purposeId;
  final String purposeName;
  final int amountMinor;

  /// 'yyyy-MM-dd'
  final String date;
  final String? note;

  /// The linked expense or transfer; null for a set-aside line.
  final int? transactionId;
  final bool isTransfer;

  bool get isSetAside => transactionId == null;
}

class FlowPurpose {
  const FlowPurpose({
    required this.id,
    required this.name,
    required this.isSetAside,
    required this.isActive,
  });

  final int id;
  final String name;
  final bool isSetAside;
  final bool isActive;
}

/// An income that can be tracked.
class TrackableIncome {
  const TrackableIncome({
    required this.transactionId,
    required this.title,
    required this.date,
    required this.amountMinor,
  });

  final int transactionId;
  final String title;
  final String date;
  final int amountMinor;
}
