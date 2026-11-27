import '../models/order.dart';

abstract class PaymentRepository {
  Future<Order> createOrder({required String bookId, String paymentMethod = 'MOCK'});
  Future<Map<String, dynamic>> mockCheckout({required String orderId, String action = 'SUCCESS'});
  Future<OrderStatusInfo> getOrderStatus(String orderId);
  Future<void> cancelOrder(String orderId);
  Future<List<Map<String, dynamic>>> getMyPurchases();
}
