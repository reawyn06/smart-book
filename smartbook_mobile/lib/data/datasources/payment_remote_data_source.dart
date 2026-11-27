import 'package:dio/dio.dart';
import '../../core/network/dio_client.dart';
import '../../domain/models/order.dart';

class PaymentRemoteDataSource {
  final DioClient _dioClient;

  PaymentRemoteDataSource(this._dioClient);

  Future<Order> createOrder({
    required String bookId,
    String paymentMethod = 'MOCK',
  }) async {
    try {
      final response = await _dioClient.dio.post(
        '/payments/orders',
        data: {
          'book_id': bookId,
          'payment_method': paymentMethod,
        },
      );
      return Order.fromJson(response.data);
    } on DioException catch (e) {
      final message = e.response?.data?['detail'] ?? e.message ?? 'Lỗi tạo đơn hàng';
      throw Exception(message);
    }
  }

  Future<Map<String, dynamic>> mockCheckout({
    required String orderId,
    String action = 'SUCCESS',
  }) async {
    try {
      final response = await _dioClient.dio.post(
        '/payments/mock-checkout/$orderId?action=$action',
      );
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      final message = e.response?.data?['detail'] ?? e.message ?? 'Lỗi xác nhận thanh toán giả lập';
      throw Exception(message);
    }
  }

  Future<OrderStatusInfo> getOrderStatus(String orderId) async {
    try {
      final response = await _dioClient.dio.get(
        '/payments/orders/$orderId/status',
      );
      return OrderStatusInfo.fromJson(response.data);
    } on DioException catch (e) {
      final message = e.response?.data?['detail'] ?? e.message ?? 'Lỗi kiểm tra trạng thái đơn hàng';
      throw Exception(message);
    }
  }

  Future<void> cancelOrder(String orderId) async {
    try {
      await _dioClient.dio.post('/payments/orders/$orderId/cancel');
    } on DioException catch (e) {
      final message = e.response?.data?['detail'] ?? e.message ?? 'Lỗi hủy đơn hàng';
      throw Exception(message);
    }
  }

  Future<List<Map<String, dynamic>>> getMyPurchases() async {
    try {
      final response = await _dioClient.dio.get('/payments/my-purchases');
      return (response.data as List).map((e) => e as Map<String, dynamic>).toList();
    } on DioException catch (e) {
      final message = e.response?.data?['detail'] ?? e.message ?? 'Lỗi tải danh sách mua hàng';
      throw Exception(message);
    }
  }
}
