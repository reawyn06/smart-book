import 'book.dart';

class LibraryItem {
  final int id;
  final String userId;
  final String bookId;
  String status;
  double readingProgress;
  bool isFavorite;
  Book? book;

  LibraryItem({
    required this.id,
    required this.userId,
    required this.bookId,
    required this.status,
    required this.readingProgress,
    required this.isFavorite,
    this.book,
  });

  double get normalizedProgress {
    if (readingProgress > 1.0) {
      return (readingProgress / 100.0).clamp(0.0, 1.0);
    }
    return readingProgress.clamp(0.0, 1.0);
  }

  int get percent => (normalizedProgress * 100).round();

  factory LibraryItem.fromJson(Map<String, dynamic> json) {
    return LibraryItem(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      userId: json['user_id'] ?? '',
      bookId: json['book_id'] ?? '',
      status: json['status'] ?? 'Reading',
      readingProgress: (json['reading_progress'] as num?)?.toDouble() ?? 0.0,
      isFavorite: json['is_favorite'] ?? false,
      book: json['book'] != null ? Book.fromJson(json['book']) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'book_id': bookId,
      'status': status,
      'reading_progress': readingProgress,
      'is_favorite': isFavorite,
    };
  }
}
