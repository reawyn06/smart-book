import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../data/datasources/offline_reading_store.dart';
import '../../domain/models/book.dart';
import 'reader_screen.dart';

class OfflineBooksScreen extends StatefulWidget {
  const OfflineBooksScreen({super.key});

  @override
  State<OfflineBooksScreen> createState() => _OfflineBooksScreenState();
}

class _OfflineBooksScreenState extends State<OfflineBooksScreen> {
  late Future<List<({Book book, double progress})>> _books = OfflineReadingStore
      .instance
      .list();

  void _reload() {
    setState(() {
      _books = OfflineReadingStore.instance.list();
    });
  }

  Future<void> _remove(Book book) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa bản tải?'),
        content: Text('“${book.title}” sẽ cần kết nối mạng để đọc lại.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa bản tải'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await OfflineReadingStore.instance.removeDownload(book.id);
      if (mounted) _reload();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa xóa được bản tải. Vui lòng thử lại.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(title: const Text('Sách đọc offline')),
      body: SafeArea(
        child: FutureBuilder(
          future: _books,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Chưa đọc được dữ liệu đã lưu.'),
                    TextButton(
                      onPressed: _reload,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              );
            }
            final books = snapshot.data ?? [];
            if (books.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Chọn “Lưu để đọc offline” ở trang chi tiết một cuốn sách miễn phí khi có mạng.',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
              itemCount: books.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final entry = books[index];
                return ListTile(
                  leading: Icon(
                    Icons.menu_book_outlined,
                    color: colors.primary,
                  ),
                  title: Text(
                    entry.book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(entry.book.author),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${entry.progress.round()}%'),
                      IconButton(
                        tooltip: 'Xóa bản tải của ${entry.book.title}',
                        onPressed: () => _remove(entry.book),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ),
                  onTap: () async {
                    await Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ReaderScreen(book: entry.book),
                      ),
                    );
                    if (mounted) _reload();
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}
