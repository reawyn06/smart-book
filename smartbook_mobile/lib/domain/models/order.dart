class Order {
  final String id;
  final String userId;
  final String bookId;
  final double amount;
  final String currency;
  final String status;
  final int? orderCode;
  final String? paymentUrl;
  final String? qrCode;
  final DateTime? createdAt;

  Order({
    required this.id,
    required this.userId,
    required this.bookId,
    required this.amount,
    required this.currency,
    required this.status,
    this.orderCode,
    this.paymentUrl,
    this.qrCode,
    this.createdAt,
  });

  factory Order.fromJson(Map<String, dynamic> json) {
    return Order(
      id: json['id'] ?? '',
      userId: json['user_id'] ?? '',
      bookId: json['book_id'] ?? '',
      amount: double.tryParse(json['amount'].toString()) ?? 0.0,
      currency: json['currency'] ?? 'VND',
      status: json['status'] ?? 'PENDING',
      orderCode: json['order_code'] != null
          ? int.tryParse(json['order_code'].toString())
          : null,
      paymentUrl: json['payment_url'],
      qrCode: json['qr_code'],
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }
}

class OrderStatusInfo {
  final String orderId;
  final String bookId;
  final String status;
  final double amount;
  final String currency;
  final bool hasPurchased;
  final String? transactionStatus;

  OrderStatusInfo({
    required this.orderId,
    required this.bookId,
    required this.status,
    required this.amount,
    required this.currency,
    required this.hasPurchased,
    this.transactionStatus,
  });

  factory OrderStatusInfo.fromJson(Map<String, dynamic> json) {
    return OrderStatusInfo(
      orderId: json['order_id'] ?? '',
      bookId: json['book_id'] ?? '',
      status: json['status'] ?? '',
      amount: double.tryParse(json['amount'].toString()) ?? 0.0,
      currency: json['currency'] ?? 'VND',
      hasPurchased: json['has_purchased'] ?? false,
      transactionStatus: json['transaction_status'],
    );
  }
}
