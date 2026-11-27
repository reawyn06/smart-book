import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../viewmodels/profile_view_model.dart';
import '../widgets/profile_avatar.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, required this.viewModel});

  final ProfileViewModel viewModel;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _profile = widget.viewModel.profile!;
  late final _name = TextEditingController(text: _profile.name);
  late final _bio = TextEditingController(text: _profile.bio);
  late final _avatar = TextEditingController(text: _profile.avatarUrl);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _avatar.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.viewModel.save(
        name: _valueOrNull(_name),
        bio: _valueOrNull(_bio),
        avatarUrl: _valueOrNull(_avatar),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Chưa lưu được hồ sơ. Vui lòng thử lại.';
      });
    }
  }

  String? _valueOrNull(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  String? _validateAvatar(String? input) {
    final value = input?.trim() ?? '';
    if (value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (value.length > 2048 ||
        uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return 'Nhập liên kết ảnh HTTPS hợp lệ.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(title: const Text('Chỉnh sửa hồ sơ')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ProfileAvatar(
                      name: _profile.displayName,
                      imageUrl: _profile.avatarUrl,
                      size: 60,
                    ),
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _name,
                    enabled: !_saving,
                    maxLength: 60,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: 'Tên hiển thị',
                      hintText: _profile.email.split('@').first,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _bio,
                    enabled: !_saving,
                    maxLength: 240,
                    minLines: 2,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Giới thiệu'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _avatar,
                    enabled: !_saving,
                    keyboardType: TextInputType.url,
                    validator: _validateAvatar,
                    decoration: InputDecoration(
                      labelText: 'Liên kết ảnh đại diện',
                      hintText: 'https://…',
                      helperText: 'Để trống để dùng chữ cái đầu của tên.',
                      helperMaxLines: 2,
                      suffixIcon: IconButton(
                        tooltip: 'Xóa liên kết ảnh',
                        onPressed: _saving ? null : _avatar.clear,
                        icon: const Icon(Icons.clear_rounded),
                      ),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'Đang lưu…' : 'Lưu thay đổi'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
