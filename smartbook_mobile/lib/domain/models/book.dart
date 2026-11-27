import '../../core/network/dio_client.dart';

class Book {
  final String id;
  final String title;
  final String author;
  final String? coverUrl;
  final String? categories;
  final String? description; 
  final double price;
  final bool isFree;
  bool isPurchased; 

  Book({
    required this.id,
    required this.title,
    required this.author,
    this.coverUrl,
    this.categories,
    this.description,
    required this.price,
    required this.isFree,
    this.isPurchased = false,
  });

  factory Book.fromJson(Map<String, dynamic> json) {
    final String bookId = (json['id'] ?? '').toString();
    String? rawCover = json['cover_url']?.toString();
    if (rawCover != null && rawCover.isNotEmpty && bookId.isNotEmpty) {
      // Proxy qua Backend để có CORS headers chuẩn cho Flutter Web (CanvasKit) và Android
      rawCover = '${DioClient.baseUrl}/books/$bookId/cover';
    }
    return Book(
      id: bookId,
      title: json['title'] ?? 'Chưa cập nhật tên',
      author: json['author'] ?? 'Khuyết danh',
      coverUrl: rawCover,
      categories: json['categories'],
      description: json['description'],
      price: double.tryParse(json['price'].toString()) ?? 0.0,
      isFree: json['is_free'] ?? false,
      isPurchased: json['is_purchased'] ?? false,
    );
  }
}