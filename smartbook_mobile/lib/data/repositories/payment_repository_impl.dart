import '../../domain/models/order.dart';
import '../../domain/repositories/payment_repository.dart';
import '../datasources/payment_remote_data_source.dart';

class PaymentRepositoryImpl implements PaymentRepository {
  final PaymentRemoteDataSource remoteDataSource;

  PaymentRepositoryImpl({required this.remoteDataSource});

  @override
  Future<Order> createOrder({required String bookId, String paymentMethod = 'MOCK'}) {
    return remoteDataSource.createOrder(bookId: bookId, paymentMethod: paymentMethod);
  }

  @override
  Future<Map<String, dynamic>> mockCheckout({required String orderId, String action = 'SUCCESS'}) {
    return remoteDataSource.mockCheckout(orderId: orderId, action: action);
  }

  @override
  Future<OrderStatusInfo> getOrderStatus(String orderId) {
    return remoteDataSource.getOrderStatus(orderId);
  }

  @override
  Future<void> cancelOrder(String orderId) {
    return remoteDataSource.cancelOrder(orderId);
  }

  @override
  Future<List<Map<String, dynamic>>> getMyPurchases() {
    return remoteDataSource.getMyPurchases();
  }
}
