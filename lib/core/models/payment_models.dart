/// FLEET1's bank account, as the owner of FLEET1 saved it on the server.
class BankDetails {
  final String accountName, accountNumber, ifsc, bankName;
  const BankDetails({
    required this.accountName,
    required this.accountNumber,
    required this.ifsc,
    required this.bankName,
  });
}

enum ClaimStatus { checking, received, notReceived, returned, closed }

/// The bank reference (UTR) a customer entered after paying. It never marks a
/// bill as paid: only money seen in FLEET1's account does.
class PaymentClaim {
  final String id, utr;
  final int amount;
  final ClaimStatus status;
  final String? note;
  final DateTime createdAt;
  const PaymentClaim({
    required this.id,
    required this.utr,
    required this.amount,
    required this.status,
    required this.createdAt,
    this.note,
  });

  String get statusLabel => switch (status) {
    ClaimStatus.checking => 'Payment being checked',
    ClaimStatus.received => 'Received',
    ClaimStatus.notReceived => 'Not received',
    ClaimStatus.returned => 'Returned by the bank',
    ClaimStatus.closed => 'Closed: paid another way',
  };
}

class BillToPay {
  final String id, number, shipmentCode;
  final int total, left;
  const BillToPay({
    required this.id,
    required this.number,
    required this.shipmentCode,
    required this.total,
    required this.left,
  });
}

/// Everything needed to pay one or more bills with one bank transfer.
class PaymentDetails {
  /// Null until FLEET1 has saved its bank account.
  final BankDetails? bank;

  /// Ties the transfer to exactly these bills.
  final String reference;
  final int amount;
  final List<BillToPay> bills;
  final List<PaymentClaim> claims;

  /// Only an owner of the company may enter the bank reference.
  final bool canReport;
  const PaymentDetails({
    required this.bank,
    required this.reference,
    required this.amount,
    required this.bills,
    required this.claims,
    required this.canReport,
  });
}
